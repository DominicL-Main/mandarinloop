import SwiftUI
import MandarinCore

struct RolePlayPlayerView: View {
    let rolePlay: RolePlay

    @Environment(AppEnvironment.self) private var environment
    @State private var session: ScriptedSession
    @State private var input = ""
    @State private var voiceInput: String?
    @State private var hint: String?
    @State private var errorMessage: String?
    @State private var finished = false
    @State private var isRecording = false
    @State private var didStart = false

    init(rolePlay: RolePlay) {
        self.rolePlay = rolePlay
        _session = State(initialValue: ScriptedSession(rolePlay: rolePlay))
    }

    private var npcTurns: [ScriptedTurn] {
        session.turns.filter { $0.speaker == "npc" }
    }

    private var showsHanzi: Bool {
        environment.preferences.value.learningMode == .full
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.space3) {
                    Text("You are practising: \(LearningDisplay.text(rolePlay.title, showsHanzi: showsHanzi))")
                        .font(.caption)
                        .foregroundStyle(Tokens.textSecondary)

                    ForEach(Array(session.turns.enumerated()), id: \.offset) { _, turn in
                        turnBubble(turn)
                    }

                    if let hint = hint {
                        HStack(alignment: .top, spacing: Tokens.space2) {
                            Image(systemName: "lightbulb")
                                .foregroundStyle(Tokens.warning)
                            Text(LearningDisplay.text(hint, showsHanzi: showsHanzi))
                                .font(.footnote)
                                .foregroundStyle(Tokens.textPrimary)
                        }
                        .padding(Tokens.space3)
                        .background(Tokens.warning.opacity(0.12), in: RoundedRectangle(cornerRadius: Tokens.radiusSmall))
                    }

                    if finished {
                        SectionCard {
                            Label("Role-play complete", systemImage: "checkmark.seal.fill")
                                .foregroundStyle(Tokens.success)
                            Text("Switch to another scenario, or try it again with a different answer.")
                                .font(.footnote)
                                .foregroundStyle(Tokens.textSecondary)
                            HStack {
                                Button("Restart") { restart() }
                                    .buttonStyle(.borderedProminent)
                                    .tint(Tokens.accent)
                                Button("Done") {
                                    environment.selectedTab = .speak
                                    restart(clearOnly: true)
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                }
                .padding(Tokens.space4)
            }

            if !finished {
                inputBar
            }
        }
        .screenBackground()
        .navigationTitle(LearningDisplay.text(rolePlay.title, showsHanzi: showsHanzi))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: startIfNeeded)
        .onDisappear { environment.tts.stop() }
    }

    private func turnBubble(_ turn: ScriptedTurn) -> some View {
        HStack {
            if turn.speaker == "you" { Spacer(minLength: 30) }
            VStack(alignment: .leading, spacing: 3) {
                Text(showsHanzi
                     ? turn.text
                     : (turn.pinyin.isEmpty ? LearningDisplay.pinyin(turn.text) : turn.pinyin))
                    .font(.title3)
                    .foregroundStyle(Tokens.textPrimary)
                if showsHanzi && !turn.pinyin.isEmpty {
                    Text(turn.pinyin)
                        .font(.caption)
                        .foregroundStyle(Tokens.textSecondary)
                }
                if !turn.en.isEmpty {
                    Text(LearningDisplay.text(turn.en, showsHanzi: showsHanzi))
                        .font(.caption)
                        .foregroundStyle(Tokens.textSecondary)
                }
                if turn.speaker == "npc" {
                    Button {
                        environment.tts.speak(turn.text, rate: 0.44)
                    } label: {
                        Label("Hear", systemImage: "speaker.wave.2")
                            .font(.caption2)
                    }
                    .buttonStyle(.borderless)
                    .tint(Tokens.accent)
                }
            }
            .padding(Tokens.space3)
            .background(
                turn.speaker == "npc" ? Tokens.surface : Tokens.accent.opacity(0.16),
                in: RoundedRectangle(cornerRadius: Tokens.radiusMedium)
            )
            if turn.speaker == "npc" { Spacer(minLength: 30) }
        }
    }

    private var inputBar: some View {
        VStack(spacing: Tokens.space2) {
            if let errorMessage = errorMessage {
                ErrorBanner(message: errorMessage)
            }
            HStack(spacing: Tokens.space2) {
                TextField(showsHanzi ? "Type your answer in Chinese" : "Type your answer", text: $input)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .onSubmit { submit() }
                Button {
                    Task { await record() }
                } label: {
                    Image(systemName: isRecording ? "waveform" : "mic")
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.bordered)
                .disabled(isRecording)
                .accessibilityLabel("Record an answer")
                Button {
                    submit()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title2)
                }
                .buttonStyle(.borderless)
                .tint(Tokens.accent)
                .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("Send answer")
            }
            HStack {
                if let hints = session.currentNode?.hints, !hints.isEmpty {
                    Button {
                        hint = hints.first
                    } label: {
                        Label("Hint", systemImage: "lightbulb")
                    }
                    .font(.caption)
                    .foregroundStyle(Tokens.textSecondary)
                }
                Spacer()
                Text(showsHanzi
                     ? "Typed or spoken answers both work."
                     : "Speak your answer. Typing Chinese characters also works.")
                    .font(.caption2)
                    .foregroundStyle(Tokens.textSecondary)
            }
        }
        .padding(Tokens.space3)
        .background(.ultraThinMaterial)
    }

    private func startIfNeeded() {
        guard !didStart else { return }
        didStart = true
        if let turn = session.start() {
            environment.tts.speak(turn.text, rate: 0.44)
        }
    }

    private func restart(clearOnly: Bool = false) {
        session = ScriptedSession(rolePlay: rolePlay)
        input = ""
        voiceInput = nil
        hint = nil
        errorMessage = nil
        finished = false
        didStart = false
        if clearOnly { return }
        startIfNeeded()
    }

    private func submit() {
        let visible = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !visible.isEmpty else { return }
        let answer: String
        if let raw = voiceInput, visible == LearningDisplay.text(raw, showsHanzi: showsHanzi) {
            answer = raw
        } else {
            answer = visible
        }
        let result = session.submit(answer)
        input = ""
        voiceInput = nil
        hint = result.hint
        switch result.outcome {
        case .accepted:
            errorMessage = nil
            Haptics.success()
        case .hint:
            errorMessage = nil
        case .fallback:
            errorMessage = "The role-play did not understand that. Try a shorter answer, or ask for a hint."
        }
        if let reply = result.npcReply {
            environment.tts.speak(reply.text, rate: 0.44)
        }
        if result.finished {
            finished = true
        }
    }

    private func record() async {
        errorMessage = nil
        environment.tts.stop()
        isRecording = true
        guard await environment.recorder.start() else {
            isRecording = false
            errorMessage = "Microphone unavailable. Type your answer instead."
            return
        }
        try? await Task.sleep(nanoseconds: 2_800_000_000)
        guard let take = await environment.recorder.stop() else {
            isRecording = false
            errorMessage = "No audio was captured. Type your answer instead."
            return
        }
        isRecording = false
        if let text = await environment.speech.transcribe(url: take.fileURL), !text.isEmpty {
            voiceInput = text
            input = LearningDisplay.text(text, showsHanzi: showsHanzi)
            environment.userData.addSpokenLine()
        } else {
            errorMessage = "On-device speech recognition is unavailable here. Type your answer instead."
        }
    }
}
