import SwiftUI

/// Design tokens. Spacing and radii are the only values views may hardcode.
enum Tokens {
    // Spacing scale
    static let space1: CGFloat = 4
    static let space2: CGFloat = 8
    static let space3: CGFloat = 12
    static let space4: CGFloat = 16
    static let space5: CGFloat = 24
    static let space6: CGFloat = 32

    // Corner radii
    static let radiusSmall: CGFloat = 12
    static let radiusMedium: CGFloat = 20
    static let radiusLarge: CGFloat = 28

    // Semantic colors (asset catalog, light + dark variants)
    static let background = Color("Background")
    static let surface = Color("Surface")
    static let textPrimary = Color("TextPrimary")
    static let textSecondary = Color("TextSecondary")
    static let accent = Color("AccentColor")
    static let success = Color("Success")
    static let warning = Color("Warning")
    static let danger = Color("Danger")

    /// Minimum tappable size.
    static let minTouch: CGFloat = 44
}

/// Type styles. All sizes scale with Dynamic Type because they use text styles.
enum Typography {
    static let hanziHero = Font.system(.largeTitle, design: .default).weight(.medium)
    static let hanziSubtitle = Font.system(.title, design: .default).weight(.medium)
    static let pinyinSubtitle = Font.system(.title3, design: .default).weight(.regular)
    static let body = Font.system(.body, design: .default)
    static let caption = Font.system(.caption, design: .default)
}
