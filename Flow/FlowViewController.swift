//
//  FlowViewController.swift
//  Flow
//
//  Records audio, transcribes it with Whisper, and shares the result with
//  the keyboard extension through the App Group.
//

import UIKit
import AVFoundation

final class FlowViewController: UIViewController {

    // MARK: UI

    private let statusLabel = UILabel()
    private let waveformView = WaveformView()
    private let recordButton = UIButton(type: .system)
    private let transcriptView = UITextView()
    private let copyButton = UIButton(type: .system)
    private let apiKeyButton = UIButton(type: .system)

    // MARK: State

    private var recorder: AVAudioRecorder?
    private var meterTimer: Timer?
    private var isTranscribing = false
    private var isRecording: Bool { recorder?.isRecording ?? false }

    private let recordingURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("flow-recording.m4a")

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        buildUI()
        transcriptView.text = SharedStore.latestTranscript() ?? ""
        updateUI()
        if !WhisperService.shared.hasAPIKey {
            setStatus("Tap “API Key” to add your OpenAI key.")
        }
    }

    private func buildUI() {
        let titleLabel = UILabel()
        titleLabel.text = "Flow"
        titleLabel.font = .systemFont(ofSize: 34, weight: .bold)

        statusLabel.font = .preferredFont(forTextStyle: .subheadline)
        statusLabel.textColor = .secondaryLabel
        statusLabel.numberOfLines = 0
        statusLabel.textAlignment = .center

        var recordConfig = UIButton.Configuration.filled()
        recordConfig.cornerStyle = .capsule
        recordConfig.buttonSize = .large
        recordButton.configuration = recordConfig
        recordButton.addTarget(self, action: #selector(recordTapped), for: .touchUpInside)

        transcriptView.font = .preferredFont(forTextStyle: .body)
        transcriptView.layer.cornerRadius = 12
        transcriptView.backgroundColor = .secondarySystemBackground
        transcriptView.textContainerInset = UIEdgeInsets(top: 12, left: 8, bottom: 12, right: 8)
        transcriptView.isEditable = false

        copyButton.setTitle("Copy", for: .normal)
        copyButton.addTarget(self, action: #selector(copyTapped), for: .touchUpInside)
        apiKeyButton.setTitle("API Key", for: .normal)
        apiKeyButton.addTarget(self, action: #selector(apiKeyTapped), for: .touchUpInside)

        let bottomRow = UIStackView(arrangedSubviews: [apiKeyButton, UIView(), copyButton])
        bottomRow.axis = .horizontal

        let stack = UIStackView(arrangedSubviews: [titleLabel, waveformView, recordButton, statusLabel, transcriptView, bottomRow])
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: guide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -16),
            waveformView.heightAnchor.constraint(equalToConstant: 80),
            recordButton.heightAnchor.constraint(equalToConstant: 56),
            transcriptView.heightAnchor.constraint(greaterThanOrEqualToConstant: 120)
        ])
    }

    // MARK: Public

    /// Called when the keyboard opens the app via flowvoice://record.
    func startRecordingIfIdle() {
        guard !isRecording, !isTranscribing else { return }
        requestPermissionAndRecord()
    }

    // MARK: Actions

    @objc private func recordTapped() {
        if isRecording {
            stopAndTranscribe()
        } else if !isTranscribing {
            requestPermissionAndRecord()
        }
    }

    @objc private func copyTapped() {
        guard let text = transcriptView.text, !text.isEmpty else { return }
        UIPasteboard.general.string = text
        setStatus("Copied.")
    }

    @objc private func apiKeyTapped() {
        let alert = UIAlertController(title: "OpenAI API Key",
                                      message: "Stored in the Keychain on this device only.",
                                      preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = "sk-..."
            field.isSecureTextEntry = true
            field.autocorrectionType = .no
            field.autocapitalizationType = .none
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Save", style: .default) { [weak self, weak alert] _ in
            let key = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !key.isEmpty else { return }
            let saved = KeychainHelper.save(key, account: WhisperService.apiKeyAccount)
            self?.setStatus(saved ? "API key saved." : "Could not save the API key.")
        })
        present(alert, animated: true)
    }

    // MARK: Recording

    private func requestPermissionAndRecord() {
        let handler: (Bool) -> Void = { [weak self] granted in
            DispatchQueue.main.async {
                if granted {
                    self?.startRecording()
                } else {
                    self?.setStatus("Microphone access is off. Enable it in Settings › Flow.")
                }
            }
        }
        if #available(iOS 17.0, *) {
            AVAudioApplication.requestRecordPermission(completionHandler: handler)
        } else {
            AVAudioSession.sharedInstance().requestRecordPermission(handler)
        }
    }

    private func startRecording() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
            try session.setActive(true)

            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 16_000,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue
            ]
            let recorder = try AVAudioRecorder(url: recordingURL, settings: settings)
            recorder.isMeteringEnabled = true
            guard recorder.record() else {
                setStatus("Could not start recording.")
                return
            }
            self.recorder = recorder
            waveformView.reset()
            startMetering()
            setStatus("Listening… tap Stop when done.")
        } catch {
            setStatus("Audio error: \(error.localizedDescription)")
        }
        updateUI()
    }

    private func startMetering() {
        meterTimer?.invalidate()
        meterTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            guard let self, let recorder = self.recorder, recorder.isRecording else { return }
            recorder.updateMeters()
            let decibels = recorder.averagePower(forChannel: 0)   // -160...0
            let level = CGFloat(max(0, min(1, (decibels + 50) / 50)))
            self.waveformView.add(level: level)
        }
    }

    private func stopAndTranscribe() {
        meterTimer?.invalidate()
        meterTimer = nil
        recorder?.stop()
        recorder = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)

        isTranscribing = true
        setStatus("Transcribing…")
        updateUI()

        let url = recordingURL
        Task { [weak self] in
            do {
                let text = try await WhisperService.shared.transcribe(audioURL: url)
                await MainActor.run { self?.finish(with: text) }
            } catch {
                await MainActor.run { self?.fail(with: error) }
            }
        }
    }

    private func finish(with text: String) {
        isTranscribing = false
        transcriptView.text = text
        if text.isEmpty {
            setStatus("No speech detected.")
        } else {
            SharedStore.saveTranscript(text)
            UIPasteboard.general.string = text
            setStatus("Done. Switch back and tap Insert on the Flow keyboard (also copied).")
        }
        try? FileManager.default.removeItem(at: recordingURL)
        updateUI()
    }

    private func fail(with error: Error) {
        isTranscribing = false
        try? FileManager.default.removeItem(at: recordingURL)
        setStatus(error.localizedDescription)
        updateUI()
    }

    // MARK: UI state

    private func setStatus(_ text: String) {
        statusLabel.text = text
    }

    private func updateUI() {
        var config = recordButton.configuration ?? .filled()
        if isRecording {
            config.title = "Stop"
            config.image = UIImage(systemName: "stop.fill")
            config.baseBackgroundColor = .systemRed
        } else if isTranscribing {
            config.title = "Transcribing…"
            config.image = nil
            config.baseBackgroundColor = .systemGray
        } else {
            config.title = "Record"
            config.image = UIImage(systemName: "mic.fill")
            config.baseBackgroundColor = .systemBlue
        }
        config.imagePadding = 8
        recordButton.configuration = config
        recordButton.isEnabled = !isTranscribing
        copyButton.isEnabled = !(transcriptView.text ?? "").isEmpty
    }
}
