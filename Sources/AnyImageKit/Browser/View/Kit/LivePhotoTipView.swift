//
//  LivePhotoTipView.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2019/10/22.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit

final class LivePhotoTipView: UIView {

    var onAccessibilityActivate: (() -> Void)?

    var isLivePhotoEnabled: Bool = true {
        didSet {
            guard isLivePhotoEnabled != oldValue else { return }
            applyAppearance()
        }
    }
    
    private var options: BrowserOptionsInfo?
    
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
        addSubview(imageView)
        addSubview(label)
        imageView.snp.makeConstraints { maker in
            maker.left.equalToSuperview().offset(5)
            maker.centerY.equalToSuperview()
            maker.width.height.equalTo(20)
        }
        label.snp.makeConstraints { maker in
            maker.left.equalTo(imageView.snp.right).offset(5)
            maker.right.equalToSuperview().offset(-5)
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
        options.theme.labelConfiguration[.livePhotoMark]?.configuration(label)
    }
    
    private func applyAppearance() {
        guard let options else { return }
        let color = options.theme[color: .tipsText]
        label.textColor = color
        imageView.tintColor = color
        label.text = options.theme[string: isLivePhotoEnabled ? .livePhoto : .livePhotoOff]
        accessibilityLabel = options.theme[string: .livePhoto]
        accessibilityValue = options.theme[string: isLivePhotoEnabled ? .livePhotoOn : .livePhotoOff]
        imageView.image = options.theme[icon: isLivePhotoEnabled ? .livePhoto : .livePhotoSlash]
        backgroundColor = options.theme[color: .background].withAlphaComponent(0.7)
    }
}
