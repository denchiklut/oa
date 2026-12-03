import CryptoKit
import Foundation

@MainActor
struct OutlookAuthorization {
    enum Failure: Error { case unavailable, signedOut }
    struct Token: Decodable {
        let access_token: String
        let refresh_token: String?
        let expires_in: Int
    }

    static let session = URLSession(configuration: .ephemeral)
    static let clientID = (Bundle.main.object(forInfoDictionaryKey: "OdyOutlookClientID") as? String)
        .flatMap(UUID.init(uuidString:))?.uuidString
    static let redirect = URL(string: "https://login.microsoftonline.com/common/oauth2/nativeclient")!
    private let mailbox: OutlookMailbox
    private let service: OutlookService
    private let applicationID: String
    private let verifier = Self.base64URL(Data((0..<32).map { _ in UInt8.random(in: .min ... .max) }))
    private let state = UUID().uuidString

    init?(mailbox: OutlookMailbox, service: OutlookService) {
        guard let clientID = Self.clientID else { return nil }
        self.service = service
        self.mailbox = mailbox
        applicationID = clientID
    }

    var url: URL {
        let challenge = Self.base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
        var request = URLComponents(
            url: mailbox.authority.appending(path: "authorize"), resolvingAgainstBaseURL: false)!
        request.queryItems = [
            .init(name: "client_id", value: applicationID),
            .init(name: "redirect_uri", value: Self.redirect.absoluteString),
            .init(name: "scope", value: service.scope),
            .init(name: "response_type", value: "code"), .init(name: "response_mode", value: "query"),
            .init(name: "state", value: state),
            .init(name: "code_challenge", value: challenge), .init(name: "code_challenge_method", value: "S256"),
        ]
        return request.url!
    }

    static func get(_ url: URL, token: String, prefer: String? = nil) async throws -> Data {
        var request = URLRequest(url: url)
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue(prefer, forHTTPHeaderField: "Prefer")
        let (data, response) = try await session.data(for: request)
        try Task.checkCancellation()
        let status = (response as? HTTPURLResponse)?.statusCode
        if status == 401 { throw Failure.signedOut }
        guard status == 200 else { throw Failure.unavailable }
        return data
    }

    static func isCallback(_ url: URL) -> Bool {
        url.scheme == redirect.scheme && url.host == redirect.host && url.port == nil && url.user == nil
            && url.password == nil && url.path == redirect.path
    }

    func token(from callback: URL) async throws -> Token {
        guard Self.isCallback(callback),
            let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems,
            items.filter({ $0.name == "state" }).map(\.value) == [state]
        else { throw Failure.unavailable }
        if items.contains(where: { $0.name == "error" && $0.value == "access_denied" }) {
            throw CancellationError()
        }
        let codes = items.filter { $0.name == "code" }
        guard codes.count == 1, let code = codes.first?.value, !code.isEmpty else { throw Failure.unavailable }
        return try await Self.exchange(
            mailbox: mailbox, clientID: applicationID,
            fields: [
                "grant_type": "authorization_code", "code": code, "redirect_uri": Self.redirect.absoluteString,
                "code_verifier": verifier,
            ])
    }

    static func exchange(mailbox: OutlookMailbox, clientID: String, fields: [String: String]) async throws -> Token {
        var form = URLComponents()
        form.queryItems =
            fields.map { URLQueryItem(name: $0.key, value: $0.value) } + [.init(name: "client_id", value: clientID)]
        var request = URLRequest(url: mailbox.authority.appending(path: "token"))
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = form.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            struct OAuthError: Decodable { let error: String }
            if (try? JSONDecoder().decode(OAuthError.self, from: data).error) == "invalid_grant" {
                throw Failure.signedOut
            }
            throw Failure.unavailable
        }
        return try JSONDecoder().decode(Token.self, from: data)
    }

    private static func base64URL(_ bytes: Data) -> String {
        bytes.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}
