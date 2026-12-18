//
//  PhotoPreviewController+LiquidGlass.swift
//  AnyImageKit
//
//  Created by Ray Jiang on 2025/11/11.
//  Copyright © 2025 AnyImageKit.org. All rights reserved.
//

import UIKit

extension PhotoPreviewController {
    
    func lgSetupNavigation() {
        guard #available(iOS 26.0, *) else { return }

        let options = manager.options
        let theme = options.theme
        let backImage = theme[icon: .returnButtonLiquidGlass]
        let backLabel = theme[string: .back]
        let usesCustomButtons = theme.glassButtonConfiguration[.back] != nil || theme.glassButtonConfiguration[.select] != nil
        let backItem: UIBarButtonItem
        if usesCustomButtons {
            let backButton = lgView.backButton
            backButton.configuration?.image = backImage
            backButton.accessibilityLabel = backLabel
            backButton.addTarget(self, action: #selector(backButtonTapped), for: .touchUpInside)
            theme.applyGlassButtonConfiguration(.back, to: backButton)
            backItem = UIBarButtonItem(customView: backButton)
        } else {
            backItem = UIBarButtonItem(image: backImage, style: .plain, target: self, action: #selector(backButtonTapped))
            backItem.accessibilityLabel = backLabel
        }
        configurePreviewGlassItem(backItem)
        navigationItem.leftBarButtonItem = backItem

        let selectItem: UIBarButtonItem
        if usesCustomButtons {
            let selectButton = lgView.selectButton
            selectButton.addTarget(self, action: #selector(selectButtonTapped), for: .touchUpInside)
            selectButton.update(options: options)
            selectItem = UIBarButtonItem(customView: selectButton)
        } else {
            selectItem = UIBarButtonItem(image: UIImage(systemName: "checkmark"), style: .plain, target: self, action: #selector(selectButtonTapped))
            selectItem.accessibilityLabel = theme[string: .pickerSelectPhoto]
        }
        configurePreviewGlassItem(selectItem)
        navigationItem.rightBarButtonItem = selectItem

        #if canImport(UIKit, _version: 9127.0.84)
        if #available(iOS 27.0, *), ScreenHelper.isFoldable {
            navigationItem.navigationBarMinimization.minimizationBehavior = .never
        }
        #endif
    }

    func lgSyncSelection(number: Int, isSelected: Bool, animated: Bool) {
        guard #available(iOS 26.0, *), let item = navigationItem.rightBarButtonItem else { return }
        if let button = item.customView as? NumberCircleLGButton {
            button.setNum(number, isSelected: isSelected, animated: animated)
            return
        }

        let theme = manager.options.theme
        item.style = isSelected ? .prominent : .plain
        item.tintColor = isSelected ? theme[color: .primary] : nil
        item.accessibilityLabel = theme[string: isSelected ? .pickerUnselectPhoto : .pickerSelectPhoto]
        item.accessibilityValue = isSelected ? String(number) : nil
        if isSelected {
            // Keep an image-only item so the system gives the number the same round background as the checkmark.
            let title = NSAttributedString(string: String(number), attributes: [.font: UIFont.systemFont(ofSize: 18, weight: .medium)])
            let size = title.size()
            let side = ceil(max(size.width, size.height))
            item.image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { _ in
                title.draw(at: CGPoint(x: (side - size.width) / 2, y: (side - size.height) / 2))
            }.withRenderingMode(.alwaysTemplate)
        } else {
            item.image = UIImage(systemName: "checkmark")
        }
    }

    @available(iOS 26.0, *)
    private func configurePreviewGlassItem(_ item: UIBarButtonItem) {
        item.hidesSharedBackground = item.customView != nil
    }
}
