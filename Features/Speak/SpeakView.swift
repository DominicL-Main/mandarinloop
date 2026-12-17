import SwiftUI
import MandarinCore

struct SpeakView: View {
    @Environment(AppEnvironment.self) private var environment

    private var showsHanzi: Bool {
        environment.preferences.value.learningMode == .full
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.space4) {
                header

                NavigationLink {
                    ShadowingView()
                } label: {
                    featureCard(
                        title: "Shadowing",
                        subtitle: "Hear a line, record yourself, compare pitch contours and timing.",
                        symbol: "waveform.path.ecg",
                        tint: Tokens.accent
                    )
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: Tokens.space3) {
                    Text("Scripted role-plays")
                        .font(.headline)
                        .foregroundStyle(Tokens.textPrimary)
                    Text("No key needed. These work fully offline.")
                        .font(.caption)
                        .foregroundStyle(Tokens.textSecondary)
                    ForEach(environment.content.rolePlays) { rolePlay in
                        NavigationLink {
                            RolePlayPlayerView(rolePlay: rolePlay)
                        } label: {
                            HStack(spacing: Tokens.space3) {
                                Image(systemName: "bubble.left.and.bubble.right")
                                    .foregroundStyle(Tokens.accent)
                                    .frame(width: 32)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(LearningDisplay.text(rolePlay.title, showsHanzi: showsHanzi))
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(Tokens.textPrimary)
                                    Text("HSK \(rolePlay.level) · \(rolePlay.nodes.count) turns")
                                        .font(.caption)
                                        .foregroundStyle(Tokens.textSecondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(Tokens.textSecondary)
                            }
                            .padding(Tokens.space3)
                            .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusSmall))
                        }
                        .buttonStyle(.plain)
                    }
                }

                if environment.aiConfigured {
                    NavigationLink {
                        AIChatView()
                    } label: {
                        featureCard(
                            title: "AI conversation",
                            subtitle: "Your own key, your chosen provider. Consent is required and can be revoked.",
                            symbol: "sparkles",
                            tint: Tokens.success
                        )
                    }
                    .buttonStyle(.plain)
                } else {
                    NavigationLink {
                        AISettingsView()
                    } label: {
                        featureCard(
                            title: "AI conversation",
                            subtitle: environment.aiSettings.keyPresent
                                ? "Add permission or finish setup to use your key."
                                : "Optional. Bring your own API key; the scripted role-plays work without one.",
                            symbol: "key",
                            tint: Tokens.textSecondary
                        )
                    }
                    .buttonStyle(.plain)
                }

                if let error = environment.userData.lastError {
                    ErrorBanner(message: error)
                }
            }
            .padding(Tokens.space4)
        }
        .screenBackground()
        .navigationTitle("Speak")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var header: some View {
        HStack(spacing: Tokens.space3) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Speak a little every day")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Tokens.textPrimary)
                Text("Pitch feedback works on this device. No audio leaves it.")
                    .font(.caption)
                    .foregroundStyle(Tokens.textSecondary)
            }
            Spacer()
            VStack(spacing: 2) {
                Text("\(environment.userData.todaySpokenLines())")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Tokens.accent)
                Text("today")
                    .font(.caption2)
                    .foregroundStyle(Tokens.textSecondary)
            }
        }
        .padding(Tokens.space3)
        .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusMedium))
    }

    private func featureCard(title: String, subtitle: String, symbol: String, tint: Color) -> some View {
        HStack(alignment: .top, spacing: Tokens.space3) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(tint)
                .frame(width: 38)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Tokens.textPrimary)
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(Tokens.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(Tokens.textSecondary)
        }
        .padding(Tokens.space4)
        .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusMedium))
    }
}
