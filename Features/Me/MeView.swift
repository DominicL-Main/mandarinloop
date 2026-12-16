import SwiftUI
import MandarinCore

struct MeView: View {
    @Environment(AppEnvironment.self) private var environment

    private var preferences: UserPreferences { environment.preferences.value }
    private var knownCount: Int { environment.knownWords.knownIDs.count }
    private var phraseSummary: PhraseProgressSummary {
        _ = environment.userData.revision
        return environment.userData.phraseProgressSummary()
    }
    private var overallAccuracyPercent: Int {
        _ = environment.userData.revision
        return Int((environment.userData.overallRetention() * 100).rounded())
    }
    private var estimatedHSK: Int {
        HSKEstimator.estimatedLevel(knownIDs: environment.knownWords.knownIDs, lemmas: environment.content.lemmas)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.space4) {
                goalCard
                metrics
                weekly
                achievements
                navigation
            }
            .padding(Tokens.space4)
        }
        .screenBackground()
        .navigationTitle("Me")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            environment.refreshKnownWords(force: true)
        }
    }

    private var goalCard: some View {
        HStack(spacing: Tokens.space4) {
            ZStack {
                ProgressRing(
                    progress: DailyGoal.fraction(
                        minutes: environment.userData.todayMinutes(),
                        goalMinutes: preferences.dailyMinutes
                    ),
                    lineWidth: 10
                )
                .frame(width: 82, height: 82)
                VStack(spacing: 0) {
                    Text("\(environment.userData.todayMinutes())")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Tokens.textPrimary)
                    Text("min")
                        .font(.caption2)
                        .foregroundStyle(Tokens.textSecondary)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("Today")
                    .font(.headline)
                    .foregroundStyle(Tokens.textPrimary)
                Text("\(DailyGoal.remaining(minutes: environment.userData.todayMinutes(), goalMinutes: preferences.dailyMinutes)) minutes left of your \(preferences.dailyMinutes)-minute goal.")
                    .font(.caption)
                    .foregroundStyle(Tokens.textSecondary)
                HStack(spacing: 4) {
                    Image(systemName: "flame.fill")
                        .foregroundStyle(Tokens.warning)
                    Text("\(environment.userData.currentStreak()) day streak")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Tokens.textPrimary)
                }
            }
            Spacer()
        }
        .padding(Tokens.space4)
        .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusMedium))
    }

    private var metrics: some View {
        HStack(spacing: Tokens.space2) {
            metric("Words", "\(knownCount)", "character.book.closed")
            metric("Level", estimatedHSK > 0 ? "HSK \(estimatedHSK)" : "—", "chart.bar")
            metric("Saved", "\(environment.userData.savedClipIDs().count)", "heart")
        }
    }

    private func metric(_ title: String, _ value: String, _ symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Image(systemName: symbol)
                .foregroundStyle(Tokens.accent)
            Text(value)
                .font(.headline)
                .foregroundStyle(Tokens.textPrimary)
            Text(title)
                .font(.caption2)
                .foregroundStyle(Tokens.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Tokens.space3)
        .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusSmall))
    }

    private var weekly: some View {
        let summary = environment.userData.weeklySummary()
        return SectionCard("This week") {
            HStack {
                summaryItem("\(summary.minutes)", "minutes")
                summaryItem("\(summary.cardsReviewed)", "reviews")
                summaryItem("\(summary.wordsSaved)", "words")
                summaryItem("\(summary.spokenLines)", "spoken")
            }
            Text("Accuracy \(overallAccuracyPercent)% · \(phraseSummary.mastered) of \(phraseSummary.introduced) phrases mastered · \(environment.userData.totalDeckCount) word cards")
                .font(.caption)
                .foregroundStyle(Tokens.textSecondary)
        }
    }

    private func summaryItem(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.headline.monospacedDigit())
                .foregroundStyle(Tokens.textPrimary)
            Text(label)
                .font(.caption2)
                .foregroundStyle(Tokens.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var achievements: some View {
        let completed = environment.userData.completedLessonIDs().count
        return SectionCard("Achievements") {
            achievement("First steps", "Complete a lesson", completed > 0, "flag.checkered")
            achievement("Small habit", "Reach a 7-day streak", environment.userData.currentStreak() >= 7, "flame")
            achievement("Word collector", "Know 50 words", knownCount >= 50, "books.vertical")
            achievement("Voice found", "Record a shadowing take", environment.userData.todaySpokenLines() > 0, "waveform")
        }
    }

    private func achievement(_ title: String, _ detail: String, _ earned: Bool, _ symbol: String) -> some View {
        HStack(spacing: Tokens.space3) {
            Image(systemName: earned ? "\(symbol).fill" : symbol)
                .foregroundStyle(earned ? Tokens.success : Tokens.textSecondary)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline.weight(.medium)).foregroundStyle(Tokens.textPrimary)
                Text(detail).font(.caption2).foregroundStyle(Tokens.textSecondary)
            }
            Spacer()
            if earned {
                Image(systemName: "checkmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Tokens.success)
            }
        }
    }

    private var navigation: some View {
        VStack(spacing: 0) {
            NavigationLink {
                SettingsView()
            } label: {
                row("Settings", "Subtitle defaults, downloads, reminders, AI", "gearshape")
            }
            Divider().padding(.leading, 48)
            NavigationLink {
                SavedClipsView()
            } label: {
                row("Saved clips", "\(environment.userData.savedClipIDs().count) saved", "heart")
            }
            Divider().padding(.leading, 48)
            NavigationLink {
                AcknowledgementsView()
            } label: {
                row("Acknowledgements", "Data, libraries and licences", "doc.text")
            }
        }
        .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusMedium))
    }

    private func row(_ title: String, _ detail: String, _ symbol: String) -> some View {
        HStack(spacing: Tokens.space3) {
            Image(systemName: symbol)
                .foregroundStyle(Tokens.accent)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).foregroundStyle(Tokens.textPrimary)
                Text(detail).font(.caption2).foregroundStyle(Tokens.textSecondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Tokens.textSecondary)
        }
        .padding(Tokens.space3)
    }
}
