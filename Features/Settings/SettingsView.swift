import SwiftUI
import MandarinCore

struct SettingsView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss

    @State private var confirmReset = false
    @State private var shareURL: URL?
    @State private var reminderError: String?
    @State private var showExport = false

    var body: some View {
        @Bindable var preferences = environment.preferences
        Form {
            Section("Learning") {
                Picker("Learning mode", selection: $preferences.value.learningMode) {
                    Text("Listen and speak").tag(LearningMode.listenAndSpeak)
                    Text("Read along too").tag(LearningMode.full)
                }
                Text("Listen and speak hides Chinese characters. Pinyin, tone marks and English stay. You can change this at any time.")
                    .font(.caption2)
                    .foregroundStyle(Tokens.textSecondary)
                if preferences.value.learningMode == .full {
                    Picker("Characters", selection: $preferences.value.charset) {
                        Text("Simplified (汉语)").tag(ChineseCharset.simplified)
                        Text("Traditional (漢語)").tag(ChineseCharset.traditional)
                    }
                }
                Picker("Level", selection: $preferences.value.level) {
                    ForEach(1...4, id: \.self) { level in
                        Text("HSK \(level)").tag(level)
                    }
                }
                Picker("Daily goal", selection: $preferences.value.dailyMinutes) {
                    Text("5 minutes").tag(5)
                    Text("10 minutes").tag(10)
                    Text("20 minutes").tag(20)
                }
            }

            Section("Subtitles") {
                if preferences.value.learningMode == .listenAndSpeak {
                    Toggle("Show pinyin", isOn: .constant(true))
                        .disabled(true)
                    Text("Pinyin stays on in this mode. Chinese characters are hidden.")
                        .font(.caption2)
                        .foregroundStyle(Tokens.textSecondary)
                    Toggle("Show English", isOn: $preferences.value.showEnglish)
                    Toggle("Tone colours", isOn: $preferences.value.toneColors)
                } else {
                    Toggle("Show Chinese characters", isOn: $preferences.value.showHanzi)
                    Toggle("Show pinyin", isOn: $preferences.value.showPinyin)
                    Toggle("Show English", isOn: $preferences.value.showEnglish)
                    Toggle("Tone colours", isOn: $preferences.value.toneColors)
                }
                Text("Tone marks always stay visible. Colours are an extra hint, never the only signal.")
                    .font(.caption2)
                    .foregroundStyle(Tokens.textSecondary)
            }

            Section("Audio") {
                Picker("Playback speed", selection: $preferences.value.playbackSpeed) {
                    Text("0.5×").tag(0.5)
                    Text("0.75×").tag(0.75)
                    Text("1×").tag(1.0)
                }
                .pickerStyle(.segmented)
            }

            Section("Reminder") {
                Toggle("Daily reminder", isOn: $preferences.value.reminderEnabled)
                    .tint(Tokens.accent)
                    .onChange(of: preferences.value.reminderEnabled) { _, enabled in
                        Task { await updateReminder(enabled: enabled) }
                    }
                if preferences.value.reminderEnabled {
                    Picker("Time", selection: $preferences.value.reminderHour) {
                        ForEach(6...22, id: \.self) { hour in
                            Text(String(format: "%02d:00", hour)).tag(hour)
                        }
                    }
                    .onChange(of: preferences.value.reminderHour) { _, hour in
                        Task { await environment.reminders.scheduleDaily(hour: hour) }
                    }
                }
                if let reminderError = reminderError {
                    Text(reminderError)
                        .font(.caption)
                        .foregroundStyle(Tokens.warning)
                }
                Text("Reminders are local notifications. The app asks after your first lesson, never during setup.")
                    .font(.caption2)
                    .foregroundStyle(Tokens.textSecondary)
            }

            Section("Content and AI") {
                NavigationLink {
                    DownloadsView()
                } label: {
                    Label("Downloads and storage", systemImage: "arrow.down.circle")
                }
                NavigationLink {
                    AISettingsView()
                } label: {
                    Label("AI conversation", systemImage: "sparkles")
                }
            }

            Section("Your data") {
                Button {
                    exportData()
                } label: {
                    Label("Export my data (JSON)", systemImage: "square.and.arrow.up")
                }
                if let shareURL = shareURL {
                    ShareLink(item: shareURL) {
                        Label("Share the exported file", systemImage: "doc")
                    }
                }
                Button("Delete all local learning data", role: .destructive) {
                    confirmReset = true
                }
                Text("Deleting learning data does not delete API keys. Delete a key in AI settings. There is no account and no cloud copy.")
                    .font(.caption2)
                    .foregroundStyle(Tokens.textSecondary)
            }

            Section {
                NavigationLink {
                    AcknowledgementsView()
                } label: {
                    Label("Acknowledgements", systemImage: "doc.text")
                }
                HStack {
                    Text("Version")
                    Spacer()
                    Text(environment.versionText).foregroundStyle(Tokens.textSecondary)
                }
                HStack {
                    Text("Content")
                    Spacer()
                    Text("v\(environment.content.contentVersion) · seed").foregroundStyle(Tokens.textSecondary)
                }
            } header: {
                Text("About")
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            let current = environment.preferences.value
            environment.userData.updateProfile(
                goal: current.goal,
                level: current.level,
                charset: current.charset,
                dailyMinutes: current.dailyMinutes,
                onboardingDone: true
            )
        }
        .alert("Delete all learning data?", isPresented: $confirmReset) {
            Button("Delete", role: .destructive) {
                environment.userData.deleteAllData()
                environment.preferences.reset()
                environment.clipCache.clear()
                environment.refreshKnownWords(force: true)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes your deck, review history, progress, saved clips and settings from this device. It cannot be undone.")
        }
    }

    private func updateReminder(enabled: Bool) async {
        reminderError = nil
        guard enabled else {
            environment.reminders.cancel()
            return
        }
        let granted = await environment.reminders.requestAuthorization()
        if granted {
            await environment.reminders.scheduleDaily(hour: environment.preferences.value.reminderHour)
        } else {
            environment.updatePreferences { $0.reminderEnabled = false }
            reminderError = "Notifications are off for this app. Turn them on in iOS Settings to use reminders."
        }
    }

    private func exportData() {
        let script = environment.preferences.value.learningMode.script
        guard let data = environment.userData.exportJSON(script: script, content: environment.content) else {
            reminderError = "Could not build the export. Try again."
            return
        }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("mandarinloop-export.json")
        do {
            try data.write(to: url, options: .atomic)
            shareURL = url
        } catch {
            reminderError = "Could not write the export file."
        }
    }
}
