import AppKit
import SwiftUI

@main
struct ParaVoiceApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var appModel: AppModel
    @State private var historySearch = ""

    var body: some Scene {
        MenuBarExtra("ParaVoice", systemImage: appModel.status.symbolName) {
            VStack(alignment: .leading, spacing: 12) {
                Label(appModel.status.label, systemImage: appModel.status.symbolName)
                    .foregroundStyle(appModel.status.color)

                if !appModel.setupMessage.isEmpty {
                    Text(appModel.setupMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Divider()

                Button(appModel.status == .recordingDictation ? "Stop Dictation" : "Start Dictation") {
                    appModel.transcribeManualSample()
                }

                Button(appModel.status == .recordingCapture ? "Stop Slack Capture" : "Start Slack Capture") {
                    if appModel.status == .recordingCapture {
                        appModel.stopSlackCaptureAndSend()
                    } else {
                        appModel.startSlackCapture()
                    }
                }

                Button(appModel.status == .paused ? "Resume" : "Pause") {
                    appModel.togglePause()
                }

                Divider()

                Text("Recent")
                    .font(.headline)

                if appModel.historyStore.entries.isEmpty {
                    Text("No transcriptions yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(appModel.historyStore.entries.prefix(5)) { entry in
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(entry.text, forType: .string)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.text)
                                    .lineLimit(2)
                                Text(entry.sourceApp)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }

                Divider()

                SettingsLink()
                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
            }
            .padding()
            .frame(width: 320)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(appModel: appModel, historySearch: $historySearch)
                .frame(width: 640, height: 520)
        }
    }

    init() {
        NSWindow.allowsAutomaticWindowTabbing = false
        let model = AppModel()
        model.launch()
        _appModel = StateObject(wrappedValue: model)
    }
}
