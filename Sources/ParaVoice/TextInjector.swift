import AppKit
import ApplicationServices
import Carbon
import Foundation

enum InjectionMode {
    case clipboard
    case keystroke
}

struct TextInjector {
    static func recommendedMode(for bundleIdentifier: String) -> InjectionMode {
        return .clipboard
    }

    func inject(text: String, mode: InjectionMode, sourceBundleIdentifier: String) throws {
        guard !text.isEmpty else {
            throw NSError(domain: "ParaVoice", code: 4, userInfo: [NSLocalizedDescriptionKey: "No text to paste"])
        }
        guard AXIsProcessTrusted() else {
            throw NSError(domain: "ParaVoice", code: 2, userInfo: [NSLocalizedDescriptionKey: "Accessibility access required"])
        }
        guard !isFocusedFieldSecure() else {
            throw NSError(domain: "ParaVoice", code: 3, userInfo: [NSLocalizedDescriptionKey: "Secure text field detected"])
        }

        switch mode {
        case .clipboard:
            try injectViaClipboard(text: text)
        case .keystroke:
            injectViaKeystrokes(text: text)
        }
    }

    private func injectViaClipboard(text: String) throws {
        let pasteboard = NSPasteboard.general
        let previous = pasteboard.pasteboardItems?.map { item in
            PasteboardSnapshot(types: item.types, strings: item.types.compactMap { type in
                item.string(forType: type).map { (type, $0) }
            })
        } ?? []

        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        AppLog.write("Clipboard set for paste: chars=\(text.count)")

        try postCommandV()
        AppLog.write("Command-V posted")

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            pasteboard.clearContents()
            for snapshot in previous {
                let item = NSPasteboardItem()
                for (type, string) in snapshot.strings {
                    item.setString(string, forType: type)
                }
                pasteboard.writeObjects([item])
            }
        }
    }

    private func injectViaKeystrokes(text: String) {
        guard let source = CGEventSource(stateID: .hidSystemState) else { return }

        for scalar in text.unicodeScalars {
            var value = UInt16(scalar.value)
            let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true)
            keyDown?.keyboardSetUnicodeString(stringLength: 1, unicodeString: &value)
            keyDown?.post(tap: .cghidEventTap)

            let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false)
            keyUp?.keyboardSetUnicodeString(stringLength: 1, unicodeString: &value)
            keyUp?.post(tap: .cghidEventTap)
        }
    }

    private func postCommandV() throws {
        guard let source = CGEventSource(stateID: .hidSystemState) else {
            throw NSError(domain: "ParaVoice", code: 1, userInfo: [NSLocalizedDescriptionKey: "Unable to create event source"])
        }

        let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true)
        down?.flags = .maskCommand
        down?.post(tap: .cghidEventTap)

        let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false)
        up?.flags = .maskCommand
        up?.post(tap: .cghidEventTap)
    }

    private func isFocusedFieldSecure() -> Bool {
        let systemWideElement = AXUIElementCreateSystemWide()
        var focusedObject: AnyObject?
        let result = AXUIElementCopyAttributeValue(systemWideElement, kAXFocusedUIElementAttribute as CFString, &focusedObject)
        guard result == .success, let focusedElement = focusedObject else {
            return false
        }

        let uiElement = focusedElement as! AXUIElement
        var subroleObject: AnyObject?
        if AXUIElementCopyAttributeValue(uiElement, kAXSubroleAttribute as CFString, &subroleObject) == .success,
           let subrole = subroleObject as? String,
           subrole == kAXSecureTextFieldSubrole as String {
            return true
        }

        return false
    }
}

private struct PasteboardSnapshot {
    let types: [NSPasteboard.PasteboardType]
    let strings: [(NSPasteboard.PasteboardType, String)]
}
