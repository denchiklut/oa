import SwiftUI

struct StatusTextView: View {
    let controller: StatusTextController
    @Environment(\.windowTheme) private var theme
    @Environment(\.windowColorScheme) private var scheme

    var body: some View {
        if let content = controller.content {
            Text(attributed(content))
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
                .truncationMode(content.outcome == nil && controller.style == .expanded ? .tail : .middle)
                .padding(.horizontal, 9)
                .frame(height: 24)
                .background(theme.semanticColorPalette[scheme].background.color, in: Capsule())
                .overlay { Capsule().strokeBorder(ink.opacity(0.2)) }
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

    private var ink: Color { scheme == .dark ? .white : .black }

    private func attributed(_ content: StatusText) -> AttributedString {
        guard let outcome = content.outcome else {
            var address = Substring(content.text)
            if let scheme = ["mailto:", "http://", "https://"].first(where: address.hasPrefix) {
                address = address.dropFirst(scheme.count)
            }
            if address.hasSuffix("/") { address = address.dropLast() }
            var plain = AttributedString(address)
            plain.foregroundColor = ink
            return plain
        }
        var phrase = AttributedString(outcome.displayValue)
        phrase.foregroundColor = ink.opacity(0.7)
        if let range = phrase.range(of: outcome.url.absoluteString) { phrase[range].foregroundColor = ink }
        return phrase
    }
}
