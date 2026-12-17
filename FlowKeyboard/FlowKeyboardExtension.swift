//
//  FlowKeyboardExtension.swift
//  FlowKeyboard
//

import UIKit
import UniformTypeIdentifiers

class FlowKeyboardExtension: UIResponder {
    
    var window: UIWindow?
    
    override init() {
        super.init()
        
        // Create and configure the window
        window = UIWindow(frame: UIScreen.main.bounds)
        
        // Set the keyboard view controller as the root
        let storyboard = UIStoryboard(name: "MainInterface", bundle: nil)
        let viewController = storyboard.instantiateViewController(withIdentifier: "FlowKeyboardViewController")
        window?.rootViewController = viewController
        
        // Make the window key and visible
        window?.makeKeyAndVisible()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
