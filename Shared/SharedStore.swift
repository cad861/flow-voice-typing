//
//  SharedStore.swift
//  Shared between the Flow app and the FlowKeyboard extension.
//
//  The app records and transcribes; the keyboard only reads the latest
//  transcript from the App Group and inserts it. (iOS does not allow
//  custom keyboards to use the microphone.)
//

import Foundation

enum SharedStore {
    /// Must match the App Group in both .entitlements files.
    static let appGroup = "group.com.flowapp.Flow"
    /// URL scheme registered by the Flow app (see Flow/Info.plist).
    static let recordURL = URL(string: "flowvoice://record")!

    private static let transcriptKey = "latestTranscript"
    private static let transcriptDateKey = "latestTranscriptDate"

    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: appGroup)
    }

    static func saveTranscript(_ text: String) {
        defaults?.set(text, forKey: transcriptKey)
        defaults?.set(Date(), forKey: transcriptDateKey)
    }

    static func latestTranscript() -> String? {
        guard let text = defaults?.string(forKey: transcriptKey), !text.isEmpty else { return nil }
        return text
    }

    /// Transcripts older than this are ignored by the keyboard.
    static let transcriptMaxAge: TimeInterval = 10 * 60

    /// The latest transcript, or nil if it is older than maxAge.
    static func latestTranscript(maxAge: TimeInterval) -> String? {
        guard let text = latestTranscript(),
              let date = latestTranscriptDate(),
              Date().timeIntervalSince(date) <= maxAge else { return nil }
        return text
    }

    static func latestTranscriptDate() -> Date? {
        defaults?.object(forKey: transcriptDateKey) as? Date
    }

    static func clearTranscript() {
        defaults?.removeObject(forKey: transcriptKey)
        defaults?.removeObject(forKey: transcriptDateKey)
    }
}
