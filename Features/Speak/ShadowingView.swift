import SwiftUI
import MandarinCore

struct ShadowingView: View {
    @Environment(AppEnvironment.self) private var environment

    @State private var selectedLineID: String?
    @State private var reference: [Double] = []
    @State private var attempt: [Double] = []
    @State private var result: ShadowResult?
    @State private var isRecording = false
    @State private var errorMessage: String?
    @State private var didLoad = false

    private struct ShadowLine: Identifiable {
        var clip: Clip
        var line: ClipLine
        var id: String { line.id }
    }

    private var lines: [ShadowLine] {
        let saved = environment.userData.savedClipIDs()
        let sourceClips = environment.content.clips.filter { saved.contains($0.id) }
        let clips = sourceClips.isEmpty ? environment.content.clips : sourceClips
        return clips.flatMap { clip in
            clip.lines.map { ShadowLine(clip: clip, line: $0) }
        }.prefix(40).map { $0 }
    }

    private var selected: ShadowLine? {
        guard let selectedLineID = selectedLineID else { return lines.first }
        return lines.first { $0.id == selectedLineID }
    }

    private var showsHanzi: Bool {
        environment.preferences.value.learningMode == .full
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.space4) {
                Text(environment.userData.savedClipIDs().isEmpty
                     ? "Pick a seed line. Save clips in Watch to build your own shadowing list."
                     : "Lines from your saved clips.")
                    .font(.subheadline)
                    .foregroundStyle(Tokens.textSecondary)

                if lines.isEmpty {
                    EmptyStateView(
                        title: "No lines yet",
                        message: "Save a clip in Watch, then come back to shadow its lines.",
                        systemImage: "waveform",
                        actionTitle: "Go to Watch",
                        action: { environment.selectedTab = .watch }
                    )
                } else if let line = selected {
                    lineCard(line)
                    if let result = result {
                        resultCard(result)
                    } else {
                        recordButton
                    }
                    if let errorMessage = errorMessage {
                        ErrorBanner(message: errorMessage)
                    }
                }
            }
            .padding(Tokens.space4)
        }
        .screenBackground()
        .navigationTitle("Shadowing")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard !didLoad else { return }
            didLoad = true
            selectedLineID = lines.first?.id
            rebuildReference()
        }
        .onChange(of: selectedLineID) { _, _ in
            result = nil
            attempt = []
            errorMessage = nil
            rebuildReference()
        }
        .onDisappear {
            environment.tts.stop()
        }
    }

    private func lineCard(_ line: ShadowLine) -> some View {
        SectionCard {
            Text(LearningDisplay.text(line.clip.title, showsHanzi: showsHanzi))
                .font(.caption.weight(.semibold))
                .foregroundStyle(Tokens.textSecondary)

            Picker("Line", selection: $selectedLineID) {
                ForEach(lines) { item in
                    Text(showsHanzi ? item.line.hanzi : item.line.pinyin)
                        .tag(Optional(item.id))
                }
            }
            .pickerStyle(.menu)
            .tint(Tokens.accent)

            if showsHanzi {
                Text(environment.preferences.value.charset == .traditional ? line.line.hanziTrad : line.line.hanzi)
                    .font(.system(size: 42, weight: .medium))
                    .foregroundStyle(Tokens.textPrimary)
            }
            TonePinyinText(
                pinyin: line.line.pinyin,
                font: showsHanzi ? .title3 : .system(size: 34, weight: .medium),
                showColors: environment.preferences.value.toneColors
            )
            Text(LearningDisplay.text(line.line.en, showsHanzi: showsHanzi))
                .font(.subheadline)
                .foregroundStyle(Tokens.textSecondary)

            Button {
                environment.tts.speak(line.line.hanzi, rate: 0.42)
            } label: {
                Label("Hear the native line", systemImage: "speaker.wave.2")
            }
            .buttonStyle(.bordered)
            .tint(Tokens.accent)

            if !reference.isEmpty {
                PitchContourView(reference: reference, attempt: attempt.isEmpty ? nil : attempt)
                    .frame(height: 150)
                    .padding(.top, Tokens.space2)
            }
            Text("Grey line: the reference. Accent line: your recording.")
                .font(.caption2)
                .foregroundStyle(Tokens.textSecondary)
        }
    }

    private var recordButton: some View {
        VStack(spacing: Tokens.space2) {
            Button {
                Task { await record() }
            } label: {
                Label(isRecording ? "Listening…" : "Record your line", systemImage: isRecording ? "waveform" : "mic.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(isRecording ? Tokens.danger : Tokens.accent)
            .disabled(isRecording)

            Text("A few seconds is enough. Scoring uses pitch shape and timing, not speech recognition.")
                .font(.caption2)
                .foregroundStyle(Tokens.textSecondary)
                .multilineTextAlignment(.center)
        }
    }

    private func resultCard(_ result: ShadowResult) -> some View {
        SectionCard {
            HStack(alignment: .firstTextBaseline) {
                Text("\(Int(result.overallScore.rounded()))")
                    .font(.system(size: 44, weight: .bold))
                    .foregroundStyle(result.passed ? Tokens.success : Tokens.warning)
                Text("/ 100")
                    .font(.subheadline)
                    .foregroundStyle(Tokens.textSecondary)
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Contour \(Int(result.contourScore.rounded()))")
                    Text("Timing \(Int(result.timingScore.rounded()))")
                }
                .font(.caption)
                .foregroundStyle(Tokens.textSecondary)
            }
            Text(result.summary)
                .font(.body)
                .foregroundStyle(Tokens.textPrimary)
            Text("Contours are normalised to your own speaking pitch, so a low voice is not penalised.")
                .font(.caption2)
                .foregroundStyle(Tokens.textSecondary)

            ForEach(result.syllables, id: \.index) { syllable in
                HStack(alignment: .top, spacing: Tokens.space2) {
                    Image(systemName: syllable.isCorrect ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .foregroundStyle(syllable.isCorrect ? Tokens.success : Tokens.warning)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Expected \(syllable.expectedTone.title) · heard \(syllable.perceivedTone.title)")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Tokens.textPrimary)
                        if let hint = syllable.hint {
                            Text(hint)
                                .font(.caption)
                                .foregroundStyle(Tokens.textSecondary)
                        }
                    }
                }
            }

            HStack {
                Button("Try again") {
                    self.result = nil
                    attempt = []
                    errorMessage = nil
                }
                .buttonStyle(.borderedProminent)
                .tint(Tokens.accent)
                Button {
                    environment.tts.speak(selected?.line.hanzi ?? "", rate: 0.42)
                } label: {
                    Label("Hear it again", systemImage: "speaker.wave.2")
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private func rebuildReference() {
        guard let line = selected?.line else {
            reference = []
            return
        }
        if let stored = line.refF0, stored.count >= 3 {
            reference = stored
        } else {
            reference = ShadowScorer.schematicReference(tokens: shadowTokens(for: line))
        }
    }

    private func shadowTokens(for line: ClipLine) -> [ShadowToken] {
        let tokens = line.tokens.compactMap { token -> ShadowToken? in
            guard token.lemmaID != nil else { return nil }
            let duration = Double(max(120, token.endMs - token.startMs))
            let tone = Tone(rawValue: ToneColors.toneNumber(in: token.pinyin) ?? 5) ?? .neutral
            return ShadowToken(durationMs: duration, expectedTone: tone)
        }
        if tokens.isEmpty {
            return [ShadowToken(durationMs: 600, expectedTone: .neutral)]
        }
        return tokens
    }

    private func record() async {
        guard let line = selected?.line else { return }
        errorMessage = nil
        environment.tts.stop()
        isRecording = true
        guard await environment.recorder.start() else {
            isRecording = false
            errorMessage = "The microphone is unavailable. You can still hear the line and read the pitch shape."
            return
        }
        try? await Task.sleep(nanoseconds: 3_200_000_000)
        guard let take = await environment.recorder.stop() else {
            isRecording = false
            errorMessage = "No audio was captured. Check microphone access in Settings."
            return
        }
        isRecording = false
        environment.userData.addSpokenLine()
        environment.userData.addMinutes(1)
        let contour = take.pitch.semitones.compactMap { $0 }
        guard contour.count >= 3 else {
            errorMessage = "No clear pitch was found. Try a little louder and hold the line for a moment."
            return
        }
        attempt = contour
        let tokens = shadowTokens(for: line)
        let reference = line.refF0.flatMap { $0.count >= 3 ? $0 : nil }
            ?? ShadowScorer.schematicReference(tokens: tokens)
        self.reference = reference
        result = ShadowScorer.score(reference: reference, attempt: contour, tokens: tokens)
        Haptics.light()
    }
}
