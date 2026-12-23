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
        guard let inputView = inputView else { return }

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
        inputView.addSubview(stack)

        let height = inputView.heightAnchor.constraint(equalToConstant: 216)
        height.priority = .defaultHigh

        NSLayoutConstraint.activate([
            height,
            stack.topAnchor.constraint(equalTo: inputView.topAnchor, constant: 8),
            stack.leadingAnchor.constraint(equalTo: inputView.leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: inputView.trailingAnchor, constant: -8),
            stack.bottomAnchor.constraint(equalTo: inputView.bottomAnchor, constant: -8),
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
        } else if let text = SharedStore.latestTranscript() {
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
        guard let text = SharedStore.latestTranscript() else {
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
    /// This walks the responder chain to the host UIApplication — a widely
    /// used workaround that App Review may question. Returns false if it
    /// could not find one.
    private func openContainingApp(_ url: URL) -> Bool {
        var responder: UIResponder? = self
        while let current = responder {
            if let application = current as? UIApplication {
                application.open(url, options: [:], completionHandler: nil)
                return true
            }
            responder = current.next
        }
        return false
    }
}
