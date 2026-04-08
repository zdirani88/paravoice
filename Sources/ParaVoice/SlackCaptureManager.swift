import Foundation

struct SlackCaptureRecord: Codable, Sendable {
    let text: String
    let capturedAt: String
    let type: String
    let source: String
}

struct SlackCaptureConfiguration: Sendable {
    let webhookURL: URL
    let destinationLabel: String
    let includeTimestamp: Bool
    let includeMachineReadableMetadata: Bool
}

enum SlackSendError: LocalizedError {
    case invalidWebhook
    case unsuccessfulStatus(Int)
    case emptyResponse

    var errorDescription: String? {
        switch self {
        case .invalidWebhook:
            return "Configure a valid Slack webhook URL in Settings."
        case let .unsuccessfulStatus(code):
            return "Slack send failed with status \(code)."
        case .emptyResponse:
            return "Slack send failed with an empty response."
        }
    }
}

struct SlackCaptureManager {
    func sendCapture(text: String, configuration: SlackCaptureConfiguration) async throws {
        let payload = try makePayload(text: text, configuration: configuration)
        var request = URLRequest(url: configuration.webhookURL)
        request.httpMethod = "POST"
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = payload

        AppLog.write("Slack send starting: destination=\(configuration.destinationLabel)")
        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw SlackSendError.emptyResponse
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let responseBody = String(data: data, encoding: .utf8) ?? "<empty>"
            AppLog.write("Slack send failed: status=\(httpResponse.statusCode) body=\(responseBody)")
            throw SlackSendError.unsuccessfulStatus(httpResponse.statusCode)
        }

        AppLog.write("Slack send succeeded")
    }

    private func makePayload(text: String, configuration: SlackCaptureConfiguration) throws -> Data {
        let capturedAt = ISO8601DateFormatter().string(from: Date())
        let readableTimestamp = Date.now.formatted(date: .numeric, time: .shortened)
        let record = SlackCaptureRecord(
            text: text,
            capturedAt: capturedAt,
            type: "capture",
            source: "desktop"
        )

        var lines = ["🎙️ ParaVoice Capture", "", "Text: \(text)"]
        if configuration.includeTimestamp {
            lines.append("Captured at: \(readableTimestamp)")
        }
        lines.append("Type: capture")
        lines.append("Source: desktop")

        if configuration.includeMachineReadableMetadata {
            let jsonData = try JSONEncoder().encode(record)
            let metadata = String(data: jsonData, encoding: .utf8) ?? "{}"
            lines.append("")
            lines.append("PARAVOICE_CAPTURE::\(metadata)")
        }

        let payload = ["text": lines.joined(separator: "\n")]
        return try JSONSerialization.data(withJSONObject: payload)
    }
}
