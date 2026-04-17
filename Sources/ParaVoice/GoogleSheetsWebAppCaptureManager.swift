import Foundation

struct GoogleSheetsWebAppConfiguration: Sendable {
    let endpointURL: URL
    let includeTimestamp: Bool
    let includeMachineReadableMetadata: Bool
}

struct GoogleSheetsWebAppCapturePayload: Codable, Sendable {
    let text: String
    let capturedAtISO8601: String
    let capturedAtDisplay: String?
    let type: String
    let source: String
    let metadataJSON: String?
}

enum GoogleSheetsWebAppError: LocalizedError {
    case invalidEndpointURL
    case invalidResponse
    case unsuccessfulStatus(Int)

    var errorDescription: String? {
        switch self {
        case .invalidEndpointURL:
            return "Configure a valid Google Apps Script web app URL in Settings."
        case .invalidResponse:
            return "Google Sheets web app returned an invalid response."
        case let .unsuccessfulStatus(code):
            return "Google Sheets web app failed with status \(code)."
        }
    }
}

struct GoogleSheetsWebAppCaptureManager {
    func sendCapture(text: String, configuration: GoogleSheetsWebAppConfiguration) async throws {
        let isoTimestamp = ISO8601DateFormatter().string(from: Date())
        let displayTimestamp = configuration.includeTimestamp ? Date.now.formatted(date: .numeric, time: .shortened) : nil

        let metadataJSON: String?
        if configuration.includeMachineReadableMetadata {
            let metadataObject: [String: String] = [
                "text": text,
                "captured_at": isoTimestamp,
                "type": "capture",
                "source": "desktop",
            ]
            let data = try JSONSerialization.data(withJSONObject: metadataObject)
            metadataJSON = String(data: data, encoding: .utf8)
        } else {
            metadataJSON = nil
        }

        let payload = GoogleSheetsWebAppCapturePayload(
            text: text,
            capturedAtISO8601: isoTimestamp,
            capturedAtDisplay: displayTimestamp,
            type: "capture",
            source: "desktop",
            metadataJSON: metadataJSON
        )

        var request = URLRequest(url: configuration.endpointURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(payload)

        AppLog.write("Google Sheets web app send started")
        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw GoogleSheetsWebAppError.invalidResponse
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? "<empty>"
            AppLog.write("Google Sheets web app send failed: status=\(httpResponse.statusCode) body=\(body)")
            throw GoogleSheetsWebAppError.unsuccessfulStatus(httpResponse.statusCode)
        }

        AppLog.write("Google Sheets web app send succeeded")
    }
}
