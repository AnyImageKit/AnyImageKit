//
//  EditorTextToolView.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2019/12/2.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit

protocol EditorTextToolViewDelegate: AnyObject {
    
    func textToolView(_ toolView: EditorTextToolView, textButtonTapped isSelected: Bool)
    func textToolView(_ toolView: EditorTextToolView, colorDidChange idx: Int)
}

final class EditorTextToolView: UIView {
    
    weak var delegate: EditorTextToolViewDelegate?
    
    private var currentIdx: Int
    private let scroll = EditorOptionScrollView()
    var preferredWidth: CGFloat { buttonWidth + scroll.preferredLength }
    
    private lazy var textButton: UIButton = {
        let view = UIButton(type: .custom)
        view.isSelected = true
        view.setImage(options.theme[icon: .textNormalIcon], for: .normal)
        view.setImage(options.theme[icon: .photoToolText], for: .selected)
        view.addTarget(self, action: #selector(textButtonTapped(_:)), for: .touchUpInside)
        return view
    }()
    
    private let options: EditorPhotoOptionsInfo
    private let colorOptions: [EditorTextColor]
    private var colorButtons: [ColorButton] = []
    private let spacing: CGFloat = 10
    private let itemWidth: CGFloat = 24
    private let buttonWidth: CGFloat = 34
    
    init(frame: CGRect, options: EditorPhotoOptionsInfo, idx: Int, isTextSelected: Bool) {
        self.options = options
        self.colorOptions = options.textColors
        self.currentIdx = idx
        super.init(frame: frame)
        setupView()
        self.textButton.isSelected = isTextSelected
    }
    
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupView() {
        addSubview(textButton)
        textButton.snp.makeConstraints { maker in
            maker.leading.equalToSuperview().offset(options.appearance == .liquidGlass ? 0 : 12)
            maker.centerY.equalToSuperview()
            maker.width.height.equalTo(buttonWidth)
        }
        options.theme.buttonConfiguration[.textSwitch]?.configuration(textButton)

        colorButtons = colorOptions.enumerated().map { createColorView($0.element, idx: $0.offset) }
        scroll.fadesBothEdges = options.appearance == .liquidGlass
        installOptionStrip(colorButtons, spacing: spacing, width: buttonWidth, scroll: scroll, after: textButton)
        updateSelection()
    }

    private func updateSelection() {
        for button in colorButtons {
            button.setColorSelected(button.tag == currentIdx)
        }
    }

    private func createColorView(_ color: EditorTextColor, idx: Int) -> ColorButton {
        let view = ColorButton(tag: idx, size: itemWidth, color: color.color, borderWidth: 2, borderColor: UIColor.white)
        view.addTarget(self, action: #selector(colorButtonTapped(_:)), for: .touchUpInside)
        options.theme.buttonConfiguration[.textColor(color)]?.configuration(view.colorView)
        return view
    }
}

// MARK: - Target
extension EditorTextToolView {
    
    @objc private func textButtonTapped(_ sender: UIButton) {
        sender.isSelected = !sender.isSelected
        delegate?.textToolView(self, textButtonTapped: sender.isSelected)
    }
    
    @objc private func colorButtonTapped(_ sender: UIButton) {
        if currentIdx != sender.tag {
            currentIdx = sender.tag
            updateSelection()
            delegate?.textToolView(self, colorDidChange: sender.tag)
        }
    }
}
