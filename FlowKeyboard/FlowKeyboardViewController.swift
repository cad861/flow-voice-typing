//
//  FlowKeyboardViewController.swift
//  FlowKeyboard
//
//  Custom keyboards cannot use the microphone, so this keyboard:
//   • opens the Flow app to record (flowvoice://record), and
//   • inserts the latest transcript the app saved to the App Group.
//  Requires "Allow Full Access" so it can read the shared App Group.
//

import UIKit
import ObjectiveC

final class FlowKeyboardViewController: UIInputViewController {

    private let previewLabel = UILabel()
    private let nextKeyboardButton = UIButton(type: .system)
    private let recordButton = UIButton(type: .system)
    private let insertButton = UIButton(type: .system)
    private let deleteButton = UIButton(type: .system)
    private let spaceButton = UIButton(type: .system)
    private let returnButton = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        buildUI()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshPreview()
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        nextKeyboardButton.isHidden = !needsInputModeSwitchKey
    }

    // MARK: UI

    private func buildUI() {
        let container: UIView = view

        previewLabel.font = .preferredFont(forTextStyle: .footnote)
        previewLabel.textColor = .secondaryLabel
        previewLabel.numberOfLines = 2
        previewLabel.textAlignment = .center

        style(nextKeyboardButton, symbol: "globe")
        nextKeyboardButton.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)

        style(recordButton, title: "Record", symbol: "mic.fill", prominent: true)
        recordButton.addTarget(self, action: #selector(recordTapped), for: .touchUpInside)

        style(insertButton, title: "Insert", symbol: "text.insert", prominent: true)
        insertButton.addTarget(self, action: #selector(insertTapped), for: .touchUpInside)

        style(deleteButton, symbol: "delete.left")
        deleteButton.addTarget(self, action: #selector(deleteTapped), for: .touchUpInside)

        style(spaceButton, title: "space")
        spaceButton.addTarget(self, action: #selector(spaceTapped), for: .touchUpInside)

        style(returnButton, title: "return")
        returnButton.addTarget(self, action: #selector(returnTapped), for: .touchUpInside)

        let actionRow = UIStackView(arrangedSubviews: [recordButton, insertButton])
        actionRow.distribution = .fillEqually
        actionRow.spacing = 8

        let bottomRow = UIStackView(arrangedSubviews: [nextKeyboardButton, spaceButton, deleteButton, returnButton])
        bottomRow.spacing = 8

        let stack = UIStackView(arrangedSubviews: [previewLabel, actionRow, bottomRow])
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
            actionRow.heightAnchor.constraint(equalToConstant: 64),
            bottomRow.heightAnchor.constraint(equalToConstant: 44),
            nextKeyboardButton.widthAnchor.constraint(equalToConstant: 44),
            deleteButton.widthAnchor.constraint(equalToConstant: 56),
            returnButton.widthAnchor.constraint(equalToConstant: 80)
        ])
    }

    private func style(_ button: UIButton, title: String? = nil, symbol: String? = nil, prominent: Bool = false) {
        var config: UIButton.Configuration = prominent ? .filled() : .gray()
        config.title = title
        if let symbol { config.image = UIImage(systemName: symbol) }
        config.imagePadding = 6
        config.cornerStyle = .medium
        button.configuration = config
    }

    private func refreshPreview() {
        if !hasFullAccess {
            previewLabel.text = "Turn on Allow Full Access for Flow in Settings › General › Keyboard."
            insertButton.isEnabled = false
        } else if let text = SharedStore.latestTranscript(maxAge: SharedStore.transcriptMaxAge) {
            previewLabel.text = "“\(text)”"
            insertButton.isEnabled = true
        } else {
            previewLabel.text = "Tap Record to dictate in Flow, then come back and tap Insert."
            insertButton.isEnabled = false
        }
    }

    // MARK: Actions

    @objc private func recordTapped() {
        if !openContainingApp(SharedStore.recordURL) {
            previewLabel.text = "Open the Flow app to record, then come back and tap Insert."
        }
    }

    @objc private func insertTapped() {
        guard let text = SharedStore.latestTranscript(maxAge: SharedStore.transcriptMaxAge) else {
            refreshPreview()
            return
        }
        textDocumentProxy.insertText(text)
        SharedStore.clearTranscript()
        refreshPreview()
    }

    @objc private func deleteTapped() { textDocumentProxy.deleteBackward() }
    @objc private func spaceTapped() { textDocumentProxy.insertText(" ") }
    @objc private func returnTapped() { textDocumentProxy.insertText("\n") }

    /// Keyboards have no supported API to open their containing app.
    /// This walks the responder chain and calls the host application's
    /// openURL:options:completionHandler: through the Objective-C runtime,
    /// because UIApplication.open is unavailable to app extensions.
    /// (The one-argument openURL: does nothing on iOS 18+.) App Review may
    /// question this. Returns false if no responder handles it; it cannot
    /// tell whether the URL actually opened.
    private func openContainingApp(_ url: URL) -> Bool {
        let selector = NSSelectorFromString("openURL:options:completionHandler:")
        typealias OpenURL = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, Any?) -> Void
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
