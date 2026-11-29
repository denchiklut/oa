import SwiftUI

struct SidebarPreviewBackground: ViewModifier {
    let status: Bool
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        if status && colorScheme == .dark {
            let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
            content
                .clipShape(shape)
                .background(.black.opacity(0.42), in: shape)
                .background(.ultraThickMaterial, in: shape)
                .overlay {
                    shape.strokeBorder(.white.opacity(0.17), lineWidth: 1).allowsHitTesting(false)
                }
                .background { ShadowView(shape: shape, color: .black.opacity(0.32), radius: 10, y: 5) }
        } else {
            content.modifier(
                PopoverBackgroundView(cornerRadius: 12, shadowColor: .black.opacity(0.32), shadowRadius: 10, shadowY: 5)
            )
        }
    }
}
