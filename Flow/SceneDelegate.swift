//
//  SceneDelegate.swift
//  Flow
//

import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = FlowViewController()
        window.makeKeyAndVisible()
        self.window = window

        if let url = connectionOptions.urlContexts.first?.url {
            handle(url)
        }
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        if let url = URLContexts.first?.url {
            handle(url)
        }
    }

    /// flowvoice://start — sent by the keyboard's mic button when no session
    /// is running. Starts a session and begins recording immediately, so the
    /// user can swipe back to their app and keep talking.
    private func handle(_ url: URL) {
        guard url.scheme == SharedStore.startURL.scheme, url.host == "start" else { return }
        DispatchQueue.main.async {
            DictationEngine.shared.startSession { ok in
                if ok { DictationEngine.shared.startRecording() }
            }
        }
    }
}
