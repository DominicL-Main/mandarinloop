import SwiftUI
import Charts
import MandarinCore

struct ReviewView: View {
    @Environment(AppEnvironment.self) private var environment

    @State private var queue: [ReviewCard] = []
    @State private var showAnswer = false
    @State private var reviewed = 0
    @State private var remembered = 0
    @State private var showStats = false
    @State private var showDeck = false

    private var current: ReviewCard? { queue.first }

    var body: some View {
        Group {
            if let card = current {
                cardScreen(card)
            } else if reviewed > 0 {
                summary
            } else {
                emptyState
            }
        }
        .screenBackground()
        .navigationTitle("Review")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Session stats") { showStats = true }
                    Button("Browse deck") { showDeck = true }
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
        .onAppear {
            if queue.isEmpty && reviewed == 0 {
                loadQueue()
            }
        }
    }

    private var emptyState: some View {
        ScrollView {
            VStack(spacing: Tokens.space4) {
                EmptyStateView(
                    title: "No cards due",
                    message: "Save a word while watching a clip, and it appears here at the right time. Text cards and saved clips work offline.",
                    systemImage: "checkmark.circle",
                    actionTitle: "Find a clip",
                    action: { environment.selectedTab = .watch }
                )
                if environment.userData.totalDeckCount > 0 {
                    Text("\(environment.userData.totalDeckCount) cards in your deck · \(environment.userData.forecast().first?.count ?? 0) due today")
                        .font(.footnote)
                        .foregroundStyle(Tokens.textSecondary)
                }
                if environment.userData.newCardCount() > 0 && environment.preferences.newCardsSeenToday >= environment.preferences.value.newCardsPerDay {
                    Text("You reached today's \(environment.preferences.value.newCardsPerDay)-card new-word limit. Change it in Settings if you want more.")
                        .font(.footnote)
                        .foregroundStyle(Tokens.textSecondary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(Tokens.space5)
        }
    }

    private func cardScreen(_ card: ReviewCard) -> some View {
        VStack(alignment: .leading, spacing: Tokens.space3) {
            HStack {
                Label(card.kind.title, systemImage: card.kind.symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Tokens.textSecondary)
                Spacer()
                Text("\(queue.count) left")
                    .font(.caption)
                    .foregroundStyle(Tokens.textSecondary)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.space4) {
                    sourceSnippet(card)
                    cardFace(card)
                }
                .padding(.vertical, Tokens.space2)
            }

            if showAnswer {
                RatingBar(preview: environment.scheduler.preview(card: card.cardState, now: Date())) { rating in
                    rate(rating)
                }
                Button {
                    undo()
                } label: {
                    Label("Undo last rating", systemImage: "arrow.uturn.backward")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(!environment.userData.canUndoLastReview)
            } else {
                Button {
                    withAnimation { showAnswer = true }
                    Haptics.light()
                } label: {
                    Text("Show answer")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(Tokens.accent)
            }
        }
        .padding(Tokens.space4)
    }

    @ViewBuilder
    private func sourceSnippet(_ card: ReviewCard) -> some View {
        if let clipID = card.clipID, let clip = environment.content.clip(id: clipID),
           let lineID = card.lineID, let line = clip.lines.first(where: { $0.id == lineID }) {
            VStack(alignment: .leading, spacing: 3) {
                Text(clip.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Tokens.textSecondary)
                Text(environment.preferences.value.charset == .traditional ? line.hanziTrad : line.hanzi)
                    .font(.title3)
                    .foregroundStyle(Tokens.textPrimary)
                Text(line.pinyin)
                    .font(.subheadline)
                    .foregroundStyle(Tokens.textSecondary)
                HStack {
                    Text(line.en)
                        .font(.caption)
                        .foregroundStyle(Tokens.textSecondary)
                        .lineLimit(2)
                    Spacer()
                    Button {
                        environment.tts.speak(line.hanzi, rate: 0.44)
                    } label: {
                        Image(systemName: "speaker.wave.2")
                    }
                    .accessibilityLabel("Hear the source line")
                }
            }
            .padding(Tokens.space3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusSmall))
        }
    }

    private func cardFace(_ card: ReviewCard) -> some View {
        VStack(alignment: .leading, spacing: Tokens.space3) {
            Text(cardPrompt(card.kind))
                .font(.caption.weight(.semibold))
                .foregroundStyle(Tokens.textSecondary)

            switch card.kind {
            case .listen:
                Button {
                    speakCard(card)
                } label: {
                    Image(systemName: "speaker.wave.3.fill")
                        .font(.system(size: 48))
                        .foregroundStyle(Tokens.accent)
                        .frame(width: 90, height: 90)
                        .background(Tokens.surface, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Play the word")
                .onAppear { speakCard(card) }
            case .cloze:
                Text(card.front)
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(Tokens.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            default:
                Text(card.front)
                    .font(.system(size: card.front.count <= 4 ? 64 : 34, weight: .medium))
                    .foregroundStyle(Tokens.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if showAnswer {
                Divider()
                Text(card.back)
                    .font(.title3)
                    .foregroundStyle(Tokens.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let lemmaID = card.lemmaID, let lemma = environment.content.lemma(id: lemmaID) {
                    TonePinyinText(
                        pinyin: lemma.pinyin,
                        font: .title3,
                        showColors: environment.preferences.value.toneColors
                    )
                    Button {
                        environment.tts.speak(lemma.hanzi, rate: 0.44)
                    } label: {
                        Label("Hear it", systemImage: "speaker.wave.2")
                    }
                    .buttonStyle(.bordered)
                    .tint(Tokens.accent)
                }
            }

            Spacer(minLength: Tokens.space3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Tokens.space4)
        .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusMedium))
    }

    private func cardPrompt(_ kind: ReviewCardKind) -> String {
        switch kind {
        case .listen: return "What do you hear?"
        case .produce: return "Say it in Mandarin"
        case .cloze: return "Fill the blank"
        default: return "What does this mean?"
        }
    }

    private var summary: some View {
        ScrollView {
            VStack(spacing: Tokens.space4) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 54))
                    .foregroundStyle(Tokens.success)
                Text("Session complete")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Tokens.textPrimary)
                Text("\(reviewed) cards reviewed · \(remembered) remembered")
                    .font(.body)
                    .foregroundStyle(Tokens.textSecondary)
                HStack(spacing: Tokens.space3) {
                    Button("Review more") {
                        reviewed = 0
                        remembered = 0
                        loadQueue()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Tokens.accent)
                    Button("View stats") { showStats = true }
                        .buttonStyle(.bordered)
                }
                if environment.userData.canUndoLastReview {
                    Button {
                        undo()
                    } label: {
                        Label("Undo last rating", systemImage: "arrow.uturn.backward")
                    }
                    .buttonStyle(.bordered)
                }
                EmptyStateView(
                    title: "Keep the loop going",
                    message: "Watch another clip or try a short role-play. Everything here runs on this device.",
                    systemImage: "arrow.triangle.2.circlepath",
                    actionTitle: "Watch a clip",
                    action: { environment.selectedTab = .watch }
                )
            }
            .padding(Tokens.space5)
        }
    }

    private func loadQueue() {
        environment.refreshKnownWords()
        let due = environment.userData.dueCards()
        let newBudgetLimit = environment.preferences.value.newCardsPerDay
        var newBudget = max(0, newBudgetLimit - environment.preferences.newCardsSeenToday)
        queue = due.filter { card in
            guard card.reps == 0 else { return true }
            guard newBudget > 0 else { return false }
            newBudget -= 1
            return true
        }
        showAnswer = false
    }

    private func rate(_ rating: Rating) {
        guard let card = current else { return }
        let wasNew = card.reps == 0
        environment.rate(card: card, rating: rating)
        if wasNew {
            environment.preferences.recordNewCardSeen()
        }
        queue.removeFirst()
        reviewed += 1
        if rating != .again { remembered += 1 }
        showAnswer = false
        Haptics.light()
        if queue.isEmpty {
            environment.userData.addMinutes(1)
        }
    }

    private func undo() {
        guard environment.userData.undoLastReview() else { return }
        reviewed = max(0, reviewed - 1)
        loadQueue()
        Haptics.light()
    }

    private func speakCard(_ card: ReviewCard) {
        if let lemmaID = card.lemmaID, let lemma = environment.content.lemma(id: lemmaID) {
            environment.tts.speak(lemma.hanzi, rate: 0.44)
        } else if let clipID = card.clipID, let clip = environment.content.clip(id: clipID),
                  let lineID = card.lineID, let line = clip.lines.first(where: { $0.id == lineID }) {
            environment.tts.speak(line.hanzi, rate: 0.44)
        }
    }
}

private struct RatingBar: View {
    let preview: [Rating: Date]
    let onRate: (Rating) -> Void

    var body: some View {
        HStack(spacing: Tokens.space2) {
            ForEach(Rating.allCases, id: \.self) { rating in
                Button {
                    onRate(rating)
                } label: {
                    VStack(spacing: 2) {
                        Text(rating.title)
                            .font(.footnote.weight(.semibold))
                        Text(Self.intervalLabel(preview[rating]))
                            .font(.caption2)
                            .opacity(0.8)
                    }
                    .frame(maxWidth: .infinity, minHeight: Tokens.minTouch)
                }
                .buttonStyle(.bordered)
                .tint(tint(for: rating))
                .accessibilityLabel("\(rating.title), next in \(Self.intervalLabel(preview[rating]))")
            }
        }
    }

    private func tint(for rating: Rating) -> Color {
        switch rating {
        case .again: return Tokens.danger
        case .hard: return Tokens.warning
        case .good: return Tokens.success
        case .easy: return Tokens.accent
        }
    }

    private static func intervalLabel(_ date: Date?) -> String {
        guard let date = date else { return "—" }
        let seconds = max(0, date.timeIntervalSinceNow)
        if seconds < 3600 { return "\(max(1, Int((seconds / 60).rounded()))) min" }
        if seconds < 86_400 { return "\(max(1, Int((seconds / 3600).rounded()))) h" }
        return "\(max(1, Int((seconds / 86_400).rounded()))) d"
    }
}
