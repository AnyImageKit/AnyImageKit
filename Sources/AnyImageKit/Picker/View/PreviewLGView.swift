//
//  PreviewLGView.swift
//  AnyImageKit
//
//  Created by Ray Jiang on 2025/11/11.
//  Copyright © 2025 AnyImageKit.org. All rights reserved.
//


import UIKit

final class PreviewLGView: UIView {

    private let buttonDiameter: CGFloat = 48

    private(set) lazy var backButton: UIButton = {
        let button = UIButton(type: .system)
        if #available(iOS 26.0, *) {
            var configuration = UIButton.Configuration.glass()
            configuration.cornerStyle = .capsule
            button.configuration = configuration
        }
        button.snp.makeConstraints { $0.size.equalTo(buttonDiameter) }
        return button
    }()

    private(set) lazy var selectButton: NumberCircleLGButton = {
        let button = NumberCircleLGButton(type: .system)
        if #available(iOS 26.0, *) {
            var configuration = UIButton.Configuration.glass()
            configuration.cornerStyle = .capsule
            configuration.preferredSymbolConfigurationForImage = .init(pointSize: 18, weight: .medium)
            button.configuration = configuration
        }
        button.snp.makeConstraints { $0.size.equalTo(buttonDiameter) }
        return button
    }()
}
