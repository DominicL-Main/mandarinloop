import Foundation
import SwiftUI
import MandarinCore

/// One active phrase session. The displayed question stays on screen while
/// feedback is shown; the engine advances underneath and the next question is
/// revealed when the learner taps Continue.
struct PhraseStudySessionView: View {
    @Environment(AppEnvironment.self) private var environment
    @Binding var session: PhraseQuizSession
    let onRecord: (StudyPhrase, PhraseQuizSession.AnswerOutcome, Bool) -> Void
    let onFinish: () -> Void
    let onEndEarly: () -> Void

    @State private var displayed: PhraseQuestion?
    @State private var awaitingNext = false
    @State private var didLoad = false

    private var maxQuestions: Int { session.configuration.maxQuestions }

    private var shownAnswered: Int {
        max(0, session.answeredCount - (awaitingNext ? 1 : 0))
    }

    private var progress: Double {
        guard maxQuestions > 0 else { return 0 }
        return min(1, Double(shownAnswered) / Double(maxQuestions))
    }

    private var showsHanzi: Bool {
        environment.preferences.value.learningMode == .full
    }

    private var toneColors: Bool {
        environment.preferences.value.toneColors
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                if let question = displayed {
                    PhraseQuestionCard(
                        question: question,
                        showsHanzi: showsHanzi,
                        toneColors: toneColors,
                        contextualPhrases: session.activePhrases.map(\.hanzi).filter { $0 != question.phrase.hanzi },
                        onSubmit: { correct, spoken in
                            submit(correct: correct, spoken: spoken)
                        },
                        onNext: { next() }
                    )
                    .id(question.id)
                    .padding(Tokens.space4)
                } else {
                    ProgressView("Preparing phrases…")
                        .padding(Tokens.space5)
                }
            }
        }
        .screenBackground()
        .navigationBarBackButtonHidden(true)
        .navigationTitle("Review session")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("End") { onEndEarly() }
            }
        }
        .onAppear {
            guard !didLoad else { return }
            didLoad = true
            displayed = session.current
        }
        .onDisappear {
            environment.tts.stop()
        }
    }

    private var header: some View {
        VStack(spacing: Tokens.space1) {
            ProgressView(value: progress)
                .tint(Tokens.accent)
            HStack {
                Text("Question \(min(shownAnswered + 1, maxQuestions)) of \(maxQuestions)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Tokens.textSecondary)
                Spacer()
                Text("\(session.correctCount) correct · \(session.newPhrasesStudiedCount) new")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Tokens.textSecondary)
            }
            Text("\(session.activeIDs.count) phrases in rotation · missed and mastered phrases come back")
                .font(.caption2)
                .foregroundStyle(Tokens.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Tokens.space4)
        .padding(.vertical, Tokens.space2)
        .background(Tokens.background)
    }

    private func submit(correct: Bool, spoken: Bool) {
        guard !awaitingNext, let question = displayed else { return }
        guard let outcome = session.answer(correct: correct, now: Date()) else { return }
        awaitingNext = true
        onRecord(question.phrase, outcome, spoken)
        if correct {
            Haptics.success()
        } else {
            Haptics.warning()
        }
    }

    private func next() {
        if session.finished || session.current == nil {
            onFinish()
            return
        }
        displayed = session.current
        awaitingNext = false
    }
}

// MARK: - One question

private struct PhraseQuestionCard: View {
    let question: PhraseQuestion
    let showsHanzi: Bool
    let toneColors: Bool
    let contextualPhrases: [String]
    let onSubmit: (Bool, Bool) -> Void
    let onNext: () -> Void

    @Environment(AppEnvironment.self) private var environment

    private struct Evaluation: Equatable {
        var isCorrect: Bool
        var detail: String
        var heard: String?
        var usedAI: Bool
    }

    @State private var selectedOption: String?
    @State private var typedAnswer = ""
    @State private var result: Evaluation?
    @State private var isRecording = false
    @State private var isChecking = false
    @State private var statusMessage: String?
    @State private var showHint = false
    @State private var didAutoPlay = false
    @State private var checkTask: Task<Void, Never>?
    @State private var isGone = false

    private var phrase: StudyPhrase { question.phrase }

    private var isListeningQuestion: Bool {
        question.kind == .listenChoice || question.kind == .listenType
    }

    private var isBusy: Bool {
        isRecording || isChecking || result != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.space4) {
            questionHeader

            switch question.kind {
            case .listenChoice:
                listenChoiceContent
            case .listenType:
                listenTypeContent
            case .produceSpeak:
                produceContent
            }

            if let result = result {
                feedbackCard(result)
            }

            if let statusMessage = statusMessage {
                ErrorBanner(message: statusMessage)
            }
        }
        .padding(Tokens.space4)
        .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusMedium))
        .task {
            guard isListeningQuestion, !didAutoPlay else { return }
            didAutoPlay = true
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled, result == nil else { return }
            playAudio()
        }
        .onAppear {
            isGone = false
        }
        .onDisappear {
            isGone = true
            checkTask?.cancel()
            checkTask = nil
            environment.tts.stop()
            if isRecording {
                environment.recorder.cancel()
            }
        }
    }

    // MARK: Header

    private var questionHeader: some View {
        VStack(alignment: .leading, spacing: Tokens.space1) {
            HStack(spacing: Tokens.space2) {
                Label(question.kind.title, systemImage: question.kind == .produceSpeak ? "mic" : "ear")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Tokens.accent)
                Spacer()
                if question.isMaintenance {
                    Text("Keep-up review")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Tokens.success)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Tokens.success.opacity(0.12), in: Capsule())
                }
            }
            if !phrase.sourceTitle.isEmpty {
                Text(phrase.sourceTitle)
                    .font(.caption2)
                    .foregroundStyle(Tokens.textSecondary)
            }
        }
    }

    // MARK: Listen → choose meaning

    private var listenChoiceContent: some View {
        VStack(alignment: .leading, spacing: Tokens.space3) {
            audioButton
            Text("What does it mean in English?")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Tokens.textSecondary)
            ForEach(question.options, id: \.self) { option in
                optionButton(option)
            }
        }
    }

    private var audioButton: some View {
        Button {
            playAudio()
        } label: {
            VStack(spacing: Tokens.space2) {
                Image(systemName: "speaker.wave.3.fill")
                    .font(.system(size: 38))
                    .foregroundStyle(Tokens.accent)
                    .frame(width: 82, height: 82)
                    .background(Tokens.accent.opacity(0.10), in: Circle())
                Text("Tap to hear it again")
                    .font(.caption)
                    .foregroundStyle(Tokens.textSecondary)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Play the Mandarin phrase again")
    }

    private func optionButton(_ option: String) -> some View {
        let chosen = selectedOption == option
        let answer = option == phrase.english

        return Button {
            chooseOption(option)
        } label: {
            HStack(spacing: Tokens.space2) {
                Text(option)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Tokens.textPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Tokens.space2)
                if result != nil {
                    if answer {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Tokens.success)
                    } else if chosen {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(Tokens.danger)
                    }
                }
            }
            .padding(Tokens.space3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                optionBackground(chosen: chosen, answer: answer),
                in: RoundedRectangle(cornerRadius: Tokens.radiusSmall)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Tokens.radiusSmall)
                    .stroke(optionBorder(chosen: chosen, answer: answer), lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .opacity(optionOpacity(chosen: chosen, answer: answer))
        .accessibilityLabel(optionAccessibilityLabel(option, chosen: chosen, answer: answer))
    }

    private func optionAccessibilityLabel(_ option: String, chosen: Bool, answer: Bool) -> String {
        guard result != nil else { return option }
        if answer { return "\(option), correct answer" }
        if chosen { return "\(option), your answer, incorrect" }
        return option
    }

    private func optionBackground(chosen: Bool, answer: Bool) -> Color {
        guard result != nil else { return Tokens.background.opacity(0.55) }
        if answer { return Tokens.success.opacity(0.16) }
        if chosen { return Tokens.danger.opacity(0.14) }
        return Tokens.background.opacity(0.35)
    }

    private func optionBorder(chosen: Bool, answer: Bool) -> Color {
        guard result != nil else { return Tokens.textSecondary.opacity(0.18) }
        if answer { return Tokens.success }
        if chosen { return Tokens.danger }
        return Color.clear
    }

    private func optionOpacity(chosen: Bool, answer: Bool) -> Double {
        guard result != nil else { return 1 }
        return answer || chosen ? 1 : 0.55
    }

    private func chooseOption(_ option: String) {
        guard result == nil else { return }
        selectedOption = option
        let correct = option == phrase.english
        let detail = correct ? "Correct." : "The meaning is: \(phrase.english)"
        finish(correct: correct, spoken: false, detail: detail, heard: nil, usedAI: false)
    }

    // MARK: Listen → type meaning

    private var listenTypeContent: some View {
        VStack(alignment: .leading, spacing: Tokens.space3) {
            audioButton
            Text("Type the English meaning.")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Tokens.textSecondary)
            TextField("English meaning", text: $typedAnswer)
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .disabled(isBusy)
                .onSubmit { checkTypedEnglish() }
            Button {
                checkTypedEnglish()
            } label: {
                Label("Check", systemImage: "checkmark")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Tokens.accent)
            .disabled(isBusy || typedAnswer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private func checkTypedEnglish() {
        guard result == nil else { return }
        let trimmed = typedAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let correct = PhraseAnswerChecker.checkEnglish(trimmed, expected: phrase.english)
        let detail = correct ? "Correct." : "The answer is: \(phrase.english)"
        finish(correct: correct, spoken: false, detail: detail, heard: nil, usedAI: false)
    }

    // MARK: English → speak Mandarin

    private var produceContent: some View {
        VStack(alignment: .leading, spacing: Tokens.space3) {
            VStack(alignment: .leading, spacing: Tokens.space2) {
                Text("Say this in Mandarin")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Tokens.textSecondary)
                Text(phrase.english)
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Tokens.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Tokens.space4)
            .background(Tokens.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: Tokens.radiusSmall))

            if !phrase.pinyin.isEmpty {
                Button {
                    showHint.toggle()
                } label: {
                    Label(showHint ? "Hide pinyin hint" : "Show pinyin hint", systemImage: "lightbulb")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .tint(Tokens.accent)
                .disabled(isBusy)

                if showHint {
                    TonePinyinText(
                        pinyin: phrase.pinyin,
                        font: .title3,
                        showColors: toneColors
                    )
                    .padding(Tokens.space2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Tokens.background.opacity(0.5), in: RoundedRectangle(cornerRadius: Tokens.radiusSmall))
                }
            }

            if result == nil {
                Button {
                    checkTask?.cancel()
                    checkTask = Task { await recordAndCheck() }
                } label: {
                    VStack(spacing: Tokens.space2) {
                        Image(systemName: isRecording ? "waveform" : "mic.fill")
                            .font(.title2)
                        Text(micButtonTitle)
                            .font(.subheadline.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity, minHeight: 76)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(isRecording ? Tokens.danger : Tokens.accent)
                .disabled(isBusy)

                if isChecking {
                    ProgressView("Checking what you said…")
                        .font(.caption)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Text("Speak at a normal pace. Recording stops by itself. Speech recognition runs on this device.")
                    .font(.caption2)
                    .foregroundStyle(Tokens.textSecondary)

                Divider()

                Text(showsHanzi
                     ? "Microphone unavailable? Type what you would say in pinyin or 汉字."
                     : "Microphone unavailable? Type what you would say in pinyin.")
                    .font(.caption)
                    .foregroundStyle(Tokens.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                TextField(showsHanzi ? "Type pinyin or 汉字" : "Type pinyin", text: $typedAnswer)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .disabled(isBusy)
                    .onSubmit { checkTypedMandarin() }

                Button {
                    checkTypedMandarin()
                } label: {
                    Label("Check typed answer", systemImage: "keyboard")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(Tokens.accent)
                .disabled(isBusy || typedAnswer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private var micButtonTitle: String {
        if isRecording { return "Listening… speak now" }
        if isChecking { return "Checking…" }
        return "Tap to speak Mandarin"
    }

    private func recordAndCheck() async {
        guard result == nil, !isBusy, !isGone, !Task.isCancelled else { return }
        statusMessage = nil
        environment.tts.stop()
        isRecording = true
        let started = await environment.recorder.start()
        guard !isGone, !Task.isCancelled else {
            environment.recorder.cancel()
            isRecording = false
            return
        }
        guard started else {
            isRecording = false
            statusMessage = "The microphone is unavailable. Type your answer below, or check microphone access in Settings."
            return
        }
        let seconds = min(7.0, max(3.5, Double(phrase.hanzi.count) * 0.6))
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        guard !isGone, !Task.isCancelled else {
            environment.recorder.cancel()
            isRecording = false
            return
        }
        let take = await environment.recorder.stop()
        isRecording = false
        guard !isGone, !Task.isCancelled else { return }
        guard let take = take else {
            statusMessage = "No audio was captured. Try again, or type your answer below."
            return
        }

        isChecking = true
        let transcript = await environment.speech.transcribe(url: take.fileURL, contextualPhrases: contextualPhrases)
        guard !isGone, !Task.isCancelled, result == nil else {
            isChecking = false
            return
        }
        guard let heard = transcript?.trimmingCharacters(in: .whitespacesAndNewlines), !heard.isEmpty else {
            isChecking = false
            statusMessage = "On-device speech recognition is unavailable here, or I did not catch that. Type your answer below."
            return
        }

        let local = PhraseAnswerChecker.checkMandarin(spoken: heard, phrase: phrase)
        if !local.isCorrect && local.similarity >= 0.35 && environment.aiConfigured {
            if let ai = await environment.gradePhraseSpeech(phrase: phrase, transcript: heard) {
                guard !isGone, !Task.isCancelled, result == nil else {
                    isChecking = false
                    return
                }
                isChecking = false
                let detail: String
                if !ai.feedback.isEmpty {
                    detail = ai.feedback
                } else if ai.isCorrect {
                    detail = "AI check accepted that answer."
                } else {
                    detail = "AI check: \(local.feedback)"
                }
                finish(correct: ai.isCorrect, spoken: true, detail: detail, heard: heard, usedAI: true)
                return
            }
        }
        guard !isGone, !Task.isCancelled, result == nil else {
            isChecking = false
            return
        }
        isChecking = false
        finish(correct: local.isCorrect, spoken: true, detail: local.feedback, heard: heard, usedAI: false)
    }

    private func checkTypedMandarin() {
        guard result == nil else { return }
        let trimmed = typedAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let match = PhraseAnswerChecker.checkMandarin(spoken: trimmed, phrase: phrase)
        finish(correct: match.isCorrect, spoken: false, detail: match.feedback, heard: nil, usedAI: false)
    }

    // MARK: Submit and feedback

    private func finish(correct: Bool, spoken: Bool, detail: String, heard: String?, usedAI: Bool) {
        guard result == nil, !isGone, !Task.isCancelled else { return }
        result = Evaluation(isCorrect: correct, detail: detail, heard: heard, usedAI: usedAI)
        onSubmit(correct, spoken)
    }

    private func feedbackCard(_ result: Evaluation) -> some View {
        VStack(alignment: .leading, spacing: Tokens.space3) {
            HStack(alignment: .top, spacing: Tokens.space2) {
                Image(systemName: result.isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(result.isCorrect ? Tokens.success : Tokens.danger)
                VStack(alignment: .leading, spacing: 2) {
                    Text(result.isCorrect ? "Correct" : "Not quite")
                        .font(.headline)
                        .foregroundStyle(result.isCorrect ? Tokens.success : Tokens.danger)
                    Text(result.detail)
                        .font(.subheadline)
                        .foregroundStyle(Tokens.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let heard = result.heard, !heard.isEmpty {
                        Text("I heard: \(heardDisplay(heard))")
                            .font(.caption)
                            .foregroundStyle(Tokens.textSecondary)
                    }
                    if result.usedAI {
                        Label("Checked by AI because the spoken answer was close.", systemImage: "sparkles")
                            .font(.caption2)
                            .foregroundStyle(Tokens.textSecondary)
                    }
                    if !result.isCorrect {
                        Text("This phrase will come back later in the session.")
                            .font(.caption)
                            .foregroundStyle(Tokens.textSecondary)
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 3) {
                if showsHanzi {
                    Text(phrase.hanzi)
                        .font(.title2.weight(.medium))
                        .foregroundStyle(Tokens.textPrimary)
                }
                if !phrase.pinyin.isEmpty {
                    TonePinyinText(pinyin: phrase.pinyin, font: .title3, showColors: toneColors)
                }
                Text(phrase.english)
                    .font(.subheadline)
                    .foregroundStyle(Tokens.textSecondary)
            }

            HStack(spacing: Tokens.space2) {
                Button {
                    playAudio()
                } label: {
                    Label("Hear it", systemImage: "speaker.wave.2")
                }
                .buttonStyle(.bordered)
                .tint(Tokens.accent)

                Spacer()

                Button {
                    environment.tts.stop()
                    onNext()
                } label: {
                    Label("Continue", systemImage: "arrow.right")
                }
                .buttonStyle(.borderedProminent)
                .tint(Tokens.accent)
            }
        }
        .padding(Tokens.space3)
        .background(
            (result.isCorrect ? Tokens.success : Tokens.warning).opacity(0.10),
            in: RoundedRectangle(cornerRadius: Tokens.radiusSmall)
        )
    }

    private func heardDisplay(_ heard: String) -> String {
        guard !showsHanzi else { return heard }
        let pinyin = heard.applyingTransform(.mandarinToLatin, reverse: false) ?? ""
        return pinyin.isEmpty ? "…" : pinyin
    }

    private func playAudio() {
        environment.tts.stop()
        environment.tts.speak(phrase.hanzi, rate: 0.42)
    }
}
