import SwiftUI

/// Arc's `PIPSizeClass`, from the window's width.
enum PIPSizeClass {
    case tiny, small, normal, large

    init(width: CGFloat) {
        self = width < 280 ? .tiny : width < 400 ? .small : width < 600 ? .normal : .large
    }
}

/// The playback half of Arc's picture-in-picture `Controls`: skip back, play or pause and skip ahead at the centre,
/// the scrubber along the bottom, and the precision label that takes the centre while the scrubber is dragged. The
/// values are Arc 1.175.0's (arc-picture-in-picture-controls-static.md, arc-picture-in-picture-controls-live.md).
struct PlaybackControls: View {
    let player: ObservablePlayer
    let onInteraction: () -> Void

    private static let animation = Animation.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.3)

    var body: some View {
        GeometryReader { geometry in
            let sizeClass = PIPSizeClass(width: geometry.size.width)
            if player.showPlaybackControls {
                ZStack {
                    if let scrubSpeed = player.scrubSpeed {
                        Text(scrubSpeed < 2 ? "Drag upwards to seek precisely" : "Seeking at \(scrubSpeed)× precision")
                            .font(.headline)
                            .transition(.opacity)
                    } else {
                        PlayControls(player: player, sizeClass: sizeClass, onInteraction: onInteraction)
                            .transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(Self.animation, value: player.scrubSpeed != nil)
                if player.scrubEnabled {
                    BasicScrubber(player: player, onInteraction: onInteraction)
                        .padding(.bottom, sizeClass == .tiny ? 4 : 8)
                        .padding(.horizontal, sizeClass == .tiny ? 12 : 16)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }
            }
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.2), radius: 10)
    }
}

private struct PlayControls: View {
    let player: ObservablePlayer
    let sizeClass: PIPSizeClass
    let onInteraction: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            if showsSkip {
                SkipButton(seconds: -15, player: player, sizeClass: sizeClass, onInteraction: onInteraction)
            }
            if player.playPauseEnabled {
                PlayButton(playing: player.playing, sizeClass: sizeClass) {
                    player.togglePlayPause()
                    onInteraction()
                }
            }
            if showsSkip { SkipButton(seconds: 15, player: player, sizeClass: sizeClass, onInteraction: onInteraction) }
        }
    }

    private var showsSkip: Bool { player.skipButtonEnabled && sizeClass != .tiny }
}

/// The glyph follows the engine's state and never the press, as Arc's.
private struct PlayButton: View {
    let playing: Bool
    let sizeClass: PIPSizeClass
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Image(systemName: "pause")
                    .scaleEffect(playing ? 1 : 0.4)
                    .opacity(playing ? 1 : 0)
                Image(systemName: "play.fill")
                    .scaleEffect(playing ? 0.4 : 1)
                    .opacity(playing ? 0 : 1)
            }
            .font(.system(size: fontSize, weight: .bold))
            .frame(width: size.width, height: size.height)
            .contentShape(Rectangle())
        }
        .buttonStyle(UnstyledButtonStyle())
        .scaleEffect(hovered ? 1.05 : 1)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: playing)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: hovered)
        .onHover { hovered = $0 }
        .accessibilityLabel(playing ? "Pause" : "Play")
    }

    private var fontSize: CGFloat {
        switch sizeClass {
        case .tiny: 48
        case .small: 50
        case .normal, .large: 75
        }
    }

    private var size: CGSize {
        switch sizeClass {
        case .tiny: CGSize(width: 48, height: 48)
        case .small: CGSize(width: 66, height: 50)
        case .normal, .large: CGSize(width: 91, height: 75)
        }
    }
}

/// Arc's `AnimatedSkipButton` as it shows live: no turn on a press, larger and fully opaque under the pointer. Arc
/// draws its own arrow; the system's is its match.
private struct SkipButton: View {
    let seconds: TimeInterval
    let player: ObservablePlayer
    let sizeClass: PIPSizeClass
    let onInteraction: () -> Void
    @State private var hovered = false

    var body: some View {
        Button {
            player.skip(by: seconds)
            onInteraction()
        } label: {
            ZStack {
                Image(systemName: seconds < 0 ? "gobackward" : "goforward")
                    .font(.system(size: glyphSize * 0.74, weight: .bold))
                Text("15")
                    .font(.system(size: sizeClass == .small ? 10.8 : 13.2, weight: .bold))
                    .offset(y: glyphSize * 0.05)
            }
            .frame(width: glyphSize, height: glyphSize)
            .padding(sizeClass == .small ? 0 : 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(UnstyledButtonStyle())
        .scaleEffect(hovered ? 1.075 : 1)
        .opacity(hovered ? 1 : 0.925)
        .animation(.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.3), value: hovered)
        .onHover { hovered = $0 }
        .accessibilityLabel(seconds < 0 ? "Skip back 15 seconds" : "Skip ahead 15 seconds")
    }

    private var glyphSize: CGFloat { sizeClass == .small ? 36 : 44 }
}

private struct UnstyledButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

/// Arc's `BasicScrubber`: a press seeks to its point and every step of a drag seeks again, slower by a power of two
/// for each 60 pt the pointer is above where it went down.
private struct BasicScrubber: View {
    let player: ObservablePlayer
    let onInteraction: () -> Void
    @State private var width: CGFloat = 0
    @State private var dragState: DragState?
    @State private var hovered = false

    private struct DragState {
        var startTime: TimeInterval
        var startLocation: CGPoint
        var time: TimeInterval
        var wasPlaying: Bool
    }

    private static let barHeight: CGFloat = 5
    private static let draggableHeight: CGFloat = 15

    var body: some View {
        let height = Self.barHeight * (hovered || dragState != nil ? 2 : 1)
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: height / 2, style: .continuous).fill(.white.opacity(0.3))
            RoundedRectangle(cornerRadius: height / 2, style: .continuous).fill(.white).frame(width: fillWidth)
        }
        .frame(height: height)
        .animation(.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.2), value: height)
        .frame(height: Self.draggableHeight)
        .background { GeometryReader { Color.clear.preference(key: WidthKey.self, value: $0.size.width) } }
        .onPreferenceChange(WidthKey.self) { width = $0 }
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .gesture(DragGesture(minimumDistance: 0).onChanged(dragged).onEnded { _ in dragEnded() })
    }

    private var fillWidth: CGFloat {
        guard width > 4, player.duration > 0 else { return 0 }
        let time = dragState?.time ?? player.playbackTime
        return (width - 4) * min(time / player.duration, 1) + 4
    }

    private func dragged(_ value: DragGesture.Value) {
        guard width > 4, player.duration.isFinite, player.duration > 0 else { return }
        let tier = Int(min(max(exp2((-value.translation.height / 60).rounded()), 1), 16))
        var state =
            dragState
            ?? DragState(
                startTime: max(0, value.location.x - 4) / (width - 4) * player.duration,
                startLocation: value.location, time: 0, wasPlaying: player.beginScrubbing())
        if dragState != nil, tier != player.scrubSpeed {
            state.startTime = state.time
            state.startLocation = value.location
        }
        player.scrubSpeed = tier
        let moved = (value.location.x - state.startLocation.x) / width * player.duration / Double(tier)
        state.time = min(max(state.startTime + moved, 0), player.duration)
        dragState = state
        player.seek(to: state.time)
        onInteraction()
    }

    private func dragEnded() {
        guard let dragState else { return }
        player.endScrubbing(wasPlaying: dragState.wasPlaying)
        self.dragState = nil
        player.scrubSpeed = nil
    }
}

private struct WidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}
