import SwiftUI

struct MailMessage: Identifiable {
    let id: String
    let subject: String
    let senders: String
    let summary: String
    let date: Date
    let url: URL
}

typealias MailPreviewState = PreviewLoadState<MailMessage>

extension PreviewLoadState where Item == MailMessage {

    var showsCompose: Bool {
        switch self {
        case .signedOut: false
        default: true
        }
    }
}

struct MailPreviewView: View {
    let model: WindowModel
    let layout: WindowLayoutController
    let tabID: UUID
    let state: MailPreviewState
    let compose: URL
    let navigate: (URL) -> Void
    var connect: (() -> Void)?
    var disconnect: (() -> Void)?
    let anchor: CGRect
    @Environment(\.colorScheme) private var colorScheme
    @State private var hoveringCard = false
    @State private var highlighted: String?
    @State private var listHeight: CGFloat = 70

    private var emptyOutlookInbox: Bool {
        if case .loaded(let messages) = state { return connect != nil && messages.isEmpty }
        return false
    }

    private var usesOutlookStatusBackground: Bool {
        if case .signedOut = state { return true }
        return emptyOutlookInbox
    }

    var body: some View {
        let width = min(240, max(0, layout.size.width - 8))
        let contentHeight: CGFloat =
            switch state {
            case .signedOut: 128
            case .loaded(let messages) where !messages.isEmpty: listHeight
            default: 62
            }
        let height = min(contentHeight, WindowLayoutController.tabPreviewMaxHeight, max(0, layout.size.height - 8))
        let frame = layout.tabPreviewFrame(
            anchor: anchor, width: width, height: height,
            favorite: model.state.isFavorite(tabID), centered: true)
        ZStack(alignment: .leading) {
            switch state {
            case .signedOut(let error):
                VStack {
                    Text(error ?? "Sign in to your Email to see messages at a glance.")
                        .font(.system(size: 13))
                        .foregroundStyle(colorScheme == .dark ? Color.white.opacity(0.5) : .secondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    Button {
                        connect?()
                    } label: {
                        Text("Sign In")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(colorScheme == .dark ? Color.white.opacity(0.8) : .primary)
                            .frame(maxWidth: .infinity)
                            .padding(8)
                            .background(
                                LinearGradient(
                                    colors: colorScheme == .dark
                                        ? [Color(white: 39 / 255), Color(white: 22 / 255)]
                                        : [.black.opacity(0.04), .black.opacity(0.12)],
                                    startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 6)
                            )
                            .overlay {
                                RoundedRectangle(cornerRadius: 6).strokeBorder(
                                    LinearGradient(
                                        colors: [.white.opacity(colorScheme == .dark ? 0.28 : 0.6), .clear],
                                        startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.18)), lineWidth: 0.5)
                            }
                            .shadow(color: .black.opacity(0.32), radius: 2, y: 1)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(10)
            case .loading: status("Loading…")
            case .unavailable: status("Couldn’t load this inbox.")
            case .loaded(let messages) where messages.isEmpty:
                if emptyOutlookInbox {
                    Text("No unread emails, you can exhale! 🍃")
                        .font(.system(size: 13))
                        .foregroundStyle(colorScheme == .dark ? Color.white.opacity(0.67) : .secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 10)
                        .padding(.trailing, hoveringCard ? 40 : 0)
                        .frame(maxWidth: .infinity)
                } else {
                    status("No unread emails, you can exhale! 🍃")
                }
            case .loaded(let messages):
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(messages) { message in
                            if message.id != messages.first?.id { Divider() }
                            row(message)
                        }
                    }
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.height
                    } action: {
                        listHeight = $0
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .frame(width: width, height: height, alignment: .leading)
        .accessibilityLabel("Unread")
        .overlay(alignment: .bottomTrailing) {
            if state.showsCompose && (!emptyOutlookInbox || hoveringCard) {
                SidebarPreviewCreateButton(title: "New Email") { open(compose) }
            }
        }
        .modifier(SidebarPreviewBackground(status: usesOutlookStatusBackground))
        .contentShape(Rectangle())
        .onHover {
            hoveringCard = $0
            if !$0 { layout.leaveSidebarPreview(tabID) }
        }
        .offset(x: frame.minX, y: frame.minY)
        .onChange(of: frame, initial: true) {
            if layout.sidebarPreview?.id == tabID { layout.sidebarPreviewFrame = frame }
        }
        .onDisappear { if layout.sidebarPreview?.id == tabID { layout.dismissSidebarPreview() } }
        .contextMenu {
            if let disconnect { Button("Disconnect Outlook", action: disconnect) }
        }
    }

    private func row(_ message: MailMessage) -> some View {
        Button {
            open(message.url)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(message.senders).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 4)
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        let age = Duration.seconds(max(0, context.date.timeIntervalSince(message.date)))
                        Text(
                            age.formatted(
                                .units(
                                    allowed: [.days, .hours, .minutes], width: .narrow,
                                    maximumUnitCount: 1, fractionalPart: .hide(rounded: .toNearestOrAwayFromZero))))
                    }
                    .font(.system(size: 11, weight: .medium))
                    .fixedSize()
                }
                Text(message.subject).font(.system(size: 13, weight: .medium)).lineLimit(1)
                if !message.summary.isEmpty {
                    Text(message.summary).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.primary.opacity(highlighted == message.id ? 0.08 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { highlighted = $0 ? message.id : nil }
    }

    private func status(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(.secondary).padding(.leading, 12).padding(.trailing, 52)
    }

    private func open(_ url: URL) {
        layout.dismissSidebarPreview()
        navigate(url)
    }
}
