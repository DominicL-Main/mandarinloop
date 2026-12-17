import SwiftUI
import MandarinCore

struct PlacementTestView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss

    @State private var session = PlacementSession()
    @State private var item: PlacementItem?
    @State private var finished = false
    @State private var selected: Int?
    @State private var applied = false

    private var showsHanzi: Bool {
        environment.preferences.value.learningMode == .full
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.space4) {
                if finished {
                    result
                } else if let item = item {
                    question(item)
                } else {
                    ProgressView("Preparing questions…")
                        .task { item = session.nextItem() }
                }
            }
            .padding(Tokens.space4)
        }
        .screenBackground()
        .navigationTitle("Placement")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if item == nil && !finished {
                item = session.nextItem()
            }
        }
    }

    private func question(_ item: PlacementItem) -> some View {
        VStack(alignment: .leading, spacing: Tokens.space4) {
            HStack {
                Text("Question \(session.answeredCount + 1) of \(session.maximumItems)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Tokens.textSecondary)
                Spacer()
                Text("HSK \(item.hsk)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Tokens.accent)
            }
            ProgressView(value: Double(session.answeredCount), total: Double(session.maximumItems))
                .tint(Tokens.accent)
            Text(showsHanzi ? item.prompt : LearningDisplay.pinyin(item.prompt))
                .font(.title2.weight(.semibold))
                .foregroundStyle(Tokens.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            ForEach(Array(item.options.enumerated()), id: \.offset) { index, option in
                Button {
                    selected = index
                    session.record(item: item, correct: index == item.answerIndex)
                    if index == item.answerIndex { Haptics.success() } else { Haptics.warning() }
                    selected = nil
                    if session.isFinished {
                        finished = true
                    } else {
                        self.item = session.nextItem()
                    }
                } label: {
                    HStack {
                        Text(LearningDisplay.text(option, showsHanzi: showsHanzi)).foregroundStyle(Tokens.textPrimary)
                        Spacer()
                        if selected == index {
                            Image(systemName: "circle.fill").font(.caption)
                        }
                    }
                    .padding(Tokens.space3)
                    .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusSmall))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var result: some View {
        VStack(alignment: .leading, spacing: Tokens.space4) {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.system(size: 44))
                .foregroundStyle(Tokens.accent)
            Text("Starting level: HSK \(session.estimatedLevel)")
                .font(.title.weight(.bold))
                .foregroundStyle(Tokens.textPrimary)
            Text("You answered \(session.correctCount) of \(session.answeredCount) correctly. This only changes which clips and lessons appear first; you can change it anytime.")
                .font(.subheadline)
                .foregroundStyle(Tokens.textSecondary)
            Button {
                environment.applyPlacement(level: session.estimatedLevel)
                applied = true
                Haptics.success()
            } label: {
                Label(applied ? "Level updated" : "Use this level", systemImage: applied ? "checkmark" : "arrow.right")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(Tokens.accent)
            .disabled(applied)

            Button("Retake", action: reset)
                .buttonStyle(.bordered)

            Button("Done") { dismiss() }
                .foregroundStyle(Tokens.textSecondary)
        }
        .padding(Tokens.space4)
        .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusMedium))
    }

    private func reset() {
        session = PlacementSession()
        selected = nil
        finished = false
        applied = false
        item = session.nextItem()
    }
}
