import CryptoKit
import Foundation

@MainActor
struct GoogleCalendarCredentials {
    typealias Token = PreviewCredentials.Token
    private let directory: URL

    init(directory: URL, profile: UUID) {
        self.directory = directory.appending(path: "GoogleCalendarPreviews").appending(path: profile.uuidString)
    }

    private func file(client: String) -> URL {
        let name = SHA256.hash(data: Data(client.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appending(component: name + ".json")
    }

    func accounts(client: String) throws -> [String: Token] {
        do {
            return try JSONDecoder().decode([String: Token].self, from: Data(contentsOf: file(client: client)))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return [:]
        }
    }

    func save(_ token: Token?, client: String, email: String) throws {
        var entries = try accounts(client: client)
        entries[email] = token
        try PreviewCredentials.write(entries, to: file(client: client))
    }

    func remove() throws {
        if FileManager.default.fileExists(atPath: directory.path) { try FileManager.default.removeItem(at: directory) }
    }
}
