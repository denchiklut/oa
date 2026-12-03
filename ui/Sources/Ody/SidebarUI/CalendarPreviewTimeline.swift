import SwiftUI

struct CalendarPreviewTimeline: View {
    let events: [CalendarPreviewEvent]
    let now: Date
    let open: (CalendarPreviewEvent) -> Void

    struct Block: Identifiable {
        let event: CalendarPreviewEvent
        let column: Int
        var columns: Int
        let end: Date
        var id: [String] { event.id }
    }

    static func interval(at now: Date) -> DateInterval {
        let hour = Calendar.current.dateInterval(of: .hour, for: now)?.start ?? now
        return DateInterval(start: hour.addingTimeInterval(-900), duration: 21600)
    }

    static func blocks(_ events: [CalendarPreviewEvent], in interval: DateInterval, minimumDuration: TimeInterval)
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
