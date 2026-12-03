import DevKit
import SwiftUI

/// Arc's `MediaControlsView` as its binary lays it out and as measured live (arc-mini-player.md §2, §6): the mini
/// players of the pages that play out of sight, above the dock. At rest the newest shows its controls with the
/// others' edges behind it; under the pointer each opens to its title and controls, one over the other. A mini player
/// comes and goes with no animation.
struct MediaControlsView: View {
    let model: WindowModel
    @State private var isExpanded = false
    @State private var volumeDrawerPageID: UUID?
    @State private var hover: Task<Void, Never>?

    private static let animation = Animation.spring(response: 0.25, dampingFraction: 0.9)
    private static let rowHeight: CGFloat = 33

    var body: some View {
        let controls = Array(model.pictureInPicture.visibleMediaControls(in: model).reversed())
        let pages = controls.map(\.page)
        let heights = pages.map { page in
            Self.rowHeight * (!isExpanded ? 1 : volumeDrawerPageID == page.id ? 3 : 2)
        }
        let offsets = pages.indices.map { index in
            isExpanded ? heights[..<index].reduce(0) { $0 + $1 + 5 } : CGFloat(index) * 7
        }
        ZStack(alignment: .bottom) {
            ForEach(Array(pages.enumerated()), id: \.element.id) { index, page in
                MiniPlayerView(
                    model: model, page: page, type: controls[index].type, isExpanded: isExpanded,
                    showsControls: isExpanded || index == 0,
                    showsVolume: Binding(
                        get: { volumeDrawerPageID == page.id },
                        set: { volumeDrawerPageID = $0 ? page.id : nil })
                )
                .frame(height: heights[index])
                .padding(.horizontal, isExpanded ? 0 : min(CGFloat(index) * 5, 45))
                .opacity(isExpanded ? 1 : max(1 - 0.2 * Double(index), 0.4))
                .offset(y: -offsets[index])
                .zIndex(Double(-index))
                .transition(.identity)
            }
        }
        .frame(height: pages.isEmpty ? 0 : (offsets.last ?? 0) + (heights.last ?? 0), alignment: .bottom)
        .padding(.horizontal, 8)
        .contentShape(Rectangle())
        .onHover { hovering in
            hover?.cancel()
            hover = Task {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { return }
                withAnimation(Self.animation) {
                    isExpanded = hovering
                    if !hovering { volumeDrawerPageID = nil }
                }
            }
        }
        .onChange(of: pages.isEmpty) { if pages.isEmpty { isExpanded = false } }
        .animation(Self.animation, value: volumeDrawerPageID)
    }
}

/// Arc's `MiniPlayerView` for a page's audio or video: the tab's title, Open Picture in Picture and Close Mini Player
/// over its favicon, the session's track and play controls and its volume, whose drawer holds a slider. The title, the
/// favicon and the rows themselves go back to the tab. A page that records has its microphone and camera instead,
/// as its session declares them (arc-mini-player-extras-live.md §A).
private struct MiniPlayerView: View {
    let model: WindowModel
    let page: any Page
    let type: PictureInPicture.MediaControlsType
    let isExpanded: Bool
    let showsControls: Bool
    @Binding var showsVolume: Bool
    @Environment(\.windowColorScheme) private var scheme

    var body: some View {
        let palette = (model.space.map(model.theme(of:)) ?? .default).semanticColorPalette[scheme]
        let pictureInPicture = model.pictureInPicture
        let state = page.mediaSession.state
        let isPlaying = state?.status == .active
        let ink: Color = scheme == .dark ? .white : .black
        HStack(spacing: 0) {
            MusicalIcon(
                animating: type == .audioVideo && isPlaying && !isExpanded && shouldAnimateMusicalIcon(page.url)
            ) {
                Button {
                    pictureInPicture.showTab(of: page.id)
                } label: {
                    favicon.modifier(MiniPlayerHoverFill())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back to Tab")
            }
            Spacer(minLength: 0)
            switch type {
            case .audioVideo:
                MiniPlayerButton(
                    symbol: "backward.end.fill", label: "Previous Track", isEnabled: state?.hasPreviousTrack == true,
                    showsToolTip: false
                ) { page.mediaSession.playPreviousTrack() }
                Spacer(minLength: 0)
                MiniPlayerButton(
                    symbol: isPlaying ? "pause.fill" : "play.fill", label: isPlaying ? "Pause" : "Play",
                    isEnabled: state != nil && state?.status != .inactive
                ) { isPlaying ? page.mediaSession.pause() : page.mediaSession.play() }
                Spacer(minLength: 0)
                MiniPlayerButton(
                    symbol: "forward.end.fill", label: "Next Track", isEnabled: state?.hasNextTrack == true,
                    showsToolTip: false
                ) { page.mediaSession.playNextTrack() }
                Spacer(minLength: 0)
                MiniPlayerButton(
                    symbol: volumeSymbol(state), label: page.isMuted ? "Unmute" : "Adjust Tab Volume",
                    isSelected: showsVolume
                ) {
                    if page.isMuted { pictureInPicture.toggleMuted(page.id) } else { showsVolume.toggle() }
                }
            case .recording:
                let canToggleMicrophone = state?.canToggleMicrophone == true
                let canToggleCamera = state?.canToggleCamera == true
                MiniPlayerButton(
                    symbol: canToggleMicrophone && state?.isMicrophoneOn != true ? "mic.slash.fill" : "mic.fill",
                    label: "Toggle Microphone", font: .system(size: 14), isEnabled: canToggleMicrophone
                ) { page.mediaSession.toggleMicrophone() }
                MiniPlayerButton(
                    symbol: canToggleCamera && state?.isCameraOn != true ? "video.slash.fill" : "video.fill",
                    label: "Toggle Camera", font: .system(size: 14), isEnabled: canToggleCamera
                ) { page.mediaSession.toggleCamera() }
                .padding(.leading, 4)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 33)
        .opacity(showsControls ? 1 : 0)
        // The controls rise off the slider as the card grows over it.
        .offset(y: showsVolume ? -33 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .overlay(alignment: .bottom) {
            VolumeSlider(
                value: state?.volume ?? 1, fill: palette.maxContrastColor.color, track: ink.opacity(0.1)
            ) { page.mediaSession.setVolume($0) }
            .padding(.horizontal, 8)
            .frame(height: 33)
            .opacity(showsVolume ? 1 : 0)
            .allowsHitTesting(showsVolume)
        }
        // As seen in Arc: the title rides the card's top edge and fades over the controls while the card is short.
        .overlay(alignment: .top) {
            HStack(spacing: 0) {
                let title = Text(page.title)
                    .font(.system(size: 13))
                    .foregroundStyle(ink.opacity(scheme == .dark ? 0.66 : 0.5))
                if MediaControlsFlags.miniPlayerMarqueeTitleEnabled {
                    MarqueeText(text: title, isActive: isExpanded)
                } else {
                    title.lineLimit(1)
                }
                Spacer(minLength: 8)
                if pictureInPicture.canOpenPictureInPicture(for: page) {
                    MiniPlayerButton(symbol: "rectangle.on.rectangle", label: "Open Picture in Picture") {
                        pictureInPicture.openPictureInPicture(for: page)
                    }
                }
                MiniPlayerButton(symbol: "xmark", label: "Close Mini Player") {
                    pictureInPicture.closeMediaControls(for: page.id)
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 10)
            .frame(height: 33)
            .opacity(isExpanded ? 1 : 0)
            .allowsHitTesting(isExpanded)
        }
        // No clip: a music site's notes rise past the card's top edge, as Arc's.
        .background(palette.backgroundExtra.color, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.white.opacity(scheme == .dark ? 0.1 : 0), lineWidth: 0.5)
        }
        .onTapGesture { pictureInPicture.showTab(of: page.id) }
        .environment(\.miniPlayerInk, ink)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Mini Player")
    }

    @ViewBuilder private var favicon: some View {
        if let icon = page.favicon {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 16, height: 16)
                .clipShape(RoundedRectangle(cornerRadius: 4))
        } else {
            RoundedRectangle(cornerRadius: 4)
                .fill((scheme == .dark ? Color.white : .black).opacity(0.28))
                .frame(width: 16, height: 16)
        }
    }

    /// Arc's `shouldAnimateMusicalIcon`: its music hosts and their subdomains.
    private func shouldAnimateMusicalIcon(_ url: URL?) -> Bool {
        guard let host = url?.host()?.lowercased() else { return false }
        return [
            "bandcamp.com", "music.apple.com", "music.youtube.com", "nts.live", "pandora.com", "soundcloud.com",
            "spotify.com", "tidal.com",
        ].contains { host == $0 || host.hasSuffix(".\($0)") }
    }

    /// As seen in Arc: struck through for a muted tab, bare where the page muted its media, else one wave to three.
    private func volumeSymbol(_ state: MediaSessionState?) -> String {
        if page.isMuted { return "speaker.slash.fill" }
        guard let state, !state.isMuted else { return "speaker.fill" }
        return "speaker.wave.\(min(3, Int(state.volume * 3) + 1)).fill"
    }
}

extension EnvironmentValues {
    @Entry fileprivate var miniPlayerInk = Color.white
}

/// Arc's glyphs and title take its `PlaybackControlForeground`: white at 66 % on a dark scheme, black at 50 % on a
/// light one, and a third of that where the page doesn't take the action, which has no tooltip.
private struct MiniPlayerButton: View {
    let symbol: String
    let label: String
    var font = Font.system(size: 12, weight: .bold)
    var isEnabled = true
    var isSelected = false
    var showsToolTip = true
    let action: () -> Void
    @Environment(\.miniPlayerInk) private var ink
    @Environment(\.windowColorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(font)
                .foregroundStyle(ink.opacity((scheme == .dark ? 0.66 : 0.5) * (isEnabled ? 1 : 1 / 3)))
                .modifier(MiniPlayerHoverFill(isSelected: isSelected, isEnabled: isEnabled))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(label)
        .odyToolTip(showsToolTip && isEnabled ? .init(title: label) : nil)
    }
}

/// As measured on Arc's recording: a 24 pt square with 6 pt corners behind the favicon or the glyph under the pointer.
private struct MiniPlayerHoverFill: ViewModifier {
    var isSelected = false
    var isEnabled = true
    @State private var isHovered = false
    @Environment(\.miniPlayerInk) private var ink

    func body(content: Content) -> some View {
        content
            .frame(width: 24, height: 24)
            .background(ink.opacity(isSelected || (isHovered && isEnabled) ? 0.08 : 0), in: .rect(cornerRadius: 6))
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
    }
}

/// As seen in Arc, whose slider gave the page tenths only.
private struct VolumeSlider: View {
    let value: Double
    let fill: Color
    let track: Color
    let set: (Double) -> Void

    var body: some View {
        GeometryReader { geometry in
            let thumbWidth: CGFloat = 18
            let travel = geometry.size.width - thumbWidth
            let x = travel * min(1, max(0, value))
            ZStack(alignment: .leading) {
                Capsule().fill(track).frame(height: 5)
                Capsule().fill(fill).frame(width: x + thumbWidth / 2, height: 5)
                Capsule().fill(Color(white: 0.85)).frame(width: thumbWidth, height: 14).offset(x: x)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged {
                    let volume = min(1, max(0, ($0.location.x - thumbWidth / 2) / travel))
                    set((volume * 10).rounded() / 10)
                })
        }
        .accessibilityElement()
        .accessibilityLabel("Volume")
        .accessibilityValue("\(Int(value * 100)) %")
    }
}
