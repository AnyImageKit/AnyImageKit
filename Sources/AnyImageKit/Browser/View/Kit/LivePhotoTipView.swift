//
//  LivePhotoTipView.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2019/10/22.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit
import SnapKit

final class LivePhotoTipView: UIView {

    var onAccessibilityActivate: (() -> Void)?

    var isLivePhotoEnabled: Bool = true {
        didSet {
            guard isLivePhotoEnabled != oldValue else { return }
            applyAppearance()
        }
    }
    
    private var options: BrowserOptionsInfo?
    private var leadingPaddingConstraint: Constraint?
    private var trailingPaddingConstraint: Constraint?
    
    private lazy var glassView: UIVisualEffectView? = BrowserGlassAppearance.makeCapsuleGlassView(isInteractive: true)
    
    private lazy var imageView: UIImageView = {
        let view = UIImageView(frame: .zero)
        return view
    }()
    
    private lazy var label: UILabel = {
        let view = UILabel(frame: .zero)
        view.font = UIFont.systemFont(ofSize: 12)
        return view
    }()
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 6
        accessibilityTraits = .button
        setupView()
        if #available(iOS 17.0, *) {
            registerForTraitChanges(UITraitCollection.systemTraitsAffectingColorAppearance) { (view: LivePhotoTipView, _) in
                view.applyAppearance()
            }
        }
    }
    
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func accessibilityActivate() -> Bool {
        guard isUserInteractionEnabled, let onAccessibilityActivate else { return false }
        onAccessibilityActivate()
        UIAccessibility.post(notification: .announcement, argument: accessibilityValue)
        return true
    }
    
    private func setupView() {
        if let glassView {
            addSubview(glassView)
            glassView.snp.makeConstraints { maker in
                maker.edges.equalToSuperview()
            }
        }
        addSubview(imageView)
        addSubview(label)
        imageView.snp.makeConstraints { maker in
            leadingPaddingConstraint = maker.leading.equalToSuperview().offset(5).constraint
            maker.centerY.equalToSuperview()
            maker.width.height.equalTo(20)
        }
        label.snp.makeConstraints { maker in
            maker.leading.equalTo(imageView.snp.trailing).offset(5)
            trailingPaddingConstraint = maker.trailing.equalToSuperview().offset(-5).constraint
            maker.centerY.equalToSuperview()
        }
    }
}

// MARK: - PickerOptionsConfigurable
extension LivePhotoTipView: BrowserOptionsConfigurable {
    
    func update(options: BrowserOptionsInfo) {
        self.options = options
        applyAppearance()
        updateChildrenConfigurable(options: options)
    }
    
    private func applyAppearance() {
        guard let options else { return }
        let isLiquidGlass = !options.designRequiresCompatibility
        let icon = options.theme[icon: isLivePhotoEnabled ? .livePhoto : .livePhotoSlash]
        label.text = options.theme[string: isLivePhotoEnabled ? .livePhoto : .livePhotoOff]
        accessibilityLabel = options.theme[string: .livePhoto]
        accessibilityValue = options.theme[string: isLivePhotoEnabled ? .livePhotoOn : .livePhotoOff]
        if isLiquidGlass {
            let appearance = BrowserGlassAppearance(options: options, traitCollection: traitCollection)
            glassView?.overrideUserInterfaceStyle = appearance.interfaceStyle
            glassView?.isHidden = false
            backgroundColor = .clear
            layer.cornerRadius = 0
            layer.masksToBounds = false
            label.textColor = appearance.foregroundColor
            imageView.tintColor = appearance.foregroundColor
            imageView.image = icon?.withRenderingMode(.alwaysTemplate)
            leadingPaddingConstraint?.update(offset: 10)
            trailingPaddingConstraint?.update(offset: -10)
        } else {
            let color = options.theme[color: .tipsText]
            glassView?.isHidden = true
            layer.cornerRadius = 6
            backgroundColor = options.theme[color: .background].withAlphaComponent(0.7)
            label.textColor = color
            imageView.tintColor = color
            imageView.image = icon
            leadingPaddingConstraint?.update(offset: 5)
            trailingPaddingConstraint?.update(offset: -5)
        }
        options.theme.labelConfiguration[.livePhotoMark]?.configuration(label)
    }
}
