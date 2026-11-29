import CryptoKit
import Foundation
import Security

struct GoogleCalendarCredentials {
    private let service: String

    init(directory: URL, profile: UUID) {
        let path = directory.standardizedFileURL.resolvingSymlinksInPath().path
        let namespace = Data(SHA256.hash(data: Data(path.utf8))).base64EncodedString()
        service = "org.oa.google-calendar.\(namespace).\(profile.uuidString)"
    }

    private var query: [CFString: Any] { [kSecClass: kSecClassGenericPassword, kSecAttrService: service] }

    func accounts(client: String) throws -> [String] {
        var query = query
        query[kSecAttrLabel] = client
        query[kSecReturnAttributes] = true
        query[kSecMatchLimit] = kSecMatchLimitAll
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return [] }
        guard status == errSecSuccess, let entries = result as? [[CFString: Any]] else {
            throw GoogleCalendarAPI.Failure.unavailable
        }
        let prefix = client + "/"
        return entries.compactMap { entry in
            guard let account = entry[kSecAttrAccount] as? String, account.hasPrefix(prefix) else { return nil }
            return String(account.dropFirst(prefix.count))
        }.sorted()
    }

    func read(client: String, email: String) throws -> String {
        var query = query
        query[kSecAttrAccount] = client + "/" + email
        query[kSecReturnData] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { throw GoogleCalendarAPI.Failure.reconnect }
        guard status == errSecSuccess, let data = result as? Data, let token = String(data: data, encoding: .utf8)
        else { throw GoogleCalendarAPI.Failure.unavailable }
        return token
    }

    func save(_ token: String, client: String, email: String) throws {
        var query = query
        query[kSecAttrAccount] = client + "/" + email
        let value = Data(token.utf8)
        var status = SecItemUpdate(query as CFDictionary, [kSecValueData: value] as CFDictionary)
        if status == errSecItemNotFound {
            query[kSecAttrLabel] = client
            query[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            query[kSecValueData] = value
            status = SecItemAdd(query as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw GoogleCalendarAPI.Failure.unavailable }
    }

    func remove(account: String? = nil) throws {
        var query = query
        query[kSecAttrAccount] = account
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw GoogleCalendarAPI.Failure.unavailable
        }
    }
}
