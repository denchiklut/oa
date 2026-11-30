import Foundation
import Security

enum PreviewCredentials {
    struct Token: Codable {
        let access: String
        let refresh: String?
        let expires: Date
    }

    static func write(_ value: some Encodable, to url: URL) throws {
        let folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        // mkstemp creates the file with mode 0600 before any token bytes are written.
        var template = Array(folder.appending(component: ".preview-XXXXXX").path.utf8CString)
        let fd = mkstemp(&template)
        guard fd >= 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
        defer { unlink(template) }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        try handle.write(contentsOf: JSONEncoder().encode(value))
        try handle.close()
        guard rename(template, url.path) == 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
    }

    // Older builds wrote to the file-based login Keychain. Suppress its ACL and unlock dialogs during migration.
    private static func withoutLegacyPrompts<T>(_ operation: () -> T) throws -> T {
        var previous = DarwinBoolean(false)
        guard SecKeychainGetUserInteractionAllowed(&previous) == errSecSuccess,
            SecKeychainSetUserInteractionAllowed(false) == errSecSuccess
        else { throw CocoaError(.fileReadNoPermission) }
        defer { SecKeychainSetUserInteractionAllowed(previous.boolValue) }
        return operation()
    }

    static func legacyLookup(_ query: [CFString: Any]) throws -> CFTypeRef? {
        var value: CFTypeRef?
        let status = try withoutLegacyPrompts { SecItemCopyMatching(query as CFDictionary, &value) }
        switch status {
        case errSecSuccess: return value
        case errSecItemNotFound, errSecInteractionNotAllowed, errSecAuthFailed, errSecUserCanceled: return nil
        default: throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
    }

    static func legacyRefreshToken(_ query: [CFString: Any]) throws -> String? {
        var lookup = query
        lookup[kSecReturnData] = true
        guard let value = try legacyLookup(lookup) else { return nil }
        guard let data = value as? Data, let refresh = String(data: data, encoding: .utf8), !refresh.isEmpty
        else { throw CocoaError(.fileReadCorruptFile) }
        return refresh
    }

    static func deleteLegacy(_ query: [CFString: Any]) throws {
        let status = try withoutLegacyPrompts { SecItemDelete(query as CFDictionary) }
        if status != errSecSuccess && status != errSecItemNotFound {
            NSLog("Oa: deleting legacy preview credentials returned %d", status)
        }
    }
}
