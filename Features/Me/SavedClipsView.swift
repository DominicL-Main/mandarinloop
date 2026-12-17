import SwiftUI
import MandarinCore

struct SavedClipsView: View {
    @Environment(AppEnvironment.self) private var environment

    private var savedClips: [Clip] {
        let ids = environment.userData.savedClipIDs()
        return environment.content.clips.filter { ids.contains($0.id) }
    }

    private var showsHanzi: Bool {
        environment.preferences.value.learningMode == .full
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.space3) {
                if savedClips.isEmpty {
                    EmptyStateView(
                        title: "No saved clips",
                        message: "Tap the heart while watching. Saved clips are available offline and feed your shadowing list.",
                        systemImage: "heart",
                        actionTitle: "Go to Watch",
                        action: { environment.selectedTab = .watch }
                    )
                } else {
                    ForEach(savedClips) { clip in
                        SectionCard(LearningDisplay.text(clip.title, showsHanzi: showsHanzi)) {
                            Text("HSK \(clip.level) · \(LearningDisplay.text(clip.topic, showsHanzi: showsHanzi)) · \(clip.lines.count) lines")
                                .font(.caption)
                                .foregroundStyle(Tokens.textSecondary)
                            Text(showsHanzi ? (clip.lines.first?.hanzi ?? "") : (clip.lines.first?.pinyin ?? ""))
                                .font(.title3)
                                .foregroundStyle(Tokens.textPrimary)
                            Text(LearningDisplay.text(clip.lines.first?.en ?? "", showsHanzi: showsHanzi))
                                .font(.caption)
                                .foregroundStyle(Tokens.textSecondary)
                            HStack {
                                Button {
                                    environment.tts.speakSequence(clip.lines.map(\.hanzi), rate: 0.45) { _ in } completion: {}
                                } label: {
                                    Label("Play", systemImage: "speaker.wave.2")
                                }
                                .buttonStyle(.bordered)
                                .tint(Tokens.accent)
                                Button(role: .destructive) {
                                    _ = environment.toggleSaved(clipID: clip.id)
                                    Haptics.light()
                                } label: {
                                    Label("Remove", systemImage: "heart.slash")
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                }
            }
            .padding(Tokens.space4)
        }
        .screenBackground()
        .navigationTitle("Saved clips")
        .navigationBarTitleDisplayMode(.inline)
    }
}
