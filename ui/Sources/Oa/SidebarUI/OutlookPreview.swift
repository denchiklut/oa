import Foundation
import Observation

enum OutlookMailbox: Hashable {
    case personal, business

    init?(url: URL?, service: OutlookService = .mail) {
        guard let url, let host = Self.host(of: url), url.pathComponents.dropFirst().first == service.rawValue else {
            return nil
        }
        self = host == "outlook.live.com" ? .personal : .business
    }

    private static func host(of url: URL) -> String? {
        guard url.scheme == "https", url.port == nil || url.port == 443, url.user == nil, url.password == nil,
            let host = url.host()?.lowercased(),
            ["outlook.live.com", "outlook.office.com", "outlook.office365.com", "outlook.cloud.microsoft"].contains(
                host)
        else { return nil }
        return host
    }

    func allows(_ url: URL) -> Bool { Self.host(of: url) != nil }

    var authority: URL {
        let tenant = self == .personal ? "consumers" : "common"
        return URL(string: "https://login.microsoftonline.com/\(tenant)/oauth2/v2.0/")!
    }

    static let compose = URL(string: "https://outlook.live.com/mail/0/deeplink/compose")!

    // Keep the existing default mailbox connections when grouping pins by account type.
    var credentialKey: String {
        self == .personal ? "outlook.live.com/0" : "outlook.office.com/0"
    }
}

enum OutlookService: String {
    case mail, calendar

    var scope: String {
        let permission = self == .mail ? "Mail.Read" : "Calendars.Read"
        return "offline_access https://graph.microsoft.com/" + permission
    }
}

enum PreviewLoadState<Item> {
    case loading, unavailable, loaded([Item])
    case signedOut(error: String? = nil)
}

@MainActor
protocol OutlookPreviewSource {
    associatedtype Item
    static var service: OutlookService { get }
    static func fetch(mailbox: OutlookMailbox, token: String) async throws -> [Item]
}

@MainActor
protocol OutlookSignInTarget: AnyObject {
    var mailbox: OutlookMailbox { get }
    var profile: UUID { get }
    var service: OutlookService { get }
    func finishSignIn(_ authorization: OutlookAuthorization, callback: URL)
}

@MainActor
@Observable
final class OutlookPreview<Source: OutlookPreviewSource>: OutlookSignInTarget {
    var service: OutlookService { Source.service }
    let mailbox: OutlookMailbox
    private(set) var state = PreviewLoadState<Source.Item>.loading
    private(set) var connected = false
    private(set) var calendarOwnerAddress: String?
    private let credentials: OutlookCredentials
    let profile: UUID
    private let clientID = OutlookAuthorization.clientID
    private var key: String {
        let prefix = "\(clientID ?? "").\(mailbox.credentialKey)"
        return service == .mail ? prefix : prefix + ".calendar"
    }
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var token: (access: String, expires: Date)?
    @ObservationIgnored private var refreshed: Date?

    init(mailbox: OutlookMailbox, profile: UUID, credentials: OutlookCredentials) {
        self.mailbox = mailbox
        self.profile = profile
        self.credentials = credentials
        if clientID == nil { state = .signedOut() }
    }

    func refresh() async {
        if let pending { return await pending.value }
        guard let clientID else { return }
        guard refreshed.map({ Date.now.timeIntervalSince($0) >= 60 }) ?? true else { return }
        let task = Task {
            defer { if !Task.isCancelled { pending = nil } }
            do {
                guard let refreshToken = try credentials.read(profile: profile, account: key) else {
                    state = .signedOut()
                    return
                }
                connected = true
                if token.map({ $0.expires > .now }) != true {
                    try await renew(refreshToken, clientID: clientID)
                }
                do {
                    try await fetch()
                } catch OutlookAuthorization.Failure.signedOut {
                    guard let current = try credentials.read(profile: profile, account: key) else {
                        throw OutlookAuthorization.Failure.signedOut
                    }
                    try await renew(current, clientID: clientID)
                    try await fetch()
                }
            } catch {
                handle(error)
            }
        }
        pending = task
        await task.value
    }

    func finishSignIn(_ authorization: OutlookAuthorization, callback: URL) {
        pending?.cancel()
        state = .loading
        calendarOwnerAddress = nil
        pending = Task {
            defer { if !Task.isCancelled { pending = nil } }
            do {
                let response = try await authorization.token(from: callback)
                guard response.refresh_token != nil else { throw OutlookAuthorization.Failure.unavailable }
                try accept(response)
                try await fetch()
            } catch {
                handle(error)
            }
        }
    }

    func cancel() {
        pending?.cancel()
        pending = nil
        token = nil
        refreshed = nil
        calendarOwnerAddress = nil
    }

    func disconnect() {
        cancel()
        do {
            try credentials.save(nil, profile: profile, account: key)
            connected = false
            state = .signedOut()
        } catch { state = .unavailable }
    }

    private func renew(_ refreshToken: String, clientID: String) async throws {
        let result = try await OutlookAuthorization.exchange(
            mailbox: mailbox, clientID: clientID,
            fields: [
                "grant_type": "refresh_token", "refresh_token": refreshToken, "scope": service.scope,
            ])
        try accept(result)
    }

    private func accept(_ result: OutlookAuthorization.Token) throws {
        try Task.checkCancellation()
        if let refresh = result.refresh_token { try credentials.save(refresh, profile: profile, account: key) }
        token = (result.access_token, .now.addingTimeInterval(TimeInterval(result.expires_in) - 60))
        connected = true
    }

    private func handle(_ error: Error) {
        guard !Task.isCancelled else { return }
        if case OutlookAuthorization.Failure.signedOut = error {
            disconnect()
        } else if !connected {
            state = .signedOut(
                error: error is CancellationError
                    ? nil : "Couldn’t connect to Outlook.")
        } else {
            state = .unavailable
        }
    }

    private func fetch() async throws {
        guard let token else { throw OutlookAuthorization.Failure.signedOut }
        let items = try await Source.fetch(mailbox: mailbox, token: token.access)
        try Task.checkCancellation()
        state = .loaded(items)
        refreshed = .now
        if service == .calendar, calendarOwnerAddress == nil {
            let address = try? await OutlookCalendarAPI.ownerAddress(token: token.access)
            try Task.checkCancellation()
            calendarOwnerAddress = address
        }
    }
}
