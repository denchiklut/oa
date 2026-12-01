import AppKit
import SwiftUI

/// Arc's video picture-in-picture window as read from its binary (arc-picture-in-picture-static.md §8): a
/// non-activating resizable panel with no title bar, floating on every Space and beside full-screen windows, with 6 pt
/// corners, at least 224×126, 320 pt wide at first, the video's aspect ratio kept, and dragged from its content. It
/// opens at the frame it last closed with. Arc's place for it with nothing saved is unknown; the main screen's top
/// right is Oa's own, at the 10 pt Arc keeps between the window and the screen's edges.
@MainActor
final class PictureInPictureWindow {
    private static let positionKey = "LastPiPPosition"
    private static let initialWidth: CGFloat = 320
    private static let minimumSize = NSSize(width: 224, height: 126)
    private static let screenMargin: CGFloat = 10

    /// Arc's `WindowPosition` in the JSON its Codable writes. Oa saves `absolute`; Arc's corner cases wait for
    /// snapping.
    private enum WindowPosition: Codable {
        case absolute(CGRect)
    }

    var videoSize = CGSize(width: 16, height: 9) {
        didSet { if videoSize != oldValue, panel.isVisible { fit(panel.frame) } }
    }

    private let panel: NSPanel
    private let content: PictureInPictureContentView
    private var videoView: NSView?

    init(
        sourceWindow: @escaping () -> NSWindow?, onBackToTab: @escaping () -> Void,
        onMinimize: @escaping () -> Void, onClose: @escaping () -> Void
    ) {
        panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: Self.minimumSize), styleMask: [.nonactivatingPanel, .resizable],
            backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.managed, .fullScreenAuxiliary, .canJoinAllSpaces]
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        // Oa's own by the author's choice: the video stays up while Oa is hidden, where Arc's goes with the app.
        panel.canHide = false
        panel.acceptsMouseMovedEvents = true
        content = PictureInPictureContentView(
            sourceWindow: sourceWindow, onBackToTab: onBackToTab, onMinimize: onMinimize, onClose: onClose)
        panel.contentView = content
    }

    func show(_ view: NSView, videoSize: CGSize?, player: ObservablePlayer, closeEnabled: Bool) {
        content.show(player, closeEnabled: closeEnabled)
        if videoView !== view {
            videoView?.removeFromSuperview()
            videoView = view
            content.host(view)
        }
        if let videoSize, videoSize.width > 0, videoSize.height > 0 { self.videoSize = videoSize }
        guard !panel.isVisible else { return }
        fit(savedFrame ?? .zero)
        panel.orderFrontRegardless()
    }

    func dismiss() {
        guard panel.isVisible else { return }
        if let data = try? JSONEncoder().encode(WindowPosition.absolute(panel.frame)) {
            UserDefaults.standard.set(String(decoding: data, as: UTF8.self), forKey: Self.positionKey)
        }
        content.dismiss()
        panel.orderOut(nil)
        videoView?.removeFromSuperview()
        videoView = nil
    }

    private var savedFrame: NSRect? {
        guard let json = UserDefaults.standard.string(forKey: Self.positionKey),
            case .absolute(let frame)? = try? JSONDecoder().decode(WindowPosition.self, from: Data(json.utf8)),
            NSScreen.screens.contains(where: { $0.visibleFrame.intersects(frame) })
        else { return nil }
        return frame
    }

    /// Keeps `frame`'s width and top left corner and takes the height from the video.
    private func fit(_ frame: NSRect) {
        let ratio = videoSize.height / videoSize.width
        let minimumWidth = max(Self.minimumSize.width, Self.minimumSize.height / ratio)
        panel.contentAspectRatio = videoSize
        panel.contentMinSize = NSSize(width: minimumWidth, height: minimumWidth * ratio)
        let width = max(frame.width > 0 ? frame.width : Self.initialWidth, minimumWidth)
        var fitted = NSRect(x: frame.minX, y: frame.maxY - width * ratio, width: width, height: width * ratio)
        if frame.isEmpty, let screen = NSScreen.main?.visibleFrame {
            fitted.origin = NSPoint(
                x: screen.maxX - Self.screenMargin - fitted.width, y: screen.maxY - Self.screenMargin - fitted.height)
        }
        panel.setFrame(fitted, display: true)
    }
}

/// The video under Arc's controls as measured live (arc-picture-in-picture-live-controls.md §3–§4,
/// arc-picture-in-picture-controls-live.md): Back to Tab top left, Minimize and Close top right, 28 pt tall and
/// 16 pt in, 12 pt under 280 pt of width, where Minimize and Close lose their labels; from 400 pt Back to Tab has
/// one. With the playback controls they show over a video dimmed by a third while the pointer is over the window and
/// moved 3 pt or more in the last 3 s. The button under the pointer brightens, and Back to Tab's arrow grows. A
/// double click goes back to the tab. By the author's choice the site's name Arc 1.175 draws at the top isn't here,
/// nor the keys Arc's window takes.
private final class PictureInPictureContentView: NSView {
    private let backToTab = PictureInPictureContentView.button(
        symbol: "arrow.up.left", label: "Back to Tab")
    private let minimize = PictureInPictureContentView.button(symbol: "minus", label: "Minimize")
    private let close = PictureInPictureContentView.button(symbol: "xmark", label: "Close")
    private let arrow: GrowingGlyphView
    private var hoveredButton: NSButton? {
        didSet {
            guard hoveredButton !== oldValue else { return }
            for button in [backToTab, minimize, close] {
                guard let layer = button.layer else { continue }
                let fill = NSColor.white.withAlphaComponent(button === hoveredButton ? 0.3 : 0.2).cgColor
                let animation = CABasicAnimation(keyPath: "backgroundColor")
                animation.fromValue = layer.presentation()?.backgroundColor ?? layer.backgroundColor
                animation.duration = 0.15
                layer.backgroundColor = fill
                layer.add(animation, forKey: "fill")
            }
            arrow.isGrown = hoveredButton === backToTab
        }
    }
    private let sourceWindow: () -> NSWindow?
    private var toolTipController: OaToolTipController?
    private let toolTipIDs = [UUID(), UUID()]
    private let scrim = NSView()
    private var playback: PlaybackHostingView?
    private var player: ObservablePlayer?
    private var closeEnabled = true
    private var isHovered = false
    private var showsControls = false
    private let onBackToTab: () -> Void
    private let onMinimize: () -> Void
    private let onClose: () -> Void
    private var hidesControls: Task<Void, Never>?

    init(
        sourceWindow: @escaping () -> NSWindow?, onBackToTab: @escaping () -> Void,
        onMinimize: @escaping () -> Void, onClose: @escaping () -> Void
    ) {
        self.sourceWindow = sourceWindow
        self.onBackToTab = onBackToTab
        self.onMinimize = onMinimize
        self.onClose = onClose
        // The button keeps the arrow's place and the view above it draws it, so it can grow.
        let image = backToTab.image ?? NSImage()
        arrow = GrowingGlyphView(image: image)
        backToTab.image = NSImage(size: image.size)
        backToTab.addSubview(arrow)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor.black.cgColor
        backToTab.setAccessibilityHelp("Back to Tab")
        backToTab.target = self
        backToTab.action = #selector(pressBackToTab)
        minimize.setAccessibilityHelp("Minimize")
        minimize.target = self
        minimize.action = #selector(pressMinimize)
        close.target = self
        close.action = #selector(pressClose)
        scrim.wantsLayer = true
        scrim.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.33).cgColor
        for control in [scrim, backToTab, minimize, close] {
            control.isHidden = true
            control.alphaValue = 0
            addSubview(control)
        }
        // Enter and exit during a drag too: Arc's controls go when a scrubber drag leaves the window.
        addTrackingArea(
            NSTrackingArea(
                rect: .zero,
                options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect, .enabledDuringMouseDrag],
                owner: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func host(_ view: NSView) {
        view.frame = bounds
        view.autoresizingMask = [.width, .height]
        addSubview(view, positioned: .below, relativeTo: scrim)
    }

    /// The site's attributes hold for the window's life, as Arc's.
    func show(_ player: ObservablePlayer, closeEnabled: Bool) {
        guard player !== self.player else { return }
        dismiss()
        self.player = player
        self.closeEnabled = closeEnabled
        let playback = PlaybackHostingView(
            rootView: PlaybackControls(player: player) { [weak self] in self?.revealControls() })
        playback.sizingOptions = []
        playback.frame = bounds
        playback.autoresizingMask = [.width, .height]
        playback.isHidden = true
        playback.alphaValue = 0
        addSubview(playback, positioned: .above, relativeTo: scrim)
        self.playback = playback
        needsLayout = true
        observeScrubbing(of: player)
    }

    func dismiss() {
        dismissToolTip()
        hidesControls?.cancel()
        showsControls = false
        player?.invalidate()
        player = nil
        playback?.removeFromSuperview()
        playback = nil
        updateControls(animated: false)
    }

    /// The corner buttons leave while the scrubber is dragged, as Arc's.
    private func observeScrubbing(of player: ObservablePlayer) {
        withObservationTracking {
            _ = player.scrubSpeed
        } onChange: { [weak self, weak player] in
            Task { @MainActor in
                guard let self, let player, player === self.player else { return }
                self.updateControls(animated: true)
                self.observeScrubbing(of: player)
            }
        }
    }

    override func layout() {
        super.layout()
        scrim.frame = bounds
        let inset: CGFloat = bounds.width < 280 ? 12 : 16
        backToTab.title = bounds.width < 400 ? "" : "Back to Tab"
        minimize.title = bounds.width < 280 ? "" : "Minimize"
        close.title = bounds.width < 280 ? "" : "Close"
        for button in [backToTab, minimize, close] {
            button.imagePosition = button.title.isEmpty ? .imageOnly : .imageLeading
        }
        let backWidth: CGFloat = bounds.width < 400 ? 28 : 109
        let minimizeWidth: CGFloat = bounds.width < 280 ? 29 : 91
        let closeWidth: CGFloat = bounds.width < 280 ? 29 : 72
        let y = bounds.maxY - inset - 28
        backToTab.frame = NSRect(x: inset, y: y, width: backWidth, height: 28)
        close.frame = NSRect(x: bounds.maxX - inset - closeWidth, y: y, width: closeWidth, height: 28)
        let minimizeMaxX = closeEnabled ? close.frame.minX - 8 : bounds.maxX - inset
        minimize.frame = NSRect(x: minimizeMaxX - minimizeWidth, y: y, width: minimizeWidth, height: 28)
        arrow.frame = backToTab.cell?.imageRect(forBounds: backToTab.bounds) ?? .zero
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let hit = super.hitTest(point) else { return nil }
        if hit is NSButton { return hit }
        if let playback, hit.isDescendant(of: playback) { return hit }
        return self
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { onBackToTab() } else { window?.performDrag(with: event) }
    }
    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        revealControls()
        updateHover(event)
    }
    override func mouseExited(with event: NSEvent) {
        isHovered = false
        hidesControls?.cancel()
        hideControls()
    }
    override func mouseMoved(with event: NSEvent) {
        isHovered = true
        if hypot(event.deltaX, event.deltaY) >= 3 { revealControls() }
        updateHover(event)
    }

    private func updateHover(_ event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        hoveredButton = [backToTab, minimize, close].first { !$0.isHidden && $0.frame.contains(point) }
        let buttons = [(backToTab, "Back to Tab"), (minimize, "Minimize")]
        guard let window, let index = buttons.firstIndex(where: { $0.0 === hoveredButton })
        else { return dismissToolTip() }
        let host = OaToolTipController.host(for: window)
        toolTipController = host
        host.unregister(toolTipIDs[1 - index])
        host.register(
            toolTipIDs[index], configuration: .init(title: buttons[index].1),
            palette: .forWindow(sourceWindow() ?? window))
    }

    func dismissToolTip() {
        toolTipIDs.forEach { toolTipController?.unregister($0) }
        toolTipController = nil
    }

    private func revealControls() {
        guard isHovered else { return }
        hidesControls?.cancel()
        showsControls = true
        updateControls(animated: true)
        hidesControls = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { self?.hideControls() }
        }
    }

    private func hideControls() {
        dismissToolTip()
        hoveredButton = nil
        showsControls = false
        updateControls(animated: true)
    }

    private func updateControls(animated: Bool) {
        let isScrubbing = player?.scrubSpeed != nil
        var alphas: [(NSView, CGFloat)] = [(scrim, showsControls ? 1 : 0)]
        if let playback { alphas.append((playback, showsControls ? 1 : 0)) }
        for button in [backToTab, minimize, close] {
            alphas.append((button, showsControls && !isScrubbing && (closeEnabled || button !== close) ? 1 : 0))
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = animated ? 0.3 : 0
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.25, 0.1, 0.25, 1)
            for (view, alpha) in alphas {
                if alpha > 0 { view.isHidden = false }
                view.animator().alphaValue = alpha
            }
        } completionHandler: {
            MainActor.assumeIsolated { alphas.forEach { $0.0.isHidden = $0.0.alphaValue == 0 } }
        }
    }

    @objc private func pressBackToTab() { onBackToTab() }
    @objc private func pressMinimize() { onMinimize() }
    @objc private func pressClose() { onClose() }

    /// Arc's buttons carry no accessibility labels; Oa's do.
    private static func button(symbol: String, label: String) -> NSButton {
        let configuration = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        let button = NSButton(title: "", image: image ?? NSImage(), target: nil, action: nil)
        button.isBordered = false
        button.imagePosition = .imageLeading
        button.imageHugsTitle = true
        button.font = .systemFont(ofSize: 13, weight: .semibold)
        button.contentTintColor = .white
        button.setAccessibilityLabel(label)
        button.wantsLayer = true
        button.layer?.cornerRadius = 8
        button.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.2).cgColor
        return button
    }
}

private final class PlaybackHostingView: NSHostingView<PlaybackControls> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Back to Tab's arrow as measured on a 120 fps recording of Arc 1.175.0: under the pointer it grows to 1.4 times
/// toward the corner it points at, about a point near its tail, and settles within 0.15 s. The spring is the one
/// Arc's other picture-in-picture buttons use.
private final class GrowingGlyphView: NSView {
    private let glyph = CALayer()
    private let image: NSImage

    var isGrown = false {
        didSet {
            guard isGrown != oldValue else { return }
            let scale: CGFloat = isGrown ? 1.4 : 1
            let spring = CASpringAnimation(keyPath: "transform.scale")
            spring.stiffness = pow(2 * .pi / 0.25, 2)
            spring.damping = 4 * .pi * 0.7 / 0.25
            spring.fromValue = glyph.presentation()?.value(forKeyPath: "transform.scale")
            spring.toValue = scale
            spring.duration = spring.settlingDuration
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            glyph.setValue(scale, forKeyPath: "transform.scale")
            CATransaction.commit()
            glyph.add(spring, forKey: "grow")
        }
    }

    init(image: NSImage) {
        self.image = NSImage(size: image.size, flipped: false) { rect in
            image.draw(in: rect)
            NSColor.white.set()
            rect.fill(using: .sourceIn)
            return true
        }
        super.init(frame: .zero)
        wantsLayer = true
        glyph.anchorPoint = CGPoint(x: 0.85, y: 0.15)
        layer?.addSublayer(glyph)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glyph.bounds = bounds
        glyph.position = CGPoint(x: bounds.width * 0.85, y: bounds.height * 0.15)
        glyph.contents = image.layerContents(forContentsScale: window?.backingScaleFactor ?? 2)
        CATransaction.commit()
    }
}
