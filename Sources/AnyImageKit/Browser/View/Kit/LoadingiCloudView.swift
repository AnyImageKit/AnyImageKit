//
//  LoadingiCloudView.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2019/10/14.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit
import SnapKit

final public class LoadingiCloudView: UIView {
    
    private var options: BrowserOptionsInfo?
    private var leadingPaddingConstraint: Constraint?
    private var trailingPaddingConstraint: Constraint?
    
    private lazy var glassView: UIVisualEffectView? = BrowserGlassAppearance.makeCapsuleGlassView()
    
    private lazy var imageView: UIImageView = {
        let view = UIImageView(frame: .zero)
        return view
    }()
    
    private lazy var tipsLabel: UILabel = {
        let view = UILabel(frame: .zero)
        view.font = UIFont.systemFont(ofSize: 12)
        return view
    }()
    
    private lazy var progressLabel: UILabel = {
        let view = UILabel(frame: .zero)
        view.text = "0%"
        view.font = UIFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        return view
    }()
    
    override public init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 6
        setupView()
        if #available(iOS 17.0, *) {
            registerForTraitChanges(UITraitCollection.systemTraitsAffectingColorAppearance) { (view: LoadingiCloudView, _) in
                view.applyAppearance()
            }
        }
    }
    
    required public init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupView() {
        if let glassView {
            addSubview(glassView)
            glassView.snp.makeConstraints { maker in
                maker.edges.equalToSuperview()
            }
        }
        addSubview(imageView)
        addSubview(tipsLabel)
        addSubview(progressLabel)
        
        imageView.snp.makeConstraints { maker in
            leadingPaddingConstraint = maker.leading.equalToSuperview().offset(5).constraint
            maker.centerY.equalToSuperview()
            maker.width.height.equalTo(20)
        }
        tipsLabel.snp.makeConstraints { maker in
            maker.leading.equalTo(imageView.snp.trailing).offset(5)
            maker.centerY.equalToSuperview()
        }
        progressLabel.snp.makeConstraints { maker in
            maker.leading.equalTo(tipsLabel.snp.trailing).offset(5)
            trailingPaddingConstraint = maker.trailing.equalToSuperview().offset(-5).priority(.high).constraint
            maker.centerY.equalToSuperview()
        }
    }
}

// MARK: - PickerOptionsConfigurable
extension LoadingiCloudView: BrowserOptionsConfigurable {
    
    public func update(options: BrowserOptionsInfo) {
        self.options = options
        applyAppearance()
        updateChildrenConfigurable(options: options)
    }
    
    private func applyAppearance() {
        guard let options else { return }
        let isLiquidGlass = !options.designRequiresCompatibility
        tipsLabel.text = options.theme[string: .browserDownloadingFromiCloud]
        let icon = options.theme[icon: .iCloud]
        if isLiquidGlass {
            let appearance = BrowserGlassAppearance(options: options, traitCollection: traitCollection)
            glassView?.overrideUserInterfaceStyle = appearance.interfaceStyle
            glassView?.isHidden = false
            backgroundColor = .clear
            layer.cornerRadius = 0
            layer.masksToBounds = false
            progressLabel.textColor = appearance.foregroundColor
            tipsLabel.textColor = appearance.foregroundColor
            imageView.tintColor = appearance.foregroundColor
            imageView.image = icon?.withRenderingMode(.alwaysTemplate)
            leadingPaddingConstraint?.update(offset: 10)
            trailingPaddingConstraint?.update(offset: -10)
        } else {
            let color = options.theme[color: .tipsText]
            glassView?.isHidden = true
            layer.cornerRadius = 6
            backgroundColor = options.theme[color: .background].withAlphaComponent(0.7)
            progressLabel.textColor = color
            tipsLabel.textColor = color
            imageView.tintColor = color
            imageView.image = icon
            leadingPaddingConstraint?.update(offset: 5)
            trailingPaddingConstraint?.update(offset: -5)
        }
        options.theme.labelConfiguration[.loadingFromiCloudTips]?.configuration(tipsLabel)
        options.theme.labelConfiguration[.loadingFromiCloudProgress]?.configuration(progressLabel)
    }
    
}

// MARK: - Function
extension LoadingiCloudView {
    
    public func reset() {
        setProgress(0)
        isHidden = true
    }
    
    public func setProgress(_ progress: Double) {
        progressLabel.text = "\(Int(progress * 100))%"
    }
}
