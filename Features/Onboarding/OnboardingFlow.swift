import SwiftUI
import MandarinCore

enum OnboardingStep: String, CaseIterable, Hashable {
    case welcome
    case goal
    case mode
    case level
    case placement
    case display
    case time
    case firstLesson
}

private enum LevelChoice: Equatable {
    case brandNew
    case placement
}

struct OnboardingFlow: View {
    @Environment(AppEnvironment.self) private var environment

    @State private var step: OnboardingStep = .welcome
    @State private var goal: LearningGoal = .general
    @State private var learningMode: LearningMode = .full
    @State private var levelChoice: LevelChoice = .brandNew
    @State private var level: Int = 1
    @State private var charset: ChineseCharset = .simplified
    @State private var showPinyin = true
    @State private var showToneColors = true
    @State private var dailyMinutes = 10
    @State private var placementSession = PlacementSession()
    @State private var placementItem: PlacementItem?
    @State private var placementKnown: Set<Int> = []
    @State private var isFinishing = false
    @State private var didRestore = false

    var body: some View {
        VStack(spacing: 0) {
            progressBar
                .padding(.horizontal, Tokens.space5)
                .padding(.top, Tokens.space4)

            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.space5) {
                    stepContent
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(Tokens.space5)
            }

            footer
                .padding(.horizontal, Tokens.space5)
                .padding(.vertical, Tokens.space4)
                .background(.ultraThinMaterial)
        }
        .background(Tokens.background.ignoresSafeArea())
        .onAppear(perform: restore)
        .onChange(of: step) { _, newValue in
            environment.updatePreferences { $0.onboardingStepRaw = newValue.rawValue }
        }
    }

    private var progressBar: some View {
        HStack(spacing: 4) {
            ForEach(Array(OnboardingStep.allCases.enumerated()), id: \.element) { index, item in
                Capsule()
                    .fill(index <= stepIndex ? Tokens.accent : Tokens.accent.opacity(0.18))
                    .frame(height: 4)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Onboarding progress")
        .accessibilityValue("Step \(stepIndex + 1) of \(OnboardingStep.allCases.count)")
    }

    private var stepIndex: Int {
        OnboardingStep.allCases.firstIndex(of: step) ?? 0
    }

    @ViewBuilder
    private var stepContent: some View {
        switch step {
        case .welcome: welcome
        case .goal: goalStep
        case .mode: modeStep
        case .level: levelStep
        case .placement: placementStep
        case .display: displayStep
        case .time: timeStep
        case .firstLesson: firstLessonStep
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: Tokens.space5) {
            HStack(spacing: 5) {
                ForEach(1...4, id: \.self) { tone in
                    RoundedRectangle(cornerRadius: 4)
                        .fill(ToneColors.color(forTone: tone))
                        .frame(width: 20, height: CGFloat(28 + tone * 8))
                }
            }
            .accessibilityHidden(true)
            .padding(.top, Tokens.space6)

            Text("Speak a little Mandarin every day")
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(Tokens.textPrimary)
            Text("Short real-life clips, tap-to-define subtitles, spaced review and speaking practice. No account. Works offline.")
                .font(.body)
                .foregroundStyle(Tokens.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: Tokens.space3) {
                featureRow("play.rectangle", "Watch", "Short clips with pinyin and English on demand.")
                featureRow("rectangle.on.rectangle.angled", "Review", "A small deck that grows from what you save.")
                featureRow("mic", "Speak", "Shadow native lines and see your pitch.")
            }
        }
    }

    private func featureRow(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: Tokens.space3) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(Tokens.accent)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Tokens.textPrimary)
                Text(detail).font(.footnote).foregroundStyle(Tokens.textSecondary)
            }
        }
    }

    private var goalStep: some View {
        VStack(alignment: .leading, spacing: Tokens.space4) {
            Text("What is your Mandarin for?")
                .font(.title.weight(.bold))
                .foregroundStyle(Tokens.textPrimary)
            Text("This changes which clips appear first. You can change it later.")
                .font(.subheadline)
                .foregroundStyle(Tokens.textSecondary)

            ForEach(LearningGoal.allCases) { option in
                Button {
                    goal = option
                } label: {
                    HStack(spacing: Tokens.space3) {
                        Image(systemName: option.symbol)
                            .frame(width: 28)
                            .foregroundStyle(goal == option ? Tokens.accent : Tokens.textSecondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(option.title).font(.body.weight(.semibold)).foregroundStyle(Tokens.textPrimary)
                            Text(option.explanation).font(.caption).foregroundStyle(Tokens.textSecondary)
                        }
                        Spacer()
                        if goal == option {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Tokens.accent)
                        }
                    }
                    .padding(Tokens.space3)
                    .background(
                        RoundedRectangle(cornerRadius: Tokens.radiusSmall)
                            .fill(goal == option ? Tokens.accent.opacity(0.10) : Tokens.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: Tokens.radiusSmall)
                            .stroke(goal == option ? Tokens.accent.opacity(0.5) : Color.clear, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var modeStep: some View {
        VStack(alignment: .leading, spacing: Tokens.space4) {
            Text("How do you want to learn?")
                .font(.title.weight(.bold))
                .foregroundStyle(Tokens.textPrimary)
            Text("You can change this later in Settings.")
                .font(.subheadline)
                .foregroundStyle(Tokens.textSecondary)

            modeButton(
                .listenAndSpeak,
                title: "Listen and speak",
                detail: "No Chinese characters. Pinyin, tone marks and English stay."
            )
            modeButton(
                .full,
                title: "Read along too",
                detail: "See Chinese characters with pinyin and English."
            )
        }
    }

    private func modeButton(_ option: LearningMode, title: String, detail: String) -> some View {
        Button {
            learningMode = option
            if option == .listenAndSpeak {
                showPinyin = true
            }
            environment.updatePreferences {
                $0.learningMode = option
                if option == .listenAndSpeak {
                    $0.showPinyin = true
                }
            }
        } label: {
            HStack(alignment: .top, spacing: Tokens.space3) {
                Image(systemName: option == .listenAndSpeak ? "ear" : "book")
                    .frame(width: 28)
                    .foregroundStyle(learningMode == option ? Tokens.accent : Tokens.textSecondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.body.weight(.semibold)).foregroundStyle(Tokens.textPrimary)
                    Text(detail).font(.footnote).foregroundStyle(Tokens.textSecondary)
                }
                Spacer()
                Image(systemName: learningMode == option ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(learningMode == option ? Tokens.accent : Tokens.textSecondary)
            }
            .padding(Tokens.space3)
            .background(
                RoundedRectangle(cornerRadius: Tokens.radiusSmall)
                    .fill(learningMode == option ? Tokens.accent.opacity(0.10) : Tokens.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Tokens.radiusSmall)
                    .stroke(learningMode == option ? Tokens.accent.opacity(0.5) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var levelStep: some View {
        VStack(alignment: .leading, spacing: Tokens.space4) {
            Text("Where are you starting?")
                .font(.title.weight(.bold))
                .foregroundStyle(Tokens.textPrimary)
            Text(learningMode == .listenAndSpeak
                 ? "Listen and speak starts at HSK 1. Placement comes later."
                 : "There is no wrong answer. A placement test only adjusts the first clips.")
                .font(.subheadline)
                .foregroundStyle(Tokens.textSecondary)

            levelButton(
                title: "I am brand new",
                detail: "Start with greetings and the first tones.",
                choice: .brandNew
            )
            if learningMode == .full {
                levelButton(
                    title: "I know some Chinese",
                    detail: "Answer up to 10 short questions to pick a level.",
                    choice: .placement
                )
            } else {
                Text("Placement comes later. You start at HSK 1.")
                    .font(.caption)
                    .foregroundStyle(Tokens.textSecondary)
            }
        }
    }

    private func levelButton(title: String, detail: String, choice: LevelChoice) -> some View {
        Button {
            levelChoice = choice
        } label: {
            HStack(alignment: .top, spacing: Tokens.space3) {
                Image(systemName: levelChoice == choice ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(Tokens.accent)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.body.weight(.semibold)).foregroundStyle(Tokens.textPrimary)
                    Text(detail).font(.footnote).foregroundStyle(Tokens.textSecondary)
                }
                Spacer()
            }
            .padding(Tokens.space4)
            .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusSmall))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var placementStep: some View {
        VStack(alignment: .leading, spacing: Tokens.space4) {
            Text("Quick placement")
                .font(.title.weight(.bold))
                .foregroundStyle(Tokens.textPrimary)
            Text("Choose the meaning. The questions get easier or harder as you go.")
                .font(.subheadline)
                .foregroundStyle(Tokens.textSecondary)

            if let item = placementItem {
                Text("Question \(placementSession.answeredCount + 1) of \(placementSession.maximumItems)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Tokens.textSecondary)

                SectionCard {
                    Text(LearningDisplay.text(item.prompt, showsHanzi: learningMode == .full))
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Tokens.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    ForEach(Array(item.options.enumerated()), id: \.offset) { index, option in
                        Button {
                            answerPlacement(item: item, index: index)
                        } label: {
                            HStack {
                                Text(LearningDisplay.text(option, showsHanzi: learningMode == .full))
                                    .foregroundStyle(Tokens.textPrimary)
                                Spacer()
                            }
                            .padding(Tokens.space3)
                            .background(Tokens.background, in: RoundedRectangle(cornerRadius: Tokens.radiusSmall))
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else {
                ProgressView("Preparing questions…")
            }
        }
    }

    private var displayStep: some View {
        VStack(alignment: .leading, spacing: Tokens.space4) {
            Text(learningMode == .listenAndSpeak ? "Sounds and text" : "How should characters look?")
                .font(.title.weight(.bold))
                .foregroundStyle(Tokens.textPrimary)
            Text(learningMode == .listenAndSpeak
                 ? "No Chinese characters in this mode. Pinyin, tone marks and English stay."
                 : "Pinyin and English can be hidden independently while you watch.")
                .font(.subheadline)
                .foregroundStyle(Tokens.textSecondary)

            if learningMode == .full {
                Picker("Character set", selection: $charset) {
                    ForEach(ChineseCharset.allCases) { option in
                        Text("\(option.title) (\(option.example))").tag(option)
                    }
                }
                .pickerStyle(.segmented)
            }

            SectionCard {
                if learningMode == .listenAndSpeak {
                    Toggle("Show pinyin", isOn: $showPinyin)
                        .tint(Tokens.accent)
                        .disabled(true)
                } else {
                    Toggle("Show pinyin by default", isOn: $showPinyin)
                        .tint(Tokens.accent)
                }
                Toggle("Tone colours", isOn: $showToneColors)
                    .tint(Tokens.accent)
                Text(learningMode == .listenAndSpeak
                     ? "Pinyin and tone marks stay on. Colours are an extra hint."
                     : "Tone colours are a hint; the tone marks always stay visible.")
                    .font(.caption)
                    .foregroundStyle(Tokens.textSecondary)
            }
        }
    }

    private var timeStep: some View {
        VStack(alignment: .leading, spacing: Tokens.space4) {
            Text("How much time each day?")
                .font(.title.weight(.bold))
                .foregroundStyle(Tokens.textPrimary)
            Text("A small daily habit beats a long weekend session. You can change this in Settings.")
                .font(.subheadline)
                .foregroundStyle(Tokens.textSecondary)

            HStack(spacing: Tokens.space3) {
                ForEach([5, 10, 20], id: \.self) { minutes in
                    Button {
                        dailyMinutes = minutes
                    } label: {
                        VStack(spacing: 6) {
                            Text("\(minutes)")
                                .font(.title.weight(.bold))
                                .foregroundStyle(dailyMinutes == minutes ? Tokens.accent : Tokens.textPrimary)
                            Text("minutes")
                                .font(.caption)
                                .foregroundStyle(Tokens.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Tokens.space4)
                        .background(
                            RoundedRectangle(cornerRadius: Tokens.radiusSmall)
                                .fill(dailyMinutes == minutes ? Tokens.accent.opacity(0.10) : Tokens.surface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: Tokens.radiusSmall)
                                .stroke(dailyMinutes == minutes ? Tokens.accent.opacity(0.6) : Color.clear, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var firstLessonStep: some View {
        VStack(alignment: .leading, spacing: Tokens.space4) {
            Text("Your first two syllables")
                .font(.title.weight(.bold))
                .foregroundStyle(Tokens.textPrimary)
            Text("Look at the tone marks, then listen. Third tone dips low and rises.")
                .font(.subheadline)
                .foregroundStyle(Tokens.textSecondary)

            SectionCard {
                if learningMode == .full {
                    Text("你好")
                        .font(.system(size: 56, weight: .medium))
                        .foregroundStyle(Tokens.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                TonePinyinText(
                    pinyin: "nǐ hǎo",
                    font: learningMode == .listenAndSpeak ? .system(size: 44, weight: .medium) : .title2,
                    showColors: showToneColors,
                    alignment: .center
                )
                .frame(maxWidth: .infinity, alignment: .center)
                Text("hello")
                    .font(.body)
                    .foregroundStyle(Tokens.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .center)

                Button {
                    environment.tts.speak("你好", rate: 0.42)
                } label: {
                    Label("Hear it", systemImage: "speaker.wave.2")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Tokens.accent)
                .accessibilityHint("Plays the two syllables slowly.")

                Text("Now say it out loud: nǐ hǎo. Speaking practice asks for the microphone only when you tap a speaking activity.")
                    .font(.caption)
                    .foregroundStyle(Tokens.textSecondary)
            }
        }
    }

    private var footer: some View {
        VStack(spacing: Tokens.space2) {
            if step == .firstLesson {
                Button(action: finish) {
                    Text(isFinishing ? "Saving…" : "Start learning")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(Tokens.accent)
                .disabled(isFinishing)
            } else if step != .placement {
                Button(action: advance) {
                    Text("Continue").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(Tokens.accent)
            }

            if step != .welcome {
                Button("Back") { goBack() }
                    .font(.subheadline)
                    .foregroundStyle(Tokens.textSecondary)
            }
        }
    }

    private func advance() {
        switch step {
        case .welcome:
            step = .goal
        case .goal:
            step = .mode
        case .mode:
            step = .level
        case .level:
            if learningMode == .listenAndSpeak {
                level = 1
                step = .display
            } else if levelChoice == .brandNew {
                level = 1
                step = .display
            } else {
                startPlacement()
                step = .placement
            }
        case .display:
            step = .time
        case .time:
            step = .firstLesson
        case .firstLesson, .placement:
            break
        }
    }

    private func goBack() {
        switch step {
        case .welcome: break
        case .goal: step = .welcome
        case .mode: step = .goal
        case .level: step = .mode
        case .placement: step = .level
        case .display: step = .level
        case .time: step = .display
        case .firstLesson: step = .time
        }
    }

    private func restore() {
        guard !didRestore else { return }
        didRestore = true
        let preferences = environment.preferences.value
        goal = preferences.goal
        learningMode = preferences.learningMode
        charset = preferences.charset
        showPinyin = learningMode == .listenAndSpeak ? true : preferences.showPinyin
        showToneColors = preferences.toneColors
        dailyMinutes = preferences.dailyMinutes
        let raw = OnboardingStep(rawValue: preferences.onboardingStepRaw) ?? .welcome
        step = raw == .placement ? .level : raw
        if step == .firstLesson {
            step = .time
        }
    }

    private func startPlacement() {
        placementSession = PlacementSession()
        placementKnown = []
        placementItem = placementSession.nextItem()
    }

    private func answerPlacement(item: PlacementItem, index: Int) {
        placementSession.record(item: item, correct: index == item.answerIndex)
        Haptics.light()
        if placementSession.isFinished {
            level = placementSession.estimatedLevel
            placementKnown = PlacementSeeder.initialKnownIDs(
                estimatedLevel: level,
                lemmas: environment.content.lemmas
            )
            step = .display
        } else {
            placementItem = placementSession.nextItem()
        }
    }

    private func finish() {
        guard !isFinishing else { return }
        isFinishing = true
        environment.completeOnboarding(
            goal: goal,
            level: level,
            charset: charset,
            dailyMinutes: dailyMinutes,
            placementKnownIDs: placementKnown
        )
        environment.updatePreferences {
            $0.showPinyin = learningMode == .listenAndSpeak ? true : showPinyin
            $0.learningMode = learningMode
            $0.toneColors = showToneColors
        }
        Task {
            let granted = await environment.reminders.requestAuthorization()
            if granted {
                environment.updatePreferences { $0.reminderEnabled = true }
                await environment.reminders.scheduleDaily(hour: 19)
            }
            isFinishing = false
        }
    }
}
