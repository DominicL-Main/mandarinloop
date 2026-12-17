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
        var feedback: String
        var heard: String?
        var gotParts: [String]
        var missingParts: [String]
        var extraParts: [String]
        var usedAI: Bool

        var isPartial: Bool {
            !isCorrect && !gotParts.isEmpty
        }
    }

    @State private var typedAnswer = ""
    @State private var result: Evaluation?
    @State private var isRecording = false
    @State private var stopRequested = false
    @State private var isChecking = false
    @State private var statusMessage: String?
    @State private var showHint = false
    @State private var didAutoPlay = false
    @State private var checkTask: Task<Void, Never>?
    @State private var isGone = false

    private var phrase: StudyPhrase { question.phrase }

    private var isMeaningQuestion: Bool {
        question.kind.skill == .meaning
    }

    private var isBusy: Bool {
        isRecording || isChecking || result != nil
    }

    private var recordingSeconds: Double {
        if isMeaningQuestion {
            let words = phrase.english.split(whereSeparator: { $0 == " " }).count
            return min(12, max(4, Double(words) * 0.7 + 2))
        }
        return min(12, max(4, Double(phrase.hanzi.count) * 0.6 + 2))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.space4) {
            questionHeader

            if isMeaningQuestion {
                listenSpeakContent
            } else {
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
            guard !didAutoPlay else { return }
            didAutoPlay = true
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled, result == nil, !isRecording, !isChecking else { return }
            if isMeaningQuestion {
                playAudio()
            } else {
                playEnglishAudio()
            }
        }
        .onAppear {
            isGone = false
        }
        .onDisappear {
            isGone = true
            stopRequested = false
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
                Label(question.kind.title, systemImage: isMeaningQuestion ? "ear" : "mic")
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
                Text(LearningDisplay.text(phrase.sourceTitle, showsHanzi: showsHanzi))
                    .font(.caption2)
                    .foregroundStyle(Tokens.textSecondary)
            }
        }
    }

    // MARK: Listen → speak English

    private var listenSpeakContent: some View {
        VStack(alignment: .leading, spacing: Tokens.space3) {
            audioButton
            Text("What does it mean in English?")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Tokens.textSecondary)
            speakingControls(
                languageName: "English",
                localeIdentifier: "en-US",
                placeholder: "Type the English meaning",
                isMandarinAnswer: false
            )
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

    // MARK: English → speak Mandarin

    private var produceContent: some View {
        VStack(alignment: .leading, spacing: Tokens.space3) {
            VStack(alignment: .leading, spacing: Tokens.space2) {
                Text("Say this in Mandarin")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Tokens.textSecondary)
                Text(display(phrase.english))
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Tokens.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    playEnglishAudio()
                } label: {
                    Label("Hear it in English", systemImage: "speaker.wave.2")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .tint(Tokens.accent)
                .accessibilityLabel("Play the English phrase again")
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

            speakingControls(
                languageName: "Mandarin",
                localeIdentifier: "zh-CN",
                placeholder: showsHanzi ? "Type pinyin or 汉字" : "Type pinyin",
                isMandarinAnswer: true
            )
        }
    }

    // MARK: Speaking controls

    private func speakingControls(
        languageName: String,
        localeIdentifier: String,
        placeholder: String,
        isMandarinAnswer: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: Tokens.space3) {
            if result == nil {
                if isRecording {
                    VStack(alignment: .leading, spacing: Tokens.space3) {
                        HStack(spacing: Tokens.space2) {
                            Image(systemName: "waveform")
                                .font(.title2)
                                .foregroundStyle(Tokens.danger)
                                .symbolEffect(.variableColor.iterative, options: .repeating)
                            Text("Listening…")
                                .font(.headline)
                                .foregroundStyle(Tokens.textPrimary)
                        }
                        Text("Say your \(languageName) answer. Tap the button below when you finish, even if you do not know the rest.")
                            .font(.caption)
                            .foregroundStyle(Tokens.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button {
                            finishRecordingEarly()
                        } label: {
                            Label("I'm done — I don't know the rest", systemImage: "checkmark.circle.fill")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 52)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .tint(Tokens.warning)
                        .disabled(isChecking)
                        .accessibilityHint("Stops recording and checks the part you said.")
                    }
                    .padding(Tokens.space3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Tokens.warning.opacity(0.10), in: RoundedRectangle(cornerRadius: Tokens.radiusSmall))
                } else {
                    Button {
                        checkTask?.cancel()
                        stopRequested = false
                        checkTask = Task { await recordAndCheck(localeIdentifier: localeIdentifier) }
                    } label: {
                        VStack(spacing: Tokens.space2) {
                            Image(systemName: "mic.fill")
                                .font(.title2)
                            Text("Tap to speak \(languageName)")
                                .font(.subheadline.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 76)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .tint(Tokens.accent)
                    .disabled(isBusy)
                }

                if isChecking {
                    ProgressView("Checking what you said…")
                        .font(.caption)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Text("Speak at a normal pace. Recording stops after \(Int(recordingSeconds.rounded())) seconds, or you can tap done early. Speech recognition runs on this device.")
                    .font(.caption2)
                    .foregroundStyle(Tokens.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                Divider()

                Text(typedHint(isMandarinAnswer: isMandarinAnswer))
                    .font(.caption)
                    .foregroundStyle(Tokens.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                TextField(placeholder, text: $typedAnswer)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .disabled(isBusy)
                    .onSubmit { checkTypedAnswer() }

                Button {
                    checkTypedAnswer()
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

    private func typedHint(isMandarinAnswer: Bool) -> String {
        if !isMandarinAnswer {
            return "Microphone unavailable? Type the English meaning."
        }
        return showsHanzi
            ? "Microphone unavailable? Type what you would say in pinyin or 汉字."
            : "Microphone unavailable? Type what you would say in pinyin."
    }

    private func finishRecordingEarly() {
        guard isRecording, !isChecking else { return }
        stopRequested = true
        Haptics.light()
    }

    private func recordAndCheck(localeIdentifier: String) async {
        guard result == nil, !isBusy, !isGone, !Task.isCancelled else { return }
        statusMessage = nil
        stopRequested = false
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

        let totalSteps = Int((recordingSeconds * 10).rounded())
        var elapsedSteps = 0
        while elapsedSteps < totalSteps && !stopRequested && !Task.isCancelled && !isGone {
            try? await Task.sleep(nanoseconds: 100_000_000)
            elapsedSteps += 1
        }
        guard !isGone, !Task.isCancelled else {
            environment.recorder.cancel()
            isRecording = false
            return
        }
        let take = await environment.recorder.stop()
        isRecording = false
        stopRequested = false
        guard !isGone, !Task.isCancelled else { return }
        guard let take = take else {
            statusMessage = "No audio was captured. Try again, or type your answer below."
            return
        }

        isChecking = true
        let contextual = isMeaningQuestion ? [] : contextualPhrases
        let transcript = await environment.speech.transcribe(
            url: take.fileURL,
            localeIdentifier: localeIdentifier,
            contextualPhrases: contextual
        )
        guard !isGone, !Task.isCancelled, result == nil else {
            isChecking = false
            return
        }
        guard let heard = transcript?.trimmingCharacters(in: .whitespacesAndNewlines), !heard.isEmpty else {
            isChecking = false
            statusMessage = "On-device speech recognition is unavailable here, or I did not catch that. Try again or type your answer below."
            return
        }

        await evaluateSpoken(heard: heard)
    }

    private func evaluateSpoken(heard: String) async {
        let local: PhraseAnswerReview
        if isMeaningQuestion {
            local = PhraseAnswerChecker.reviewEnglish(spoken: heard, expected: phrase.english)
        } else {
            local = PhraseAnswerChecker.reviewMandarin(spoken: heard, phrase: phrase)
        }

        var evaluation = Evaluation(
            isCorrect: local.isCorrect,
            feedback: display(local.feedback),
            heard: heard,
            gotParts: local.gotParts,
            missingParts: local.missingParts,
            extraParts: local.extraParts,
            usedAI: false
        )

        // The AI gets a second opinion for partial or close answers. It can
        // accept a valid paraphrase and can name the parts still missing.
        if !local.isCorrect && local.similarity >= 0.25 && environment.aiConfigured {
            let direction: PhraseAnswerDirection = isMeaningQuestion ? .listenEnglish : .speakMandarin
            if let ai = await environment.gradePhraseSpeech(
                phrase: phrase,
                transcript: heard,
                direction: direction,
                showsHanzi: showsHanzi
            ) {
                guard !isGone, !Task.isCancelled, result == nil else {
                    isChecking = false
                    return
                }
                let missing = ai.missingParts.isEmpty ? local.missingParts : ai.missingParts
                let extra = ai.extraParts.isEmpty ? local.extraParts : ai.extraParts
                let feedbackText = ai.feedback.isEmpty
                    ? display(local.feedback)
                    : display(ai.feedback)
                evaluation = Evaluation(
                    isCorrect: ai.isCorrect,
                    feedback: feedbackText,
                    heard: heard,
                    gotParts: local.gotParts,
                    missingParts: ai.isCorrect ? [] : missing,
                    extraParts: ai.isCorrect ? [] : extra,
                    usedAI: true
                )
            }
        }

        guard !isGone, !Task.isCancelled, result == nil else {
            isChecking = false
            return
        }
        isChecking = false
        finish(evaluation, spoken: true)
    }

    private func checkTypedAnswer() {
        guard result == nil else { return }
        let trimmed = typedAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let review: PhraseAnswerReview
        if isMeaningQuestion {
            review = PhraseAnswerChecker.reviewEnglish(spoken: trimmed, expected: phrase.english)
        } else {
            review = PhraseAnswerChecker.reviewMandarin(spoken: trimmed, phrase: phrase)
        }
        let evaluation = Evaluation(
            isCorrect: review.isCorrect,
            feedback: display(review.feedback),
            heard: trimmed,
            gotParts: review.gotParts,
            missingParts: review.missingParts,
            extraParts: review.extraParts,
            usedAI: false
        )
        finish(evaluation, spoken: false)
    }

    // MARK: Submit and feedback

    private func finish(_ evaluation: Evaluation, spoken: Bool) {
        guard result == nil, !isGone, !Task.isCancelled else { return }
        result = evaluation
        onSubmit(evaluation.isCorrect, spoken)
    }

    private func feedbackCard(_ result: Evaluation) -> some View {
        let accentColor: Color = result.isCorrect
            ? Tokens.success
            : (result.isPartial ? Tokens.warning : Tokens.danger)
        let title: String = result.isCorrect
            ? "Correct"
            : (result.isPartial ? "Partly right" : "Not quite")
        let icon: String = result.isCorrect
            ? "checkmark.circle.fill"
            : (result.isPartial ? "circle.lefthalf.filled" : "xmark.circle.fill")

        return VStack(alignment: .leading, spacing: Tokens.space3) {
            HStack(alignment: .top, spacing: Tokens.space2) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundStyle(accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(accentColor)
                    Text(result.feedback)
                        .font(.subheadline)
                        .foregroundStyle(Tokens.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let heard = result.heard, !heard.isEmpty {
                        Text("I heard: \(display(heard))")
                            .font(.caption)
                            .foregroundStyle(Tokens.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if result.usedAI {
                        Label("Checked by AI for the full meaning and missing parts.", systemImage: "sparkles")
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

            partBreakdown(result)

            Divider()

            VStack(alignment: .leading, spacing: 3) {
                if showsHanzi {
                    Text(phrase.hanzi)
                        .font(.title2.weight(.medium))
                        .foregroundStyle(Tokens.textPrimary)
                }
                if !phrase.pinyin.isEmpty {
                    TonePinyinText(
                        pinyin: phrase.pinyin,
                        font: showsHanzi ? .title3 : .title2,
                        showColors: toneColors
                    )
                }
                Text(display(phrase.english))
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
            accentColor.opacity(0.10),
            in: RoundedRectangle(cornerRadius: Tokens.radiusSmall)
        )
    }

    private func partBreakdown(_ result: Evaluation) -> some View {
        VStack(alignment: .leading, spacing: Tokens.space2) {
            if result.isCorrect {
                Label("You got every part.", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Tokens.success)
            } else {
                if !result.gotParts.isEmpty {
                    partRow(
                        title: "You got",
                        text: joinedParts(result.gotParts),
                        symbol: "checkmark.circle.fill",
                        color: Tokens.success
                    )
                }
                if !result.missingParts.isEmpty {
                    partRow(
                        title: "Still missing",
                        text: joinedParts(result.missingParts),
                        symbol: "circle.dashed",
                        color: Tokens.warning
                    )
                }
                if !result.extraParts.isEmpty {
                    partRow(
                        title: "Check this",
                        text: joinedParts(result.extraParts),
                        symbol: "exclamationmark.circle.fill",
                        color: Tokens.danger
                    )
                }
                if result.gotParts.isEmpty && result.missingParts.isEmpty && result.extraParts.isEmpty {
                    Text("Listen to the full phrase once more, then try again.")
                        .font(.caption)
                        .foregroundStyle(Tokens.textSecondary)
                }
            }
        }
    }

    private func partRow(title: String, text: String, symbol: String, color: Color) -> some View {
        HStack(alignment: .top, spacing: Tokens.space2) {
            Image(systemName: symbol)
                .font(.caption)
                .foregroundStyle(color)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Tokens.textSecondary)
                Text(text)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Tokens.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func joinedParts(_ parts: [String]) -> String {
        guard !parts.isEmpty else { return "" }
        let allHanzi = parts.allSatisfy { TextClassifier.containsHanzi($0) }
        let raw = allHanzi ? parts.joined() : parts.joined(separator: " ")
        return display(raw)
    }

    private func display(_ text: String) -> String {
        LearningDisplay.text(text, showsHanzi: showsHanzi)
    }

    private func playAudio() {
        environment.tts.stop()
        environment.tts.speak(phrase.hanzi, rate: 0.42)
    }

    private func playEnglishAudio() {
        environment.tts.stop()
        environment.tts.speak(phrase.english, rate: 0.46, language: "en-US")
    }
}
