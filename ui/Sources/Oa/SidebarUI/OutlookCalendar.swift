import Foundation

typealias OutlookCalendar = OutlookPreview<OutlookCalendarAPI>

enum OutlookCalendarAPI: OutlookPreviewSource {
    static let service = OutlookService.calendar
    static let editor = URL(string: "https://outlook.live.com/calendar/0/deeplink/compose")!

    static func ownerAddress(token: String) async throws -> String? {
        struct Calendar: Decodable {
            struct Owner: Decodable { let address: String? }
            let owner: Owner?
        }
        let url = URL(string: "https://graph.microsoft.com/v1.0/me/calendar")!
            .appending(queryItems: [.init(name: "$select", value: "owner")])
        let data = try await OutlookAuthorization.get(url, token: token)
        return try JSONDecoder().decode(Calendar.self, from: data).owner?.address
    }

    static func fetch(mailbox: OutlookMailbox, token: String) async throws -> [CalendarPreviewEvent] {
        let now = Date.now
        var query = URLComponents(string: "https://graph.microsoft.com/v1.0/me/calendar/calendarView")!
        query.queryItems = [
            .init(name: "startDateTime", value: now.addingTimeInterval(-10_800).ISO8601Format()),
            .init(name: "endDateTime", value: now.addingTimeInterval(25_200).ISO8601Format()),
            .init(
                name: "$select",
                value: "id,subject,start,end,webLink,onlineMeeting,location,body,isCancelled,isAllDay,responseStatus"),
            .init(name: "$top", value: "100"),
        ]
        var events = [String: CalendarPreviewEvent]()
        var next = query.url
        var visited = Set<URL>()
        while let url = next {
            guard url.scheme == "https", url.host == "graph.microsoft.com", url.port == nil,
                url.user == nil, url.password == nil, visited.insert(url).inserted
            else { throw OutlookAuthorization.Failure.unavailable }
            let data = try await OutlookAuthorization.get(
                url, token: token, prefer: #"outlook.timezone="UTC", outlook.body-content-type="text""#)
            let page = try JSONDecoder().decode(OutlookEventPage.self, from: data)
            for item in page.value {
                if let event = item.event(mailbox: mailbox) { events[event.eventID] = event }
            }
            next = page.nextLink
        }
        return events.values.sorted { ($0.start, $0.eventID) < ($1.start, $1.eventID) }
    }
}

private struct OutlookEventPage: Decodable {
    let value: [Item]
    let nextLink: URL?
    enum CodingKeys: String, CodingKey { case value, nextLink = "@odata.nextLink" }

    struct Item: Decodable {
        struct Time: Decodable {
            let dateTime: String

            var utc: Date? {
                let text = dateTime.hasSuffix("Z") ? dateTime : dateTime + "Z"
                return (try? Date(text, strategy: .iso8601.time(includingFractionalSeconds: true)))
                    ?? (try? Date(text, strategy: .iso8601))
            }
        }
        struct Meeting: Decodable { let joinUrl: String? }
        struct Location: Decodable { let displayName: String? }
        struct Body: Decodable { let content: String? }
        struct Status: Decodable { let response: String? }

        let id: String
        let subject, webLink: String?
        let start, end: Time?
        let onlineMeeting: Meeting?
        let location: Location?
        let body: Body?
        let responseStatus: Status?
        let isAllDay, isCancelled: Bool?

        func event(mailbox: OutlookMailbox) -> CalendarPreviewEvent? {
            guard isCancelled != true, let start = start?.utc, let end = end?.utc, end > start else { return nil }
            let link = webLink.flatMap(URL.init(string:)).flatMap { mailbox.allows($0) ? $0 : nil }
            let direct = onlineMeeting?.joinUrl.flatMap(URL.init(string:)).flatMap {
                CalendarPreviewEvent.isHTTPS($0) ? $0 : nil
            }
            let call =
                direct
                ?? CalendarPreviewEvent.meetingLink(
                    in: [location?.displayName, body?.content].compactMap { $0 }.joined(separator: "\n"))
            return CalendarPreviewEvent(
                account: mailbox.credentialKey, eventID: id, title: subject ?? "(No title)", start: start, end: end,
                permalink: link, call: call, canAttend: responseStatus?.response != "declined", allDay: isAllDay == true
            )
        }
    }
}
