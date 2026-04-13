import AppKit
import Carbon
import Foundation

struct GoogleSheetsCaptureConfiguration: Sendable {
    let sheetURL: URL
    let includeTimestamp: Bool
    let includeMachineReadableMetadata: Bool
    let returnFocusToPreviousApp: Bool
}

struct GoogleSheetsCaptureRecord: Codable, Sendable {
    let text: String
    let capturedAt: String
    let type: String
    let source: String
}

enum GoogleSheetsCaptureError: LocalizedError {
    case invalidSheetURL
    case chromeNotInstalled
    case chromeAutomationFailed

    var errorDescription: String? {
        switch self {
        case .invalidSheetURL:
            return "Configure a valid Google Sheet URL in Settings."
        case .chromeNotInstalled:
            return "Google Chrome is required for sheet capture mode."
        case .chromeAutomationFailed:
            return "Unable to target the configured Chrome sheet tab."
        }
    }
}

struct GoogleSheetsCaptureManager {
    func sendCapture(
        text: String,
        configuration: GoogleSheetsCaptureConfiguration,
        previousAppBundleIdentifier: String?
    ) async throws {
        let sourceApp = previousAppBundleIdentifier ?? "unknown"
        let row = try makeTSVRow(text: text, includeTimestamp: configuration.includeTimestamp, includeMachineReadableMetadata: configuration.includeMachineReadableMetadata)

        try activateChromeTab(url: configuration.sheetURL)
        try await Task.sleep(for: .milliseconds(500))
        try pasteCaptureRow(row)

        if configuration.returnFocusToPreviousApp,
           let previousAppBundleIdentifier,
           let previousApp = NSRunningApplication.runningApplications(withBundleIdentifier: previousAppBundleIdentifier).first {
            try await Task.sleep(for: .milliseconds(250))
            previousApp.activate()
            AppLog.write("Returned focus to previous app: \(sourceApp)")
        }
    }

    private func makeTSVRow(
        text: String,
        includeTimestamp: Bool,
        includeMachineReadableMetadata: Bool
    ) throws -> String {
        let capturedAt = ISO8601DateFormatter().string(from: Date())
        let readableTimestamp = Date.now.formatted(date: .numeric, time: .shortened)

        var columns: [String] = []
        if includeTimestamp {
            columns.append(readableTimestamp)
        }

        columns.append(text)
        columns.append("capture")
        columns.append("desktop")

        if includeMachineReadableMetadata {
            let record = GoogleSheetsCaptureRecord(
                text: text,
                capturedAt: capturedAt,
                type: "capture",
                source: "desktop"
            )
            let data = try JSONEncoder().encode(record)
            columns.append(String(data: data, encoding: .utf8) ?? "{}")
        }

        return columns.joined(separator: "\t")
    }

    private func activateChromeTab(url: URL) throws {
        guard NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.Chrome") != nil else {
            throw GoogleSheetsCaptureError.chromeNotInstalled
        }

        let targetURL = Self.sheetAutomationURL(from: url).absoluteString.replacingOccurrences(of: "\"", with: "\\\"")
        let script = """
        tell application "Google Chrome"
            activate
            set targetUrl to "\(targetURL)"
            set foundTab to false
            repeat with w in windows
                repeat with t in tabs of w
                    if URL of t starts with targetUrl then
                        set active tab index of w to (index of t)
                        set index of w to 1
                        set foundTab to true
                        exit repeat
                    end if
                end repeat
                if foundTab then exit repeat
            end repeat
            if foundTab is false then
                if (count of windows) is 0 then
                    make new window
                end if
                tell front window
                    make new tab with properties {URL:targetUrl}
                    set active tab index to (count of tabs)
                end tell
            end if
        end tell
        """

        var error: NSDictionary?
        let appleScript = NSAppleScript(source: script)
        appleScript?.executeAndReturnError(&error)

        if error != nil {
            AppLog.write("Chrome tab activation failed: \(String(describing: error))")
            throw GoogleSheetsCaptureError.chromeAutomationFailed
        }

        AppLog.write("Chrome sheet tab activated")
    }

    private func pasteCaptureRow(_ row: String) throws {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(row, forType: .string)

        AppLog.write("Google Sheets row prepared for paste")

        try postKey(CGKeyCode(kVK_DownArrow), flags: .maskCommand)
        try postKey(CGKeyCode(kVK_DownArrow))
        try postKey(CGKeyCode(kVK_ANSI_V), flags: .maskCommand)

        AppLog.write("Google Sheets paste sequence posted")
    }

    private func postKey(_ keyCode: CGKeyCode, flags: CGEventFlags = []) throws {
        guard let source = CGEventSource(stateID: .hidSystemState) else {
            throw GoogleSheetsCaptureError.chromeAutomationFailed
        }

        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true)
        keyDown?.flags = flags
        keyDown?.post(tap: .cghidEventTap)

        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        keyUp?.flags = flags
        keyUp?.post(tap: .cghidEventTap)
    }

    private static func sheetAutomationURL(from url: URL) -> URL {
        var absolute = url.absoluteString
        if absolute.contains("#") {
            if !absolute.contains("range=A:A") {
                absolute += "&range=A:A"
            }
        } else {
            absolute += "#gid=0&range=A:A"
        }
        return URL(string: absolute) ?? url
    }
}
