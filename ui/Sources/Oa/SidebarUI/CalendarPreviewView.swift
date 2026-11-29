import SwiftUI

struct CalendarPreviewView: View {
    let model: WindowModel
    let layout: WindowLayoutController
    let tabID: UUID
    let anchor: CGRect
    let isOutlook: Bool
    let hasAccounts: Bool
    let loading: Bool
    let message: String?
    let events: [CalendarPreviewEvent]
    let reconnect: (email: String, action: () -> Void)?
    let connecting: Bool
    let connect: () -> Void
    let menu: () -> NSMenu
    let editor: URL
    let navigate: (URL, Bool) -> Void
    let scheduleID: ObjectIdentifier
    let refresh: () async -> Void

    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let width = min(240, max(0, layout.size.width - 8))
        let height = min(hasAccounts ? 256 : 144, max(0, layout.size.height - 8))
        let frame = layout.tabPreviewFrame(
            anchor: anchor, width: width, height: height, favorite: model.state.isFavorite(tabID), centered: true)
        Group {
            if hasAccounts {
                VStack(spacing: 0) {
                    if let reconnect {
                        Button("Reconnect " + reconnect.email, action: reconnect.action)
                            .lineLimit(1).padding(4).disabled(connecting)
                    }
                    if let message { Text(message).font(.caption).padding(4) }
                    TimelineView(.periodic(from: .now, by: 1)) { clock in
                        CalendarPreviewTimeline(events: events, now: clock.date, open: openEvent)
                            .overlay(alignment: .bottomLeading) {
                                if let event = CalendarPreviewEvent.quickJoin(
                                    in: events, at: clock.date),
                                    let call = event.call
                                {
                                    Button {
                                        open(call, join: true)
                                    } label: {
                                        Label("Join " + event.title, systemImage: "video.fill").lineLimit(1)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .padding(.leading, 8).padding(.trailing, 88).padding(.bottom, 9)
                                }
                            }
                    }
                    .overlay(alignment: .bottomTrailing) { calendarControls }
                }
            } else if loading {
                ProgressView().controlSize(.small)
            } else {
                VStack(spacing: 0) {
                    VStack(spacing: 4) {
                        Text("See upcoming meetings and join video calls instantly with the Calendar Preview.")
                            .font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
                        if let message { Text(message).font(.caption) }
                    }
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    Button(action: connect) {
                        Text(connecting ? "Cancel Connection" : "Connect Calendar")
                            .font(.system(size: 14, weight: .semibold))
                            .frame(maxWidth: .infinity).frame(height: 34)
                            .background(controlFill, in: RoundedRectangle(cornerRadius: 6))
                            .overlay {
                                RoundedRectangle(cornerRadius: 6).strokeBorder(.primary.opacity(0.12), lineWidth: 0.5)
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(9)
            }
        }
        .frame(width: width, height: height)
        .background(hasAccounts && !isOutlook ? theme.folderBackFill.opacity(0.14) : .clear)
        .modifier(SidebarPreviewBackground(status: !hasAccounts || isOutlook))
        .contentShape(Rectangle())
        .onHover { if !$0 { layout.leaveSidebarPreview(tabID) } }
        .offset(x: frame.minX, y: frame.minY)
        .onChange(of: frame, initial: true) { layout.sidebarPreviewFrame = frame }
        .onDisappear { if layout.sidebarPreview?.id == tabID { layout.dismissSidebarPreview() } }
        .task(id: scheduleID) {
            while !Task.isCancelled {
                await refresh()
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    private var controlFill: LinearGradient {
        LinearGradient(
            colors: colorScheme == .dark
                ? [Color(white: 0.16), Color(white: 0.08)]
                : [Color(white: 1), Color(white: 0.92)], startPoint: .top, endPoint: .bottom)
    }

    private var calendarControls: some View {
        HStack(spacing: 8) {
            PointerMenuButton(opensAbove: !isOutlook, trackingChanged: layout.trackSidebarPreviewMenu) {
                menu()
            } label: {
                Image(systemName: "gearshape.fill")
                    .frame(width: 32, height: 32)
                    .background(.regularMaterial, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Calendar settings").help("Calendar settings")
            Button {
                open(editor)
            } label: {
                Image(systemName: "plus").font(.system(size: 15, weight: .semibold))
                    .frame(width: 32, height: 32)
                    .background(controlFill, in: Circle())
                    .overlay { Circle().strokeBorder(.primary.opacity(0.15), lineWidth: 0.5) }
                    .contentShape(Circle())
            }
            .buttonStyle(.plain).accessibilityLabel("New Event").help("New Event")
        }
        .padding(9)
    }

    private func openEvent(_ event: CalendarPreviewEvent) {
        if let url = event.permalink {
            open(url)
        } else if event.canAttend, let url = event.call {
            open(url, join: true)
        }
    }

    private func open(_ url: URL, join: Bool = false) {
        layout.dismissSidebarPreview()
        navigate(url, join)
    }
}

extension CalendarPreviewView {
    init(
        model: WindowModel, layout: WindowLayoutController, tabID: UUID, schedule: GoogleCalendarSchedule,
        anchor: CGRect
    ) {
        let email = schedule.accounts.first(where: schedule.needsConnection.contains)
        self.init(
            model: model, layout: layout, tabID: tabID, anchor: anchor,
            isOutlook: false, hasAccounts: !schedule.accounts.isEmpty, loading: schedule.loading,
            message: schedule.message,
            events: schedule.orderedEvents,
            reconnect: email.map { email in (email, { model.connectCalendar(from: tabID, email: email) }) },
            connecting: schedule.connecting,
            connect: {
                if schedule.connecting { schedule.cancelConnection() } else { model.connectCalendar(from: tabID) }
            },
            menu: {
                let menu = NSMenu()
                menu.autoenablesItems = false
                for email in schedule.accounts {
                    menu.addItem(MenuActionItem(email))
                    menu.addItem(MenuActionItem("Sign Out") { schedule.disconnect(email) })
                    menu.addItem(.separator())
                }
                menu.addItem(
                    MenuActionItem("Add Another Account", enabled: !schedule.connecting) {
                        model.connectCalendar(from: tabID)
                    })
                return menu
            }, editor: URL(string: "https://calendar.google.com/calendar/u/0/r/eventedit")!,
            navigate: { model.openCalendar($0, from: tabID, schedule: schedule, join: $1) },
            scheduleID: ObjectIdentifier(schedule), refresh: { await schedule.refresh() })
    }

    init(model: WindowModel, layout: WindowLayoutController, tabID: UUID, schedule: OutlookCalendar, anchor: CGRect) {
        var events = [CalendarPreviewEvent]()
        var message: String?
        var loading = false
        switch schedule.state {
        case .loaded(let items): events = items
        case .signedOut(let error): message = error
        case .unavailable: message = "Couldn’t update Outlook Calendar."
        case .loading: loading = true
        }
        self.init(
            model: model, layout: layout, tabID: tabID, anchor: anchor,
            isOutlook: true, hasAccounts: schedule.connected, loading: loading, message: message, events: events,
            reconnect: nil, connecting: false, connect: { model.signInToOutlook(from: tabID, target: schedule) },
            menu: {
                let menu = NSMenu()
                menu.autoenablesItems = false
                let account =
                    schedule.calendarOwnerAddress
                    ?? (schedule.mailbox == .personal ? "Personal calendar" : "Work calendar")
                menu.addItem(MenuActionItem(account))
                menu.addItem(MenuActionItem("Sign Out") { schedule.disconnect() })
                return menu
            }, editor: OutlookCalendarAPI.editor,
            navigate: { model.openCalendar($0, from: tabID, schedule: schedule, join: $1) },
            scheduleID: ObjectIdentifier(schedule), refresh: { await schedule.refresh() })
    }
}
