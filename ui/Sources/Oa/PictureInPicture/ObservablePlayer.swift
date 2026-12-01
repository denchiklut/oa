import DevKit
import Foundation

/// Arc's `ObservablePlayer` behind its picture-in-picture controls (arc-picture-in-picture-controls-static.md §1–§4):
/// `playing` follows the engine alone, the time is read from it every half second while it plays, and every seek
/// goes to it in whole seconds.
@MainActor
@Observable
final class ObservablePlayer {
    private(set) var playing: Bool {
        didSet { restartTimer() }
    }
    private(set) var duration: TimeInterval = 0
    private(set) var playbackTime: TimeInterval = 0
    /// The engine's rule for a play button, which a stream or a live video doesn't pass.
    var showPlaybackControls: Bool
    /// The tier of a scrubber drag under way, as Arc's `scrubSpeed`.
    var scrubSpeed: Int?
    let playPauseEnabled: Bool
    let scrubEnabled: Bool
    let skipButtonEnabled: Bool

    @ObservationIgnored private let session: any MediaSession
    @ObservationIgnored private var timer: Timer?

    init(
        session: any MediaSession, playbackState: PictureInPicturePlaybackState?, showPlaybackControls: Bool,
        attributes: Set<PictureInPictureConfiguration.CustomAttribute>
    ) {
        self.session = session
        self.showPlaybackControls = showPlaybackControls
        playing = playbackState == .playing
        playPauseEnabled = !attributes.contains(.disablePlayButton)
        scrubEnabled = !attributes.contains(.disableScrubButton)
        skipButtonEnabled = !attributes.contains(.disableSkipButton)
        if let position = session.position {
            duration = position.duration
            playbackTime = position.currentTime
        }
        // As Arc's, whose init ends with play: a paused video that enters picture-in-picture plays.
        session.play()
        restartTimer()
    }

    func invalidate() {
        timer?.invalidate()
    }

    func playbackStateChanged(_ state: PictureInPicturePlaybackState) {
        switch state {
        case .playing: playing = true
        case .paused: playing = false
        case .endOfVideo:
            seek(to: 0)
            playing = false
        }
        if let position = session.position { duration = position.duration }
        restartTimer()
    }

    func togglePlayPause() {
        if playing {
            session.pause()
            timer?.invalidate()
        } else {
            session.play()
        }
    }

    func skip(by seconds: TimeInterval) {
        let time = min(duration, max(0, playbackTime + seconds))
        if time == duration { playing = false }
        seek(to: time)
        restartTimer()
    }

    func seek(to time: TimeInterval) {
        guard !time.isNaN, duration.isFinite else { return }
        playbackTime = min(max(time, 0), duration)
        session.seek(toSeconds: Int(playbackTime))
    }

    /// A scrubber drag stops the clock without pausing the media, as Arc's. Returns whether it was running, for
    /// `endScrubbing`.
    func beginScrubbing() -> Bool {
        defer { playing = false }
        return playing
    }

    func endScrubbing(wasPlaying: Bool) {
        if wasPlaying { playing = true }
    }

    private func restartTimer() {
        timer?.invalidate()
        guard playing else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.playing, let position = self.session.position else { return }
                self.playbackTime = position.currentTime
            }
        }
    }
}
