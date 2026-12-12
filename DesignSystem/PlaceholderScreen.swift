import SwiftUI

/// Shown by screens that later milestones fill in. Keeps the shell honest:
/// no fake data, no dead ends.
struct PlaceholderScreen: View {
    let title: String
    let message: String
    let systemImage: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.space4) {
                Image(systemName: systemImage)
                    .font(.system(size: 44, weight: .regular))
                    .foregroundStyle(Tokens.accent)
                    .accessibilityHidden(true)

                Text(title)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Tokens.textPrimary)

                Text(message)
                    .font(.body)
                    .foregroundStyle(Tokens.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Tokens.space5)
        }
        .background(Tokens.background)
    }
}

#Preview {
    PlaceholderScreen(
        title: "Watch",
        message: "Short clips with tap-to-define subtitles arrive in the next build.",
        systemImage: "play.rectangle"
    )
}
