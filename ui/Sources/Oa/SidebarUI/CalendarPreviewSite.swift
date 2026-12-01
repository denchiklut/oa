import Foundation

enum CalendarPreviewSite {
    case google, notion

    init?(url: URL?) {
        if GoogleCalendarAPI.matches(url) {
            self = .google
        } else {
            guard let url, CalendarPreviewEvent.isHTTPS(url), url.port == nil || url.port == 443,
                let host = url.host()?.lowercased(), ["calendar.notion.so", "calendar.notion.com"].contains(host)
            else { return nil }
            self = .notion
        }
    }

    var editor: URL {
        switch self {
        case .google: URL(string: "https://calendar.google.com/calendar/u/0/r/eventedit")!
        case .notion: URL(string: "https://calendar.notion.so/event/create")!
        }
    }

    func eventURL(for permalink: URL) -> URL {
        guard self == .notion,
            let items = URLComponents(url: permalink, resolvingAgainstBaseURL: false)?.queryItems,
            let eid = items.first(where: { $0.name == "eid" })?.value, !eid.isEmpty,
            eid != ".", eid != ".."
        else { return permalink }
        return URL(string: "https://calendar.notion.so/event/")!
            .appending(component: eid)
            .appending(queryItems: [URLQueryItem(name: "type", value: "google")])
    }
}
