import AppKit
import SwiftUI

/// Arc's `MusicalIcon` as its binary builds it and as measured live (arc-mini-player-extras-static.md §B,
/// arc-mini-player-extras-live.md §B): notes that rise from behind an icon while its music plays, from an emitter
/// 28 pt larger than the icon on every side. With Reduce Motion the icon stands alone. The two note sprites are
/// Ody's own drawings at the size of Arc's.
struct MusicalIcon<Content: View>: View {
    let animating: Bool
    @ViewBuilder let content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.windowColorScheme) private var scheme

    var body: some View {
        content.background {
            if animating, !reduceMotion {
                ParticlesView(color: scheme == .dark ? NSColor(white: 1, alpha: 0.8) : NSColor(white: 0, alpha: 0.6))
                    .padding(-28)
                    .id(scheme)
                    .allowsHitTesting(false)
            }
        }
    }
}

private struct ParticlesView: NSViewRepresentable {
    let color: NSColor

    func makeNSView(context: Context) -> ParticleNSView { ParticleNSView(color: color) }
    func updateNSView(_ view: ParticleNSView, context: Context) {}
}

/// A new emitter shows its notes already under way, which is how Arc's come back after a pause.
private final class ParticleNSView: NSView {
    private let emitter = CAEmitterLayer()

    init(color: NSColor) {
        super.init(frame: .zero)
        emitter.emitterShape = .circle
        emitter.emitterSize = CGSize(width: 6, height: 6)
        emitter.emitterCells = [("♪", 1.4), ("♫", 1.0)].map { note, birthRate in
            let cell = CAEmitterCell()
            cell.contents = Self.sprite(note, color: color)
            cell.birthRate = Float(birthRate)
            cell.lifetime = 2
            cell.scale = 0
            cell.scaleRange = 0.2
            cell.scaleSpeed = 1
            cell.color = color.cgColor
            cell.alphaRange = 0.15
            cell.alphaSpeed = -0.5
            cell.emissionLongitude = .pi / 2
            cell.emissionRange = .pi / 3
            cell.velocity = 20
            cell.velocityRange = 5
            return cell
        }
        layer = emitter
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        emitter.emitterPosition = CGPoint(x: bounds.midX, y: bounds.midY)
    }

    /// 12 pixels square whatever the screen, drawn a pixel a point, as Arc's sprites are.
    private static func sprite(_ note: String, color: NSColor) -> CGImage? {
        guard
            let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: 12, pixelsHigh: 12, bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
            let context = NSGraphicsContext(bitmapImageRep: bitmap)
        else { return nil }
        let text = NSAttributedString(
            string: note, attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .bold), .foregroundColor: color])
        let bounds = text.boundingRect(with: NSSize(width: 12, height: 12), options: [.usesLineFragmentOrigin])
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        text.draw(at: NSPoint(x: 6 - bounds.midX, y: 6 - bounds.midY))
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.cgImage
    }
}
