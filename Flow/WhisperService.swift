//
//  WhisperService.swift
//  Flow
//

import Foundation

enum WhisperError: LocalizedError {
    case missingAPIKey
    case fileError
    case apiError(status: Int, message: String)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .missingAPIKey: return "Add your OpenAI API key first (key button)."
        case .fileError: return "The recording could not be read."
        case .apiError(let status, let message): return "Whisper error \(status): \(message)"
        case .invalidResponse: return "Unexpected response from Whisper."
        }
    }
}

final class WhisperService {

    static let shared = WhisperService()
    static let apiKeyAccount = "openai-api-key"

    private let endpoint = URL(string: "https://api.openai.com/v1/audio/transcriptions")!

    private init() {}

    var hasAPIKey: Bool { KeychainHelper.load(account: Self.apiKeyAccount)?.isEmpty == false }

    func transcribe(audioURL: URL) async throws -> String {
        guard let apiKey = KeychainHelper.load(account: Self.apiKeyAccount), !apiKey.isEmpty else {
            throw WhisperError.missingAPIKey
        }
        guard let audioData = try? Data(contentsOf: audioURL), !audioData.isEmpty else {
            throw WhisperError.fileError
        }

        let boundary = "Boundary-\(UUID().uuidString)"
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        func append(_ string: String) { body.append(Data(string.utf8)) }

        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"model\"\r\n\r\n")
        append("whisper-1\r\n")

        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"file\"; filename=\"recording.m4a\"\r\n")
        append("Content-Type: audio/m4a\r\n\r\n")
        body.append(audioData)
        append("\r\n")

        append("--\(boundary)--\r\n")
        request.httpBody = body

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let http = response as? HTTPURLResponse else { throw WhisperError.invalidResponse }
        guard http.statusCode == 200 else {
            var message = String(data: data, encoding: .utf8) ?? "Unknown error"
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let error = json["error"] as? [String: Any],
               let text = error["message"] as? String {
                message = text
            }
            throw WhisperError.apiError(status: http.statusCode, message: message)
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let text = json["text"] as? String else {
            throw WhisperError.invalidResponse
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
