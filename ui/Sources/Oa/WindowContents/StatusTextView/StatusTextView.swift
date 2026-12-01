import SwiftUI

struct StatusTextView: View {
    let controller: StatusTextController
    @Environment(\.windowTheme) private var theme
    @Environment(\.windowColorScheme) private var scheme

    var body: some View {
        if let content = controller.content {
            HStack(spacing: 6) {
                if let symbol = symbol(of: content) {
                    Image(systemName: symbol).font(.system(size: 10, weight: .heavy)).foregroundStyle(secondary)
                }
                Text(attributed(content))
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(content.outcome == nil && controller.style == .expanded ? .tail : .middle)
            }
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background {
                Capsule().fill(theme.semanticColorPalette[scheme].background.color)
                    .shadow(color: .black.opacity(0.12), radius: 5)
            }
            .overlay { Capsule().strokeBorder(scheme == .dark ? .white.opacity(0.2) : .black.opacity(0.1)) }
            .onGeometryChange(for: CGFloat.self) {
                $0.size.width
            } action: {
                controller.pillWidth = $0
            }
            .frame(maxWidth: controller.style == .compact ? 400 : nil, alignment: alignment)
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
            .opacity(controller.isVisible ? 1 : 0)
            .allowsHitTesting(false)
        }
    }

    private var alignment: Alignment { controller.pinPosition == .leading ? .bottomLeading : .bottomTrailing }

    private var secondary: Color { scheme == .dark ? .white.opacity(0.7) : .black.opacity(0.7) }

    // Arc's `BaseTertiary` as its catalog has it, brighter than the words in a dark window and fainter in a light one.
    private var tertiary: Color { scheme == .dark ? .white : .black.opacity(0.3) }

    private static let schemes = ["mailto:", "http://", "https://"]

    private func symbol(of content: StatusText) -> String? {
        let address = content.outcome?.url.absoluteString ?? content.text
        return address.hasPrefix("mailto:") ? "envelope.fill" : address.hasPrefix("http://") ? "lock.slash.fill" : nil
    }

    private func attributed(_ content: StatusText) -> AttributedString {
        guard let outcome = content.outcome else {
            var address = Substring(content.text)
            if let scheme = Self.schemes.first(where: address.hasPrefix) { address = address.dropFirst(scheme.count) }
            if address.hasSuffix("/") { address = address.dropLast() }
            var plain = AttributedString(address)
            plain.foregroundColor = secondary
            return plain
        }
        var phrase = AttributedString(outcome.displayValue)
        phrase.foregroundColor = secondary
        if let range = phrase.range(of: outcome.url.absoluteString) { phrase[range].foregroundColor = tertiary }
        return phrase
    }
}
