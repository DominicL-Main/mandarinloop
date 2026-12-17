import SwiftUI
import MandarinCore

struct LearnView: View {
    @Environment(AppEnvironment.self) private var environment

    private var showsHanzi: Bool {
        environment.preferences.value.learningMode == .full
    }

    private var allLessons: [Lesson] {
        environment.content.lessons.sorted { lhs, rhs in
            if lhs.unitID != rhs.unitID { return lhs.unitID < rhs.unitID }
            return lhs.idx < rhs.idx
        }
    }

    private var nextLesson: Lesson? {
        let completed = environment.userData.completedLessonIDs()
        return allLessons.first { !completed.contains($0.id) } ?? allLessons.last
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.space4) {
                todayCard
                units
                practice
                if environment.userData.lastError != nil {
                    ErrorBanner(message: environment.userData.lastError ?? "")
                }
            }
            .padding(Tokens.space4)
        }
        .screenBackground()
        .navigationTitle("Learn")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var todayCard: some View {
        if let lesson = nextLesson {
            VStack(alignment: .leading, spacing: Tokens.space3) {
                Text("TODAY'S LESSON")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Tokens.accent)
                Text(LearningDisplay.text(lesson.title, showsHanzi: showsHanzi))
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Tokens.textPrimary)
                Text("\(lesson.minutes) minutes · Unit 1")
                    .font(.subheadline)
                    .foregroundStyle(Tokens.textSecondary)
                NavigationLink {
                    LessonPlayerView(lesson: lesson)
                } label: {
                    Label("Start lesson", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(Tokens.accent)
            }
            .padding(Tokens.space4)
            .background(
                LinearGradient(
                    colors: [Tokens.accent.opacity(0.16), Tokens.surface],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: Tokens.radiusMedium)
            )
        }
    }

    private var units: some View {
        VStack(alignment: .leading, spacing: Tokens.space3) {
            Text("Your path")
                .font(.headline)
                .foregroundStyle(Tokens.textPrimary)

            ForEach(environment.content.units.sorted { $0.idx < $1.idx }) { unit in
                let lessons = allLessons.filter { $0.unitID == unit.id }
                let completed = environment.userData.completedLessonIDs()
                let allDone = !lessons.isEmpty && lessons.allSatisfy { completed.contains($0.id) }
                let checkpointDone = completed.contains("\(unit.id)_checkpoint")
                SectionCard("\(LearningDisplay.text(unit.title, showsHanzi: showsHanzi)) · HSK \(unit.level)") {
                    VStack(spacing: Tokens.space2) {
                        ForEach(Array(lessons.enumerated()), id: \.element.id) { index, lesson in
                            lessonRow(lesson, index: index, lessons: lessons)
                        }
                        if allDone {
                            if checkpointDone {
                                Label("Unit checkpoint complete", systemImage: "checkmark.seal.fill")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(Tokens.success)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(Tokens.space2)
                            } else {
                                NavigationLink {
                                    UnitCheckpointView(unitID: unit.id)
                                } label: {
                                    HStack(spacing: Tokens.space3) {
                                        Image(systemName: "flag.checkered")
                                            .foregroundStyle(Tokens.accent)
                                            .frame(width: 28)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text("Unit checkpoint")
                                                .font(.body.weight(.medium))
                                                .foregroundStyle(Tokens.textPrimary)
                                            Text("Five quick questions from this unit")
                                                .font(.caption2)
                                                .foregroundStyle(Tokens.textSecondary)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.caption)
                                            .foregroundStyle(Tokens.textSecondary)
                                    }
                                    .padding(Tokens.space2)
                                    .background(Tokens.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: Tokens.radiusSmall))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
        }
    }

    private func lessonRow(_ lesson: Lesson, index: Int, lessons: [Lesson]) -> some View {
        let completed = environment.userData.completedLessonIDs()
        let previousDone = index == 0 || completed.contains(lessons[index - 1].id)
        let isDone = completed.contains(lesson.id)
        let locked = !previousDone && !isDone

        return Group {
            if locked {
                HStack(spacing: Tokens.space3) {
                    Image(systemName: "lock.fill")
                        .foregroundStyle(Tokens.textSecondary)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(LearningDisplay.text(lesson.title, showsHanzi: showsHanzi)).foregroundStyle(Tokens.textSecondary)
                        Text("Finish the previous lesson to unlock").font(.caption2).foregroundStyle(Tokens.textSecondary)
                    }
                    Spacer()
                }
                .padding(Tokens.space2)
            } else {
                NavigationLink {
                    LessonPlayerView(lesson: lesson)
                } label: {
                    HStack(spacing: Tokens.space3) {
                        Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(isDone ? Tokens.success : Tokens.accent)
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(LearningDisplay.text(lesson.title, showsHanzi: showsHanzi))
                                .foregroundStyle(Tokens.textPrimary)
                                .font(.body.weight(.medium))
                            Text("\(lesson.minutes) min · \(lesson.steps.count) steps")
                                .font(.caption2)
                                .foregroundStyle(Tokens.textSecondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(Tokens.textSecondary)
                    }
                    .padding(Tokens.space2)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var practice: some View {
        VStack(alignment: .leading, spacing: Tokens.space3) {
            Text("Practice")
                .font(.headline)
                .foregroundStyle(Tokens.textPrimary)
            NavigationLink {
                ToneLabView()
            } label: {
                practiceRow("Tone Lab", "Minimal pairs and tone combinations with audio.", "waveform")
            }
            .buttonStyle(.plain)
            NavigationLink {
                PinyinChartView()
            } label: {
                practiceRow("Pinyin chart", "Tap any syllable to hear it, with mouth-position notes.", "character.textbox")
            }
            .buttonStyle(.plain)
            NavigationLink {
                PlacementTestView()
            } label: {
                practiceRow("Placement test", "Ten questions to adjust your starting level.", "chart.line.uptrend.xyaxis")
            }
            .buttonStyle(.plain)
        }
    }

    private func practiceRow(_ title: String, _ subtitle: String, _ symbol: String) -> some View {
        HStack(spacing: Tokens.space3) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(Tokens.accent)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium)).foregroundStyle(Tokens.textPrimary)
                Text(subtitle).font(.caption).foregroundStyle(Tokens.textSecondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Tokens.textSecondary)
        }
        .padding(Tokens.space3)
        .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusSmall))
    }
}
