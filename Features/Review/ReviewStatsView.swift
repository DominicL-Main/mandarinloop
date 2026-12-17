import SwiftUI
import Charts
import MandarinCore

struct StatsView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss

    private var forecast: [ForecastPoint] {
        _ = environment.userData.revision
        return environment.userData.phraseForecast()
    }
    private var summary: WeekSummary { environment.userData.weeklySummary() }
    private var showsHanzi: Bool { environment.preferences.value.learningMode == .full }
    private var overallRetention: Double {
        _ = environment.userData.revision
        return environment.userData.overallRetention()
    }
    private var phraseSummary: PhraseProgressSummary {
        _ = environment.userData.revision
        return environment.userData.phraseProgressSummary()
    }
    private var phraseRecords: [PhraseMasteryRecord] {
        _ = environment.userData.revision
        return environment.userData.phraseRecords().sorted { lhs, rhs in
            let left = lhs.lastReviewedAt ?? .distantPast
            let right = rhs.lastReviewedAt ?? .distantPast
            if left != right { return left > right }
            return lhs.phraseID < rhs.phraseID
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.space4) {
                    HStack(spacing: Tokens.space3) {
                        metric("Retention", "\(Int((overallRetention * 100).rounded()))%", "checkmark.circle")
                        metric("Phrases", "\(phraseSummary.mastered)/\(phraseSummary.introduced)", "ear")
                        metric("Streak", "\(environment.userData.currentStreak())", "flame.fill")
                    }

                    phraseMasterySection

                    SectionCard("Next 14 days") {
                        if forecast.contains(where: { $0.count > 0 }) {
                            Chart(forecast) { point in
                                BarMark(
                                    x: .value("Day", point.day, unit: .day),
                                    y: .value("Phrases", point.count)
                                )
                                .foregroundStyle(Tokens.accent)
                                .cornerRadius(3)
                            }
                            .chartYAxis {
                                AxisMarks(position: .leading)
                            }
                            .frame(height: 170)
                            .accessibilityLabel("Phrases due for review in the next 14 days")
                        } else {
                            Text("Nothing scheduled yet. Study phrases in Review to fill this chart.")
                                .font(.footnote)
                                .foregroundStyle(Tokens.textSecondary)
                        }
                    }

                    SectionCard("This week") {
                        statRow("Minutes", "\(summary.minutes)")
                        statRow("Reviews and questions", "\(summary.cardsReviewed)")
                        statRow("Words saved", "\(summary.wordsSaved)")
                        statRow("Lines spoken", "\(summary.spokenLines)")
                    }

                    NavigationLink {
                        DeckBrowserView()
                    } label: {
                        Label("Browse word deck", systemImage: "list.bullet.rectangle")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.bordered)
                    .tint(Tokens.accent)
                }
                .padding(Tokens.space4)
            }
            .background(Tokens.background)
            .navigationTitle("Your progress")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var phraseMasterySection: some View {
        let summary = phraseSummary
        let records = phraseRecords
        return SectionCard("Phrase mastery") {
            statRow("Mastered", "\(summary.mastered) of \(summary.introduced)")
            statRow("In progress", "\(summary.inProgress)")
            statRow("Listening ready", "\(summary.listeningReady)")
            statRow("Speaking ready", "\(summary.speakingReady)")
            statRow("Due for keep-up", "\(summary.due)")
            if records.isEmpty {
                Text("Start a phrase session in Review. A phrase is mastered after 3 correct listening answers and 3 correct speaking answers.")
                    .font(.footnote)
                    .foregroundStyle(Tokens.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Divider()
                Text("Recent phrases")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Tokens.textSecondary)
                ForEach(records.prefix(8), id: \.phraseID) { record in
                    let state = record.state
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .top, spacing: Tokens.space2) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(LearningDisplay.text(record.english, showsHanzi: showsHanzi))
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(Tokens.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text((showsHanzi ? [record.hanzi, record.pinyin] : [record.pinyin]).filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(.caption2)
                                    .foregroundStyle(Tokens.textSecondary)
                            }
                            Spacer(minLength: Tokens.space2)
                            Text(state.isMastered ? "Mastered" : state.levelTitle)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(state.isMastered ? Tokens.success : Tokens.accent)
                        }
                        HStack(spacing: Tokens.space2) {
                            ProgressView(value: Double(state.meaningMastery) / Double(PhraseMasteryState.masteryTarget))
                                .tint(Tokens.accent)
                            ProgressView(value: Double(state.productionMastery) / Double(PhraseMasteryState.masteryTarget))
                                .tint(Tokens.success)
                        }
                        Text("Listen \(state.meaningMastery)/\(PhraseMasteryState.masteryTarget) · Speak \(state.productionMastery)/\(PhraseMasteryState.masteryTarget)")
                            .font(.caption2)
                            .foregroundStyle(Tokens.textSecondary)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private func metric(_ title: String, _ value: String, _ symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: symbol)
                .foregroundStyle(Tokens.accent)
            Text(value)
                .font(.title3.weight(.bold))
                .foregroundStyle(Tokens.textPrimary)
            Text(title)
                .font(.caption2)
                .foregroundStyle(Tokens.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Tokens.space2)
        .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusSmall))
    }

    private func statRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(Tokens.textSecondary)
            Spacer()
            Text(value)
                .fontWeight(.semibold)
                .foregroundStyle(Tokens.textPrimary)
        }
        .font(.subheadline)
    }
}

struct DeckBrowserView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss

    @State private var cards: [ReviewCard] = []
    @State private var search = ""

    private var showsHanzi: Bool {
        environment.preferences.value.learningMode == .full
    }

    private var shownCards: [ReviewCard] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return cards }
        return cards.filter {
            displayFront($0).lowercased().contains(query) || displayBack($0).lowercased().contains(query)
        }
    }

    private func displayFront(_ card: ReviewCard) -> String {
        guard !showsHanzi else { return card.front }
        if let lemmaID = card.lemmaID, let lemma = environment.content.lemma(id: lemmaID) {
            switch card.kind {
            case .recognize: return lemma.pinyin
            case .listen: return "Listen"
            case .produce: return lemma.gloss
            case .cloze: return LearningDisplay.pinyin(card.front)
            case .toneID: return lemma.pinyin
            }
        }
        return LearningDisplay.pinyin(card.front)
    }

    private func displayBack(_ card: ReviewCard) -> String {
        guard !showsHanzi else { return card.back }
        if let lemmaID = card.lemmaID, let lemma = environment.content.lemma(id: lemmaID) {
            switch card.kind {
            case .recognize: return "\(lemma.gloss)\n\(lemma.pinyin)"
            case .listen: return "\(lemma.pinyin)\n\(lemma.gloss)"
            case .produce: return lemma.pinyin
            case .cloze: return "\(lemma.pinyin) · \(lemma.gloss)"
            case .toneID: return "\(lemma.pinyin)\n\(lemma.gloss)"
            }
        }
        return LearningDisplay.pinyin(card.back)
    }

    var body: some View {
        NavigationStack {
            Group {
                if cards.isEmpty {
                    EmptyStateView(
                        title: "Your word deck is empty",
                        message: "Open a clip, tap a word and choose Add to deck.",
                        systemImage: "rectangle.on.rectangle.angled"
                    )
                    .padding(Tokens.space4)
                } else {
                    List {
                        ForEach(shownCards, id: \.id) { card in
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(card.kind.title)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(Tokens.textSecondary)
                                    Spacer()
                                    if card.suspended {
                                        Text("Suspended")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(Tokens.warning)
                                    }
                                    Text(card.due, format: .dateTime.month().day())
                                        .font(.caption2)
                                        .foregroundStyle(Tokens.textSecondary)
                                }
                                Text(displayFront(card))
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(Tokens.textPrimary)
                                Text(displayBack(card).replacingOccurrences(of: "\n", with: " · "))
                                    .font(.caption)
                                    .foregroundStyle(Tokens.textSecondary)
                                    .lineLimit(1)
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    environment.userData.deleteCard(card)
                                    reload()
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            .swipeActions(edge: .leading) {
                                Button {
                                    environment.userData.suspend(card)
                                    reload()
                                } label: {
                                    Label(card.suspended ? "Unsuspend" : "Suspend", systemImage: "pause.circle")
                                }
                                .tint(Tokens.warning)
                            }
                        }
                    }
                    .listStyle(.plain)
                    .searchable(text: $search, prompt: "Search your deck")
                }
            }
            .navigationTitle("Word deck")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    ShareLink(item: csv) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("Export deck as CSV for Anki")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onAppear(perform: reload)
    }

    private var csv: String {
        var rows = ["front,back,type,due"]
        for card in cards {
            let front = displayFront(card).replacingOccurrences(of: "\"", with: "\"\"")
            let back = displayBack(card).replacingOccurrences(of: "\"", with: "\"\"")
            rows.append("\"\(front)\",\"\(back)\",\(card.kind.rawValue),\(ISO8601DateFormatter().string(from: card.due))")
        }
        return rows.joined(separator: "\n")
    }

    private func reload() {
        cards = environment.userData.deckCards()
    }
}
