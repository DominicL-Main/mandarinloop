import SwiftUI
import UIKit
import MandarinCore

/// Wraps tokens onto as many lines as needed.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                x = 0
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            x += size.width + spacing
            widest = max(widest, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: proposal.width ?? widest, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// Pinyin with one colour per tone. Diacritics remain, so colour is never the
/// only signal.
struct TonePinyinText: View {
    let pinyin: String
    var font: Font = .title3
    var showColors: Bool = true
    var alignment: TextAlignment = .leading

    var body: some View {
        text
            .font(font)
            .multilineTextAlignment(alignment)
            .foregroundColor(showColors ? nil : Tokens.textPrimary)
            .accessibilityLabel(accessibilityText)
    }

    private var text: Text {
        let parts = pinyin.split(separator: " ", omittingEmptySubsequences: true)
        guard !parts.isEmpty else { return Text("") }
        var result = Text("")
        for (index, part) in parts.enumerated() {
            let syllable = String(part)
            var styled = Text(syllable).font(font)
            if showColors {
                styled = styled.foregroundColor(ToneColors.color(forPinyin: syllable))
            }
            result = result + styled
            if index < parts.count - 1 {
                result = result + Text(" ").font(font)
            }
        }
        return result
    }

    private var accessibilityText: String {
        pinyin.replacingOccurrences(of: "  ", with: " ")
    }
}

struct KnownBadge: View {
    let percent: Double

    private var band: KnownWords.Band { KnownWords.band(for: percent) }
    private var color: Color {
        switch band {
        case .hard: return Tokens.danger
        case .stretch: return Tokens.warning
        case .sweetSpot: return Tokens.success
        case .easy: return Tokens.accent
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text("\(Int((percent * 100).rounded()))% known")
                .font(.caption.weight(.medium))
                .foregroundStyle(Tokens.textPrimary)
            Text(band.title)
                .font(.caption2)
                .foregroundStyle(Tokens.textSecondary)
        }
        .padding(.horizontal, Tokens.space2)
        .padding(.vertical, 5)
        .background(.ultraThinMaterial, in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(Int((percent * 100).rounded())) percent known. \(band.title).")
    }
}

struct ProgressRing: View {
    let progress: Double
    var lineWidth: CGFloat = 9
    var tint: Color = Tokens.accent

    var body: some View {
        ZStack {
            Circle()
                .stroke(tint.opacity(0.15), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .accessibilityElement()
        .accessibilityLabel("Daily goal")
        .accessibilityValue("\(Int((min(max(progress, 0), 1)) * 100)) percent")
    }
}

struct PitchContourView: View {
    let reference: [Double]
    let attempt: [Double]?

    var body: some View {
        Canvas { context, size in
            let gap: CGFloat = 10
            guard size.width > gap * 2, size.height > gap * 2 else { return }
            let all = reference + (attempt ?? [])
            guard let minimum = all.min(), let maximum = all.max() else { return }
            let span = max(1, maximum - minimum)
            func point(_ values: [Double], _ index: Int) -> CGPoint {
                let x = gap + CGFloat(index) / CGFloat(max(1, values.count - 1)) * (size.width - gap * 2)
                let y = size.height - gap - CGFloat((values[index] - minimum) / span) * (size.height - gap * 2)
                return CGPoint(x: x, y: y)
            }

            for divider in 1..<4 {
                let y = gap + CGFloat(divider) / 4 * (size.height - gap * 2)
                var line = Path()
                line.move(to: CGPoint(x: gap, y: y))
                line.addLine(to: CGPoint(x: size.width - gap, y: y))
                context.stroke(line, with: .color(Tokens.textSecondary.opacity(0.12)), lineWidth: 0.5)
            }

            if reference.count > 1 {
                var path = Path()
                path.move(to: point(reference, 0))
                for index in 1..<reference.count { path.addLine(to: point(reference, index)) }
                context.stroke(path, with: .color(Tokens.textSecondary), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }

            if let attempt = attempt, attempt.count > 1 {
                var path = Path()
                path.move(to: point(attempt, 0))
                for index in 1..<attempt.count { path.addLine(to: point(attempt, index)) }
                context.stroke(path, with: .color(Tokens.accent), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            }
        }
        .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusSmall))
        .accessibilityElement()
        .accessibilityLabel("Pitch contours. Grey is the native line, accent is your voice.")
    }
}

struct EmptyStateView: View {
    let title: String
    let message: String
    let systemImage: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: Tokens.space3) {
            Image(systemName: systemImage)
                .font(.system(size: 36))
                .foregroundStyle(Tokens.accent)
                .accessibilityHidden(true)
            Text(title)
                .font(.headline)
                .foregroundStyle(Tokens.textPrimary)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Tokens.textSecondary)
                .multilineTextAlignment(.center)
            if let actionTitle = actionTitle, let action = action {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .tint(Tokens.accent)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(Tokens.space5)
        .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusMedium))
    }
}

struct ErrorBanner: View {
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.space2) {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(Tokens.warning)
                .accessibilityHidden(true)
            Text(message)
                .font(.footnote)
                .foregroundStyle(Tokens.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Tokens.space3)
        .background(Tokens.warning.opacity(0.14), in: RoundedRectangle(cornerRadius: Tokens.radiusSmall))
    }
}

struct SectionCard<Content: View>: View {
    let title: String?
    @ViewBuilder var content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.space3) {
            if let title = title {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Tokens.textPrimary)
            }
            content
        }
        .padding(Tokens.space4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.radiusMedium))
    }
}

enum Haptics {
    static func light() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}

extension View {
    func screenBackground() -> some View {
        background(Tokens.background.ignoresSafeArea())
    }
}
