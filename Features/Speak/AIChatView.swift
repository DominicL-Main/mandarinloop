import Foundation
import NaturalLanguage
import SwiftUI
import MandarinCore

struct AIChatView: View {
    @Environment(AppEnvironment.self) private var environment

    private struct Bubble: Identifiable {
        var id = UUID()
        var isUser: Bool
        var text: String
        var parsed: ParsedReply?
        var warning: String? = nil
    }

    @State private var bubbles: [Bubble] = []
    @State private var context: [ChatMessage] = []
    @State private var input = ""
    @State private var selectedRolePlayID = ""
    @State private var isStreaming = false
    @State private var streamingText = ""
    @State private var errorMessage: String?
    @State private var showConsent = false
    @State private var requestTask: Task<Void, Never>?

    private var rolePlays: [RolePlay] { environment.content.rolePlays }
    private var selectedRolePlay: RolePlay? {
        rolePlays.first { $0.id == selectedRolePlayID } ?? rolePlays.first
    }
    private var turnsUsed: Int { bubbles.filter { !$0.isUser }.count }
    private var turnLimit: Int { 20 }

    private var showsHanzi: Bool {
        environment.preferences.value.learningMode == .full
    }

    var body: some View {
        VStack(spacing: 0) {
            scenarioBar
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: Tokens.space3) {
                        intro
                        ForEach(bubbles) { bubble in
                            bubbleView(bubble)
                                .id(bubble.id)
                        }
                        if isStreaming && !streamingText.isEmpty {
                            Text(LearningDisplay.text(streamingText, showsHanzi: showsHanzi))
                                .font(.body)
                                .foregroundStyle(Tokens.textSecondary)
                                .padding(Tokens.space3)
                                .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusMedium))
                                .id("streaming")
                        }
                        if let errorMessage = errorMessage {
                            ErrorBanner(message: errorMessage)
                        }
                        if needsConsent {
                            Button("Review AI permission") { showConsent = true }
                                .buttonStyle(.bordered)
                                .tint(Tokens.warning)
                        }
                    }
                    .padding(Tokens.space4)
                }
                .onChange(of: bubbles.count) { _, _ in
                    if let last = bubbles.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }
            inputBar
        }
        .screenBackground()
        .navigationTitle("AI conversation")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if selectedRolePlayID.isEmpty {
                selectedRolePlayID = rolePlays.first?.id ?? ""
            }
        }
        .onDisappear {
            requestTask?.cancel()
            environment.tts.stop()
        }
        .sheet(isPresented: $showConsent) {
            AIConsentView(provider: environment.aiSettings.provider)
        }
    }

    private var needsConsent: Bool {
        environment.aiSettings.canSend().needsConsent
    }

    private var scenarioBar: some View {
        HStack(spacing: Tokens.space2) {
            Picker("Scenario", selection: $selectedRolePlayID) {
                ForEach(rolePlays) { rolePlay in
                    Text(LearningDisplay.text(rolePlay.title, showsHanzi: showsHanzi)).tag(rolePlay.id)
                }
            }
            .tint(Tokens.accent)
            Spacer()
            Text("\(turnsUsed)/\(turnLimit)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(Tokens.textSecondary)
            if !bubbles.isEmpty {
                Button("Clear") {
                    bubbles = []
                    context = []
                    errorMessage = nil
                }
                .font(.caption)
            }
        }
        .padding(.horizontal, Tokens.space4)
        .padding(.vertical, Tokens.space2)
        .background(.ultraThinMaterial)
    }

    private var intro: some View {
        SectionCard {
            Text("You are talking to \(environment.aiSettings.provider.displayName) using your own key.")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Tokens.textPrimary)
            Text("Messages you send here leave this device and go to the provider. Audio never does. The app never sees your key; it stays in the Keychain.")
                .font(.caption)
                .foregroundStyle(Tokens.textSecondary)
            Text("The tutor is told to stay in character, keep replies short, and stay near your vocabulary. Model output can still be wrong.")
                .font(.caption)
                .foregroundStyle(Tokens.textSecondary)
        }
    }

    private func bubbleView(_ bubble: Bubble) -> some View {
        HStack(alignment: .top) {
            if bubble.isUser { Spacer(minLength: 34) }
            VStack(alignment: .leading, spacing: 3) {
                if let parsed = bubble.parsed {
                    let pinyin = LearningDisplay.pinyin(parsed.replyHanzi)
                    if showsHanzi {
                        Text(parsed.replyHanzi)
                            .font(.title3)
                            .foregroundStyle(Tokens.textPrimary)
                        if !pinyin.isEmpty {
                            Text(pinyin)
                                .font(.caption)
                                .foregroundStyle(Tokens.textSecondary)
                        }
                    } else {
                        Text(pinyin)
                            .font(.title3)
                            .foregroundStyle(Tokens.textPrimary)
                    }
                    if !parsed.translationEN.isEmpty {
                        Text(LearningDisplay.text(parsed.translationEN, showsHanzi: showsHanzi))
                            .font(.footnote)
                            .foregroundStyle(Tokens.textSecondary)
                    }
                    if let warning = bubble.warning {
                        Text(warning)
                            .font(.caption2)
                            .foregroundStyle(Tokens.warning)
                    }
                    ForEach(Array(parsed.corrections.enumerated()), id: \.offset) { _, correction in
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(LearningDisplay.text(correction.original, showsHanzi: showsHanzi)) → \(LearningDisplay.text(correction.better, showsHanzi: showsHanzi))")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Tokens.warning)
                            if !correction.why.isEmpty {
                                Text(LearningDisplay.text(correction.why, showsHanzi: showsHanzi))
                                    .font(.caption2)
                                    .foregroundStyle(Tokens.textSecondary)
                            }
                        }
                    }
                    Button {
                        environment.tts.speak(parsed.replyHanzi, rate: 0.44)
                    } label: {
                        Label("Hear it", systemImage: "speaker.wave.2")
                            .font(.caption2)
                    }
                    .buttonStyle(.borderless)
                    .tint(Tokens.accent)
                } else {
                    Text(LearningDisplay.text(bubble.text, showsHanzi: showsHanzi))
                        .font(.body)
                        .foregroundStyle(Tokens.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(Tokens.space3)
            .background(
                bubble.isUser ? Tokens.accent.opacity(0.16) : Tokens.surface,
                in: RoundedRectangle(cornerRadius: Tokens.radiusMedium)
            )
            if !bubble.isUser { Spacer(minLength: 34) }
        }
    }

    private var inputBar: some View {
        VStack(spacing: Tokens.space2) {
            if let remaining = environment.aiSettings.remainingDailyTokens() {
                Text("\(remaining) tokens left in today's cap")
                    .font(.caption2)
                    .foregroundStyle(remaining == 0 ? Tokens.danger : Tokens.textSecondary)
            }
            HStack(spacing: Tokens.space2) {
                TextField(showsHanzi ? "Write in Chinese or English" : "Write in pinyin or English", text: $input, axis: .vertical)
                    .lineLimit(1...4)
                    .textFieldStyle(.roundedBorder)
                    .disabled(isStreaming)
                Button {
                    send()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title2)
                }
                .buttonStyle(.borderless)
                .tint(Tokens.accent)
                .disabled(isStreaming || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("Send message")
            }
            if isStreaming {
                ProgressView("Thinking…")
                    .font(.caption)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(Tokens.space3)
        .background(.ultraThinMaterial)
    }

    private func send() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isStreaming else { return }
        guard turnsUsed < turnLimit else {
            errorMessage = "This session reached its \(turnLimit)-turn limit. Clear the conversation to continue."
            return
        }
        let decision = environment.aiSettings.canSend()
        guard decision.allowed else {
            errorMessage = decision.reason + " Open Settings → AI to finish setup."
            return
        }
        guard let key = environment.aiSettings.apiKey, !key.isEmpty else {
            errorMessage = "No API key is saved. Add one in Settings → AI."
            return
        }
        if let remaining = environment.aiSettings.remainingDailyTokens(), remaining <= 0 {
            errorMessage = "You reached the daily token cap you set. Raise it in Settings → AI or continue tomorrow."
            return
        }
        let model = environment.aiSettings.modelID
        guard !model.isEmpty else {
            errorMessage = "Choose a model in Settings → AI."
            return
        }

        input = ""
        errorMessage = nil
        streamingText = ""
        isStreaming = true
        bubbles.append(Bubble(isUser: true, text: text))
        context.append(ChatMessage(role: .user, text: text))

        let rolePlay = selectedRolePlay
        let allowed = allowedVocabulary()
        let prompt = PromptBuilder.systemPrompt(
            PromptContext(
                scenarioTitle: rolePlay?.title ?? "Everyday Mandarin conversation",
                npcRole: rolePlay?.title ?? "a friendly local friend",
                level: environment.preferences.value.level,
                traditionalCharacters: environment.preferences.value.charset == .traditional,
                allowedWords: allowed,
                targetWords: []
            )
        )
        let chat = ChatRequest(
            system: prompt,
            messages: PromptBuilder.contextMessages(context),
            maxTokens: 400,
            temperature: 0.7,
            wantsJSON: true
        )
        let provider = environment.aiSettings.provider
        let baseURL = environment.aiSettings.effectiveBaseURL
        let consent = environment.aiSettings.consentRecord
        let version = environment.aiSettings.consentTextVersion

        requestTask = Task {
            var raw = ""
            do {
                let stream = environment.providerClient.stream(
                    chat: chat,
                    provider: provider,
                    model: model,
                    baseURL: baseURL,
                    apiKey: key,
                    consent: consent,
                    consentTextVersion: version
                )
                for try await event in stream {
                    switch event {
                    case .text(let chunk):
                        raw += chunk
                        streamingText = raw
                    case .usage(let usage):
                        environment.aiSettings.recordUsage(usage)
                    case .done:
                        break
                    }
                }
                guard !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw ProviderError.malformed
                }
                var parsed = ReplyValidator.parse(raw)
                // If the tutor drifted above the learner's vocabulary, ask once
                // for a simpler reply. Keep the first reply if that retry fails.
                if let first = parsed, unknownFraction(for: first.replyHanzi) > ReplyValidator.maximumUnknownFraction {
                    let retryMessages = PromptBuilder.contextMessages(
                        context + [ChatMessage(role: .assistant, text: first.replyHanzi)]
                    )
                    let stricter = ChatRequest(
                        system: prompt + "\nThe last reply used words above the learner's level. Reply again in 1 short sentence using only the allowed vocabulary. Output JSON only.",
                        messages: retryMessages,
                        maxTokens: 400,
                        temperature: 0.4,
                        wantsJSON: true
                    )
                    do {
                        var retryRaw = ""
                        let retryStream = environment.providerClient.stream(
                            chat: stricter,
                            provider: provider,
                            model: model,
                            baseURL: baseURL,
                            apiKey: key,
                            consent: consent,
                            consentTextVersion: version
                        )
                        for try await event in retryStream {
                            switch event {
                            case .text(let chunk):
                                retryRaw += chunk
                                streamingText = retryRaw
                            case .usage(let usage):
                                environment.aiSettings.recordUsage(usage)
                            case .done:
                                break
                            }
                        }
                        if let simpler = ReplyValidator.parse(retryRaw) {
                            parsed = simpler
                            raw = retryRaw
                        }
                    } catch {
                        // The first reply is still usable; do not replace it with an error.
                    }
                }
                let tooHard = parsed.map { unknownFraction(for: $0.replyHanzi) > ReplyValidator.maximumUnknownFraction } ?? false
                bubbles.append(
                    Bubble(
                        isUser: false,
                        text: raw,
                        parsed: parsed,
                        warning: tooHard ? "Some words are above your level. Tap a word to look it up." : nil
                    )
                )
                let replyText = parsed?.replyHanzi ?? raw
                context.append(ChatMessage(role: .assistant, text: replyText))
                context = PromptBuilder.contextMessages(context)
                if parsed != nil {
                    Haptics.success()
                }
            } catch {
                errorMessage = environment.aiErrorText(error)
                if !raw.isEmpty {
                    streamingText = ""
                }
            }
            streamingText = ""
            isStreaming = false
        }
    }

    private func unknownFraction(for text: String) -> Double {
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.string = text
        var tokens: [String] = []
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            tokens.append(String(text[range]))
            return true
        }
        var byHanzi: [String: Lemma] = [:]
        var hskByID: [Int: Int] = [:]
        for lemma in environment.content.lemmas {
            byHanzi[lemma.hanzi] = lemma
            hskByID[lemma.id] = lemma.hsk
        }
        return ReplyValidator.unknownFraction(
            tokens: tokens,
            resolve: { byHanzi[$0]?.id },
            known: environment.knownWords.knownIDs,
            level: environment.preferences.value.level,
            lemmaHSK: { hskByID[$0] }
        )
    }

    private func allowedVocabulary() -> [String] {
        let known = environment.knownWords.knownIDs
        let lemmas = environment.content.lemmas
            .filter { known.contains($0.id) }
            .sorted { $0.freq < $1.freq }
            .prefix(180)
            .map(\.hanzi)
        if lemmas.isEmpty {
            return environment.content.lemmas.sorted { $0.freq < $1.freq }.prefix(120).map(\.hanzi)
        }
        return Array(lemmas)
    }
}

struct AIConsentView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss

    let provider: ProviderID

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.space4) {
                    Text("Your words leave this device")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Tokens.textPrimary)
                    Text(AIConsentPolicy.disclosure(provider: provider))
                        .font(.body)
                        .foregroundStyle(Tokens.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Version \(environment.aiSettings.consentTextVersion). You can revoke this in Settings → AI at any time.")
                        .font(.caption)
                        .foregroundStyle(Tokens.textSecondary)
                    Button {
                        environment.aiSettings.grantConsent()
                        dismiss()
                    } label: {
                        Text("Allow").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .tint(Tokens.accent)
                    Button("Not now") { dismiss() }
                        .frame(maxWidth: .infinity)
                        .foregroundStyle(Tokens.textSecondary)
                }
                .padding(Tokens.space5)
            }
            .background(Tokens.background)
            .navigationTitle("AI permission")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
