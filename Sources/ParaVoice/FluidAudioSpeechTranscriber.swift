import AVFoundation
import FluidAudio
import Foundation

actor FluidAudioSpeechTranscriber: SpeechTranscribing {
    private var manager: AsrManager?
    private let progressHandler: @Sendable (String) -> Void

    init(progressHandler: @escaping @Sendable (String) -> Void = { _ in }) {
        self.progressHandler = progressHandler
    }

    func transcribe(recording: AudioRecording) async throws -> String {
        let asrManager = try await preparedManager()
        progressHandler("Transcribing with Parakeet...")
        AppLog.write("FluidAudio transcribe started")
        let audioBuffer = try recording.makePCMBuffer()
        let result = try await asrManager.transcribe(audioBuffer)
        let text = result.text.trimmingCharacters(in: .whitespacesAndNewlines)
        AppLog.write("FluidAudio transcribe completed: chars=\(text.count)")
        return text
    }

    private func preparedManager() async throws -> AsrManager {
        if let manager {
            return manager
        }

        progressHandler("Preparing Parakeet model...")
        AppLog.write("FluidAudio preparing Parakeet model")
        let models = try await AsrModels.downloadAndLoad(version: .v2) { [progressHandler] progress in
            progressHandler(Self.message(for: progress))
            AppLog.write(Self.message(for: progress))
        }
        progressHandler("Loading Parakeet into memory...")
        AppLog.write("FluidAudio loading Parakeet into memory")
        let manager = AsrManager(config: .default)
        try await manager.loadModels(models)
        self.manager = manager
        progressHandler("Parakeet ready.")
        AppLog.write("FluidAudio Parakeet ready")
        return manager
    }

    private static func message(for progress: DownloadUtils.DownloadProgress) -> String {
        let percent = Int((progress.fractionCompleted * 100).rounded())
        switch progress.phase {
        case .listing:
            return "Checking Parakeet model files..."
        case let .downloading(completedFiles, totalFiles):
            if totalFiles > 0 {
                return "Downloading Parakeet \(percent)% (\(completedFiles)/\(totalFiles) files)..."
            }
            return "Downloading Parakeet \(percent)%..."
        case let .compiling(modelName):
            if modelName.isEmpty {
                return "Compiling Parakeet CoreML models..."
            }
            return "Compiling \(modelName)..."
        }
    }
}
