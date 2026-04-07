import AppKit
import AVFoundation
import Foundation
import SwiftUI

enum DictationStatus: Equatable {
    case idle
    case recording
    case processing
    case done(String)
    case failed(String)
    case paused

    var label: String {
        switch self {
        case .idle:
            return "Ready"
        case .recording:
            return "Listening..."
        case .processing:
            return "Transcribing..."
        case .done:
            return "Done"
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
        case .recording:
            return "record.circle.fill"
        case .processing:
            return "bolt.fill"
        case .done:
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
        case .recording:
            return .red
        case .processing:
            return .yellow
        case .done:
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

    @AppStorage("hotkeyMode") var hotkeyMode = "hold"
    @AppStorage("injectionMode") var injectionMode = "auto"
    @AppStorage("soundEffectsEnabled") var soundEffectsEnabled = false
    @AppStorage("autoLaunchEnabled") var autoLaunchEnabled = false

    let audioCapture = AudioCaptureService()
    let textInjector = TextInjector()
    let historyStore = HistoryStore()
    lazy var hotkeyMonitor = GlobalHotkeyMonitor(appModel: self)
    lazy var transcriber: SpeechTranscribing = FluidAudioSpeechTranscriber { [weak self] message in
        Task { @MainActor in
            self?.setupMessage = message
        }
    }

    init() {}

    func launch() {
        microphoneAuthorized = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        accessibilityAuthorized = AXIsProcessTrusted()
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
        guard status != .recording, status != .processing, status != .paused else {
            return
        }

        guard microphoneAuthorized else {
            status = .failed("Microphone access required")
            requestMicrophonePermission()
            return
        }

        do {
            try audioCapture.start()
            status = .recording
            AppLog.write("Recording started")
        } catch {
            status = .failed(error.localizedDescription)
            AppLog.write("Recording failed to start: \(error.localizedDescription)")
        }
    }

    func stopDictationAndTranscribe() {
        guard status == .recording else {
            return
        }

        let recording = audioCapture.stop()
        status = .processing
        setupMessage = "Processing \(String(format: "%.1f", recording.duration))s recording..."
        AppLog.write("Recording stopped: duration=\(recording.duration)s samples=\(recording.samples.count) sampleRate=\(recording.sampleRate)")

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
                try await injectAndPersist(transcript: transcript, latencyMs: latencyMs)
                status = .done(transcript)
                lastTranscript = transcript
                setupMessage = makeSetupMessage()
                scheduleReset()
            } catch {
                status = .failed(error.localizedDescription)
                setupMessage = error.localizedDescription
                AppLog.write("Dictation failed: \(error.localizedDescription)")
            }
        }
    }

    func transcribeManualSample() {
        if status == .recording {
            stopDictationAndTranscribe()
        } else {
            startDictation()
        }
    }

    private func injectAndPersist(transcript: String, latencyMs: Int) async throws {
        let sourceApp = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "unknown"
        AppLog.write("Injecting text: sourceApp=\(sourceApp) mode=\(preferredInjectionMode()) chars=\(transcript.count)")
        try textInjector.inject(text: transcript, mode: preferredInjectionMode(), sourceBundleIdentifier: sourceApp)
        AppLog.write("Injection completed")
        historyStore.insert(
            text: transcript,
            latencyMs: latencyMs,
            sourceApp: sourceApp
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
            try? await Task.sleep(for: .milliseconds(900))
            if case .done = status {
                status = .idle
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
        return "Ready"
    }
}
