import CryptoKit
import Foundation
import Security

@MainActor
struct GoogleCalendarCredentials {
    typealias Token = PreviewCredentials.Token
    private let directory: URL
    private let service: String

    init(directory: URL, profile: UUID) {
        self.directory = directory.appending(path: "GoogleCalendarPreviews").appending(path: profile.uuidString)
        let path = directory.standardizedFileURL.resolvingSymlinksInPath().path
        let namespace = Data(SHA256.hash(data: Data(path.utf8))).base64EncodedString()
        service = "org.oa.google-calendar.\(namespace).\(profile.uuidString)"
    }

    private var legacyQuery: [CFString: Any] { [kSecClass: kSecClassGenericPassword, kSecAttrService: service] }

    private func file(client: String) -> URL {
        let name = SHA256.hash(data: Data(client.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appending(component: name + ".json")
    }

    func accounts(client: String) throws -> [String: Token] {
        let url = file(client: client)
        do {
            return try JSONDecoder().decode([String: Token].self, from: Data(contentsOf: url))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return try migrate(client: client, to: url)
        }
    }

    private func migrate(client: String, to url: URL) throws -> [String: Token] {
        var query = legacyQuery
        query[kSecAttrLabel] = client
        query[kSecReturnAttributes] = true
        query[kSecMatchLimit] = kSecMatchLimitAll
        let matches = try PreviewCredentials.legacyLookup(query) as? [[CFString: Any]] ?? []
        let prefix = client + "/"
        var accounts = [String: Token]()
        var migrated = [[CFString: Any]]()
        for entry in matches {
            guard let account = entry[kSecAttrAccount] as? String, account.hasPrefix(prefix) else { continue }
            var item = legacyQuery
            item[kSecAttrAccount] = account
            let refresh = try PreviewCredentials.legacyRefreshToken(item)
            accounts[String(account.dropFirst(prefix.count))] = Token(
                access: "", refresh: refresh, expires: .distantPast)
            if refresh != nil { migrated.append(item) }
        }
        // Commit all accounts before deleting any legacy token. An empty file also remembers the last sign-out.
        try PreviewCredentials.write(accounts, to: url)
        for item in migrated { try PreviewCredentials.deleteLegacy(item) }
        return accounts
    }

    func save(_ token: Token?, client: String, email: String) throws {
        var entries = try accounts(client: client)
        entries[email] = token
        try PreviewCredentials.write(entries, to: file(client: client))
    }

    func remove() throws {
        if FileManager.default.fileExists(atPath: directory.path) { try FileManager.default.removeItem(at: directory) }
        try PreviewCredentials.deleteLegacy(legacyQuery)
    }
}
