import SwiftUI
import MandarinCore

/// The Review tab: a Quizlet-style phrase workout. The learner picks sources
/// and a direction, then hears Mandarin for meaning and speaks Mandarin from
/// English. Missed phrases return, new phrases arrive slowly, and mastered
/// phrases come back for keep-up.
struct ReviewView: View {
    @Environment(AppEnvironment.self) private var environment

    private enum Phase {
        case setup
        case studying
        case summary
    }

    @State private var phase: Phase = .setup
    @State private var session: PhraseQuizSession?
    @State private var showStats = false
    @State private var showDeck = false
    @State private var startedSeed: UInt64 = 1

    private var preferences: UserPreferences { environment.preferences.value }

    private var progressSummary: PhraseProgressSummary {
        _ = environment.userData.revision
        return environment.userData.phraseProgressSummary()
    }

    private var sourceCounts: [PhraseSourceKind: Int] {
        _ = environment.userData.revision
        return PhraseCatalog.counts(environment: environment)
    }

    private var showsHanzi: Bool {
        preferences.learningMode == .full
    }

    var body: some View {
        Group {
            switch phase {
            case .setup:
                setupScreen
            case .studying:
                if let activeSession = Binding($session) {
                    PhraseStudySessionView(
                        session: activeSession,
                        onRecord: { phrase, outcome, spoken in
                            environment.userData.recordPhraseAnswer(
                                phrase: phrase,
                                state: outcome.state,
                                spoken: spoken
                            )
                        },
                        onFinish: { finishSession() },
                        onEndEarly: { endEarly() }
                    )
                } else {
                    setupScreen
                }
            case .summary:
                summaryScreen
            }
        }
        .screenBackground()
        .navigationTitle("Review")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Progress") { showStats = true }
                    Button("Word deck") { showDeck = true }
                } label: {
                    Image(systemName: "chart.bar")
                }
                .accessibilityLabel("Review options")
            }
        }
        .sheet(isPresented: $showStats) {
            StatsView()
        }
        .sheet(isPresented: $showDeck) {
            DeckBrowserView()
        }
        .onDisappear {
            environment.tts.stop()
        }
    }

    // MARK: - Setup

    private var setupScreen: some View {
        let counts = sourceCounts
        let progress = progressSummary
        let phraseCount = PhraseCatalog.merged(preferences.phraseSources, environment: environment).count
        return ScrollView {
            VStack(alignment: .leading, spacing: Tokens.space4) {
                heroCard
                if progress.introduced > 0 {
                    progressCard(progress)
                }
                sourceSection(counts: counts, selectedCount: phraseCount)
                modeSection
                startSection(count: phraseCount)
                if let error = environment.userData.lastError {
                    ErrorBanner(message: error)
                }
            }
            .padding(Tokens.space4)
        }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: Tokens.space2) {
            Label("PHRASE REVIEW", systemImage: "ear")
                .font(.caption.weight(.bold))
                .foregroundStyle(Tokens.accent)
            Text("Listen. Understand. Speak.")
                .font(.title2.weight(.bold))
                .foregroundStyle(Tokens.textPrimary)
            Text("Hear a phrase and say its English meaning out loud. Then hear English and say the phrase in Mandarin. Answer by speaking out loud. If you only know part of it, tap done early and see the parts you missed or got wrong. A typed fallback is there if the microphone is unavailable. Phrases come back in new ways until they stick, and old ones return to keep your mastery.")
                .font(.subheadline)
                .foregroundStyle(Tokens.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Tokens.space4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [Tokens.accent.opacity(0.16), Tokens.surface],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: Tokens.radiusMedium)
        )
    }

    private func progressCard(_ summary: PhraseProgressSummary) -> some View {
        SectionCard("Your phrase mastery") {
            HStack(spacing: Tokens.space2) {
                progressMetric("Mastered", "\(summary.mastered)/\(summary.introduced)", "checkmark.seal")
                progressMetric("Listening", "\(summary.listeningReady)", "ear")
                progressMetric("Speaking", "\(summary.speakingReady)", "mic")
            }
            if summary.due > 0 {
                Text(summary.due == 1 ? "1 phrase is due for a keep-up review." : "\(summary.due) phrases are due for a keep-up review.")
                    .font(.caption)
                    .foregroundStyle(Tokens.textSecondary)
            }
            Text("A phrase is mastered after 3 correct listening answers and 3 correct speaking answers.")
                .font(.caption2)
                .foregroundStyle(Tokens.textSecondary)
        }
    }

    private func progressMetric(_ title: String, _ value: String, _ symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Image(systemName: symbol)
                .foregroundStyle(Tokens.accent)
            Text(value)
                .font(.headline.monospacedDigit())
                .foregroundStyle(Tokens.textPrimary)
            Text(title)
                .font(.caption2)
                .foregroundStyle(Tokens.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Tokens.space2)
        .background(Tokens.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: Tokens.radiusSmall))
    }

    private func sourceSection(counts: [PhraseSourceKind: Int], selectedCount: Int) -> some View {
        VStack(alignment: .leading, spacing: Tokens.space3) {
            Text("1. Choose what to study")
                .font(.headline)
                .foregroundStyle(Tokens.textPrimary)
            Text("Pick one or more places in the app. Each source adds full phrases, not single words.")
                .font(.caption)
                .foregroundStyle(Tokens.textSecondary)

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: Tokens.space2),
                    GridItem(.flexible(), spacing: Tokens.space2),
                ],
                spacing: Tokens.space2
            ) {
                ForEach(PhraseSourceKind.allCases) { source in
                    sourceTile(source, count: counts[source] ?? 0)
                }
            }

            Text(selectedCount == 1 ? "1 phrase selected" : "\(selectedCount) phrases selected")
                .font(.caption.weight(.semibold))
                .foregroundStyle(selectedCount == 0 ? Tokens.warning : Tokens.accent)
        }
    }

    private func sourceTile(_ source: PhraseSourceKind, count: Int) -> some View {
        let selected = preferences.phraseSources.contains(source)
        let available = count > 0 || selected

        return Button {
            toggleSource(source)
        } label: {
            VStack(alignment: .leading, spacing: Tokens.space1) {
                HStack {
                    Image(systemName: source.symbol)
                        .foregroundStyle(selected ? Tokens.accent : Tokens.textSecondary)
                    Spacer()
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? Tokens.accent : Tokens.textSecondary)
                }
                Text(source.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Tokens.textPrimary)
                Text(count == 1 ? "1 phrase" : "\(count) phrases")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(Tokens.textSecondary)
                Text(source.subtitle)
                    .font(.caption2)
                    .foregroundStyle(Tokens.textSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 108, alignment: .topLeading)
            .padding(Tokens.space3)
            .background(
                selected ? Tokens.accent.opacity(0.12) : Tokens.surface,
                in: RoundedRectangle(cornerRadius: Tokens.radiusSmall)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Tokens.radiusSmall)
                    .stroke(selected ? Tokens.accent : Color.clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
        .disabled(!available)
        .opacity(available ? 1 : 0.45)
        .accessibilityLabel("\(source.title), \(count) phrases, \(selected ? "selected" : "not selected")")
    }

    private var modeSection: some View {
        VStack(alignment: .leading, spacing: Tokens.space3) {
            Text("2. Choose how to practice")
                .font(.headline)
                .foregroundStyle(Tokens.textPrimary)

            ForEach(PhrasePracticeMode.allCases) { mode in
                modeRow(mode)
            }

            Text("Mixed is the full workout: hear Mandarin and say the meaning, then hear English and say it in Mandarin. Focus modes drill one direction. Every answer is spoken out loud, with a typed fallback if needed.")
                .font(.caption)
                .foregroundStyle(Tokens.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(alignment: .top, spacing: Tokens.space2) {
                Image(systemName: environment.aiConfigured ? "sparkles" : "lock.shield")
                    .foregroundStyle(Tokens.accent)
                Text(environment.aiConfigured
                     ? "Speech recognition runs on this device, and every answer gets a breakdown of what you got, missed, or said wrong. Your AI key adds a second opinion on partial or close answers. Audio never leaves the device."
                     : "Speech recognition runs on this device, and every answer gets a breakdown of what you got, missed, or said wrong. Add your own AI key in Settings → AI for a second opinion on partial or close answers.")
                    .font(.caption2)
                    .foregroundStyle(Tokens.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func modeRow(_ mode: PhrasePracticeMode) -> some View {
        let selected = preferences.phrasePracticeMode == mode
        return Button {
            environment.updatePreferences { $0.phrasePracticeMode = mode }
            Haptics.light()
        } label: {
            HStack(alignment: .top, spacing: Tokens.space3) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(selected ? Tokens.accent : Tokens.textSecondary)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: Tokens.space2) {
                        Text(mode.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Tokens.textPrimary)
                        if mode == .mixed {
                            Text("Recommended")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Tokens.accent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Tokens.accent.opacity(0.12), in: Capsule())
                        }
                    }
                    Text(mode.subtitle)
                        .font(.caption)
                        .foregroundStyle(Tokens.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }
            .padding(Tokens.space3)
            .background(
                selected ? Tokens.accent.opacity(0.10) : Tokens.surface,
                in: RoundedRectangle(cornerRadius: Tokens.radiusSmall)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Tokens.radiusSmall)
                    .stroke(selected ? Tokens.accent : Color.clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(mode.title). \(mode.subtitle)")
        .accessibilityValue(selected ? "Selected" : "Not selected")
    }

    private func startSection(count: Int) -> some View {
        VStack(alignment: .leading, spacing: Tokens.space2) {
            Button {
                startSession()
            } label: {
                Label("Start session", systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(Tokens.accent)
            .disabled(count == 0)

            if count == 0 {
                Text("No phrases in these sources yet. Save a clip in Watch, finish a lesson, or pick another source above.")
                    .font(.caption)
                    .foregroundStyle(Tokens.warning)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("A session has 20 questions. Speak every answer out loud. It starts with a couple of phrases, repeats missed ones, adds new phrases slowly as you master them, and brings mastered phrases back for keep-up.")
                    .font(.caption2)
                    .foregroundStyle(Tokens.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Summary

    @ViewBuilder
    private var summaryScreen: some View {
        if let currentSession = session {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.space4) {
                    VStack(spacing: Tokens.space2) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 54))
                            .foregroundStyle(Tokens.success)
                        Text("Session complete")
                            .font(.title2.weight(.bold))
                            .foregroundStyle(Tokens.textPrimary)
                        Text(summaryLine(currentSession))
                            .font(.body)
                            .foregroundStyle(Tokens.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, Tokens.space3)

                    HStack(spacing: Tokens.space2) {
                        progressMetric("Answered", "\(currentSession.answeredCount)", "checkmark.circle")
                        progressMetric("At mastery", "\(currentSession.masteredPhraseIDs.count)", "star")
                        progressMetric("New studied", "\(currentSession.newPhrasesStudiedCount)", "sparkles")
                    }

                    if currentSession.newPhrasesStudiedCount > 0 {
                        Text("New phrases join one or two at a time, then another joins each time you master one. Mastered phrases still come back.")
                            .font(.caption)
                            .foregroundStyle(Tokens.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    phraseBreakdown(currentSession)
                    overallProgressCard

                    VStack(spacing: Tokens.space2) {
                        Button {
                            startSession()
                        } label: {
                            Label("Keep going", systemImage: "arrow.clockwise")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .tint(Tokens.accent)

                        Button {
                            environment.tts.stop()
                            session = nil
                            withAnimation { phase = .setup }
                        } label: {
                            Text("Change what I study")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            showStats = true
                        } label: {
                            Text("View progress")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(Tokens.space4)
            }
        } else {
            setupScreen
        }
    }

    private func summaryLine(_ session: PhraseQuizSession) -> String {
        let accuracy = session.answeredCount > 0
            ? Int((Double(session.correctCount) / Double(session.answeredCount) * 100).rounded())
            : 0
        return "\(session.answeredCount) questions · \(accuracy)% correct · \(session.wrongCount) to repeat"
    }

    private func phraseBreakdown(_ session: PhraseQuizSession) -> some View {
        SectionCard("Phrases in this session") {
            let phrases = session.seenPhrases
            if phrases.isEmpty {
                Text("No answers yet. Press Keep going to begin.")
                    .font(.footnote)
                    .foregroundStyle(Tokens.textSecondary)
            } else {
                ForEach(phrases) { phrase in
                    let state = session.state(for: phrase.id)
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .top, spacing: Tokens.space2) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(LearningDisplay.text(phrase.english, showsHanzi: showsHanzi))
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(Tokens.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                                if showsHanzi {
                                    Text(phrase.hanzi)
                                        .font(.subheadline)
                                        .foregroundStyle(Tokens.textPrimary)
                                }
                                if !phrase.pinyin.isEmpty {
                                    TonePinyinText(
                                        pinyin: phrase.pinyin,
                                        font: .caption,
                                        showColors: preferences.toneColors
                                    )
                                }
                            }
                            Spacer(minLength: Tokens.space2)
                            Text(masteryLabel(state))
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(masteryColor(state))
                                .multilineTextAlignment(.trailing)
                        }
                        ProgressView(value: modeProgress(state))
                            .tint(masteryColor(state))
                        if let state = state {
                            Text("Listening \(state.meaningMastery)/\(PhraseMasteryState.masteryTarget) · Speaking \(state.productionMastery)/\(PhraseMasteryState.masteryTarget)")
                                .font(.caption2)
                                .foregroundStyle(Tokens.textSecondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private var overallProgressCard: some View {
        let summary = progressSummary
        return SectionCard("All phrases") {
            HStack(spacing: Tokens.space2) {
                progressMetric("Mastered", "\(summary.mastered)/\(summary.introduced)", "checkmark.seal")
                progressMetric("Listening", "\(summary.listeningReady)", "ear")
                progressMetric("Speaking", "\(summary.speakingReady)", "mic")
            }
            Text("Mastered phrases still return for keep-up reviews, so your memory stays fresh.")
                .font(.caption2)
                .foregroundStyle(Tokens.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func masteryLabel(_ state: PhraseMasteryState?) -> String {
        guard let state = state else { return "New" }
        guard state.isMastered(for: preferences.phrasePracticeMode) else { return state.levelTitle }
        return preferences.phrasePracticeMode == .mixed ? "Mastered" : "Ready for keep-up"
    }

    private func masteryColor(_ state: PhraseMasteryState?) -> Color {
        guard let state = state else { return Tokens.textSecondary }
        return state.isMastered(for: preferences.phrasePracticeMode) ? Tokens.success : Tokens.accent
    }

    private func modeProgress(_ state: PhraseMasteryState?) -> Double {
        guard let state = state else { return 0 }
        switch preferences.phrasePracticeMode {
        case .mixed:
            return state.progress
        case .listen:
            return Double(state.meaningMastery) / Double(PhraseMasteryState.masteryTarget)
        case .speak:
            return Double(state.productionMastery) / Double(PhraseMasteryState.masteryTarget)
        }
    }

    // MARK: - Actions

    private func toggleSource(_ source: PhraseSourceKind) {
        var selected = Set(preferences.phraseSources)
        if selected.contains(source) {
            selected.remove(source)
        } else {
            selected.insert(source)
        }
        let ordered = PhraseSourceKind.allCases.filter { selected.contains($0) }
        environment.updatePreferences { $0.phraseSources = ordered }
        Haptics.light()
    }

    private func startSession() {
        environment.tts.stop()
        let phrases = PhraseCatalog.merged(preferences.phraseSources, environment: environment)
        guard !phrases.isEmpty else { return }
        startedSeed = startedSeed &+ 1
        let seed = UInt64(Date().timeIntervalSince1970) &+ startedSeed
        let configuration = PhraseQuizSession.Configuration(
            practiceMode: preferences.phrasePracticeMode,
            maxQuestions: 20,
            newPhrasesPerSession: 3,
            activeLimit: 6
        )
        guard let next = PhraseQuizSession(
            phrases: phrases,
            states: environment.userData.phraseStates(),
            configuration: configuration,
            now: Date(),
            seed: seed
        ) else {
            return
        }
        session = next
        withAnimation { phase = .studying }
    }

    private func finishSession() {
        guard phase == .studying else { return }
        let answered = session?.answeredCount ?? 0
        if answered > 0 {
            environment.userData.addMinutes(max(1, Int((Double(answered) / 4.0).rounded(.up))))
        }
        environment.tts.stop()
        Haptics.success()
        withAnimation { phase = .summary }
    }

    private func endEarly() {
        if (session?.answeredCount ?? 0) > 0 {
            finishSession()
        } else {
            environment.tts.stop()
            session = nil
            withAnimation { phase = .setup }
        }
    }
}
