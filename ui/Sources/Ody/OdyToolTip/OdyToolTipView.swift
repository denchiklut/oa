import SwiftUI

/// Arc's tooltip bubble: a continuous asymmetric capsule pinched toward the pointer, with optional subtitle and
/// keyboard-shortcut keycaps, rendered inside transparent shadow insets for its borderless child window.
struct OdyToolTipView: View {
    static let shadowInsets = NSEdgeInsets(top: 16, left: 28, bottom: 40, right: 28)
    static let maxWidth: CGFloat = 296
    private static let pinchedRadius: CGFloat = 4
    private static let roundedRadius: CGFloat = 14

    let configuration: OdyToolTipConfiguration
    let pinchedCorner: OdyToolTipCorner
    let palette: OdyToolTipPalette

    var body: some View {
        let shape = UnevenRoundedRectangle(cornerRadii: cornerRadii, style: .continuous)
        let symbols = configuration.shortcut?.symbols ?? []
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(configuration.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.title)
                    .multilineTextAlignment(.leading)
                if let subtitle = configuration.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(palette.subtitle)
                        .multilineTextAlignment(.leading)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            if !symbols.isEmpty {
                HStack(spacing: 4) {
                    ForEach(Array(symbols.enumerated()), id: \.offset) { _, symbol in
                        keyCap(symbol)
                    }
                }
            }
        }
        .padding(.leading, 11)
        .padding(.trailing, symbols.isEmpty ? 11 : 6)
        .padding(.vertical, configuration.subtitle == nil ? 5 : 6)
        .frame(minHeight: 28)
        .background {
            shape
                .fill(palette.background)
                .shadow(color: .black.opacity(0.15), radius: 14, y: 8)
                .shadow(color: Color(white: 0.18, opacity: 0.15), radius: 4, y: 2)
            shape.strokeBorder(palette.border, lineWidth: 0.5)
        }
        .padding(.top, Self.shadowInsets.top)
        .padding(.leading, Self.shadowInsets.left)
        .padding(.bottom, Self.shadowInsets.bottom)
        .padding(.trailing, Self.shadowInsets.right)
    }

    private var cornerRadii: RectangleCornerRadii {
        let small = Self.pinchedRadius
        let large = Self.roundedRadius
        return RectangleCornerRadii(
            topLeading: pinchedCorner == .topLeading ? small : large,
            bottomLeading: pinchedCorner == .bottomLeading ? small : large,
            bottomTrailing: pinchedCorner == .bottomTrailing ? small : large,
            topTrailing: pinchedCorner == .topTrailing ? small : large
        )
    }

    private func keyCap(_ symbol: String) -> some View {
        let cap = RoundedRectangle(cornerRadius: 5, style: .continuous)
        return Text(symbol)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(palette.keyForeground)
            .frame(minWidth: 21, minHeight: 17)
            .padding(.horizontal, 2)
            .background {
                cap.fill(palette.keyBorder).offset(y: 1.5)
                cap.fill(palette.keyBackground)
            }
            .overlay(cap.strokeBorder(palette.keyBorder, lineWidth: 1))
            .padding(.bottom, 1.5)
    }
}

private struct OdyToolTipModifier: ViewModifier {
    let configuration: OdyToolTipConfiguration?
    @State private var hovered = false

    func body(content: Content) -> some View {
        content
            .accessibilityHint(configuration?.title ?? "")
            .onHover { hovered = $0 }
            .background {
                if hovered, let configuration, !configuration.title.isEmpty {
                    OdyToolTipAnchor(configuration: configuration).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
    }
}

// AppKit popovers and preview panels can host the same controls in a different window.
private struct OdyToolTipAnchor: NSViewRepresentable {
    let configuration: OdyToolTipConfiguration
    @Environment(\.odyToolTipPalette) private var palette
    @Environment(\.sidebarToolTips) private var inSidebar

    func makeNSView(context: Context) -> Anchor { Anchor() }

    func updateNSView(_ view: Anchor, context: Context) {
        view.configuration = configuration
        view.palette = palette
        view.inSidebar = inSidebar
        view.update()
    }

    final class Anchor: NSView {
        let id = UUID()
        var configuration: OdyToolTipConfiguration?
        var palette: OdyToolTipPalette?
        var inSidebar = false
        private var host: OdyToolTipController?

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if newWindow !== window {
                host?.unregister(id)
                host = nil
            }
            super.viewWillMove(toWindow: newWindow)
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            update()
        }

        func update() {
            guard let window, let configuration else { return }
            let controller = OdyToolTipController.host(for: window)
            host = controller
            controller.register(
                id, configuration: configuration, palette: palette ?? .forWindow(window), inSidebar: inSidebar)
        }
    }
}

extension View {
    func odyToolTip(_ configuration: OdyToolTipConfiguration?) -> some View {
        modifier(OdyToolTipModifier(configuration: configuration))
    }

    func odyToolTip(
        _ title: String, subtitle: String? = nil, shortcut: ARCKeyboardShortcut? = nil,
        delay: TimeInterval = OdyToolTipConfiguration.controlDelay, priority: Int = 0
    ) -> some View {
        odyToolTip(
            OdyToolTipConfiguration(
                title: title, subtitle: subtitle, shortcut: shortcut, delay: delay, priority: priority))
    }
}

extension EnvironmentValues {
    @Entry var odyToolTipPalette: OdyToolTipPalette?
    @Entry var sidebarToolTips = false
}
