import DevKit
import SwiftUI

/// Arc's `WebContentViewController` readiness, one per page for its life: a page not ready to display is covered by
/// its placeholder until it is, for at most Arc's `placeholderMaxTimeSec` from its making, on screen or not. So a
/// new page never shows the frame its recycled compositor last drew for another. Arc's remote flag for it is on.
@MainActor
@Observable
final class WebContentReadiness {
    private static var pages: [UUID: WebContentReadiness] = [:]
    private static let placeholderMaxTime = Duration.seconds(3)

    private(set) var showsPlaceholder = false
    @ObservationIgnored private var isReady: Bool?
    @ObservationIgnored private var timeout: Task<Void, Never>?

    static func of(_ page: any Page) -> WebContentReadiness? { pages[page.id] }

    static func follow(_ page: any Page) {
        let readiness = pages[page.id] ?? WebContentReadiness()
        pages[page.id] = readiness
        let ready = withObservationTracking {
            page.isReadyToDisplay
        } onChange: { [followed = FollowedPage(page)] in
            Task { @MainActor in
                if let page = followed.page { follow(page) }
            }
        }
        readiness.receive(ready)
    }

    static func pageClosed(_ pageID: UUID) {
        pages.removeValue(forKey: pageID)?.timeout?.cancel()
    }

    private func receive(_ ready: Bool) {
        guard ready != isReady else { return }
        isReady = ready
        timeout?.cancel()
        showsPlaceholder = !ready
        guard !ready else { return }
        timeout = Task { [weak self] in
            try? await Task.sleep(for: Self.placeholderMaxTime)
            if !Task.isCancelled { self?.showsPlaceholder = false }
        }
    }
}

/// Arc's `WebContentPlaceholderView`: its `BackgroundPrimary`, opaque white or black by the window's appearance.
struct WebContentPlaceholderView: View {
    let page: any Page
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if WebContentReadiness.of(page)?.showsPlaceholder == true {
            (colorScheme == .dark ? Color.black : .white).allowsHitTesting(false)
        }
    }
}
