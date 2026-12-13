import SwiftUI
import MandarinCore

struct SavedClipsView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.studyScript) private var script

    private var savedClips: [Clip] {
        let ids = environment.userData.savedClipIDs()
        return environment.content.clips.filter { ids.contains($0.id) }
    }

    private var toneColors: Bool { environment.preferences.value.toneColors }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.space3) {
                if savedClips.isEmpty {
                    EmptyStateView(
                        title: "No saved clips",
                        message: "Tap the heart while watching. Saved clips are available offline and feed your shadowing list.",
                        systemImage: "heart",
                        actionTitle: "Go to Watch",
                        action: { environment.selectedTab = .watch }
                    )
                } else {
                    ForEach(savedClips) { clip in
                        let text = SavedClipDisplay.text(for: clip, script: script)
                        SectionCard(text.title.isEmpty ? nil : text.title) {
                            Text(text.meta)
                                .font(.caption)
                                .foregroundStyle(Tokens.textSecondary)
                            if !text.line.isEmpty {
                                if script == .pinyin {
                                    TonePinyinText(
                                        pinyin: text.line,
                                        font: .title3,
                                        showColors: toneColors
                                    )
                                } else {
                                    Text(text.line)
                                        .font(.title3)
                                        .foregroundStyle(Tokens.textPrimary)
                                }
                            }
                            if !text.english.isEmpty {
                                Text(text.english)
                                    .font(.caption)
                                    .foregroundStyle(Tokens.textSecondary)
                            }
                            HStack {
                                Button {
                                    environment.tts.speakSequence(clip.lines.map(\.hanzi), rate: 0.45) { _ in } completion: {}
                                } label: {
                                    Label("Play", systemImage: "speaker.wave.2")
                                }
                                .buttonStyle(.bordered)
                                .tint(Tokens.accent)
                                Button(role: .destructive) {
                                    _ = environment.toggleSaved(clipID: clip.id)
                                    Haptics.light()
                                } label: {
                                    Label("Remove", systemImage: "heart.slash")
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                }
            }
            .padding(Tokens.space4)
        }
        .screenBackground()
        .navigationTitle("Saved clips")
        .navigationBarTitleDisplayMode(.inline)
    }
}
