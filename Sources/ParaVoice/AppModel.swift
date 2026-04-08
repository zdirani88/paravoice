import AppKit
import AVFoundation
import Foundation
import SwiftUI

enum RecordingMode: String {
    case dictation
    case capture
}

enum DictationStatus: Equatable {
    case idle
    case recordingDictation
    case recordingCapture
    case processing
    case sendingCapture
    case done(String)
    case sentToSlack
    case failed(String)
    case paused

    var label: String {
        switch self {
        case .idle:
            return "Ready"
        case .recordingDictation:
            return "Listening..."
        case .recordingCapture:
            return "Capturing for Slack..."
        case .processing:
            return "Transcribing..."
        case .sendingCapture:
            return "Sending to Slack..."
        case .done:
            return "Done"
        case .sentToSlack:
            return "Sent to Slack"
        case let .failed(message):
            return message
        case .paused:
            return "Paused"
        }
    }

    var symbolName: String {
        switch self {
        case .idle:
            return "mic"
        case .recordingDictation:
            return "record.circle.fill"
        case .recordingCapture:
            return "paperplane.circle.fill"
        case .processing:
            return "bolt.fill"
        case .sendingCapture:
            return "paperplane.fill"
        case .done:
            return "checkmark.circle.fill"
        case .sentToSlack:
            return "checkmark.circle.fill"
        case .failed:
            return "exclamationmark.triangle.fill"
        case .paused:
            return "pause.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .idle:
            return .secondary
        case .recordingDictation:
            return .red
        case .recordingCapture:
            return .orange
        case .processing:
            return .yellow
        case .sendingCapture:
            return .yellow
        case .done:
            return .green
        case .sentToSlack:
            return .green
        case .failed:
            return .orange
        case .paused:
            return .gray
        }
    }
}

@MainActor
final class AppModel: ObservableObject {
    @Published var status: DictationStatus = .idle
    @Published var lastTranscript = ""
    @Published var microphoneAuthorized = false
    @Published var accessibilityAuthorized = false
    @Published var setupMessage = ""
    @Published var slackWebhookInput = ""
    @Published var slackWebhookConfigured = false

    @AppStorage("hotkeyMode") var hotkeyMode = "hold"
    @AppStorage("injectionMode") var injectionMode = "auto"
    @AppStorage("soundEffectsEnabled") var soundEffectsEnabled = false
    @AppStorage("autoLaunchEnabled") var autoLaunchEnabled = false
    @AppStorage("slackCaptureEnabled") var slackCaptureEnabled = true
    @AppStorage("slackDestinationLabel") var slackDestinationLabel = "Personal Slack Inbox"
    @AppStorage("slackConfirmationNotification") var slackConfirmationNotification = true
    @AppStorage("slackKeepLocalBackup") var slackKeepLocalBackup = true
    @AppStorage("slackIncludeTimestamp") var slackIncludeTimestamp = true
    @AppStorage("slackIncludeMetadata") var slackIncludeMetadata = true

    let audioCapture = AudioCaptureService()
    let textInjector = TextInjector()
    let historyStore = HistoryStore()
    let slackCaptureManager = SlackCaptureManager()
    lazy var hotkeyMonitor = GlobalHotkeyMonitor(appModel: self)
    lazy var transcriber: SpeechTranscribing = FluidAudioSpeechTranscriber { [weak self] message in
        Task { @MainActor in
            self?.setupMessage = message
        }
    }
    private var activeRecordingMode: RecordingMode?

    init() {}

    func launch() {
        microphoneAuthorized = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        accessibilityAuthorized = AXIsProcessTrusted()
        refreshSlackWebhookState()
        setupMessage = makeSetupMessage()
        AppLog.write("Launch: microphoneAuthorized=\(microphoneAuthorized) accessibilityAuthorized=\(accessibilityAuthorized)")
        hotkeyMonitor.start()
    }

    func requestMicrophonePermission() {
        AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
            Task { @MainActor in
                self?.microphoneAuthorized = granted
                self?.setupMessage = self?.makeSetupMessage() ?? ""
            }
        }
    }

    func requestAccessibilityPermission() {
        let promptKey = "AXTrustedCheckOptionPrompt" as CFString
        let options = [promptKey: true] as CFDictionary
        accessibilityAuthorized = AXIsProcessTrustedWithOptions(options)
        setupMessage = makeSetupMessage()
    }

    func togglePause() {
        status = status == .paused ? .idle : .paused
    }

    func startDictation() {
        startRecording(mode: .dictation)
    }

    func stopDictationAndTranscribe() {
        stopRecording(mode: .dictation)
    }

    func startSlackCapture() {
        guard slackCaptureEnabled else {
            status = .failed("Slack capture is disabled")
            return
        }

        guard slackWebhookURL() != nil else {
            status = .failed("Configure Slack webhook")
            setupMessage = "Open Settings and save a Slack webhook URL."
            return
        }

        startRecording(mode: .capture)
    }

    func stopSlackCaptureAndSend() {
        stopRecording(mode: .capture)
    }

    func saveSlackWebhook() {
        let trimmed = slackWebhookInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            status = .failed("Slack webhook is empty")
            return
        }

        do {
            try KeychainStore.set(trimmed, account: "slackWebhookURL")
            slackWebhookConfigured = true
            setupMessage = makeSetupMessage()
            AppLog.write("Slack webhook saved to Keychain")
        } catch {
            status = .failed(error.localizedDescription)
        }
    }

    func refreshSlackWebhookState() {
        if let stored = KeychainStore.get(account: "slackWebhookURL") {
            slackWebhookInput = stored
            slackWebhookConfigured = true
        } else {
            slackWebhookInput = ""
            slackWebhookConfigured = false
        }
    }

    func transcribeManualSample() {
        if activeRecordingMode == .dictation {
            stopDictationAndTranscribe()
        } else {
            startDictation()
        }
    }

    private func startRecording(mode: RecordingMode) {
        guard status != .recordingDictation,
              status != .recordingCapture,
              status != .processing,
              status != .sendingCapture,
              status != .paused else {
            return
        }

        guard microphoneAuthorized else {
            status = .failed("Microphone access required")
            requestMicrophonePermission()
            return
        }

        do {
            try audioCapture.start()
            activeRecordingMode = mode
            status = mode == .dictation ? .recordingDictation : .recordingCapture
            AppLog.write("Recording started: mode=\(mode.rawValue)")
        } catch {
            status = .failed(error.localizedDescription)
            AppLog.write("Recording failed to start: \(error.localizedDescription)")
        }
    }

    private func stopRecording(mode: RecordingMode) {
        guard activeRecordingMode == mode else {
            return
        }

        let recording = audioCapture.stop()
        status = .processing
        setupMessage = "Processing \(String(format: "%.1f", recording.duration))s recording..."
        AppLog.write("Recording stopped: mode=\(mode.rawValue) duration=\(recording.duration)s samples=\(recording.samples.count) sampleRate=\(recording.sampleRate)")

        Task {
            do {
                let startedAt = Date()
                let transcript = try await transcriber.transcribe(recording: recording)
                guard !transcript.isEmpty else {
                    status = .failed("No speech detected")
                    setupMessage = "No speech detected. Try a longer phrase closer to the mic."
                    AppLog.write("Transcription returned empty text")
                    return
                }
                let latencyMs = Int(Date().timeIntervalSince(startedAt) * 1_000)
                AppLog.write("Transcription succeeded: chars=\(transcript.count) latencyMs=\(latencyMs) text=\(transcript)")
                switch mode {
                case .dictation:
                    try await injectAndPersist(transcript: transcript, latencyMs: latencyMs)
                    status = .done(transcript)
                case .capture:
                    try await sendCaptureAndPersist(transcript: transcript, latencyMs: latencyMs)
                    status = .sentToSlack
                }
                lastTranscript = transcript
                setupMessage = makeSetupMessage()
                scheduleReset()
            } catch {
                status = .failed(error.localizedDescription)
                setupMessage = error.localizedDescription
                AppLog.write("Dictation failed: \(error.localizedDescription)")
            }

            activeRecordingMode = nil
        }
    }

    private func sendCaptureAndPersist(transcript: String, latencyMs: Int) async throws {
        status = .sendingCapture
        setupMessage = "Sending capture to Slack..."
        guard let webhookURL = slackWebhookURL() else {
            throw SlackSendError.invalidWebhook
        }

        let config = SlackCaptureConfiguration(
            webhookURL: webhookURL,
            destinationLabel: slackDestinationLabel,
            includeTimestamp: slackIncludeTimestamp,
            includeMachineReadableMetadata: slackIncludeMetadata
        )

        let sourceApp = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "unknown"

        do {
            try await slackCaptureManager.sendCapture(text: transcript, configuration: config)
            historyStore.insert(
                text: transcript,
                latencyMs: latencyMs,
                sourceApp: sourceApp,
                mode: .capture,
                destination: "slack",
                sendStatus: "sent",
                retryCount: 0
            )
            AppLog.write("Slack capture persisted as sent")
        } catch {
            historyStore.insert(
                text: transcript,
                latencyMs: latencyMs,
                sourceApp: sourceApp,
                mode: .capture,
                destination: "slack",
                sendStatus: "failed",
                retryCount: 0
            )
            AppLog.write("Slack capture persisted as failed")
            throw error
        }
    }

    private func slackWebhookURL() -> URL? {
        guard let value = KeychainStore.get(account: "slackWebhookURL"),
              let url = URL(string: value),
              let scheme = url.scheme,
              scheme.lowercased() == "https" else {
            return nil
        }

        return url
    }

    private func injectAndPersist(transcript: String, latencyMs: Int) async throws {
        let mode = preferredInjectionMode()
        let sourceApp = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "unknown"
        AppLog.write("Injecting text: sourceApp=\(sourceApp) mode=\(mode) chars=\(transcript.count)")
        try textInjector.inject(text: transcript, mode: mode, sourceBundleIdentifier: sourceApp)
        AppLog.write("Injection completed")
        historyStore.insert(
            text: transcript,
            latencyMs: latencyMs,
            sourceApp: sourceApp,
            mode: .dictation,
            destination: "cursor",
            sendStatus: "sent",
            retryCount: 0
        )
    }

    private func preferredInjectionMode() -> InjectionMode {
        switch injectionMode {
        case "clipboard":
            return .clipboard
        case "keystroke":
            return .keystroke
        default:
            let bundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
            return TextInjector.recommendedMode(for: bundleID)
        }
    }

    private func scheduleReset() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1200))
            switch status {
            case .done, .sentToSlack:
                status = .idle
                setupMessage = makeSetupMessage()
            default:
                break
            }
        }
    }

    private func makeSetupMessage() -> String {
        if !microphoneAuthorized {
            return "Grant microphone access to record."
        }
        if !accessibilityAuthorized {
            return "Grant Accessibility access to paste into other apps."
        }
        if slackCaptureEnabled && !slackWebhookConfigured {
            return "Configure Slack capture webhook in Settings."
        }
        return "Ready"
    }
}
