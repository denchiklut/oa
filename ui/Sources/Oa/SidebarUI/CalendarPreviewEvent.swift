import Foundation

struct CalendarPreviewEvent: Identifiable {
    let account: String
    let eventID: String
    var id: [String] { [account, eventID] }
    let title: String
    let start: Date
    let end: Date
    let permalink: URL?
    let call: URL?
    let canAttend: Bool
    let allDay: Bool

    static func quickJoin(in events: [Self], at now: Date) -> Self? {
        events.filter {
            $0.canAttend && $0.call != nil && !$0.allDay && now <= $0.end && $0.start.timeIntervalSince(now) < 1_200
        }.min { abs($0.start.timeIntervalSince(now)) < abs($1.start.timeIntervalSince(now)) }
    }

    static func isHTTPS(_ url: URL) -> Bool {
        url.scheme == "https" && url.host() != nil && url.user == nil && url.password == nil
    }

    static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    static func meetingLink(in text: String) -> URL? {
        detector?.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap(\.url).first { url in
            guard isHTTPS(url), let host = url.host()?.lowercased(), url.path.count > 1 else { return false }
            switch host {
            case "meet.google.com": return true
            case "teams.live.com": return url.path.hasPrefix("/meet/")
            case "teams.microsoft.com": return url.path.hasPrefix("/l/meetup-join/") || url.path.hasPrefix("/meet/")
            case "around.co": return url.path.hasPrefix("/r/")
            default: return host == "zoom.us" || host.hasSuffix(".zoom.us")
            }
        }
    }
}
