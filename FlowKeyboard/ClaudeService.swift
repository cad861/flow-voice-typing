//
//  ClaudeService.swift
//  FlowKeyboard
//

import Foundation

class ClaudeService {
    
    static let shared = ClaudeService()
    
    private let apiKey: String
    private let baseURL = "https://api.anthropic.com/v1/messages"
    
    private init() {
        self.apiKey = "your-api-key-here"
    }
    
    func transcribe(audioURL: URL) async throws -> String {
        guard FileManager.default.fileExists(atPath: audioURL.path) else {
            throw ClaudeError.fileError
        }
        
        let audioData = try Data(contentsOf: audioURL)
        let base64Audio = audioData.base64EncodedString()
        
        var request = URLRequest(url: URL(string: baseURL)!)
        request.httpMethod = "POST"
        request.setValue("x-api-key: \(apiKey)", forHTTPHeaderField: "x-api-key")
        request.setValue("anthropic-version: 2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let body: [String: Any] = [
            "model": "claude-sonnet-4-20250514",
            "max_tokens": 1024,
            "messages": [
                [
                    "role": "user",
                    "content": [
                        [
                            "type": "text",
                            "text": "Transcribe this audio to text."
                        ],
                        [
                            "type": "content",
                            "source": [
                                "type": "base64",
                                "media_type": "audio/wav",
                                "data": base64Audio
                            ]
                        ]
                    ]
                ]
            ]
        ]
        
        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        } catch {
            throw ClaudeError.apiError("Failed to serialize request")
        }
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw ClaudeError.apiError("Invalid response")
        }
        
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let content = json["content"] as? [[String: Any]],
              let firstContent = content.first,
              let text = firstContent["text"] as? String else {
            throw ClaudeError.apiError("Invalid response format")
        }
        
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum ClaudeError: Error {
    case apiError(String)
    case invalidResponse
    case fileError
}
