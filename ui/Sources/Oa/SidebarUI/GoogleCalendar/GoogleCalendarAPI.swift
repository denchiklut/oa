import Foundation

struct GoogleCalendarEvent: Identifiable {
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

    static func matches(_ url: URL?) -> Bool {
        guard let url, url.scheme == "https", url.user == nil, url.password == nil,
            url.port == nil || url.port == 443, let host = url.host()?.lowercased()
        else { return false }
        return host == "calendar.google.com" || host.hasSuffix(".calendar.google.com")
            || (["google.com", "www.google.com"].contains(host) && url.pathComponents.dropFirst().first == "calendar")
    }

    static func quickJoin(in events: [Self], at now: Date) -> Self? {
        events.filter {
            $0.canAttend && $0.call != nil && !$0.allDay && now <= $0.end && $0.start.timeIntervalSince(now) < 1_200
        }.min { abs($0.start.timeIntervalSince(now)) < abs($1.start.timeIntervalSince(now)) }
    }
}

struct GoogleCalendarAPI {
    enum Failure: Error { case reconnect, unavailable }
    struct Client: Decodable {
        let client_id: String
        let client_secret: String?

        static func load(directory: URL) -> Self? {
            struct Registration: Decodable { let installed: Client }
            let url =
                Bundle.main.url(forResource: "GoogleCalendarClient", withExtension: "json")
                ?? directory.appending(path: "GoogleCalendarClient.json")
            guard let data = try? Data(contentsOf: url),
                let client = try? JSONDecoder().decode(Registration.self, from: data).installed,
                client.client_id.hasSuffix(".apps.googleusercontent.com")
            else { return nil }
            return client
        }
    }
    struct Token: Decodable {
        let access_token: String
        let refresh_token: String?
        let expires_in: Int
    }

    let client: Client
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()

    func token(_ fields: [String: String]) async throws -> Token {
        var fields = fields
        fields["client_id"] = client.client_id
        fields["client_secret"] = client.client_secret
        var form = URLComponents()
        form.queryItems = fields.map { URLQueryItem(name: $0.key, value: $0.value) }
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.httpBody = form.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let (body, response) = try await Self.session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            struct Response: Decodable { let error: String }
            if (try? JSONDecoder().decode(Response.self, from: body).error) == "invalid_grant" {
                throw Failure.reconnect
            }
            throw Failure.unavailable
        }
        return try JSONDecoder().decode(Token.self, from: body)
    }

    func email(token: Token) async throws -> String {
        struct Identity: Decodable { let email: String }
        let url = URL(string: "https://www.googleapis.com/oauth2/v1/userinfo")!
        let identity: Identity = try await get(url, token: token.access_token)
        guard !identity.email.isEmpty else { throw Failure.unavailable }
        return identity.email.lowercased()
    }

    func events(account: String, token: String, now: Date) async throws -> [GoogleCalendarEvent] {
        struct Result: Decodable { let items: [Item] }
        var url = URLComponents(string: "https://www.googleapis.com/calendar/v3/calendars/primary/events")!
        url.queryItems = [
            .init(name: "maxResults", value: "10"), .init(name: "singleEvents", value: "true"),
            .init(name: "orderBy", value: "startTime"),
            .init(name: "timeMin", value: now.addingTimeInterval(-7200).ISO8601Format()),
            .init(name: "timeMax", value: now.addingTimeInterval(172800).ISO8601Format()),
        ]
        let result: Result = try await get(url.url!, token: token)
        return result.items.compactMap { $0.event(account: account) }
    }

    private func get<Value: Decodable>(_ url: URL, token: String) async throws -> Value {
        var request = URLRequest(url: url)
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        let (body, response) = try await Self.session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode
        if status == 401 { throw Failure.reconnect }
        guard status == 200 else { throw Failure.unavailable }
        return try JSONDecoder().decode(Value.self, from: body)
    }

    private struct Item: Decodable {
        struct Time: Decodable {
            let date: String?
            let dateTime: String?
            var value: Date? {
                if let dateTime {
                    return (try? Date(dateTime, strategy: .iso8601))
                        ?? (try? Date(dateTime, strategy: .iso8601.time(includingFractionalSeconds: true)))
                }
                guard let parts = date?.split(separator: "-"), parts.count == 3,
                    let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
                else { return nil }
                return Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: month, day: day))
            }
        }
        struct Conference: Decodable {
            struct Entry: Decodable { let entryPointType: String?; let uri: String? }
            let entryPoints: [Entry]?
        }
        struct Attendee: Decodable {
            let isSelf: Bool?
            let responseStatus: String?
            enum CodingKeys: String, CodingKey { case isSelf = "self", responseStatus }
        }
        let id: String
        let status: String?
        let summary: String?
        let start: Time?
        let end: Time?
        let htmlLink: String?
        let hangoutLink: String?
        let conferenceData: Conference?
        let location: String?
        let description: String?
        let attendees: [Attendee]?

        func event(account: String) -> GoogleCalendarEvent? {
            guard status != "cancelled", let from = start?.value, let to = end?.value, to > from else { return nil }
            let permalink = htmlLink.flatMap(URL.init(string:)).flatMap { GoogleCalendarEvent.matches($0) ? $0 : nil }
            let links = conferenceData?.entryPoints?.filter { $0.entryPointType == "video" }.compactMap(\.uri) ?? []
            let direct = (links + [hangoutLink].compactMap { $0 }).compactMap(URL.init(string:)).first(
                where: Self.isHTTPS)
            return GoogleCalendarEvent(
                account: account, eventID: id, title: summary ?? "(No title)", start: from, end: to,
                permalink: permalink,
                call: direct
                    ?? Self.meetingLink(in: [location, description].compactMap { $0 }.joined(separator: "\n")),
                canAttend: attendees?.contains(where: { $0.isSelf == true && $0.responseStatus == "declined" }) != true,
                allDay: start?.dateTime == nil)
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
}
