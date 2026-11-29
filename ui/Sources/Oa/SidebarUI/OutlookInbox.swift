import AppKit
import Foundation

enum OutlookMailbox: Hashable {
    case personal, business

    init?(url: URL?) {
        guard let url, let host = Self.host(of: url), url.pathComponents.dropFirst().first == "mail" else {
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

@MainActor
@Observable
final class OutlookInbox {
    let mailbox: OutlookMailbox
    private(set) var state = MailPreviewState.loading
    private(set) var connected = false
    private let credentials: OutlookCredentials
    let profile: UUID
    private let clientID = OutlookAuthorization.clientID
    private var key: String { "\(clientID ?? "").\(mailbox.credentialKey)" }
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
                "grant_type": "refresh_token", "refresh_token": refreshToken,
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
        var url = URLComponents(string: "https://graph.microsoft.com/v1.0/me/mailFolders/inbox/messages")!
        url.queryItems = [
            .init(name: "$filter", value: "isRead eq false"),
            .init(name: "$select", value: "id,createdDateTime,sender,subject,bodyPreview,webLink"),
            .init(name: "$top", value: "25"),
        ]
        var request = URLRequest(url: url.url!)
        request.setValue("Bearer " + token.access, forHTTPHeaderField: "Authorization")
        let (data, response) = try await OutlookAuthorization.session.data(for: request)
        try Task.checkCancellation()
        let status = (response as? HTTPURLResponse)?.statusCode
        if status == 401 { throw OutlookAuthorization.Failure.signedOut }
        guard status == 200 else { throw OutlookAuthorization.Failure.unavailable }
        let page = try JSONDecoder().decode(MessagePage.self, from: data)
        state = .loaded(
            page.value.compactMap { item in
                guard let link = URL(string: item.webLink), mailbox.allows(link),
                    let date =
                        (try? Date(item.createdDateTime, strategy: .iso8601.time(includingFractionalSeconds: true)))
                        ?? (try? Date(item.createdDateTime, strategy: .iso8601))
                else { return nil }
                return MailMessage(
                    id: item.id, subject: item.subject,
                    senders: item.sender?.emailAddress.name
                        ?? item.sender?.emailAddress.address ?? "", summary: item.bodyPreview ?? "", date: date,
                    url: link)
            })
        refreshed = .now
    }

    private struct MessagePage: Decodable {
        let value: [Message]
        struct Message: Decodable {
            let id, createdDateTime, subject, webLink: String
            let bodyPreview: String?
            let sender: Sender?
            struct Sender: Decodable { let emailAddress: Address }
            struct Address: Decodable { let name, address: String? }
        }
    }
}
