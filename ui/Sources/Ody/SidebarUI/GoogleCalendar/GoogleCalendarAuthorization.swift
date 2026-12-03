import CryptoKit
import Foundation
import Network

@MainActor
final class GoogleCalendarAuthorization {
    private let state = UUID().uuidString
    private let verifier = base64URL(Data((0..<32).map { _ in UInt8.random(in: .min ... .max) }))
    private let listener: NWListener
    private var connections: [NWConnection] = []
    private var timeout: Task<Void, Never>?
    private var completion: CheckedContinuation<String, any Error>?
    private var redirect: URL?

    init() throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
    }

    func authorize(
        api: GoogleCalendarAPI, email: String?,
        open: @escaping @MainActor @Sendable (URL) -> Bool
    )
        async throws -> GoogleCalendarAPI.Token
    {
        let code = try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                completion = continuation
                listener.stateUpdateHandler = { [weak self] status in
                    MainActor.assumeIsolated {
                        guard let self, self.completion != nil else { return }
                        switch status {
                        case .ready:
                            guard let port = self.listener.port,
                                let redirect = URL(string: "http://127.0.0.1:\(port.rawValue)/")
                            else { return self.finish(.failure(GoogleCalendarAPI.Failure.unavailable)) }
                            self.redirect = redirect
                            if !open(self.authorizationURL(client: api.client, redirect: redirect, email: email)) {
                                self.finish(.failure(GoogleCalendarAPI.Failure.unavailable))
                            }
                        case .failed: self.finish(.failure(GoogleCalendarAPI.Failure.unavailable))
                        default: break
                        }
                    }
                }
                listener.newConnectionHandler = { [weak self] connection in
                    MainActor.assumeIsolated {
                        guard let self, self.completion != nil else { return connection.cancel() }
                        self.connections.append(connection)
                        connection.start(queue: .main)
                        self.read(connection, buffer: Data())
                    }
                }
                listener.start(queue: .main)
                timeout = Task {
                    try? await Task.sleep(for: .seconds(300))
                    if !Task.isCancelled { finish(.failure(CancellationError())) }
                }
            }
        } onCancel: {
            Task { @MainActor in self.finish(.failure(CancellationError())) }
        }
        try Task.checkCancellation()
        guard let redirect else { throw GoogleCalendarAPI.Failure.unavailable }
        return try await api.token([
            "grant_type": "authorization_code", "code": code, "redirect_uri": redirect.absoluteString,
            "code_verifier": verifier,
        ])
    }

    private func authorizationURL(client: GoogleCalendarAPI.Client, redirect: URL, email: String?) -> URL {
        var url = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        url.queryItems = [
            .init(name: "client_id", value: client.client_id), .init(name: "response_type", value: "code"),
            .init(name: "redirect_uri", value: redirect.absoluteString), .init(name: "access_type", value: "offline"),
            .init(
                name: "scope",
                value:
                    "https://www.googleapis.com/auth/calendar.events.readonly https://www.googleapis.com/auth/userinfo.email"
            ),
            .init(name: "prompt", value: "select_account consent"), .init(name: "state", value: state),
            .init(name: "code_challenge", value: Self.base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))),
            .init(name: "code_challenge_method", value: "S256"),
        ]
        if let email { url.queryItems?.append(.init(name: "login_hint", value: email)) }
        return url.url!
    }

    private func read(_ connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192 - buffer.count) {
            [weak self] chunk, _, ended, error in
            MainActor.assumeIsolated {
                guard let self else { return connection.cancel() }
                let bytes = buffer + (chunk ?? Data())
                if let end = bytes.range(of: Data("\r\n\r\n".utf8)),
                    let header = String(data: bytes[..<end.lowerBound], encoding: .utf8)
                {
                    self.respond(connection, header: header)
                } else if ended || error != nil || bytes.count >= 8192 {
                    self.close(connection)
                } else {
                    self.read(connection, buffer: bytes)
                }
            }
        }
    }

    private func respond(_ connection: NWConnection, header: String) {
        let lines = header.components(separatedBy: "\r\n")
        let method = lines.first?.split(separator: " ") ?? []
        var result: Result<String, any Error>?
        if method.count == 3, method[0] == "GET", method[1].hasPrefix("/?"),
            let port = redirect?.port,
            lines.dropFirst().contains(where: { $0.lowercased() == "host: 127.0.0.1:\(port)" }),
            let items = URLComponents(string: String(method[1]))?.queryItems,
            items.filter({ $0.name == "state" }).map(\.value) == [state]
        {
            let codes = items.filter { $0.name == "code" }
            if items.contains(where: { $0.name == "error" }) {
                result = .failure(
                    items.contains(.init(name: "error", value: "access_denied"))
                        ? CancellationError() : GoogleCalendarAPI.Failure.unavailable)
            } else if codes.count == 1, let code = codes[0].value, !code.isEmpty {
                result = .success(code)
            }
        }
        let status = result == nil ? "400 Bad Request" : "200 OK"
        let body = result == nil ? "Invalid callback." : "Return to Ody to continue."
        let reply =
            "HTTP/1.1 \(status)\r\nConnection: close\r\nContent-Type: text/plain; charset=utf-8\r\nCache-Control: no-store\r\nContent-Length: \(body.utf8.count)\r\n\r\n\(body)"
        let outcome = result
        connection.send(
            content: Data(reply.utf8),
            completion: .contentProcessed { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.close(connection)
                    if let outcome { self?.finish(outcome) }
                }
            })
    }

    private func close(_ connection: NWConnection) {
        connections.removeAll { $0 === connection }
        connection.cancel()
    }

    private func finish(_ result: Result<String, any Error>) {
        guard let completion else { return }
        self.completion = nil
        timeout?.cancel()
        timeout = nil
        listener.cancel()
        for connection in connections { connection.cancel() }
        connections.removeAll()
        completion.resume(with: result)
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
