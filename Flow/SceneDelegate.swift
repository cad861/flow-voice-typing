//
//  SceneDelegate.swift
//  Flow
//

import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?
    private let flowViewController = FlowViewController()

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = flowViewController
        window.makeKeyAndVisible()
        self.window = window

        // Launched from the keyboard's "Record" button.
        if let url = connectionOptions.urlContexts.first?.url {
            handle(url: url)
        }
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        if let url = URLContexts.first?.url {
            handle(url: url)
        }
    }

    private func handle(url: URL) {
        guard url.scheme == SharedStore.recordURL.scheme, url.host == "record" else { return }
        // Let the view finish appearing before starting the audio session.
        DispatchQueue.main.async { [weak self] in
            self?.flowViewController.startRecordingIfIdle()
        }
    }
}
