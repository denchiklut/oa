import CryptoKit
import Foundation
import Security

struct OutlookCredentials {
    typealias Token = PreviewCredentials.Token

    private let directory: URL
    private let legacyService: String

    init(directory: URL) {
        self.directory = directory.appending(path: "OutlookPreviews")
        let path = directory.standardizedFileURL.resolvingSymlinksInPath().path
        legacyService = "org.oa.outlook." + Data(SHA256.hash(data: Data(path.utf8))).base64EncodedString()
    }

    private func file(profile: UUID, account: String) -> URL {
        directory.appending(path: profile.uuidString)
            .appending(component: account.replacingOccurrences(of: "/", with: "_") + ".json")
    }

    func read(profile: UUID, account: String) throws -> Token? {
        do {
            let data = try Data(contentsOf: file(profile: profile, account: account))
            return try JSONDecoder().decode(Token?.self, from: data)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return try migrate(profile: profile, account: account)
        }
    }

    func save(_ token: Token?, profile: UUID, account: String) throws {
        try PreviewCredentials.write(token, to: file(profile: profile, account: account))
    }

    private func legacyQuery(_ profile: UUID) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "\(legacyService).\(profile.uuidString)"]
    }

    private func migrate(profile: UUID, account: String) throws -> Token? {
        var query = legacyQuery(profile)
        query[kSecAttrAccount] = account
        let token = try PreviewCredentials.legacyRefreshToken(query).map {
            Token(access: "", refresh: $0, expires: .distantPast)
        }
        // A JSON null remembers sign-out even if macOS denies cleanup of an old item.
        try save(token, profile: profile, account: account)
        if token != nil { try PreviewCredentials.deleteLegacy(query) }
        return token
    }

    func removeProfile(_ id: UUID) {
        do {
            let folder = directory.appending(path: id.uuidString)
            if FileManager.default.fileExists(atPath: folder.path) { try FileManager.default.removeItem(at: folder) }
            try PreviewCredentials.deleteLegacy(legacyQuery(id))
        } catch {
            NSLog("Oa could not remove the deleted profile’s Outlook credentials.")
        }
    }
}
