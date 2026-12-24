//
//  FlowViewController.swift
//  Flow
//
//  Home screen: start/stop a Flow session, dictate in-app, see the last
//  result, and manage API keys.
//

import UIKit

final class FlowViewController: UIViewController {

    private let engine = DictationEngine.shared

    private let titleLabel = UILabel()
    private let sessionLabel = UILabel()
    private let sessionButton = UIButton(type: .system)
    private let statusLabel = UILabel()
    private let waveformView = WaveformView()
    private let micButton = UIButton(type: .system)
    private let transcriptView = UITextView()
    private let copyButton = UIButton(type: .system)
    private let keysButton = UIButton(type: .system)
    private let helpLabel = UILabel()
    private var countdownTimer: Timer?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        buildUI()
        engine.onChange = { [weak self] in self?.updateUI() }
        engine.onLevel = { [weak self] level in self?.waveformView.add(level: level) }
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.updateSessionLabel()
        }
        updateUI()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if APIKeys.key(.whisperAI) == nil { showKeys() }
    }

    // MARK: UI

    private func buildUI() {
        titleLabel.text = "Flow"
        titleLabel.font = .systemFont(ofSize: 34, weight: .bold)

        sessionLabel.font = .preferredFont(forTextStyle: .subheadline)
        sessionLabel.textColor = .secondaryLabel
        sessionLabel.numberOfLines = 0

        sessionButton.addTarget(self, action: #selector(sessionTapped), for: .touchUpInside)

        statusLabel.font = .preferredFont(forTextStyle: .headline)
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0

        micButton.addTarget(self, action: #selector(micTapped), for: .touchUpInside)

        transcriptView.font = .preferredFont(forTextStyle: .body)
        transcriptView.isEditable = false
        transcriptView.backgroundColor = .secondarySystemBackground
        transcriptView.layer.cornerRadius = 12
        transcriptView.textContainerInset = UIEdgeInsets(top: 12, left: 8, bottom: 12, right: 8)

        var copyConfig = UIButton.Configuration.gray()
        copyConfig.title = "Copy"
        copyConfig.image = UIImage(systemName: "doc.on.doc")
        copyConfig.imagePadding = 6
        copyButton.configuration = copyConfig
        copyButton.addTarget(self, action: #selector(copyTapped), for: .touchUpInside)

        var keysConfig = UIButton.Configuration.gray()
        keysConfig.title = "API Keys"
        keysConfig.image = UIImage(systemName: "key.fill")
        keysConfig.imagePadding = 6
        keysButton.configuration = keysConfig
        keysButton.addTarget(self, action: #selector(showKeys), for: .touchUpInside)

        helpLabel.font = .preferredFont(forTextStyle: .footnote)
        helpLabel.textColor = .secondaryLabel
        helpLabel.numberOfLines = 0
        helpLabel.text = """
        Use Flow in any app: Settings › General › Keyboard › Keyboards › Add › Flow, \
        then turn on Allow Full Access. In any text field, switch to the Flow keyboard and \
        tap the mic. The first tap opens Flow to start a session; swipe back and keep \
        talking, then tap the mic again to insert the text.
        """

        let buttonRow = UIStackView(arrangedSubviews: [copyButton, keysButton])
        buttonRow.spacing = 12
        buttonRow.distribution = .fillEqually

        let stack = UIStackView(arrangedSubviews: [titleLabel, sessionLabel, sessionButton, waveformView,
                                                   statusLabel, micButton, transcriptView, buttonRow, helpLabel])
        stack.axis = .vertical
        stack.spacing = 14
        stack.setCustomSpacing(4, after: titleLabel)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.alwaysBounceVertical = true
        view.addSubview(scroll)
        scroll.addSubview(stack)

        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: guide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: guide.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -16),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -20),
            waveformView.heightAnchor.constraint(equalToConstant: 64),
            micButton.heightAnchor.constraint(equalToConstant: 64),
            transcriptView.heightAnchor.constraint(greaterThanOrEqualToConstant: 140),
            buttonRow.heightAnchor.constraint(equalToConstant: 44)
        ])
    }

    private func updateUI() {
        updateSessionLabel()

        var sessionConfig: UIButton.Configuration = engine.isSessionActive ? .gray() : .tinted()
        sessionConfig.title = engine.isSessionActive ? "End Flow session" : "Start Flow session"
        sessionButton.configuration = sessionConfig

        var mic = UIButton.Configuration.filled()
        mic.cornerStyle = .capsule
        mic.imagePadding = 8
        switch engine.state {
        case .recording:
            mic.title = "Stop"
            mic.image = UIImage(systemName: "stop.fill")
            mic.baseBackgroundColor = .systemRed
            statusLabel.text = "Listening…"
        case .processing:
            mic.title = "Working…"
            mic.image = UIImage(systemName: "hourglass")
            mic.baseBackgroundColor = .systemGray
            statusLabel.text = "Transcribing and cleaning up…"
        case .idle:
            mic.title = "Dictate"
            mic.image = UIImage(systemName: "mic.fill")
            mic.baseBackgroundColor = .systemBlue
            statusLabel.text = engine.lastError ?? (engine.lastResult == nil ? "Tap Dictate and start talking." : "Copied to clipboard.")
        }
        micButton.configuration = mic
        micButton.isEnabled = engine.state != .processing
        statusLabel.textColor = (engine.state == .idle && engine.lastError != nil) ? .systemRed : .label
        waveformView.barColor = engine.state == .recording ? .systemRed : .systemBlue
        if engine.state != .recording { waveformView.reset() }

        if let result = engine.lastResult { transcriptView.text = result }
        copyButton.isEnabled = !(transcriptView.text ?? "").isEmpty
    }

    private func updateSessionLabel() {
        let cleanup = CleanupService.shared.isConfigured ? "Claude clean-up on" : "Claude clean-up off (no key)"
        if engine.isSessionActive, let end = engine.sessionEndsAt {
            let remaining = max(0, Int(end.timeIntervalSinceNow))
            sessionLabel.text = "Flow session active · ends in \(remaining / 60):\(String(format: "%02d", remaining % 60)) · \(cleanup)"
        } else {
            sessionLabel.text = "No session. The keyboard mic starts one automatically. · \(cleanup)"
        }
    }

    // MARK: Actions

    @objc private func sessionTapped() {
        if engine.isSessionActive { engine.endSession() } else { engine.startSession() }
    }

    @objc private func micTapped() {
        guard APIKeys.key(.whisperAI) != nil else { showKeys(); return }
        engine.toggle()
    }

    @objc private func copyTapped() {
        UIPasteboard.general.string = transcriptView.text
        statusLabel.text = "Copied to clipboard."
    }

    @objc private func showKeys() {
        let alert = UIAlertController(title: "API Keys",
                                      message: "WhisperAI does the transcription. Claude (Anthropic) cleans up the text and is optional. Keys are stored in this iPhone's Keychain.",
                                      preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = "WhisperAI key (wai_…)"
            field.text = KeychainHelper.load(account: APIKeys.Kind.whisperAI.rawValue)
            field.isSecureTextEntry = true
            field.autocapitalizationType = .none
            field.autocorrectionType = .no
        }
        alert.addTextField { field in
            field.placeholder = "Anthropic key (sk-ant-…), optional"
            field.text = KeychainHelper.load(account: APIKeys.Kind.anthropic.rawValue)
            field.isSecureTextEntry = true
            field.autocapitalizationType = .none
            field.autocorrectionType = .no
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Save", style: .default) { [weak self, weak alert] _ in
            APIKeys.save(alert?.textFields?[0].text ?? "", for: .whisperAI)
            APIKeys.save(alert?.textFields?[1].text ?? "", for: .anthropic)
            self?.updateUI()
        })
        present(alert, animated: true)
    }
}
