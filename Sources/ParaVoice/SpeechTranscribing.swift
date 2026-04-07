import Foundation

protocol SpeechTranscribing: Sendable {
    func transcribe(recording: AudioRecording) async throws -> String
}

struct MockSpeechTranscriber: SpeechTranscribing {
    func transcribe(recording: AudioRecording) async throws -> String {
        let seconds = Int(recording.duration.rounded())
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        return "Mock transcript captured at \(formatter.string(from: Date())) for \(seconds)s. Replace MockSpeechTranscriber with FluidAudio Parakeet integration."
    }
}
