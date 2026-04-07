import AppKit

@MainActor
final class GlobalHotkeyMonitor {
    private weak var appModel: AppModel?
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var isRightCommandPressed = false

    init(appModel: AppModel) {
        self.appModel = appModel
    }

    func start() {
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            Task { @MainActor in
                self?.handle(event: event)
            }
        }

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handle(event: event)
            return event
        }
    }

    private func handle(event: NSEvent) {
        guard let appModel else { return }
        guard event.keyCode == 54 else { return }

        let pressed = event.modifierFlags.contains(.command)
        if pressed == isRightCommandPressed {
            return
        }

        isRightCommandPressed = pressed

        if pressed {
            appModel.startDictation()
        } else {
            appModel.stopDictationAndTranscribe()
        }
    }
}
