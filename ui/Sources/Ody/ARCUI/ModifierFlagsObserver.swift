import AppKit

@MainActor
@Observable
final class ModifierFlagsObserver {
    static let shared = ModifierFlagsObserver()
    private(set) var modifierFlags = NSEvent.modifierFlags

    private init() {
        NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
            self.modifierFlags = event.modifierFlags
            return event
        }
    }
}
