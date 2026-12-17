import SwiftUI
import MandarinCore

struct DownloadsView: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var message: String?
    @State private var confirmClear = false

    private var videoClips: [Clip] {
        environment.content.clips.filter { $0.media.kind == .video }
    }

    private var showsHanzi: Bool {
        environment.preferences.value.learningMode == .full
    }

    private func display(_ text: String) -> String {
        LearningDisplay.text(text, showsHanzi: showsHanzi)
    }

    var body: some View {
        @Bindable var cache = environment.clipCache
        Form {
            Section {
                HStack {
                    Text("Used")
                    Spacer()
                    Text(ByteCountFormatter.string(fromByteCount: environment.clipCache.totalBytes(), countStyle: .file))
                        .foregroundStyle(Tokens.textSecondary)
                }
                Picker("Cache limit", selection: $cache.cacheLimitBytes) {
                    Text("250 MB").tag(Int64(262_144_000))
                    Text("500 MB").tag(Int64(524_288_000))
                    Text("1 GB").tag(Int64(1_073_741_824))
                    Text("2 GB").tag(Int64(2_147_483_648))
                }
                Button("Clear downloaded clips", role: .destructive) {
                    confirmClear = true
                }
                if let message = message {
                    Text(display(message))
                        .font(.caption)
                        .foregroundStyle(Tokens.textSecondary)
                }
            } header: {
                Text("Storage")
            } footer: {
                Text("Text cards always work offline. Video clips download only when you ask. The least recently used downloads are evicted at the limit.")
            }

            Section("Video clips") {
                if videoClips.isEmpty {
                    Text("The bundled seed has text cards only. Video clips will appear here when a content pack adds them.")
                        .font(.footnote)
                        .foregroundStyle(Tokens.textSecondary)
                } else {
                    ForEach(videoClips) { clip in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(display(clip.title)).foregroundStyle(Tokens.textPrimary)
                                Text("HSK \(clip.level) · \(display(clip.topic))")
                                    .font(.caption2)
                                    .foregroundStyle(Tokens.textSecondary)
                            }
                            Spacer()
                            if environment.clipCache.isDownloaded(clip) {
                                Button("Remove", role: .destructive) {
                                    environment.clipCache.delete(clip.id)
                                    message = "Removed \(display(clip.title))."
                                }
                                .font(.caption)
                            } else {
                                Button("Download") {
                                    download(clip)
                                }
                                .font(.caption)
                            }
                        }
                    }
                }
            }

            Section("Content hosting") {
                if environment.contentBaseURL == nil {
                    Text("No content host is configured. The app uses its bundled seed and makes no content requests.")
                        .font(.footnote)
                        .foregroundStyle(Tokens.textSecondary)
                } else {
                    Text("Content host configured. Packs are verified before use; a host outage never blocks the seed.")
                        .font(.footnote)
                        .foregroundStyle(Tokens.textSecondary)
                }
            }
        }
        .navigationTitle("Downloads")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Clear downloaded clips?", isPresented: $confirmClear) {
            Button("Clear", role: .destructive) {
                environment.clipCache.clear()
                message = "Downloaded clips removed. Text cards are unaffected."
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You can download clips again when you have a connection.")
        }
    }

    private func download(_ clip: Clip) {
        message = "Downloading \(display(clip.title))…"
        Task {
            do {
                _ = try await environment.clipCache.download(clip)
                message = "Downloaded \(display(clip.title))."
            } catch {
                message = (error as? ClipCacheError)?.errorDescription ?? "Download failed."
            }
        }
    }
}
