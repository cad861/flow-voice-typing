//
//  FlowKeyboardViewController.swift
//  FlowKeyboard
//
//  Wispr-style voice keyboard. Custom keyboards can't use the microphone,
//  so the mic button drives the Flow app:
//   • No live session: opens Flow (flowvoice://start), which starts a
//     session and begins recording. Swipe back and keep talking.
//   • Live session: tap to start/stop dictation via a Darwin notification.
//  When the app finishes, the cleaned text is typed in automatically.
//  Requires "Allow Full Access" (App Group + network-backed app).
//

import UIKit
import ObjectiveC

final class FlowKeyboardViewController: UIInputViewController {

    private let statusLabel = UILabel()
    private let micButton = UIButton(type: .system)
    private let nextKeyboardButton = UIButton(type: .system)
    private let reinsertButton = UIButton(type: .system)
    private let deleteButton = UIButton(type: .system)
    private let spaceButton = UIButton(type: .system)
    private let returnButton = UIButton(type: .system)
    private var pollTimer: Timer?

    override func viewDidLoad() {
        super.viewDidLoad()
        buildUI()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        DarwinNotifier.shared.observe(SharedStore.stateNotification) { [weak self] in
            self?.refresh()
        }
        // Backup in case a notification is missed while the keyboard was hidden.
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        refresh()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        pollTimer?.invalidate()
        pollTimer = nil
        DarwinNotifier.shared.stopObserving(SharedStore.stateNotification)
    }

    override func viewWillLayoutSubviews() {
        nextKeyboardButton.isHidden = !needsInputModeSwitchKey
        super.viewWillLayoutSubviews()
    }

    // MARK: UI

    private func buildUI() {
        let container: UIView = view

        statusLabel.font = .preferredFont(forTextStyle: .footnote)
        statusLabel.textColor = .secondaryLabel
        statusLabel.numberOfLines = 2
        statusLabel.textAlignment = .center

        micButton.addTarget(self, action: #selector(micTapped), for: .touchUpInside)

        style(nextKeyboardButton, symbol: "globe")
        nextKeyboardButton.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)

        style(reinsertButton, symbol: "arrow.uturn.backward")
        reinsertButton.accessibilityLabel = "Insert last dictation again"
        reinsertButton.addTarget(self, action: #selector(reinsertTapped), for: .touchUpInside)

        style(deleteButton, symbol: "delete.left")
        deleteButton.addTarget(self, action: #selector(deleteTapped), for: .touchUpInside)

        style(spaceButton, title: "space")
        spaceButton.addTarget(self, action: #selector(spaceTapped), for: .touchUpInside)

        style(returnButton, title: "return")
        returnButton.addTarget(self, action: #selector(returnTapped), for: .touchUpInside)

        let bottomRow = UIStackView(arrangedSubviews: [nextKeyboardButton, reinsertButton, spaceButton, deleteButton, returnButton])
        bottomRow.spacing = 6

        let stack = UIStackView(arrangedSubviews: [statusLabel, micButton, bottomRow])
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)

        let height = container.heightAnchor.constraint(equalToConstant: 216)
        height.priority = .defaultHigh

        NSLayoutConstraint.activate([
            height,
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 8),
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -8),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -8),
            micButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 96),
            bottomRow.heightAnchor.constraint(equalToConstant: 44),
            nextKeyboardButton.widthAnchor.constraint(equalToConstant: 44),
            reinsertButton.widthAnchor.constraint(equalToConstant: 44),
            deleteButton.widthAnchor.constraint(equalToConstant: 52),
            returnButton.widthAnchor.constraint(equalToConstant: 76)
        ])
    }

    private func style(_ button: UIButton, title: String? = nil, symbol: String? = nil) {
        var config = UIButton.Configuration.gray()
        config.title = title
        if let symbol { config.image = UIImage(systemName: symbol) }
        config.cornerStyle = .medium
        button.configuration = config
    }

    private func refresh() {
        // Type any finished dictation into the field, once.
        if hasFullAccess, SharedStore.keyboardAwaitingInsert, let pending = SharedStore.pendingTranscript() {
            insert(pending.text)
            SharedStore.markInserted(id: pending.id)
        }

        // If the app was killed mid-dictation its state is stale; only trust
        // it while the app's session heartbeat is live.
        let state = (hasFullAccess && SharedStore.isSessionActive) ? SharedStore.state : .idle
        var config = UIButton.Configuration.filled()
        config.cornerStyle = .large
        config.imagePadding = 10
        config.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 26, weight: .semibold)

        if !hasFullAccess {
            config.title = "Enable Full Access"
            config.image = UIImage(systemName: "lock.fill")
            config.baseBackgroundColor = .systemGray
            statusLabel.text = "Settings › General › Keyboard › Keyboards › Flow › Allow Full Access"
        } else {
            switch state {
            case .recording:
                config.title = "Tap to finish"
                config.image = UIImage(systemName: "stop.fill")
                config.baseBackgroundColor = .systemRed
                statusLabel.text = "Listening…"
            case .processing:
                config.title = "Working…"
                config.image = UIImage(systemName: "hourglass")
                config.baseBackgroundColor = .systemGray
                statusLabel.text = "Transcribing…"
            case .idle:
                config.title = SharedStore.isSessionActive ? "Tap to talk" : "Start Flow"
                config.image = UIImage(systemName: "mic.fill")
                config.baseBackgroundColor = .systemBlue
                if let error = SharedStore.lastError {
                    statusLabel.text = error
                } else if SharedStore.isSessionActive {
                    statusLabel.text = "Flow session active"
                } else {
                    statusLabel.text = "Tap to open Flow, then swipe back and talk."
                }
            }
        }
        micButton.configuration = config
        micButton.isEnabled = state != .processing
        reinsertButton.isEnabled = hasFullAccess && SharedStore.latestTranscript() != nil
    }

    private func insert(_ text: String) {
        // Add a space when continuing after existing text.
        if let before = textDocumentProxy.documentContextBeforeInput,
           let last = before.last, !last.isWhitespace {
            textDocumentProxy.insertText(" ")
        }
        textDocumentProxy.insertText(text)
    }

    // MARK: Actions

    @objc private func micTapped() {
        guard hasFullAccess else { refresh(); return }
        if SharedStore.state == .idle { SharedStore.beginKeyboardDictation() }
        if SharedStore.isSessionActive {
            SharedStore.lastError = nil
            DarwinNotifier.post(SharedStore.toggleNotification)
        } else if !openContainingApp(SharedStore.startURL) {
            statusLabel.text = "Open the Flow app and tap Start Flow session."
        }
    }

    @objc private func reinsertTapped() {
        guard let latest = SharedStore.latestTranscript() else { return }
        insert(latest.text)
    }

    @objc private func deleteTapped() { textDocumentProxy.deleteBackward() }
    @objc private func spaceTapped() { textDocumentProxy.insertText(" ") }
    @objc private func returnTapped() { textDocumentProxy.insertText("\n") }

    /// Keyboards have no public API to open their containing app. This walks
    /// the responder chain and calls the host's
    /// openURL:options:completionHandler: through the Objective-C runtime
    /// (UIApplication.open is unavailable to extensions; the one-argument
    /// openURL: is a no-op on iOS 18+). App Review may question it.
    private func openContainingApp(_ url: URL) -> Bool {
        let selector = NSSelectorFromString("openURL:options:completionHandler:")
        typealias OpenURL = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, AnyObject?) -> Void
        var responder: UIResponder? = self
        while let current = responder {
            if current.responds(to: selector),
               let imp = class_getMethodImplementation(type(of: current), selector) {
                let open = unsafeBitCast(imp, to: OpenURL.self)
                open(current, selector, url as NSURL, NSDictionary(), nil)
                return true
            }
            responder = current.next
        }
        return false
    }
}
