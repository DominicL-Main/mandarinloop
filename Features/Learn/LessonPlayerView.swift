import SwiftUI
import MandarinCore

struct LessonPlayerView: View {
    let lesson: Lesson

    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss

    @State private var state: LessonRunState?
    @State private var completed = false
    @State private var bestScore = 0.0
    @State private var loaded = false

    private var showsHanzi: Bool {
        environment.preferences.value.learningMode == .full
    }

    var body: some View {
        Group {
            if completed {
                completionScreen
            } else if let state = state, let step = LessonRunner.currentStep(lesson, state: state) {
                VStack(spacing: 0) {
                    progressHeader(state)
                    ScrollView {
                        stepView(step)
                            .id("\(lesson.id)-\(state.stepIndex)")
                            .padding(Tokens.space4)
                    }
                }
            } else {
                ProgressView("Preparing lesson…")
                    .task { loadProgress() }
            }
        }
        .screenBackground()
        .navigationTitle(LearningDisplay.text(lesson.title, showsHanzi: showsHanzi))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Close") { dismiss() }
            }
        }
        .onAppear {
            if !loaded {
                loaded = true
                loadProgress()
            }
        }
    }

    private func progressHeader(_ state: LessonRunState) -> some View {
        VStack(spacing: Tokens.space1) {
            ProgressView(value: LessonRunner.completionRatio(lesson, state: state))
                .tint(Tokens.accent)
            HStack {
                Text("Step \(min(state.stepIndex + 1, lesson.steps.count)) of \(lesson.steps.count)")
                Spacer()
                Text("\(Int((LessonRunner.completionRatio(lesson, state: state) * 100).rounded()))%")
            }
            .font(.caption2)
            .foregroundStyle(Tokens.textSecondary)
        }
        .padding(.horizontal, Tokens.space4)
        .padding(.top, Tokens.space2)
    }

    @ViewBuilder
    private func stepView(_ step: LessonStep) -> some View {
        switch step.type {
        case "watch":
            WatchLessonStep(step: step, onContinue: advance)
        case "chunkCard":
            ChunkLessonStep(step: step, onContinue: advance)
        case "listenMatch":
            ListenMatchStep(step: step, onContinue: advance)
        case "toneDiscrim":
            ToneDiscrimStep(step: step, onContinue: advance)
        case "speakRepeat":
            SpeakRepeatStep(step: step, onContinue: advance)
        case "buildSentence":
            BuildSentenceStep(step: step, onContinue: advance)
        case "recap":
            RecapStep(lesson: lesson, onFinish: finish)
        default:
            VStack(spacing: Tokens.space3) {
                Text("This step is not available in this version.")
                    .foregroundStyle(Tokens.textSecondary)
                Button("Skip", action: advance)
                    .buttonStyle(.borderedProminent)
                    .tint(Tokens.accent)
            }
        }
    }

    private var completionScreen: some View {
        VStack(spacing: Tokens.space4) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 58))
                .foregroundStyle(Tokens.success)
            Text("Lesson complete")
                .font(.title.weight(.bold))
                .foregroundStyle(Tokens.textPrimary)
            Text("\(LearningDisplay.text(lesson.title, showsHanzi: showsHanzi)) · best score \(Int(bestScore.rounded()))%")
                .font(.body)
                .foregroundStyle(Tokens.textSecondary)
            Text("The new words from this lesson are saved in your word deck. Come back tomorrow for the next step.")
                .font(.footnote)
                .foregroundStyle(Tokens.textSecondary)
                .multilineTextAlignment(.center)
            Button("Done") { dismiss() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(Tokens.accent)
        }
        .padding(Tokens.space5)
    }

    private func loadProgress() {
        let progress = environment.userData.lessonProgress(lessonID: lesson.id)
        if let completedAt = progress?.completedAt, completedAt <= Date() {
            completed = true
            bestScore = progress?.bestScore ?? 100
            return
        }
        var next = LessonRunState(
            lessonID: lesson.id,
            stepIndex: progress?.stepIndex ?? 0,
            skippedTypes: progress?.skippedTypes.split(separator: ",").map(String.init) ?? []
        )
        while let step = LessonRunner.currentStep(lesson, state: next), !LessonRunner.isSupported(step) {
            _ = LessonRunner.advance(lesson, state: &next)
        }
        if next.isFinished {
            finish()
        } else {
            state = next
        }
    }

    private func advance() {
        guard var current = state else { return }
        environment.userData.saveLessonProgress(
            lessonID: lesson.id,
            stepIndex: current.stepIndex,
            skippedTypes: current.skippedTypes,
            bestScore: bestScore,
            completed: false
        )
        let next = LessonRunner.advance(lesson, state: &current)
        bestScore = max(bestScore, LessonRunner.completionRatio(lesson, state: current) * 100)
        if next == nil {
            finish()
        } else {
            state = current
            environment.userData.saveLessonProgress(
                lessonID: lesson.id,
                stepIndex: current.stepIndex,
                skippedTypes: current.skippedTypes,
                bestScore: bestScore,
                completed: false
            )
        }
        Haptics.light()
    }

    private func finish() {
        guard !completed else { return }
        bestScore = max(bestScore, 100)
        completed = true
        environment.userData.saveLessonProgress(
            lessonID: lesson.id,
            stepIndex: lesson.steps.count,
            skippedTypes: state?.skippedTypes ?? [],
            bestScore: bestScore,
            completed: true
        )
        environment.userData.addMinutes(lesson.minutes)
        for lemmaID in lessonLemmaIDs.prefix(5) {
            if let lemma = environment.content.lemma(id: lemmaID) {
                _ = environment.addWord(lemma)
            }
        }
        Haptics.success()
    }

    private var lessonLemmaIDs: [Int] {
        var ids: [Int] = []
        for step in lesson.steps {
            if let clipID = step.clipID, let clip = environment.content.clip(id: clipID) {
                ids.append(contentsOf: clip.lemmaIDs)
            }
            ids.append(contentsOf: step.lemmaIDs)
        }
        var seen = Set<Int>()
        return ids.filter { seen.insert($0).inserted }
    }
}

// MARK: - Steps

private struct WatchLessonStep: View {
    let step: LessonStep
    let onContinue: () -> Void

    @Environment(AppEnvironment.self) private var environment

    private var clip: Clip? { environment.content.clip(id: step.clipID) }
    private var showsHanzi: Bool { environment.preferences.value.learningMode == .full }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.space4) {
            Text("Watch and listen")
                .font(.title2.weight(.bold))
                .foregroundStyle(Tokens.textPrimary)
            if let clip = clip {
                SectionCard {
                    Text(LearningDisplay.text(clip.title, showsHanzi: showsHanzi))
                        .font(.headline)
                        .foregroundStyle(Tokens.textPrimary)
                    ForEach(clip.lines) { line in
                        VStack(alignment: .leading, spacing: 2) {
                            if showsHanzi {
                                Text(environment.preferences.value.charset == .traditional ? line.hanziTrad : line.hanzi)
                                    .font(.title3)
                                    .foregroundStyle(Tokens.textPrimary)
                                Text(line.pinyin)
                                    .font(.subheadline)
                                    .foregroundStyle(Tokens.textSecondary)
                            } else {
                                TonePinyinText(
                                    pinyin: line.pinyin,
                                    font: .title3,
                                    showColors: environment.preferences.value.toneColors
                                )
                            }
                            Text(LearningDisplay.text(line.en, showsHanzi: showsHanzi))
                                .font(.caption)
                                .foregroundStyle(Tokens.textSecondary)
                        }
                        .padding(.vertical, 2)
                    }
                    Button {
                        environment.tts.speakSequence(clip.lines.map(\.hanzi), rate: 0.46) { _ in } completion: {}
                    } label: {
                        Label("Play all lines", systemImage: "speaker.wave.2")
                    }
                    .buttonStyle(.bordered)
                    .tint(Tokens.accent)
                }
            } else {
                ErrorBanner(message: "This clip is missing from the bundled content. You can skip this step.")
            }
            Button("Continue", action: onContinue)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(Tokens.accent)
        }
    }
}

private struct ChunkLessonStep: View {
    let step: LessonStep
    let onContinue: () -> Void

    @Environment(AppEnvironment.self) private var environment

    private var chunk: [String: JSONValue] { step.payload["chunk"]?.objectValue ?? [:] }
    private var showsHanzi: Bool { environment.preferences.value.learningMode == .full }

    var body: some View {
        let hanzi = chunk["hanzi"]?.stringValue ?? "你好"
        let pinyin = chunk["pinyin"]?.stringValue ?? "nǐ hǎo"
        let note = chunk["note"]?.stringValue ?? ""
        let visibleNote = LearningDisplay.text(note, showsHanzi: showsHanzi)
        return VStack(alignment: .leading, spacing: Tokens.space4) {
            Text("A useful chunk")
                .font(.title2.weight(.bold))
                .foregroundStyle(Tokens.textPrimary)
            SectionCard {
                if showsHanzi {
                    Text(hanzi)
                        .font(.system(size: 48, weight: .medium))
                        .foregroundStyle(Tokens.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                TonePinyinText(
                    pinyin: pinyin,
                    font: showsHanzi ? .title2 : .system(size: 38, weight: .medium),
                    showColors: environment.preferences.value.toneColors,
                    alignment: .center
                )
                .frame(maxWidth: .infinity, alignment: .center)
                Text(LearningDisplay.text(chunk["en"]?.stringValue ?? "hello", showsHanzi: showsHanzi))
                    .font(.body)
                    .foregroundStyle(Tokens.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                if !visibleNote.isEmpty {
                    Text(visibleNote)
                        .font(.footnote)
                        .foregroundStyle(Tokens.textSecondary)
                }
                Button {
                    environment.tts.speak(hanzi, rate: 0.42)
                } label: {
                    Label("Hear it", systemImage: "speaker.wave.2")
                }
                .buttonStyle(.bordered)
                .tint(Tokens.accent)
            }
            Button("Continue", action: onContinue)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(Tokens.accent)
        }
    }
}

private struct ListenMatchStep: View {
    let step: LessonStep
    let onContinue: () -> Void

    @Environment(AppEnvironment.self) private var environment
    @State private var selected: Int?
    @State private var tries = 0

    private var audioText: String { step.payload["audioText"]?.stringValue ?? "你好" }
    private var options: [String] {
        (step.payload["options"]?.arrayValue ?? []).compactMap(\.stringValue)
    }
    private var answer: Int { step.payload["answer"]?.intValue ?? 0 }
    private var showsHanzi: Bool { environment.preferences.value.learningMode == .full }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.space4) {
            Text("Listen and choose")
                .font(.title2.weight(.bold))
                .foregroundStyle(Tokens.textPrimary)
            Button {
                environment.tts.speak(audioText, rate: 0.44)
            } label: {
                Label("Play audio", systemImage: "speaker.wave.3.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(Tokens.accent)

            ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                Button {
                    selected = index
                    tries += 1
                    if index == answer { Haptics.success() } else { Haptics.warning() }
                } label: {
                    HStack {
                        Text(LearningDisplay.text(option, showsHanzi: showsHanzi)).foregroundStyle(Tokens.textPrimary)
                        Spacer()
                        if selected == index {
                            Image(systemName: index == answer ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundStyle(index == answer ? Tokens.success : Tokens.danger)
                        }
                    }
                    .padding(Tokens.space3)
                    .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusSmall))
                    .overlay(
                        RoundedRectangle(cornerRadius: Tokens.radiusSmall)
                            .stroke(selected == index ? (index == answer ? Tokens.success : Tokens.danger) : Color.clear, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }

            if selected == answer {
                Button("Continue", action: onContinue)
                    .buttonStyle(.borderedProminent)
                    .tint(Tokens.accent)
            } else if tries >= 2 {
                Button("Show answer and continue") {
                    selected = answer
                }
                .buttonStyle(.bordered)
            }
        }
        .onAppear {
            environment.tts.speak(audioText, rate: 0.44)
        }
    }
}

private struct ToneDiscrimStep: View {
    let step: LessonStep
    let onContinue: () -> Void

    @Environment(AppEnvironment.self) private var environment
    @State private var pair: TonePair?
    @State private var selected: Int?
    @State private var revealed = false

    private var showsHanzi: Bool { environment.preferences.value.learningMode == .full }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.space4) {
            Text("Hear the tone")
                .font(.title2.weight(.bold))
                .foregroundStyle(Tokens.textPrimary)
            Text("Listen, then choose the syllable you heard.")
                .font(.subheadline)
                .foregroundStyle(Tokens.textSecondary)

            if let pair = pair {
                Button {
                    environment.tts.speak(pair.items.first?.hanzi ?? "", rate: 0.38)
                } label: {
                    Label("Play the syllable", systemImage: "speaker.wave.3.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(Tokens.accent)

                ForEach(Array(pair.items.enumerated()), id: \.offset) { index, item in
                    Button {
                        selected = index
                        revealed = true
                        if index == 0 { Haptics.success() } else { Haptics.warning() }
                    } label: {
                        HStack {
                            if showsHanzi {
                                Text(item.hanzi)
                                    .font(.title3)
                                    .foregroundStyle(Tokens.textPrimary)
                            }
                            Text(item.pinyin)
                                .font(showsHanzi ? .body : .title3.weight(.medium))
                                .foregroundStyle(ToneColors.color(forPinyin: item.pinyin))
                            Spacer()
                            if selected == index {
                                Image(systemName: index == 0 ? "checkmark.circle.fill" : "xmark.circle.fill")
                                    .foregroundStyle(index == 0 ? Tokens.success : Tokens.danger)
                            }
                        }
                        .padding(Tokens.space3)
                        .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusSmall))
                    }
                    .buttonStyle(.plain)
                }

                if revealed {
                    Text(pair.items.first?.pinyin ?? "")
                        .font(.headline)
                        .foregroundStyle(ToneColors.color(forPinyin: pair.items.first?.pinyin ?? ""))
                    Button("Continue", action: onContinue)
                        .buttonStyle(.borderedProminent)
                        .tint(Tokens.accent)
                }
            } else {
                ErrorBanner(message: "This tone pair is missing from the bundled content. You can skip this step.")
                Button("Skip", action: onContinue)
                    .buttonStyle(.bordered)
            }
        }
        .onAppear {
            pair = environment.content.tonePair(id: step.payload["pairId"]?.stringValue)
        }
    }
}

private struct SpeakRepeatStep: View {
    let step: LessonStep
    let onContinue: () -> Void

    @Environment(AppEnvironment.self) private var environment
    @State private var isRecording = false
    @State private var status: String?
    @State private var transcript: String?
    @State private var speechMatch: PhraseSpeechMatch?
    @State private var typed = ""
    @State private var didSpeak = false

    private var text: String { step.payload["text"]?.stringValue ?? "你好" }
    private var pinyin: String { step.payload["pinyin"]?.stringValue ?? "" }
    private var showsHanzi: Bool { environment.preferences.value.learningMode == .full }

    private var targetPhrase: StudyPhrase {
        StudyPhrase(id: "learn", hanzi: text, pinyin: pinyin, english: "")
    }

    private var typedMatch: PhraseSpeechMatch? {
        let trimmed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return PhraseAnswerChecker.checkMandarin(spoken: trimmed, phrase: targetPhrase)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.space4) {
            Text("Say it")
                .font(.title2.weight(.bold))
                .foregroundStyle(Tokens.textPrimary)
            SectionCard {
                if showsHanzi {
                    Text(text)
                        .font(.system(size: 48, weight: .medium))
                        .foregroundStyle(Tokens.textPrimary)
                }
                if !pinyin.isEmpty {
                    TonePinyinText(
                        pinyin: pinyin,
                        font: showsHanzi ? .title3 : .system(size: 34, weight: .medium),
                        showColors: environment.preferences.value.toneColors
                    )
                }
                Button {
                    environment.tts.speak(text, rate: 0.4)
                } label: {
                    Label("Hear it first", systemImage: "speaker.wave.2")
                }
                .buttonStyle(.bordered)
                .tint(Tokens.accent)
            }

            Button {
                Task { await record() }
            } label: {
                Label(isRecording ? "Listening…" : "Record and check", systemImage: isRecording ? "waveform" : "mic.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(isRecording ? Tokens.danger : Tokens.accent)
            .disabled(isRecording)

            if isRecording {
                ProgressView()
                    .frame(maxWidth: .infinity)
            }

            if let status = status {
                ErrorBanner(message: status)
            }
            if let transcript = transcript, !transcript.isEmpty {
                Text("I heard: \(LearningDisplay.text(transcript, showsHanzi: showsHanzi))")
                    .font(.body)
                    .foregroundStyle(Tokens.textPrimary)
            }
            if let speechMatch = speechMatch {
                Text(speechMatch.isCorrect
                     ? "That matches the target."
                     : LearningDisplay.text(speechMatch.feedback, showsHanzi: showsHanzi))
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(speechMatch.isCorrect ? Tokens.success : Tokens.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }

            TextField("Or type what you said", text: $typed)
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never)

            if let typedMatch = typedMatch {
                Text(typedMatch.isCorrect
                     ? "That matches the target."
                     : LearningDisplay.text(typedMatch.feedback, showsHanzi: showsHanzi))
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(typedMatch.isCorrect ? Tokens.success : Tokens.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button(didSpeak ? "Continue" : "Continue without speaking", action: onContinue)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(Tokens.accent)
        }
    }

    private func record() async {
        status = nil
        transcript = nil
        speechMatch = nil
        environment.tts.stop()
        isRecording = true
        let started = await environment.recorder.start()
        guard started else {
            isRecording = false
            status = "Microphone unavailable. You can type what you said, or continue."
            return
        }
        try? await Task.sleep(nanoseconds: 2_800_000_000)
        let take = await environment.recorder.stop()
        isRecording = false
        guard let take = take else {
            status = "No audio was recorded. Check the microphone in Settings, or continue."
            return
        }
        environment.userData.addSpokenLine()
        didSpeak = true
        if let recognized = await environment.speech.transcribe(url: take.fileURL) {
            transcript = recognized
            let local = PhraseAnswerChecker.checkMandarin(spoken: recognized, phrase: targetPhrase)
            if !local.isCorrect && local.similarity >= 0.35 && environment.aiConfigured,
               let ai = await environment.gradePhraseSpeech(
                    phrase: targetPhrase,
                    transcript: recognized,
                    showsHanzi: showsHanzi
               ) {
                let feedback = ai.feedback.isEmpty
                    ? (ai.isCorrect ? "AI check accepted that answer." : local.feedback)
                    : ai.feedback
                speechMatch = PhraseSpeechMatch(isCorrect: ai.isCorrect, similarity: local.similarity, feedback: feedback)
            } else {
                speechMatch = local
            }
        } else {
            status = "On-device speech recognition is unavailable here, so I cannot check the words. The recording itself was fine."
        }
    }
}

private struct BuildSentenceStep: View {
    let step: LessonStep
    let onContinue: () -> Void

    @Environment(AppEnvironment.self) private var environment
    @State private var selected: [Int] = []
    @State private var checked = false

    private var showsHanzi: Bool { environment.preferences.value.learningMode == .full }

    private func displayTile(_ tile: String) -> String {
        guard !showsHanzi else { return tile }
        if let lemma = environment.content.lemmas.first(where: { $0.hanzi == tile }) {
            return lemma.pinyin
        }
        return LearningDisplay.pinyin(tile)
    }

    private var tiles: [String] {
        (step.payload["tiles"]?.arrayValue ?? []).compactMap(\.stringValue)
    }
    private var answer: [String] {
        (step.payload["answer"]?.arrayValue ?? []).compactMap(\.stringValue)
    }
    private var isCorrect: Bool {
        selected.map { tiles[$0] } == answer
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.space4) {
            Text("Build the sentence")
                .font(.title2.weight(.bold))
                .foregroundStyle(Tokens.textPrimary)
            Text("Tap the tiles in the right order.")
                .font(.subheadline)
                .foregroundStyle(Tokens.textSecondary)

            FlowLayout(spacing: Tokens.space2) {
                ForEach(Array(selected.enumerated()), id: \.offset) { index, tileIndex in
                    Button {
                        selected.remove(at: index)
                        checked = false
                    } label: {
                        Text(tiles.indices.contains(tileIndex) ? displayTile(tiles[tileIndex]) : "")
                            .font(.title3)
                            .padding(.horizontal, Tokens.space3)
                            .padding(.vertical, Tokens.space2)
                            .background(Tokens.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: Tokens.radiusSmall))
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(minHeight: 60)
            .padding(Tokens.space2)
            .overlay(
                RoundedRectangle(cornerRadius: Tokens.radiusSmall)
                    .stroke(Tokens.surface, lineWidth: 1)
            )

            FlowLayout(spacing: Tokens.space2) {
                ForEach(Array(tiles.enumerated()), id: \.offset) { index, tile in
                    Button {
                        selected.append(index)
                        checked = false
                    } label: {
                        Text(displayTile(tile))
                            .font(.title3)
                            .padding(.horizontal, Tokens.space3)
                            .padding(.vertical, Tokens.space2)
                            .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusSmall))
                            .foregroundStyle(Tokens.textPrimary)
                    }
                    .buttonStyle(.plain)
                    .disabled(selected.contains(index))
                    .opacity(selected.contains(index) ? 0.35 : 1)
                }
            }

            if checked {
                Text(isCorrect ? "Correct." : "Not quite. Tap a tile above to take it back and try again.")
                    .font(.footnote)
                    .foregroundStyle(isCorrect ? Tokens.success : Tokens.danger)
            }

            HStack {
                Button("Check") {
                    checked = true
                    if isCorrect { Haptics.success() } else { Haptics.warning() }
                }
                .buttonStyle(.bordered)
                .disabled(selected.isEmpty)
                if isCorrect {
                    Button("Continue", action: onContinue)
                        .buttonStyle(.borderedProminent)
                        .tint(Tokens.accent)
                } else {
                    Button("Skip", action: onContinue)
                        .buttonStyle(.borderless)
                        .foregroundStyle(Tokens.textSecondary)
                }
            }
        }
    }
}

private struct RecapStep: View {
    let lesson: Lesson
    let onFinish: () -> Void

    @Environment(AppEnvironment.self) private var environment

    private var showsHanzi: Bool {
        environment.preferences.value.learningMode == .full
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.space4) {
            Text("Recap")
                .font(.title2.weight(.bold))
                .foregroundStyle(Tokens.textPrimary)
            SectionCard {
                Label("You finished \(LearningDisplay.text(lesson.title, showsHanzi: showsHanzi)).", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Tokens.textPrimary)
                Text("The words from this lesson are saved in your word deck.")
                    .font(.footnote)
                    .foregroundStyle(Tokens.textSecondary)
                Text("Tiny sessions beat long ones. Come back tomorrow.")
                    .font(.footnote)
                    .foregroundStyle(Tokens.textSecondary)
            }
            Button("Finish lesson", action: onFinish)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(Tokens.accent)
        }
    }
}
