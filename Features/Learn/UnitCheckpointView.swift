import SwiftUI
import MandarinCore

/// A short, offline checkpoint at the end of a unit. Questions come from the
/// bundled cloze items, so they always match the lessons that were just read.
struct UnitCheckpointView: View {
    let unitID: String

    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss

    @State private var questions: [CheckpointQuestion] = []
    @State private var index = 0
    @State private var choice: Int?
    @State private var score = 0
    @State private var missed: [Lemma] = []
    @State private var finished = false
    @State private var didLoad = false

    private var current: CheckpointQuestion? {
        questions.indices.contains(index) ? questions[index] : nil
    }

    private var showsHanzi: Bool {
        environment.preferences.value.learningMode == .full
    }

    var body: some View {
        Group {
            if finished {
                completion
            } else if let question = current {
                questionView(question)
            } else {
                ProgressView("Preparing checkpoint…")
                    .task { load() }
            }
        }
        .screenBackground()
        .navigationTitle("Unit checkpoint")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { load() }
    }

    private func questionView(_ question: CheckpointQuestion) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.space4) {
                HStack {
                    Text("Question \(index + 1) of \(questions.count)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Tokens.textSecondary)
                    Spacer()
                    Text("\(score) correct")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Tokens.textSecondary)
                }

                Text(question.prompt)
                    .font(.system(size: 36, weight: .medium))
                    .foregroundStyle(Tokens.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Text("Choose the word that fills the blank.")
                    .font(.subheadline)
                    .foregroundStyle(Tokens.textSecondary)

                ForEach(question.options, id: \.id) { option in
                    Button {
                        choose(option, in: question)
                    } label: {
                        HStack(spacing: Tokens.space3) {
                            if showsHanzi {
                                Text(option.hanzi)
                                    .font(.title3.weight(.medium))
                                    .foregroundStyle(Tokens.textPrimary)
                            }
                            TonePinyinText(
                                pinyin: option.pinyin,
                                font: showsHanzi ? .caption : .title3.weight(.medium),
                                showColors: environment.preferences.value.toneColors
                            )
                            Spacer()
                            if choice != nil {
                                if option.id == question.answer.id {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(Tokens.success)
                                } else if option.id == choice {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(Tokens.danger)
                                }
                            }
                        }
                        .padding(Tokens.space3)
                        .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusSmall))
                        .overlay(
                            RoundedRectangle(cornerRadius: Tokens.radiusSmall)
                                .stroke(choice == option.id ? Tokens.accent : Color.clear, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(choice != nil)
                }

                if choice != nil {
                    Text(choice == question.answer.id
                         ? "Correct."
                         : "The answer is \(showsHanzi ? question.answer.hanzi : question.answer.pinyin).")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(choice == question.answer.id ? Tokens.success : Tokens.warning)
                    Button(index + 1 == questions.count ? "See result" : "Next") {
                        advance()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .tint(Tokens.accent)
                }
            }
            .padding(Tokens.space4)
        }
    }

    private var completion: some View {
        VStack(spacing: Tokens.space4) {
            Image(systemName: score * 2 >= questions.count ? "checkmark.seal.fill" : "book.closed.fill")
                .font(.system(size: 58))
                .foregroundStyle(score * 2 >= questions.count ? Tokens.success : Tokens.warning)
            Text("Checkpoint complete")
                .font(.title.weight(.bold))
                .foregroundStyle(Tokens.textPrimary)
            Text("\(score) of \(questions.count) correct")
                .font(.body)
                .foregroundStyle(Tokens.textSecondary)
            if !missed.isEmpty {
                Text("Missed words were added to your word deck.")
                    .font(.footnote)
                    .foregroundStyle(Tokens.textSecondary)
                    .multilineTextAlignment(.center)
            }
            Button("Done") { dismiss() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(Tokens.accent)
        }
        .padding(Tokens.space5)
    }

    private func choose(_ option: Lemma, in question: CheckpointQuestion) {
        guard choice == nil else { return }
        choice = option.id
        if option.id == question.answer.id {
            score += 1
            Haptics.success()
        } else {
            missed.append(question.answer)
            Haptics.warning()
        }
    }

    private func advance() {
        guard choice != nil else { return }
        if index + 1 == questions.count {
            finish()
            return
        }
        index += 1
        choice = nil
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        for lemma in missed {
            _ = environment.addWord(lemma)
        }
        let percent = questions.isEmpty ? 0 : Double(score) / Double(questions.count) * 100
        environment.userData.saveLessonProgress(
            lessonID: "\(unitID)_checkpoint",
            stepIndex: questions.count,
            skippedTypes: [],
            bestScore: percent,
            completed: true
        )
        environment.userData.addMinutes(3)
        Haptics.success()
    }

    private func load() {
        guard !didLoad else { return }
        didLoad = true
        let lessons = environment.content.lessons.filter { $0.unitID == unitID }
        var seen = Set<String>()
        var result: [CheckpointQuestion] = []

        for lesson in lessons {
            for step in lesson.steps {
                guard let clipID = step.clipID, let clip = environment.content.clip(id: clipID) else { continue }
                for quiz in clip.quiz where quiz.type == "cloze" {
                    guard let lineID = quiz.lineID,
                          let line = clip.lines.first(where: { $0.id == lineID }),
                          let tokenIndex = quiz.tokenIndex,
                          line.tokens.indices.contains(tokenIndex),
                          let lemmaID = line.tokens[tokenIndex].lemmaID,
                          let answer = environment.content.lemma(id: lemmaID),
                          seen.insert(line.id).inserted else { continue }

                    var options = quiz.distractors.compactMap { environment.content.lemma(id: $0) }
                    if !options.contains(where: { $0.id == answer.id }) {
                        options.append(answer)
                    }
                    guard options.count >= 2 else { continue }

                    let prompt: String
                    if showsHanzi {
                        let spacing = TextClassifier.containsHanzi(line.hanzi) ? "" : " "
                        prompt = line.tokens.enumerated().map { offset, token in
                            offset == tokenIndex ? "___" : (environment.preferences.value.charset == .traditional ? token.surfaceTrad : token.surface)
                        }.joined(separator: spacing)
                    } else {
                        prompt = line.tokens.enumerated().map { offset, token in
                            offset == tokenIndex ? "___" : StudyText.token(token, script: .pinyin)
                        }.joined(separator: " ")
                    }

                    result.append(
                        CheckpointQuestion(
                            id: line.id,
                            prompt: prompt,
                            answer: answer,
                            options: options.shuffled()
                        )
                    )
                    if result.count >= 5 {
                        questions = result
                        return
                    }
                }
            }
        }
        questions = result
    }
}

private struct CheckpointQuestion: Identifiable {
    let id: String
    let prompt: String
    let answer: Lemma
    let options: [Lemma]
}
