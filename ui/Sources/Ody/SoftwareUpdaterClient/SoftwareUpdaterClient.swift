import Foundation

/// Arc's `AppUpdate`.
struct AppUpdate: Equatable {
    var title: String
    var bundleVersion: String
    var displayVersionString: String
}

/// Arc's `SoftwareUpdaterClient`, cut to what the update banner needs. Arc's wraps Sparkle. Ody has no feed yet, so
/// the one it runs with is disabled and reports nothing.
struct SoftwareUpdaterClient: Sendable {
    enum DelegateAction: Sendable {
        case didDownloadUpdate(AppUpdate)
    }

    var isDisabled: @Sendable () -> Bool
    var delegate: @Sendable () -> AsyncStream<DelegateAction>
    var installAndQuit: @MainActor @Sendable () async -> Bool

    static let disabled = SoftwareUpdaterClient(
        isDisabled: { true }, delegate: { AsyncStream { $0.finish() } }, installAndQuit: { false })
}
