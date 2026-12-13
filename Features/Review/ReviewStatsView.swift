import SwiftUI
import Charts
import MandarinCore

struct StatsView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss

    private var forecast: [ForecastPoint] { environment.userData.forecast() }
    private var summary: WeekSummary { environment.userData.weeklySummary() }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.space4) {
                    HStack(spacing: Tokens.space3) {
                        metric("Retention", "\(Int((environment.userData.retention() * 100).rounded()))%", "checkmark.circle")
                        metric("Cards", "\(environment.userData.totalDeckCount)", "rectangle.on.rectangle.angled")
                        metric("Streak", "\(environment.userData.currentStreak())", "flame.fill")
                    }

                    SectionCard("Next 14 days") {
                        if forecast.contains(where: { $0.count > 0 }) {
                            Chart(forecast) { point in
                                BarMark(
                                    x: .value("Day", point.day, unit: .day),
                                    y: .value("Cards", point.count)
                                )
                                .foregroundStyle(Tokens.accent)
                                .cornerRadius(3)
                            }
                            .chartYAxis {
                                AxisMarks(position: .leading)
                            }
                            .frame(height: 170)
                            .accessibilityLabel("Due cards for the next 14 days")
                        } else {
                            Text("Nothing scheduled yet. Save a word to start.")
                                .font(.footnote)
                                .foregroundStyle(Tokens.textSecondary)
                        }
                    }

                    SectionCard("This week") {
                        statRow("Minutes", "\(summary.minutes)")
                        statRow("Cards reviewed", "\(summary.cardsReviewed)")
                        statRow("Words saved", "\(summary.wordsSaved)")
                        statRow("Lines spoken", "\(summary.spokenLines)")
                    }

                    NavigationLink {
                        DeckBrowserView()
                    } label: {
                        Label("Browse the whole deck", systemImage: "list.bullet.rectangle")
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
    @Environment(\.studyScript) private var script

    @State private var cards: [ReviewCard] = []
    @State private var search = ""

    private var shownCards: [ReviewCard] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return cards }
        return cards.filter { card in
            let row = deckRow(for: card)
            return row.front.lowercased().contains(query) || row.back.lowercased().contains(query)
        }
    }

    private func deckRow(for card: ReviewCard) -> ReviewDeckRow {
        ReviewText.deckRow(
            kind: card.kind,
            lemma: environment.content.lemma(id: card.lemmaID),
            lemmaID: card.lemmaID,
            line: ReviewText.line(for: card, content: environment.content),
            storedFront: card.front,
            storedBack: card.back,
            script: script
        )
    }

    var body: some View {
        NavigationStack {
            Group {
                if cards.isEmpty {
                    EmptyStateView(
                        title: "Your deck is empty",
                        message: "Open a clip, tap a word and choose Add to deck.",
                        systemImage: "rectangle.on.rectangle.angled"
                    )
                    .padding(Tokens.space4)
                } else {
                    List {
                        ForEach(shownCards, id: \.id) { card in
                            let row = deckRow(for: card)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(card.kind.title)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(Tokens.textSecondary)
                                    Spacer()
                                    if card.suspended {
                                        Text("Suspended")
                                            .font(.caption2)
                                            .foregroundStyle(Tokens.warning)
                                    }
                                    Text(card.due, format: .dateTime.month().day())
                                        .font(.caption2)
                                        .foregroundStyle(Tokens.textSecondary)
                                }
                                Text(row.front)
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(Tokens.textPrimary)
                                Text(row.back.replacingOccurrences(of: "\n", with: " · "))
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
            .navigationTitle("Deck")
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
            let row = deckRow(for: card)
            let front = row.front.replacingOccurrences(of: "\"", with: "\"\"")
            let back = row.back.replacingOccurrences(of: "\"", with: "\"\"")
            rows.append("\"\(front)\",\"\(back)\",\(card.kind.rawValue),\(ISO8601DateFormatter().string(from: card.due))")
        }
        return rows.joined(separator: "\n")
    }

    private func reload() {
        cards = environment.userData.deckCards()
    }
}
