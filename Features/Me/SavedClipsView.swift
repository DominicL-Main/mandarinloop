import SwiftUI
import MandarinCore

struct SavedClipsView: View {
    @Environment(AppEnvironment.self) private var environment

    private var savedClips: [Clip] {
        let ids = environment.userData.savedClipIDs()
        return environment.content.clips.filter { ids.contains($0.id) }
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
                        SectionCard(clip.title) {
                            Text("HSK \(clip.level) · \(clip.topic) · \(clip.lines.count) lines")
                                .font(.caption)
                                .foregroundStyle(Tokens.textSecondary)
                            Text(clip.lines.first?.hanzi ?? "")
                                .font(.title3)
                                .foregroundStyle(Tokens.textPrimary)
                            Text(clip.lines.first?.en ?? "")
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
