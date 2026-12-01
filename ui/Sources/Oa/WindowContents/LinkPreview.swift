import SwiftUI

enum StatusTextTreatment { case regular, little, peek }

struct LinkPreview: View {
    let url: URL
    let treatment: StatusTextTreatment
    @Environment(\.windowTheme) private var theme
    @Environment(\.windowColorScheme) private var scheme
    @State private var modifiers: NSEvent.ModifierFlags = []
    @State private var monitor: Any?

    var body: some View {
        label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(ink)
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(theme.semanticColorPalette[scheme].background.color, in: Capsule())
            .overlay { Capsule().strokeBorder(ink.opacity(0.2)) }
            .padding(10)
            .allowsHitTesting(false)
            .onAppear {
                updateModifiers(NSEvent.modifierFlags)
                monitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
                    updateModifiers(event.modifierFlags)
                    return event
                }
            }
            .onDisappear {
                if let monitor { NSEvent.removeMonitor(monitor) }
                monitor = nil
            }
    }

    private var ink: Color { scheme == .dark ? .white : .black }

    private var label: Text {
        var parts = URLComponents(url: url, resolvingAgainstBaseURL: true)
        parts?.user = nil
        parts?.password = nil
        let address = parts?.string ?? url.absoluteString
        if let outcome {
            var phrase = AttributedString(outcome.displayValue)
            phrase.foregroundColor = ink.opacity(0.7)
            if let range = phrase.range(of: outcome.url.absoluteString) { phrase[range].foregroundColor = ink }
            return Text(phrase)
        }
        return Text(verbatim: address.hasPrefix("https://") ? String(address.dropFirst(8)) : address)
    }

    private var outcome: LinkExplainedOutcome? {
        let isLittleEnabled = LittleBrowserPreferences.opensOnOptionCommandClick
        return switch treatment {
        case .regular:
            LinkExplainedOutcome.makeOnClick(
                url, modifiers, isLittleEnabled: isLittleEnabled,
                isPeekEnabled: !UserDefaults.standard.bool(forKey: "disableShiftClickToOpenLinksInModal"))
        case .little: LinkExplainedOutcome.makeOnClickInLittle(url, modifiers)
        case .peek: LinkExplainedOutcome.makeOnClickInPeek(url, modifiers, isLittleEnabled: isLittleEnabled)
        }
    }

    private func updateModifiers(_ flags: NSEvent.ModifierFlags) {
        modifiers = flags.intersection([.shift, .command, .option, .control])
    }
}
