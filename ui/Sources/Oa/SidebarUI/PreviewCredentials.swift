import Foundation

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
}
