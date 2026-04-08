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

            Section("Slack Capture") {
                Toggle("Enable Slack Capture Mode", isOn: $appModel.slackCaptureEnabled)
                TextField("Slack destination label", text: $appModel.slackDestinationLabel)
                SecureField("Slack incoming webhook URL", text: $appModel.slackWebhookInput)
                Button("Save Slack Webhook") {
                    appModel.saveSlackWebhook()
                }
                LabeledContent("Webhook status", value: appModel.slackWebhookConfigured ? "Configured" : "Missing")
                Toggle("Confirmation notification (placeholder)", isOn: $appModel.slackConfirmationNotification)
                Toggle("Keep local backup of captures", isOn: $appModel.slackKeepLocalBackup)
                Toggle("Include timestamp in Slack message", isOn: $appModel.slackIncludeTimestamp)
                Toggle("Include machine-readable metadata", isOn: $appModel.slackIncludeMetadata)
            }

            Section("Local Test") {
                Text("Use Right Command for normal dictation and Right Option for Slack capture.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear {
            appModel.refreshSlackWebhookState()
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
