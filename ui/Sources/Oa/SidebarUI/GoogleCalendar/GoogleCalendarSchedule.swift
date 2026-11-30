import Foundation
import Observation

@MainActor
@Observable
final class GoogleCalendarSchedule {
    private(set) var accounts = [String]()
    private(set) var needsConnection = Set<String>()
    private(set) var events = [String: [CalendarPreviewEvent]]()
    private(set) var loading = true
    private(set) var connecting = false
    private(set) var message: String?
    let api: GoogleCalendarAPI?
    private let credentials: GoogleCalendarCredentials
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var connectTask: Task<Void, Never>?
    @ObservationIgnored private var refreshed: Date?
    @ObservationIgnored private var removed = false

    init(directory: URL, profile: UUID) {
        credentials = GoogleCalendarCredentials(directory: directory, profile: profile)
        api = GoogleCalendarAPI.Client.load(directory: directory).map(GoogleCalendarAPI.init)
    }

    var orderedEvents: [CalendarPreviewEvent] {
        accounts.flatMap { events[$0] ?? [] }.sorted {
            if $0.start != $1.start { return $0.start < $1.start }
            return $0.id.lexicographicallyPrecedes($1.id)
        }
    }

    func refresh(force: Bool = false) async {
        if let refreshTask { return await refreshTask.value }
        guard !removed, let api else { loading = false; return }
        guard force || refreshed.map({ Date.now.timeIntervalSince($0) >= 60 }) ?? true else { return }
        let task = Task {
            do {
                try Task.checkCancellation()
                let tokens = try credentials.accounts(client: api.client.client_id)
                accounts = tokens.keys.sorted()
                events = events.filter { accounts.contains($0.key) }
                var failed = false
                for (email, token) in tokens {
                    try Task.checkCancellation()
                    do {
                        let rows = try await fetch(email: email, token: token, api: api)
                        try Task.checkCancellation()
                        events[email] = rows
                        needsConnection.remove(email)
                    } catch GoogleCalendarAPI.Failure.reconnect {
                        try Task.checkCancellation()
                        events[email] = nil
                        needsConnection.insert(email)
                    } catch {
                        try Task.checkCancellation()
                        failed = true
                    }
                }
                message = failed ? "Couldn’t update calendar events." : nil
            } catch {
                guard !Task.isCancelled else { return }
                message = "Couldn’t load calendar accounts."
            }
            refreshed = .now
            loading = false
            refreshTask = nil
        }
        refreshTask = task
        await task.value
    }

    private func fetch(email: String, token: PreviewCredentials.Token, api: GoogleCalendarAPI) async throws
        -> [CalendarPreviewEvent]
    {
        if token.expires.timeIntervalSinceNow > (token.refresh == nil ? 0 : 60) {
            do {
                return try await api.events(account: email, token: token.access, now: .now)
            } catch GoogleCalendarAPI.Failure.reconnect {
                try Task.checkCancellation()
            }
        }
        guard let refresh = token.refresh else { throw GoogleCalendarAPI.Failure.reconnect }
        let renewed = try await api.token(["grant_type": "refresh_token", "refresh_token": refresh])
        try Task.checkCancellation()
        try save(renewed, refresh: renewed.refresh_token ?? refresh, client: api.client.client_id, email: email)
        return try await api.events(account: email, token: renewed.access_token, now: .now)
    }

    private func save(_ response: GoogleCalendarAPI.Token, refresh: String?, client: String, email: String) throws {
        let token = PreviewCredentials.Token(
            access: response.access_token, refresh: refresh,
            expires: .now.addingTimeInterval(TimeInterval(response.expires_in)))
        try credentials.save(token, client: client, email: email)
    }

    func connect(
        email expected: String?, open: @escaping @MainActor @Sendable (URL) -> Bool,
        finished: @escaping @MainActor () -> Void
    ) {
        guard !removed, !connecting, let api else { return }
        connecting = true
        message = nil
        connectTask = Task {
            defer { finished() }
            do {
                let token = try await GoogleCalendarAuthorization().authorize(api: api, email: expected, open: open)
                let email = try await api.email(token: token)
                try Task.checkCancellation()
                if let expected, email != expected {
                    message = "Choose \(expected) to reconnect this calendar."
                } else {
                    let client = api.client.client_id
                    let refresh = try token.refresh_token ?? credentials.accounts(client: client)[email]?.refresh
                    try save(token, refresh: refresh, client: client, email: email)
                    cancelRefresh()
                    needsConnection.remove(email)
                    if !accounts.contains(email) { accounts.append(email); accounts.sort() }
                    await self.refresh(force: true)
                }
            } catch {
                guard !Task.isCancelled else { return }
                if !(error is CancellationError) { message = "Couldn’t connect to Google Calendar. Try again." }
            }
            guard !Task.isCancelled else { return }
            connecting = false
            connectTask = nil
        }
    }

    func cancelConnection() {
        connectTask?.cancel()
        connectTask = nil
        connecting = false
    }

    func disconnect(_ email: String) {
        guard let api else { return }
        do {
            try credentials.save(nil, client: api.client.client_id, email: email)
            cancelConnection()
            cancelRefresh()
            accounts.removeAll { $0 == email }
            events[email] = nil
            needsConnection.remove(email)
            message = nil
            loading = false
            if !accounts.isEmpty { Task { await refresh(force: true) } }
        } catch { message = "Couldn’t remove the calendar account." }
    }

    func forget() {
        removed = true
        cancelRefresh()
        cancelConnection()
        accounts.removeAll()
        events.removeAll()
    }

    private func cancelRefresh() {
        refreshTask?.cancel()
        refreshTask = nil
        refreshed = nil
    }
}
