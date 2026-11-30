import CryptoKit
import Foundation
import Security

struct OutlookCredentials {
    struct Token: Codable {
        let access: String
        let refresh: String?
        let expires: Date
    }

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
        let url = file(profile: profile, account: account)
        let folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        // mkstemp creates the file with mode 0600 before any token bytes are written.
        var template = Array(folder.appending(component: ".outlook-XXXXXX").path.utf8CString)
        let fd = mkstemp(&template)
        guard fd >= 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
        defer { unlink(template) }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        try handle.write(contentsOf: JSONEncoder().encode(token))
        try handle.close()
        guard rename(template, url.path) == 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
    }

    private func legacyQuery(_ profile: UUID) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "\(legacyService).\(profile.uuidString)"]
    }

    // Older builds wrote to the file-based login Keychain. Suppress its ACL and unlock dialogs during migration.
    private func withoutLegacyPrompts<T>(_ operation: () throws -> T) throws -> T {
        var previous = DarwinBoolean(false)
        guard SecKeychainGetUserInteractionAllowed(&previous) == errSecSuccess,
            SecKeychainSetUserInteractionAllowed(false) == errSecSuccess
        else { throw OutlookAuthorization.Failure.unavailable }
        defer { SecKeychainSetUserInteractionAllowed(previous.boolValue) }
        return try operation()
    }

    private func migrate(profile: UUID, account: String) throws -> Token? {
        var query = legacyQuery(profile)
        query[kSecAttrAccount] = account
        var lookup = query
        lookup[kSecReturnData] = true
        var value: CFTypeRef?
        let status = try withoutLegacyPrompts { SecItemCopyMatching(lookup as CFDictionary, &value) }
        let token: Token?
        switch status {
        case errSecSuccess:
            guard let data = value as? Data, let refresh = String(data: data, encoding: .utf8), !refresh.isEmpty
            else { throw OutlookAuthorization.Failure.unavailable }
            token = Token(access: "", refresh: refresh, expires: .distantPast)
        case errSecItemNotFound, errSecInteractionNotAllowed, errSecAuthFailed, errSecUserCanceled:
            token = nil
        default:
            throw OutlookAuthorization.Failure.unavailable
        }
        // A JSON null remembers sign-out even if macOS denies cleanup of an old item.
        try save(token, profile: profile, account: account)
        if token != nil { try deleteLegacy(query) }
        return token
    }

    private func deleteLegacy(_ query: [CFString: Any]) throws {
        let status = try withoutLegacyPrompts { SecItemDelete(query as CFDictionary) }
        if status != errSecSuccess && status != errSecItemNotFound {
            NSLog("Oa: deleting legacy Outlook credentials returned %d", status)
        }
    }

    func removeProfile(_ id: UUID) {
        do {
            let folder = directory.appending(path: id.uuidString)
            if FileManager.default.fileExists(atPath: folder.path) { try FileManager.default.removeItem(at: folder) }
            try deleteLegacy(legacyQuery(id))
        } catch {
            NSLog("Oa could not remove the deleted profile’s Outlook credentials.")
        }
    }
}
