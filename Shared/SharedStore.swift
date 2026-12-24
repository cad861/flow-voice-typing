//
//  SharedStore.swift
//  Shared between the Flow app and the FlowKeyboard extension.
//
//  How it works (same approach as Wispr Flow on iOS):
//  iOS never gives a custom keyboard the microphone, so the Flow app runs a
//  short "Flow session" with background audio. While a session is live, the
//  keyboard's mic button tells the app to start/stop recording through a
//  Darwin notification; the app transcribes (WhisperAI), cleans up the text
//  (Claude), stores it in the App Group, and notifies the keyboard, which
//  types it into the current text field.
//

import Foundation

enum DictationState: String {
    case idle, recording, processing
}

enum SharedStore {
    /// Must match the App Group in both .entitlements files.
    static let appGroup = "group.com.flowapp.Flow"
    /// Opens the Flow app and starts a session plus a recording.
    static let startURL = URL(string: "flowvoice://start")!

    /// Darwin notification names (keyboard <-> app).
    static let toggleNotification = "com.flowapp.Flow.toggle"
    static let stateNotification = "com.flowapp.Flow.state"

    private enum Key {
        static let sessionUntil = "sessionActiveUntil"
        static let heartbeat = "sessionHeartbeat"
        static let state = "dictationState"
        static let transcript = "latestTranscript"
        static let insertedID = "insertedTranscriptID"
        static let error = "lastError"
        static let awaiting = "keyboardAwaitingInsert"
    }

    static var defaults: UserDefaults? { UserDefaults(suiteName: appGroup) }

    // MARK: Session

    static func setSession(activeUntil date: Date?) {
        defaults?.set(date, forKey: Key.sessionUntil)
        heartbeat()
    }

    /// The app refreshes this every few seconds while it is alive, so a
    /// keyboard can tell a live session from one whose app was killed.
    static func heartbeat() {
        defaults?.set(Date(), forKey: Key.heartbeat)
    }

    static var isSessionActive: Bool {
        guard let until = defaults?.object(forKey: Key.sessionUntil) as? Date, until > Date(),
              let beat = defaults?.object(forKey: Key.heartbeat) as? Date,
              Date().timeIntervalSince(beat) < 15 else { return false }
        return true
    }

    // MARK: State

    static var state: DictationState {
        get { DictationState(rawValue: defaults?.string(forKey: Key.state) ?? "") ?? .idle }
        set { defaults?.set(newValue.rawValue, forKey: Key.state) }
    }

    static var lastError: String? {
        get { defaults?.string(forKey: Key.error) }
        set { defaults?.set(newValue, forKey: Key.error) }
    }

    // MARK: Transcript

    /// Text, id and date are stored as one value so the keyboard can never
    /// read a half-written transcript.
    static func saveTranscript(_ text: String) {
        let record: [String: Any] = ["text": text, "id": UUID().uuidString, "date": Date()]
        defaults?.set(record, forKey: Key.transcript)
    }

    private static func transcriptRecord() -> (id: String, text: String, date: Date)? {
        guard let record = defaults?.dictionary(forKey: Key.transcript),
              let text = record["text"] as? String,
              let id = record["id"] as? String,
              let date = record["date"] as? Date else { return nil }
        return (id, text, date)
    }

    /// Transcripts older than this are never auto-inserted.
    static let transcriptMaxAge: TimeInterval = 10 * 60

    static func latestTranscript(maxAge: TimeInterval = transcriptMaxAge) -> (id: String, text: String)? {
        guard let record = transcriptRecord(), !record.text.isEmpty,
              Date().timeIntervalSince(record.date) <= maxAge else { return nil }
        return (record.id, record.text)
    }

    /// The newest transcript the keyboard has not inserted yet.
    static func pendingTranscript() -> (id: String, text: String)? {
        guard let latest = latestTranscript(),
              latest.id != defaults?.string(forKey: Key.insertedID) else { return nil }
        return latest
    }

    static func markInserted(id: String) {
        defaults?.set(id, forKey: Key.insertedID)
        keyboardAwaitingInsert = false
    }

    /// Called by the keyboard when it starts a dictation: anything already
    /// stored counts as handled, and the next result will be typed in.
    static func beginKeyboardDictation() {
        defaults?.set(transcriptRecord()?.id, forKey: Key.insertedID)
        keyboardAwaitingInsert = true
    }

    /// Set when dictation was started from the keyboard, so only those
    /// results are typed in automatically (not ones dictated in the app).
    static var keyboardAwaitingInsert: Bool {
        get { defaults?.bool(forKey: Key.awaiting) ?? false }
        set { defaults?.set(newValue, forKey: Key.awaiting) }
    }
}

/// Cross-process signals between the app and the keyboard.
final class DarwinNotifier {
    static let shared = DarwinNotifier()
    private var handlers: [String: () -> Void] = [:]
    private var observerPointer: UnsafeRawPointer { UnsafeRawPointer(Unmanaged.passUnretained(self).toOpaque()) }

    static func post(_ name: String) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName(name as CFString), nil, nil, true)
    }

    /// One handler per name; it runs on the main queue.
    func observe(_ name: String, handler: @escaping () -> Void) {
        let isNew = handlers[name] == nil
        handlers[name] = handler
        guard isNew else { return }
        let callback: CFNotificationCallback = { _, _, cfName, _, _ in
            guard let raw = cfName?.rawValue else { return }
            let name = raw as String
            DispatchQueue.main.async { DarwinNotifier.shared.handlers[name]?() }
        }
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), observerPointer,
                                        callback, name as CFString, nil, .deliverImmediately)
    }

    func stopObserving(_ name: String) {
        handlers[name] = nil
        CFNotificationCenterRemoveObserver(CFNotificationCenterGetDarwinNotifyCenter(), observerPointer,
                                           CFNotificationName(name as CFString), nil)
    }
}
