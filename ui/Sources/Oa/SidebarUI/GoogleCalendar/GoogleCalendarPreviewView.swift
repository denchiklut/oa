import SwiftUI

struct GoogleCalendarPreviewView: View {
    let model: WindowModel
    let layout: WindowLayoutController
    let tabID: UUID
    let schedule: GoogleCalendarSchedule
    let anchor: CGRect

    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let hasAccounts = !schedule.accounts.isEmpty
        let width = min(240, max(0, layout.size.width - 8))
        let height = min(hasAccounts ? 256 : 144, max(0, layout.size.height - 8))
        let frame = layout.tabPreviewFrame(
            anchor: anchor, width: width, height: height, favorite: model.state.isFavorite(tabID), centered: true)
        Group {
            if hasAccounts {
                VStack(spacing: 0) {
                    if let email = schedule.accounts.first(where: schedule.needsConnection.contains) {
                        Button("Reconnect " + email) { model.connectCalendar(from: tabID, email: email) }
                            .lineLimit(1).padding(4).disabled(schedule.connecting)
                    }
                    if let message = schedule.message { Text(message).font(.caption).padding(4) }
                    TimelineView(.periodic(from: .now, by: 1)) { clock in
                        GoogleCalendarTimeline(events: schedule.orderedEvents, now: clock.date, open: openEvent)
                            .overlay(alignment: .bottomLeading) {
                                if let event = GoogleCalendarEvent.quickJoin(
                                    in: schedule.orderedEvents, at: clock.date),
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
            } else if schedule.loading {
                ProgressView().controlSize(.small)
            } else {
                VStack(spacing: 0) {
                    VStack(spacing: 4) {
                        Text("See upcoming meetings and join video calls instantly with the Calendar Preview.")
                            .font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
                        if let message = schedule.message { Text(message).font(.caption) }
                    }
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    Button {
                        if schedule.connecting {
                            schedule.cancelConnection()
                        } else {
                            model.connectCalendar(from: tabID)
                        }
                    } label: {
                        Text(schedule.connecting ? "Cancel Connection" : "Connect Calendar")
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
        .background(theme.folderBackFill.opacity(0.14))
        .modifier(
            PopoverBackgroundView(cornerRadius: 12, shadowColor: .black.opacity(0.32), shadowRadius: 10, shadowY: 5)
        )
        .contentShape(Rectangle())
        .onHover { if !$0 { layout.leaveSidebarPreview(tabID) } }
        .offset(x: frame.minX, y: frame.minY)
        .onChange(of: frame, initial: true) { layout.sidebarPreviewFrame = frame }
        .onDisappear { if layout.sidebarPreview?.id == tabID { layout.dismissSidebarPreview() } }
        .task(id: ObjectIdentifier(schedule)) {
            while !Task.isCancelled {
                await schedule.refresh()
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
            PointerMenuButton(opensAbove: true, trackingChanged: layout.trackSidebarPreviewMenu) {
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
            } label: {
                Image(systemName: "gearshape.fill")
                    .frame(width: 32, height: 32)
                    .background(.regularMaterial, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Calendar settings").help("Calendar settings")
            Button {
                open(URL(string: "https://calendar.google.com/calendar/u/0/r/eventedit")!)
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

    private func openEvent(_ event: GoogleCalendarEvent) {
        if let url = event.permalink {
            open(url)
        } else if event.canAttend, let url = event.call {
            open(url, join: true)
        }
    }

    private func open(_ url: URL, join: Bool = false) {
        layout.dismissSidebarPreview()
        model.openCalendar(url, from: tabID, schedule: schedule, join: join)
    }
}

struct GoogleCalendarTimeline: View {
    let events: [GoogleCalendarEvent]
    let now: Date
    let open: (GoogleCalendarEvent) -> Void

    struct Block: Identifiable {
        let event: GoogleCalendarEvent
        let column: Int
        var columns: Int
        let end: Date
        var id: [String] { event.id }
    }

    static func interval(at now: Date) -> DateInterval {
        let hour = Calendar.current.dateInterval(of: .hour, for: now)?.start ?? now
        return DateInterval(start: hour.addingTimeInterval(-900), duration: 21600)
    }

    static func blocks(_ events: [GoogleCalendarEvent], in interval: DateInterval, minimumDuration: TimeInterval)
        -> [Block]
    {
        var blocks = [Block]()
        var ends = [Date]()
        var groupStart = 0
        func finishGroup() {
            for i in groupStart..<blocks.count { blocks[i].columns = ends.count }
            groupStart = blocks.count
            ends.removeAll(keepingCapacity: true)
        }
        for event in events where !event.allDay && event.start < interval.end && event.end > interval.start {
            if ends.allSatisfy({ $0 <= event.start }) { finishGroup() }
            let column = ends.firstIndex { $0 <= event.start } ?? ends.count
            let end = min(
                interval.end, max(event.end, max(interval.start, event.start).addingTimeInterval(minimumDuration)))
            if column == ends.count { ends.append(end) } else { ends[column] = end }
            blocks.append(Block(event: event, column: column, columns: 1, end: end))
        }
        finishGroup()
        return blocks
    }

    var body: some View {
        let interval = Self.interval(at: now)
        let allDay = events.filter { $0.allDay && $0.start < interval.end && $0.end > interval.start }
        VStack(spacing: 0) {
            if !allDay.isEmpty {
                ScrollView(.horizontal) {
                    HStack {
                        Text("All day").foregroundStyle(.secondary)
                        ForEach(allDay) { event in Button(event.title) { open(event) }.buttonStyle(.borderless) }
                    }.font(.caption).padding(.horizontal, 6)
                }.scrollIndicators(.hidden)
            }
            GeometryReader { proxy in
                let gutter: CGFloat = 40
                let width = max(1, proxy.size.width - gutter - 2)
                let scale = max(1, proxy.size.height) / interval.duration
                ZStack(alignment: .topLeading) {
                    ForEach(0..<6) { hour in
                        let date = interval.start.addingTimeInterval(900 + Double(hour) * 3600)
                        VStack(alignment: .leading, spacing: 3) {
                            Rectangle().fill(.primary.opacity(0.10)).frame(height: 1)
                            Text(date, format: .dateTime.hour()).font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary).padding(.leading, 5)
                        }
                        .offset(y: date.timeIntervalSince(interval.start) * scale)
                    }
                    ForEach(Self.blocks(events, in: interval, minimumDuration: 17 / scale)) { block in
                        let event = block.event
                        let start = max(event.start, interval.start)
                        let height = block.end.timeIntervalSince(start) * scale
                        let columnWidth = width / CGFloat(block.columns)
                        Button {
                            open(event)
                        } label: {
                            Text(event.title).font(.system(size: 11, weight: .medium)).lineLimit(2)
                                .padding(.horizontal, 3).padding(.vertical, 1).frame(
                                    maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading
                                )
                                .background(.tint.opacity(0.24), in: RoundedRectangle(cornerRadius: 3))
                        }
                        .buttonStyle(.plain)
                        .frame(width: max(1, columnWidth - 2), height: max(2, height - 1))
                        .clipped().offset(
                            x: gutter + CGFloat(block.column) * columnWidth,
                            y: start.timeIntervalSince(interval.start) * scale
                        )
                        .accessibilityLabel(event.title)
                        .help(event.title + " · " + event.start.formatted(date: .omitted, time: .shortened))
                    }
                    ZStack(alignment: .leading) {
                        Capsule().frame(height: 2)
                        Circle().frame(width: 6, height: 6)
                    }
                    .foregroundStyle(.primary.opacity(0.90))
                    .frame(width: max(0, width - 4), height: 6)
                    .offset(x: gutter, y: now.timeIntervalSince(interval.start) * scale - 3)
                    .allowsHitTesting(false).accessibilityHidden(true)
                }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).clipped()
            }
        }
    }
}
