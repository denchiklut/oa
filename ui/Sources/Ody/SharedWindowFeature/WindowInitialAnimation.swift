import AppKit

/// Arc's `WindowInitialAnimation`, a window's entrance. Arc's other case, `slideFromAboveScreen`, follows an update's
/// relaunch, which Ody hasn't.
enum WindowInitialAnimation {
    case shimmer
}

extension NSWindow {
    /// As Arc's: a white border and a band of light climb the window once, on two views over its content that go
    /// when the border is through.
    func shimmer() {
        guard let contentView else { return }
        let bounds = NSRect(origin: .zero, size: frame.size)

        let border = NSView(frame: bounds)
        border.wantsLayer = true
        border.layer?.borderColor = .white
        border.layer?.borderWidth = 2
        border.layer?.cornerRadius = 10
        border.layer?.cornerCurve = .continuous
        let reveal = CAGradientLayer()
        reveal.frame = bounds
        reveal.colors = [CGColor.clear, CGColor.black, CGColor.clear]
        border.layer?.mask = reveal
        reveal.add(Self.climb(bounds.height, duration: 0.65), forKey: nil)

        let glare = NSView(frame: bounds)
        glare.wantsLayer = true
        let band = CAGradientLayer()
        band.frame = bounds
        band.colors = [0, 0.4, 0].map { NSColor.white.withAlphaComponent($0).cgColor }
        glare.layer?.addSublayer(band)
        band.add(Self.climb(bounds.height, duration: 0.45), forKey: nil)

        contentView.addSubview(border)
        contentView.addSubview(glare)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
            border.removeFromSuperview()
            glare.removeFromSuperview()
        }
    }

    private static func climb(_ height: CGFloat, duration: CFTimeInterval) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: "position.y")
        animation.duration = duration
        animation.fromValue = -height
        animation.toValue = 1.5 * height
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        animation.fillMode = .forwards
        animation.isRemovedOnCompletion = false
        return animation
    }
}
