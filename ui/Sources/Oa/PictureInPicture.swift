import AppKit
import DevKit

/// Arc's video picture-in-picture, one for the app as the engine shows one video at a time: the rule that asks for it
/// when a window stops presenting a playing page and ends it when one presents the page again
/// (arc-picture-in-picture-static.md §5), and the window the engine's video view goes in. As Arc's
/// `MediaControlsDataStore`, it also keeps the pages with a mini player (arc-mini-player.md).
@MainActor
@Observable
final class PictureInPicture {
    /// Arc's `PIPSessionState`. Oa reaches the pending, active, hidden, user-requested and failed ones so far.
    enum SessionState {
        case pendingActive, active, pendingHidden, hidden, pendingRemoved, removed
        case userRequestedClose, userRequestedMinimize, userClosed, closeFailed, requestFailed

        var isActive: Bool { self == .pendingActive || self == .active }
        var canShowMediaControls: Bool { self == .hidden || self == .requestFailed }
    }

    /// Arc's `MediaControlsType`.
    enum MediaControlsType {
        case audioVideo, recording
    }

    /// A page's mini player. Its kind is the one it came up with, as Arc's.
    struct MediaControl {
        let page: any Page
        let type: MediaControlsType
    }

    private struct Session {
        var state: SessionState
        var controller: PictureInPictureController?
        var videoSize: CGSize?
        var playbackState: PictureInPicturePlaybackState?
        var showsPlaybackControls = false
    }

    private static let maxActiveMediaControls = 5

    @ObservationIgnored private let store: SidebarStore
    @ObservationIgnored private let configuration = PictureInPictureConfiguration()
    private var sessions: [UUID: Session] = [:]
    private var activeMediaControls: [MediaControl] = []
    @ObservationIgnored private var shownPageID: UUID?
    @ObservationIgnored private var player: ObservablePlayer?
    @ObservationIgnored private var changedPages: [UUID: any Page] = [:]
    @ObservationIgnored private var unpresentedPageIDs: Set<UUID> = []
    @ObservationIgnored private lazy var window = PictureInPictureWindow(
        sourceWindow: { [weak self] in
            guard let self, let shownPageID else { return nil }
            return store.windows.first { $0.page(id: shownPageID) != nil }?.window
        },
        onBackToTab: { [weak self] in self?.backToTab() }, onMinimize: { [weak self] in self?.minimize() },
        onClose: { [weak self] in self?.close() })

    init(store: SidebarStore) {
        self.store = store
        let center = NotificationCenter.default
        for name in [NSApplication.didHideNotification, NSApplication.didUnhideNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.store.windows.forEach { self?.visibilityChanged(of: $0) } }
            }
        }
        for name in [NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] notification in
                let window = notification.object as? NSWindow
                MainActor.assumeIsolated {
                    self?.store.windows.first { $0.window === window }.map { self?.visibilityChanged(of: $0) }
                }
            }
        }
    }

    private func visibilityChanged(of window: WindowModel) {
        window.page.map(presentationChanged)
    }

    /// Oa's own by the author's choice: a window that is minimized, or whose app is hidden, presents nothing, so its
    /// playing page goes to picture-in-picture. Arc's rule answers nothing while its app is hidden and has no hook for
    /// a minimized window (arc-picture-in-picture-hide-static.md §1–§2).
    private func isOnScreen(_ window: WindowModel) -> Bool {
        !NSApp.isHidden && window.window?.isMiniaturized != true
    }

    /// A window presents `page` or stopped presenting it. Answered once the change has settled: a page moving between
    /// windows is presented by neither for a moment.
    func presentationChanged(of page: any Page) {
        let isScheduled = !changedPages.isEmpty
        changedPages[page.id] = page
        guard !isScheduled else { return }
        Task {
            let pages = changedPages.values
            changedPages = [:]
            pages.forEach(update)
        }
    }

    func handle(_ event: PictureInPictureEvent, for pageID: UUID) {
        switch event {
        case .created(let controller):
            sessions[pageID, default: Session(state: .pendingActive)].controller = controller
        case .resolutionChanged(let size):
            sessions[pageID]?.videoSize = size
            if shownPageID == pageID { window.videoSize = size }
        case .show:
            guard let session = sessions[pageID], let controller = session.controller else { return }
            // The page was shown again while the engine was still entering, when there was nothing to exit.
            if session.state == .pendingHidden, let page = page(pageID) {
                return exit(page, pausing: false, to: .pendingHidden)
            }
            guard let page = page(pageID) else { return }
            sessions[pageID]?.state = .active
            let attributes = page.url.map(configuration.customAttributes) ?? []
            let player =
                (shownPageID == pageID ? player : nil)
                ?? ObservablePlayer(
                    session: page.mediaSession, playbackState: session.playbackState,
                    showPlaybackControls: session.showsPlaybackControls, attributes: attributes)
            self.player = player
            shownPageID = pageID
            window.show(
                controller.view, videoSize: session.videoSize, player: player,
                closeEnabled: !attributes.contains(.disableCloseButton))
        case .hide:
            let closedByUser = sessions[pageID]?.state == .userRequestedClose
            sessions[pageID]?.state = closedByUser ? .userClosed : .hidden
            dismiss(pageID)
        case .close:
            sessions[pageID]?.state = .removed
            dismiss(pageID)
        case .destroyed:
            sessions[pageID] = nil
            dismiss(pageID)
        case .playbackStateChanged(let state):
            sessions[pageID]?.playbackState = state
            if shownPageID == pageID { player?.playbackStateChanged(state) }
        case .playPauseVisibilityChanged(let visible):
            sessions[pageID]?.showsPlaybackControls = visible
            if shownPageID == pageID { player?.showPlaybackControls = visible }
        }
    }

    /// As Arc's visibility update: its `pictureInPictureEffect`, the rule's answer against what the page has, then
    /// its `mediaControlsEffect`.
    private func update(_ page: any Page) {
        guard let holder = store.windows.first(where: { $0.page(id: page.id) != nil }) else { return }
        let isPresented = store.windows.contains { $0.page?.id == page.id && isOnScreen($0) }
        // As Arc's updates, which name a page only as it stops or starts being shown: one left out of sight, as by
        // Minimize under a minimized window, isn't asked again while Oa hides around it.
        guard isPresented == unpresentedPageIDs.contains(page.id) else { return }
        if isPresented { unpresentedPageIDs.remove(page.id) } else { unpresentedPageIDs.insert(page.id) }
        if canAutoManage(page, in: holder) {
            let isActive = sessions[page.id]?.state.isActive ?? false
            let shows = shouldShow(page, isPresented: isPresented, isActive: isActive)
            if shows, !isActive {
                requestPictureInPicture(for: page)
            } else if !shows, isActive {
                exit(page, pausing: false, to: .pendingHidden)
            }
        }
        let index = activeMediaControls.firstIndex { $0.page.id == page.id }
        if let type = mediaControlsType(for: page, isPresented: isPresented) {
            guard index == nil else { return }
            activeMediaControls.append(MediaControl(page: page, type: type))
            activeMediaControls.removeFirst(max(0, activeMediaControls.count - Self.maxActiveMediaControls))
        } else if let index {
            activeMediaControls.remove(at: index)
        }
    }

    private func requestPictureInPicture(for page: any Page) {
        let requested = page.mediaSession.requestPictureInPicture()
        sessions[page.id, default: Session(state: .pendingActive)].state = requested ? .pendingActive : .requestFailed
    }

    /// Arc's decision in `mediaControlsEffect`, in its order: a page that records is asked first, whatever it plays.
    private func mediaControlsType(for page: any Page, isPresented: Bool) -> MediaControlsType? {
        if page.isRecording {
            return MediaControlsFlags.mediaTrayForRecordingTabsEnabled && !isPresented ? .recording : nil
        }
        guard let state = page.mediaSession.state, state.status == .active, !isPresented, !page.isMuted
        else { return nil }
        return state.contentType == .audioOnly || state.contentType == .audioVideo ? .audioVideo : nil
    }

    /// As Arc's `visibleMediaControls`, a page with picture-in-picture under way, or closed by the user, has none;
    /// and as its windows take them, an incognito window shows its kind's and the others the rest.
    func visibleMediaControls(in window: WindowModel) -> [MediaControl] {
        activeMediaControls.filter { control in
            let holder = store.windows.first { $0.page(id: control.page.id) != nil }
            return (holder?.sidebarContext == .incognito) == (window.sidebarContext == .incognito)
                && sessions[control.page.id]?.state.canShowMediaControls ?? true
        }
    }

    /// As Arc's `isBackToPIPButtonEnabled`.
    func canOpenPictureInPicture(for page: any Page) -> Bool {
        guard page.mediaSession.state?.contentType == .audioVideo else { return false }
        return page.url.map { !configuration.disallows($0) } ?? true
    }

    /// The mini player's Open Picture in Picture.
    func openPictureInPicture(for page: any Page) {
        guard !(sessions[page.id]?.state.isActive ?? false) else { return }
        requestPictureInPicture(for: page)
    }

    /// The mini player's close: the page plays on, with no mini player until a window has presented it again.
    func closeMediaControls(for pageID: UUID) {
        activeMediaControls.removeAll { $0.page.id == pageID }
    }

    func pageClosed(_ pageID: UUID) {
        closeMediaControls(for: pageID)
        sessions[pageID] = nil
        unpresentedPageIDs.remove(pageID)
    }

    /// As Arc's `toggleMuteStatusRequested`: the tab's own mute, in the window that holds it.
    func toggleMuted(_ pageID: UUID) {
        store.windows.first { $0.page(id: pageID) != nil }?.toggleMuted(page: pageID)
    }

    /// As the mini player's Back to Tab, and the picture-in-picture window's.
    func showTab(of pageID: UUID) {
        store.windows.first { $0.page(id: pageID) != nil }?.showPage(pageID)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Arc's `canAutoManagePictureInPicture`, in its order: the disallow list, the setting, the site's Automatic
    /// Picture-in-Picture setting. Arc leaves the page's picture-in-picture alone otherwise.
    private func canAutoManage(_ page: any Page, in window: WindowModel) -> Bool {
        if let url = page.url, configuration.disallows(url) { return false }
        if AutomaticPictureInPicture.isDisabled { return false }
        return window.siteSetting(.automaticPictureInPicture, ofPage: page.id) != .block
    }

    /// Arc's `shouldShowPictureInPicture`, in its order.
    private func shouldShow(_ page: any Page, isPresented: Bool, isActive: Bool) -> Bool {
        if page.isRecording { return !isPresented }
        guard let state = page.mediaSession.state, state.status == .active else { return false }
        switch state.contentType {
        case .audioOnly: return isActive
        case .audioVideo: break
        case .videoOnly, nil: return false
        }
        if isPresented || page.isMuted { return false }
        guard let url = page.url else { return true }
        return configuration.activatesWhenInaudible(url) || page.isAudible
    }

    /// As Arc's Back to Tab: the source tab is selected in its window, which comes to the front with the app, and
    /// the page plays on there.
    private func backToTab() {
        guard let pageID = shownPageID else { return }
        guard let page = page(pageID) else { return dismiss(pageID) }
        showTab(of: pageID)
        exit(page, pausing: false, to: .pendingHidden)
    }

    /// As Arc's Minimize: the page plays on where it is, and the rule asks again only once it was presented.
    private func minimize() {
        guard let pageID = shownPageID else { return }
        guard let page = page(pageID) else { return dismiss(pageID) }
        exit(page, pausing: false, to: .userRequestedMinimize)
    }

    /// As Arc's Close: the video pauses, and the selection stays where it is.
    private func close() {
        guard let pageID = shownPageID else { return }
        guard let page = page(pageID) else { return dismiss(pageID) }
        exit(page, pausing: true, to: .userRequestedClose)
    }

    /// The engine's `hide` follows and takes the window down. A request the engine hasn't entered yet can't be
    /// ended; its state stays, and its `show` ends it.
    private func exit(_ page: any Page, pausing: Bool, to state: SessionState) {
        let isEntering = sessions[page.id]?.state == .pendingActive
        sessions[page.id]?.state = state
        if !page.mediaSession.exitPictureInPicture(pausing: pausing), !isEntering {
            sessions[page.id]?.state = .closeFailed
            dismiss(page.id)
        }
    }

    private func page(_ pageID: UUID) -> (any Page)? {
        store.windows.lazy.compactMap { $0.page(id: pageID) }.first
    }

    private func dismiss(_ pageID: UUID) {
        guard shownPageID == pageID else { return }
        shownPageID = nil
        player = nil
        window.dismiss()
    }
}

/// Arc's key, stored the same way: absent means on.
enum AutomaticPictureInPicture {
    static let key = "autoPipGloballyDisabled"

    static var isDisabled: Bool { UserDefaults.standard.bool(forKey: key) }
}

/// Arc's `WebContentBehaviorConfiguration` for picture-in-picture, in its shape and with what Arc 1.175.0 bundles.
/// Arc refreshes it from its server; Oa's is fixed.
struct PictureInPictureConfiguration {
    /// Arc's `PIPCustomAttribute`.
    enum CustomAttribute {
        case disablePlayButton, disableScrubButton, disableSkipButton, disableCloseButton, activatesWhenInaudible
    }

    struct SiteConfig {
        var urlRegex: String
        var customAttributes: Set<CustomAttribute>
    }

    var pipDisallowList = [
        #"^(?:https?://)?(?:www\.)?app\.slack\.(?:[-a-zA-Z0-9:.]+)"#,
        #"^(?:https?://)?(?:www\.)?meet\.google\.(?:[-a-zA-Z0-9:.]+)"#,
        #"^(?:https?://)?(?:www\.)?teams\.microsoft\.(?:[-a-zA-Z0-9:.]+)"#,
    ]
    var pipSiteConfigs = [
        SiteConfig(
            urlRegex: #"^(?:https?://)?(?:www\.)?twitch\.(?:[-a-zA-Z0-9:.]+)"#,
            customAttributes: [.disablePlayButton, .disableScrubButton, .disableSkipButton]),
        SiteConfig(
            urlRegex: #"^(?:https?://)?(?:www\.)?meet\.google\.(?:[-a-zA-Z0-9:.]+)"#,
            customAttributes: [.disableCloseButton]),
        SiteConfig(
            urlRegex: #"^(?:https?://)?(?:www\.)?youtube\.(?:[-a-zA-Z0-9:.]+)"#,
            customAttributes: [.activatesWhenInaudible]),
        SiteConfig(
            urlRegex: #"^(?:https?://)?(?:www\.)?open\.spotify\.(?:[-a-zA-Z0-9:.]+)"#,
            customAttributes: [.disableSkipButton, .disableScrubButton]),
        SiteConfig(
            urlRegex: #"^(?:https?://)?(?:www\.)?netflix\.(?:[-a-zA-Z0-9:.]+)"#,
            customAttributes: [.disableSkipButton, .disableScrubButton]),
    ]

    func disallows(_ url: URL) -> Bool {
        pipDisallowList.contains { matches($0, url) }
    }

    func customAttributes(_ url: URL) -> Set<CustomAttribute> {
        pipSiteConfigs.first { matches($0.urlRegex, url) }?.customAttributes ?? []
    }

    func activatesWhenInaudible(_ url: URL) -> Bool {
        customAttributes(url).contains(.activatesWhenInaudible)
    }

    private func matches(_ regex: String, _ url: URL) -> Bool {
        url.absoluteString.range(of: regex, options: .regularExpression) != nil
    }
}
