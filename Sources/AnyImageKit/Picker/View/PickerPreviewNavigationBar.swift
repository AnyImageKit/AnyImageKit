//
//  PickerPreviewNavigationBar.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2019/9/17.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit

final class PickerPreviewNavigationBar: UIView {
    
    let backEvent = Delegate<Void, Void>()
    let selectEvent = Delegate<Void, Void>()
    
    private lazy var backButton: UIButton = {
        let view = UIButton(type: .custom)
        view.imageEdgeInsets = UIEdgeInsets(top: 0, left: -15, bottom: 0, right: 0)
        view.addTarget(self, action: #selector(backButtonTapped), for: .touchUpInside)
        return view
    }()
    private lazy var selectButton: NumberCircleButton = {
        let view = NumberCircleButton(frame: .zero, style: .large)
        view.addTarget(self, action: #selector(selectButtonTapped), for: .touchUpInside)
        return view
    }()
    
    private var didSetupView = false
    
    override init(frame: CGRect) {
        super.init(frame: frame)
    }
    
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
}

// MARK: - Action
extension PickerPreviewNavigationBar {
    
    @objc private func backButtonTapped() {
        backEvent.call()
    }
    
    @objc private func selectButtonTapped() {
        selectEvent.call()
    }
}

// MARK: - PickerOptionsConfigurable
extension PickerPreviewNavigationBar {
    
    func setNum(_ num: Int, isSelected: Bool, animated: Bool) {
        selectButton.setNum(num, isSelected: isSelected, animated: animated)
    }
    
}

// MARK: - PickerOptionsConfigurable
extension PickerPreviewNavigationBar: PickerOptionsConfigurable {
    
    func update(options: PickerOptionsInfo) {
        if !didSetupView {
            didSetupView = true
            setupView()
        }
        
        backgroundColor = options.theme[color: .toolBar].withAlphaComponent(0.95)
        backButton.setImage(options.theme[icon: .returnButton], for: .normal)
        backButton.accessibilityLabel = options.theme[string: .back]
        options.theme.buttonConfiguration[.backInPreview]?.configuration(backButton)

        updateChildrenConfigurable(options: options)
    }
}

// MARK: - UI
extension PickerPreviewNavigationBar {
    
    private func setupView() {
        let contentView = UILayoutGuide()
        addLayoutGuide(contentView)
        contentView.snp.makeConstraints { maker in
            maker.left.right.equalTo(safeAreaLayoutGuide)
            maker.bottom.equalToSuperview()
            maker.height.equalTo(44)
        }
        
        addSubview(backButton)
        addSubview(selectButton)
        backButton.snp.makeConstraints { maker in
            maker.left.equalTo(contentView).offset(8)
            maker.centerY.equalTo(contentView)
            maker.width.height.equalTo(44)
        }
        selectButton.snp.makeConstraints { maker in
            maker.right.equalTo(contentView).offset(-4)
            maker.centerY.equalTo(contentView)
            maker.width.height.equalTo(45)
        }
    }
}
