//
//  APIKeys.swift
//  Flow
//
//  Keys come from the Keychain (entered in the app) or, for testing, from
//  Secrets.xcconfig, which is gitignored and baked into Info.plist at build
//  time. Never commit real keys: this repository is public.
//

import Foundation

enum APIKeys {
    enum Kind: String {
        case whisperAI = "whisperai"
        case anthropic = "anthropic"

        var infoPlistKey: String {
            switch self {
            case .whisperAI: return "FlowWhisperAIAPIKey"
            case .anthropic: return "FlowAnthropicAPIKey"
            }
        }

        var displayName: String {
            switch self {
            case .whisperAI: return "WhisperAI"
            case .anthropic: return "Anthropic (Claude)"
            }
        }
    }

    static func key(_ kind: Kind) -> String? {
        if let saved = KeychainHelper.load(account: kind.rawValue), !saved.isEmpty {
            return saved
        }
        guard let bundled = Bundle.main.object(forInfoDictionaryKey: kind.infoPlistKey) as? String else { return nil }
        let trimmed = bundled.trimmingCharacters(in: .whitespacesAndNewlines)
        // An unset build setting leaves "" or the literal "$(…)".
        return trimmed.isEmpty || trimmed.hasPrefix("$(") ? nil : trimmed
    }

    @discardableResult
    static func save(_ value: String, for kind: Kind) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            KeychainHelper.delete(account: kind.rawValue)
            return true
        }
        return KeychainHelper.save(trimmed, account: kind.rawValue)
    }
}
