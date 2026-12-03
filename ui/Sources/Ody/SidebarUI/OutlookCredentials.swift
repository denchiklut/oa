import Foundation

struct OutlookCredentials {
    typealias Token = PreviewCredentials.Token

    private let directory: URL

    init(directory: URL) {
        self.directory = directory.appending(path: "OutlookPreviews")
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
            return nil
        }
    }

    func save(_ token: Token?, profile: UUID, account: String) throws {
        try PreviewCredentials.write(token, to: file(profile: profile, account: account))
    }

    func removeProfile(_ id: UUID) {
        do {
            let folder = directory.appending(path: id.uuidString)
            if FileManager.default.fileExists(atPath: folder.path) { try FileManager.default.removeItem(at: folder) }
        } catch {
            NSLog("Ody could not remove the deleted profile’s Outlook credentials.")
        }
    }
}
