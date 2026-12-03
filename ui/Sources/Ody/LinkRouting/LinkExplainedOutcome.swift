import AppKit

enum LinkOutcome {
    case opensNewBackgroundTab, opensNewForegroundTab, opensNewWindow, opensInPeek, opensSplitView, opensLittle
}

/// Arc's `LinkRouting.LinkExplainedOutcome`: what a click on a link does with the held modifiers, in words.
struct LinkExplainedOutcome: Equatable {
    let outcome: LinkOutcome
    let url: URL

    var displayValue: String {
        let address = url.absoluteString
        return switch outcome {
        case .opensNewBackgroundTab: "Open \(address) in a new tab"
        case .opensNewForegroundTab: "Open \(address) in a new tab and focus it"
        case .opensNewWindow: "Open \(address) in a new window"
        case .opensInPeek: "Open \(address) in Peek"
        case .opensSplitView: "Open \(address) in Split View"
        case .opensLittle: "Open \(address) in Little Ody"
        }
    }

    // As Arc's tables: each row asks that its modifiers are held, not that no others are, top to bottom.
    static func makeOnClick(
        _ url: URL, _ flags: NSEvent.ModifierFlags, isLittleEnabled: Bool, isPeekEnabled: Bool
    ) -> Self? {
        let outcome: LinkOutcome? =
            if flags.isSuperset(of: [.command, .shift]) {
                .opensNewForegroundTab
            } else if flags.isSuperset(of: [.command, .option]) {
                isLittleEnabled ? .opensLittle : .opensSplitView
            } else if flags.contains(.shift) {
                isPeekEnabled ? .opensInPeek : .opensNewWindow
            } else if flags.contains(.option) {
                .opensSplitView
            } else if flags.contains(.command) {
                .opensNewBackgroundTab
            } else {
                nil
            }
        return outcome.map { Self(outcome: $0, url: url) }
    }

    static func makeOnClickInLittle(_ url: URL, _ flags: NSEvent.ModifierFlags) -> Self? {
        if flags.isSuperset(of: [.command, .shift]) { return nil }
        if flags.isSuperset(of: [.command, .option]) { return Self(outcome: .opensLittle, url: url) }
        return flags.contains(.shift) ? Self(outcome: .opensNewWindow, url: url) : nil
    }

    static func makeOnClickInPeek(_ url: URL, _ flags: NSEvent.ModifierFlags, isLittleEnabled: Bool) -> Self? {
        makeOnClick(url, flags, isLittleEnabled: isLittleEnabled, isPeekEnabled: false)
    }
}
