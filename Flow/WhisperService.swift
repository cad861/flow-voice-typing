//
//  WhisperService.swift
//  Flow
//
//  Speech-to-text with WhisperAI (https://whisperai.com/whisper-api/docs):
//  1. POST /v1/upload with the raw audio bytes  -> upload_url
//  2. POST /v1/transcript {audio_url}           -> id
//  3. GET  /v1/transcript/{id} until "completed" -> text
//

import Foundation

enum WhisperError: LocalizedError {
    case missingAPIKey
    case fileError
    case apiError(status: Int, message: String)
    case transcriptionFailed(String)
    case timedOut
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .missingAPIKey: return "Add your WhisperAI API key in the Flow app (Keys)."
        case .fileError: return "The recording could not be read."
        case .apiError(let status, let message): return "WhisperAI error \(status): \(message)"
        case .transcriptionFailed(let message): return "Transcription failed: \(message)"
        case .timedOut: return "Transcription took too long. Try again."
        case .invalidResponse: return "Unexpected response from WhisperAI."
        }
    }
}

final class WhisperService {

    static let shared = WhisperService()

    private let baseURL = URL(string: "https://api.whisperai.com/v1")!
    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60
        return URLSession(configuration: config)
    }()

    func transcribe(audioURL: URL) async throws -> String {
        guard let apiKey = APIKeys.key(.whisperAI) else { throw WhisperError.missingAPIKey }
        guard let audio = try? Data(contentsOf: audioURL), !audio.isEmpty else { throw WhisperError.fileError }

        // 1. Upload
        var upload = URLRequest(url: baseURL.appendingPathComponent("upload"))
        upload.httpMethod = "POST"
        upload.setValue(apiKey, forHTTPHeaderField: "Authorization")
        upload.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        let uploadJSON = try await send(upload, body: audio)
        guard let uploadURL = uploadJSON["upload_url"] as? String else { throw WhisperError.invalidResponse }

        // 2. Create the transcript job
        var create = URLRequest(url: baseURL.appendingPathComponent("transcript"))
        create.httpMethod = "POST"
        create.setValue(apiKey, forHTTPHeaderField: "Authorization")
        create.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body = try JSONSerialization.data(withJSONObject: ["audio_url": uploadURL, "punctuate": true, "format_text": true])
        let job = try await send(create, body: body)
        guard let id = job["id"] as? String else { throw WhisperError.invalidResponse }

        // 3. Poll (short dictations usually finish in 2–5 s)
        var poll = URLRequest(url: baseURL.appendingPathComponent("transcript").appendingPathComponent(id))
        poll.setValue(apiKey, forHTTPHeaderField: "Authorization")
        let deadline = Date().addingTimeInterval(90)
        while Date() < deadline {
            let result = try await send(poll, body: nil)
            switch result["status"] as? String {
            case "completed":
                let text = (result["text"] as? String) ?? ""
                return text.trimmingCharacters(in: .whitespacesAndNewlines)
            case "error":
                throw WhisperError.transcriptionFailed((result["error"] as? String) ?? "unknown error")
            default:
                try await Task.sleep(nanoseconds: 700_000_000)
            }
        }
        throw WhisperError.timedOut
    }

    private func send(_ request: URLRequest, body: Data?) async throws -> [String: Any] {
        let (data, response): (Data, URLResponse)
        if let body {
            (data, response) = try await session.upload(for: request, from: body)
        } else {
            (data, response) = try await session.data(for: request)
        }
        guard let http = response as? HTTPURLResponse else { throw WhisperError.invalidResponse }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard (200..<300).contains(http.statusCode) else {
            let message = (json?["error"] as? String) ?? String(data: data, encoding: .utf8) ?? "Unknown error"
            throw WhisperError.apiError(status: http.statusCode, message: message)
        }
        guard let json else { throw WhisperError.invalidResponse }
        return json
    }
}
