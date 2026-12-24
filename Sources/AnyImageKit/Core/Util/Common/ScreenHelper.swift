//
//  ScreenHelper.swift
//  AnyImageKit
//
//  Created by 刘栋 on 2019/10/24.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit

struct ScreenHelper {
    static var designRequiresCompatibility: Bool {
        guard #available(iOS 26.0, *) else { return true }
        #if compiler(>=6.4) // Xcode 27+
        if #available(iOS 27.0, *) {
            return false
        }
        #endif
        return Bundle.main.object(forInfoDictionaryKey: "UIDesignRequiresCompatibility") as? Bool ?? false
    }

    static let isFoldable: Bool = {
        let identifier: String
        #if targetEnvironment(simulator)
        identifier = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? ""
        #else
        var systemInfo = utsname()
        guard uname(&systemInfo) == 0 else { return false }
        identifier = withUnsafeBytes(of: &systemInfo.machine) { bytes in
            String(decoding: bytes.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
        #endif
        return identifier == "iPhone19,4"
    }()
    
    static var windowScene: UIWindowScene? {
        let connectedScenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return (connectedScenes.first(where: { $0.activationState == .foregroundActive })) ?? connectedScenes.first(where: { $0.activationState == .foregroundInactive })
    }
    
    static var keyWindow: UIWindow? {
        return windowScene?
            .windows
            .first(where: { $0.isKeyWindow })
    }
    
    static var statusBarFrame: CGRect {
        if let windowScene = windowScene,
           let statusBarFrame = windowScene.statusBarManager?.statusBarFrame {
            return statusBarFrame
        } else {
            return .zero
        }
    }
    
    static var interfaceOrientation: UIInterfaceOrientation {
        if let windowScene = windowScene {
            return windowScene.interfaceOrientation
        } else {
            return .portrait
        }
    }
    
    static var mainBounds: CGRect {
        if #available(iOS 13.0, *) {
            let keyWindow = UIApplication.shared.connectedScenes
                .filter { $0.activationState == .foregroundActive }
                .map { $0 as? UIWindowScene }
                .compactMap { $0 }
                .first?.windows
                .filter { $0.isKeyWindow }.first
            return keyWindow?.bounds ?? .zero
        } else {
            return UIApplication.shared.windows[0].bounds
        }
    }
}
