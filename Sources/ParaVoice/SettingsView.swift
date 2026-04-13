import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var appModel: AppModel
    @Binding var historySearch: String

    var body: some View {
        TabView {
            generalTab
                .tabItem {
                    Label("General", systemImage: "gear")
                }

            historyTab
                .tabItem {
                    Label("History", systemImage: "clock.arrow.circlepath")
                }
        }
        .padding()
    }

    private var generalTab: some View {
        Form {
            Section("Permissions") {
                LabeledContent("Microphone", value: appModel.microphoneAuthorized ? "Granted" : "Missing")
                Button("Request Microphone Access") {
                    appModel.requestMicrophonePermission()
                }

                LabeledContent("Accessibility", value: appModel.accessibilityAuthorized ? "Granted" : "Missing")
                Button("Request Accessibility Access") {
                    appModel.requestAccessibilityPermission()
                }
            }

            Section("Dictation") {
                Picker("Input mode", selection: $appModel.hotkeyMode) {
                    Text("Hold to talk").tag("hold")
                    Text("Toggle").tag("toggle")
                    Text("VAD (placeholder)").tag("vad")
                }

                Picker("Injection method", selection: $appModel.injectionMode) {
                    Text("Auto").tag("auto")
                    Text("Clipboard").tag("clipboard")
                    Text("Keystroke").tag("keystroke")
                }

                Toggle("Sound effects", isOn: $appModel.soundEffectsEnabled)
                Toggle("Launch at login (placeholder)", isOn: $appModel.autoLaunchEnabled)
            }

            Section("Google Sheets Capture") {
                Toggle("Enable capture mode", isOn: $appModel.captureSheetEnabled)
                TextField("Google Sheet URL", text: $appModel.captureSheetURLString)
                LabeledContent("Sheet status", value: appModel.captureSheetConfigured ? "Configured" : "Missing")
                Toggle("Return focus to previous app", isOn: $appModel.captureSheetReturnFocus)
                Toggle("Confirmation notification (placeholder)", isOn: $appModel.captureConfirmationNotification)
                Toggle("Keep local backup of captures", isOn: $appModel.captureKeepLocalBackup)
                Toggle("Include timestamp column", isOn: $appModel.captureIncludeTimestamp)
                Toggle("Include machine-readable metadata column", isOn: $appModel.captureIncludeMetadata)
            }

            Section("Local Test") {
                Text("Use Right Command for normal dictation and Right Option to append a row to your dedicated Google Sheet in Chrome.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear {
            appModel.refreshCaptureConfiguration()
        }
        .onChange(of: appModel.captureSheetURLString) {
            appModel.refreshCaptureConfiguration()
        }
    }

    private var historyTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Search history", text: $historySearch)
            List(appModel.historyStore.search(query: historySearch)) { entry in
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.text)
                    Text("\(entry.mode) • \(entry.sendStatus) • \(entry.sourceApp) • \(entry.latencyMs) ms • \(entry.timestamp.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .contextMenu {
                    Button("Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(entry.text, forType: .string)
                    }
                }
            }
        }
    }
}
