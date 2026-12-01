import AppKit
import SwiftUI

enum StatusTextTreatment { case regular, little, peek }

struct StatusText: Equatable {
    let text: String
    let outcome: LinkExplainedOutcome?
}

/// Arc's `StatusTextController`, one per page view: when the pill shows, widens and hides.
@MainActor
@Observable
final class StatusTextController {
    enum Style { case compact, expanded }
    enum PinPosition { case leading, trailing }

    /// The last text, kept while the pill fades out.
    private(set) var content: StatusText?
    private(set) var isVisible = false
    private(set) var style = Style.compact
    private(set) var pinPosition = PinPosition.leading
    /// The page's view, whose lower corners the pill sits in.
    @ObservationIgnored weak var container: NSView?
    @ObservationIgnored var pillWidth = 0.0
    @ObservationIgnored private var mouseMonitor: Any?
    @ObservationIgnored var treatment = StatusTextTreatment.regular
    @ObservationIgnored var modifierFlags: NSEvent.ModifierFlags = [] {
        didSet { if modifierFlags != oldValue { update() } }
    }
    @ObservationIgnored private var latest: String?
    @ObservationIgnored private var text: String?
    @ObservationIgnored private var statusText: StatusText?
    @ObservationIgnored private var throttle: Task<Void, Never>?
    @ObservationIgnored private var visibility: Task<Void, Never>?
    @ObservationIgnored private var expansion: Task<Void, Never>?
    @ObservationIgnored private var animationID: UUID?

    // As Arc's feed: the first change passes at once, later ones at most every 0.2 s, the latest winning.
    func receive(_ text: String?) {
        latest = text
        guard throttle == nil else { return }
        self.text = text
        // A modifier released while another app was active sent no event.
        modifierFlags = NSEvent.modifierFlags
        update()
        throttle = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(200))
            guard let self, !Task.isCancelled else { return }
            throttle = nil
            if latest != self.text { receive(latest) }
        }
    }

    func reset() {
        for task in [throttle, visibility, expansion] { task?.cancel() }
        (throttle, visibility, expansion) = (nil, nil, nil)
        (latest, text, statusText, animationID) = (nil, nil, nil, nil)
        (content, isVisible, style) = (nil, false, .compact)
        didHide()
    }

    private func update() {
        let statusText = text.flatMap { $0.isEmpty ? nil : StatusText(text: $0, outcome: outcome(of: $0)) }
        if let statusText { content = statusText }
        guard statusText != self.statusText else { return }
        self.statusText = statusText
        // As Arc: shown or hidden 0.5 s after the last change, so a pointer crossing links shows nothing.
        visibility?.cancel()
        visibility = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.5))
            if !Task.isCancelled { self?.show(statusText != nil) }
        }
        expansion?.cancel()
        guard let statusText else { return }
        // As Arc: an address widens 1.5 s after it came, words at once; wide stays wide until the pill has hidden.
        expansion = Task { [weak self] in
            try? await Task.sleep(for: .seconds(statusText.outcome == nil ? 1.5 : 0))
            if !Task.isCancelled { self?.style = .expanded }
        }
    }

    private func show(_ visible: Bool) {
        let id = UUID()
        animationID = id
        if visible { willShow() }
        // AppKit's default animation, which Arc's fade leaves as it is.
        withAnimation(.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.25)) {
            isVisible = visible
        } completion: { [weak self] in
            guard let self, animationID == id, !visible else { return }
            style = .compact
            didHide()
        }
    }

    // Arc's `status-pill-mouse-avoidance-enabled`, off in its binary and on from its flag service.
    private func willShow() {
        didHide()
        mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { [weak self] event in
            if let self, let container, event.window === container.window { avoidPointer(at: event.locationInWindow) }
            return event
        }
        if let point = container?.window?.mouseLocationOutsideOfEventStream { avoidPointer(at: point) }
    }

    private func didHide() {
        if let mouseMonitor { NSEvent.removeMonitor(mouseMonitor) }
        mouseMonitor = nil
    }

    // As Arc's rule: each zone is the pill's place at that side grown by 10 pt, and a pointer in both, under a wide
    // pill, moves nothing.
    private func avoidPointer(at windowPoint: CGPoint) {
        guard let container else { return }
        let point = container.convert(windowPoint, from: nil)
        let bounds = container.bounds
        let zone = CGSize(width: pillWidth + 20, height: 44)
        let y = container.isFlipped ? bounds.maxY - zone.height : bounds.minY
        let leading = CGRect(origin: CGPoint(x: bounds.minX, y: y), size: zone).contains(point)
        let trailing = CGRect(origin: CGPoint(x: bounds.maxX - zone.width, y: y), size: zone).contains(point)
        if leading && trailing { return }
        pinPosition = leading ? .trailing : .leading
    }

    // As Arc: the engine's text read back as an address, elided or not.
    private func outcome(of text: String) -> LinkExplainedOutcome? {
        guard let url = URL(string: text) else { return nil }
        let flags = modifierFlags
        let isLittleEnabled = LittleBrowserPreferences.opensOnOptionCommandClick
        return switch treatment {
        case .regular:
            LinkExplainedOutcome.makeOnClick(
                url, flags, isLittleEnabled: isLittleEnabled,
                isPeekEnabled: !UserDefaults.standard.bool(forKey: "disableShiftClickToOpenLinksInModal"))
        case .little: LinkExplainedOutcome.makeOnClickInLittle(url, flags)
        case .peek: LinkExplainedOutcome.makeOnClickInPeek(url, flags, isLittleEnabled: isLittleEnabled)
        }
    }
}
