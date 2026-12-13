import SwiftUI

struct StartupErrorView: View {
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.space4) {
            Image(systemName: "externaldrive.badge.exclamationmark")
                .font(.system(size: 48))
                .foregroundStyle(Tokens.warning)
                .accessibilityHidden(true)
            Text("Your data could not open")
                .font(.title2.weight(.semibold))
                .foregroundStyle(Tokens.textPrimary)
            Text(message)
                .font(.body)
                .foregroundStyle(Tokens.textSecondary)
            Text("Restart the app. If this keeps happening, reinstall Mandarin Loop. Your API keys are in the Keychain and need to be added again after a reinstall.")
                .font(.footnote)
                .foregroundStyle(Tokens.textSecondary)
            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Tokens.space5)
        .background(Tokens.background)
    }
}
