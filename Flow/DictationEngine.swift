//
//  DictationEngine.swift
//  Flow
//
//  Runs the "Flow session": keeps the microphone engine running in the
//  background (UIBackgroundModes: audio) so the keyboard can start and stop
//  dictation without reopening the app. Audio is only written to disk
//  while a dictation is in progress.
//

import AVFoundation
import UIKit

final class DictationEngine: NSObject {

    static let shared = DictationEngine()

    /// How long a session stays alive after the last dictation.
    static let sessionLength: TimeInterval = 5 * 60

    /// Called on the main queue whenever state, levels or results change.
    var onChange: (() -> Void)?
    var onLevel: ((CGFloat) -> Void)?

    private(set) var isSessionActive = false
    private(set) var state: DictationState = .idle
    private(set) var lastResult: String?
    private(set) var lastError: String?
    private(set) var sessionEndsAt: Date?

    private let engine = AVAudioEngine()
    private let writeLock = NSLock()
    private var audioFile: AVAudioFile?
    private var recordingURL: URL?
    private var recordingStartedAt: Date?
    private var expiryTimer: Timer?
    private var heartbeatTimer: Timer?

    private override init() {
        super.init()
        DarwinNotifier.shared.observe(SharedStore.toggleNotification) { [weak self] in
            self?.toggle()
        }
        NotificationCenter.default.addObserver(self, selector: #selector(handleInterruption(_:)),
                                               name: AVAudioSession.interruptionNotification, object: nil)
        SharedStore.state = .idle
        SharedStore.setSession(activeUntil: nil)
    }

    // MARK: Session

    func startSession(completion: ((Bool) -> Void)? = nil) {
        if isSessionActive {
            extendSession()
            completion?(true)
            return
        }
        requestPermission { [weak self] granted in
            guard let self else { return }
            guard granted else {
                self.fail("Microphone access is off. Enable it in Settings › Flow.")
                completion?(false)
                return
            }
            do {
                try self.startEngine()
                self.isSessionActive = true
                self.extendSession()
                self.startHeartbeat()
                self.lastError = nil
                SharedStore.lastError = nil
                self.notify()
                completion?(true)
            } catch {
                self.fail("Could not start the microphone: \(error.localizedDescription)")
                completion?(false)
            }
        }
    }

    func endSession() {
        if state == .recording { cancelRecording() }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        isSessionActive = false
        sessionEndsAt = nil
        expiryTimer?.invalidate()
        heartbeatTimer?.invalidate()
        SharedStore.setSession(activeUntil: nil)
        if state != .processing { setState(.idle) } else { notify() }
    }

    private func extendSession() {
        guard isSessionActive else { return }
        let end = Date().addingTimeInterval(Self.sessionLength)
        sessionEndsAt = end
        SharedStore.setSession(activeUntil: end)
        expiryTimer?.invalidate()
        expiryTimer = Timer.scheduledTimer(withTimeInterval: Self.sessionLength, repeats: false) { [weak self] _ in
            guard let self else { return }
            if self.state == .idle { self.endSession() } else { self.extendSession() }
        }
    }

    private func startHeartbeat() {
        heartbeatTimer?.invalidate()
        SharedStore.heartbeat()
        heartbeatTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in
            SharedStore.heartbeat()
        }
    }

    private func requestPermission(_ completion: @escaping (Bool) -> Void) {
        let done: (Bool) -> Void = { granted in DispatchQueue.main.async { completion(granted) } }
        if #available(iOS 17.0, *) {
            AVAudioApplication.requestRecordPermission(completionHandler: done)
        } else {
            AVAudioSession.sharedInstance().requestRecordPermission(done)
        }
    }

    private func startEngine() throws {
        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.playAndRecord, mode: .default,
                                     options: [.mixWithOthers, .defaultToSpeaker, .allowBluetooth])
        try audioSession.setActive(true)

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw NSError(domain: "Flow", code: 1, userInfo: [NSLocalizedDescriptionKey: "No microphone input is available."])
        }
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
            self?.handle(buffer)
        }
        engine.prepare()
        try engine.start()
    }

    // MARK: Dictation

    /// Keyboard mic button / in-app button.
    func toggle() {
        switch state {
        case .recording: stopAndTranscribe()
        case .idle: startRecording()
        case .processing: break
        }
    }

    func startRecording() {
        guard state == .idle else { return }
        guard isSessionActive else {
            startSession { [weak self] ok in if ok { self?.startRecording() } }
            return
        }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("flow-\(UUID().uuidString).wav")
        let format = engine.inputNode.outputFormat(forBus: 0)
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: format.channelCount,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ]
        do {
            let file = try AVAudioFile(forWriting: url, settings: settings,
                                       commonFormat: format.commonFormat, interleaved: format.isInterleaved)
            writeLock.lock()
            audioFile = file
            writeLock.unlock()
            recordingURL = url
            recordingStartedAt = Date()
            lastError = nil
            SharedStore.lastError = nil
            extendSession()
            setState(.recording)
        } catch {
            fail("Could not start recording: \(error.localizedDescription)")
        }
    }

    func stopAndTranscribe() {
        guard state == .recording, let url = recordingURL else { return }
        writeLock.lock()
        audioFile = nil   // closes the file
        writeLock.unlock()
        recordingURL = nil
        let duration = Date().timeIntervalSince(recordingStartedAt ?? Date())
        guard duration >= 0.4 else {
            try? FileManager.default.removeItem(at: url)
            setState(.idle)
            return
        }
        setState(.processing)

        Task {
            do {
                let raw = try await WhisperService.shared.transcribe(audioURL: url)
                let text = raw.isEmpty ? raw : await CleanupService.shared.clean(raw)
                await MainActor.run { self.finish(with: text) }
            } catch {
                await MainActor.run { self.fail(error.localizedDescription) }
            }
            try? FileManager.default.removeItem(at: url)
        }
    }

    private func cancelRecording() {
        writeLock.lock()
        audioFile = nil
        writeLock.unlock()
        if let url = recordingURL { try? FileManager.default.removeItem(at: url) }
        recordingURL = nil
        setState(.idle)
    }

    private func finish(with text: String) {
        if text.isEmpty {
            fail("No speech detected.")
            return
        }
        lastResult = text
        SharedStore.saveTranscript(text)
        UIPasteboard.general.string = text
        extendSession()
        setState(.idle)
    }

    private func fail(_ message: String) {
        lastError = message
        SharedStore.lastError = message
        setState(.idle)
    }

    // MARK: Audio thread

    private func handle(_ buffer: AVAudioPCMBuffer) {
        writeLock.lock()
        if let file = audioFile { try? file.write(from: buffer) }
        let recording = audioFile != nil
        writeLock.unlock()
        guard recording, let channel = buffer.floatChannelData?[0] else { return }
        let count = Int(buffer.frameLength)
        guard count > 0 else { return }
        var sum: Float = 0
        for i in 0..<count { sum += channel[i] * channel[i] }
        let rms = sqrt(sum / Float(count))
        let level = CGFloat(min(1, rms * 12))
        DispatchQueue.main.async { [weak self] in self?.onLevel?(level) }
    }

    @objc private func handleInterruption(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              AVAudioSession.InterruptionType(rawValue: raw) == .began else { return }
        DispatchQueue.main.async {
            if self.state == .recording { self.stopAndTranscribe() }
            self.endSession()
        }
    }

    // MARK: State

    private func setState(_ newState: DictationState) {
        state = newState
        SharedStore.state = newState
        DarwinNotifier.post(SharedStore.stateNotification)
        notify()
    }

    private func notify() {
        DispatchQueue.main.async { self.onChange?() }
    }
}
