import AVFoundation
import Foundation

struct AudioRecording: Sendable {
    let samples: [Float]
    let sampleRate: Double
    let duration: TimeInterval

    func makePCMBuffer() throws -> AVAudioPCMBuffer {
        guard let sourceFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: sampleRate,
            channels: 1,
            interleaved: false
        ) else {
            throw AudioCaptureError.invalidFormat
        }

        guard let sourceBuffer = AVAudioPCMBuffer(
            pcmFormat: sourceFormat,
            frameCapacity: AVAudioFrameCount(samples.count)
        ) else {
            throw AudioCaptureError.invalidFormat
        }

        sourceBuffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { pointer in
            guard let baseAddress = pointer.baseAddress else { return }
            sourceBuffer.floatChannelData?[0].update(from: baseAddress, count: samples.count)
        }

        return sourceBuffer
    }
}

final class AudioCaptureService {
    private let engine = AVAudioEngine()
    private var samples: [Float] = []
    private var startDate: Date?
    private var format: AVAudioFormat?
    private var isRecording = false

    func start() throws {
        guard !isRecording else { return }

        let inputNode = engine.inputNode
        let inputFormat = inputNode.outputFormat(forBus: 0)
        format = inputFormat
        samples.removeAll(keepingCapacity: true)
        startDate = Date()

        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 2048, format: inputFormat) { [weak self] buffer, _ in
            guard let self else { return }
            guard let floatData = buffer.floatChannelData else { return }

            let frameCount = Int(buffer.frameLength)
            let channelCount = max(Int(buffer.format.channelCount), 1)
            for frame in 0..<frameCount {
                var mixedSample: Float = 0
                for channel in 0..<channelCount {
                    mixedSample += floatData[channel][frame]
                }
                self.samples.append(mixedSample / Float(channelCount))
            }
        }

        engine.prepare()
        try engine.start()
        isRecording = true
    }

    func stop() -> AudioRecording {
        if isRecording {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
            isRecording = false
        }

        let activeFormat = format ?? AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)!
        let duration = Date().timeIntervalSince(startDate ?? Date())

        return AudioRecording(
            samples: samples,
            sampleRate: activeFormat.sampleRate,
            duration: duration
        )
    }
}

enum AudioCaptureError: LocalizedError {
    case invalidFormat

    var errorDescription: String? {
        "Unable to create a mono audio buffer."
    }
}
