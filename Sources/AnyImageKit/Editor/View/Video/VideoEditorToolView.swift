//
//  VideoEditorToolView.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2019/12/19.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit

protocol VideoEditorToolViewDelegate: AnyObject {
    
    func videoEditorTool(_ tool: VideoEditorToolView, optionDidChange option: EditorVideoToolOption?)
}

final class VideoEditorToolView: UIView {

    public weak var delegate: VideoEditorToolViewDelegate?
    private(set) var currentOption: EditorVideoToolOption?
    
    private(set) lazy var doneButton: UIButton = {
        let view = UIButton(type: .custom)
        view.layer.cornerRadius = 2
        view.backgroundColor = options.theme[color: .primary]
        view.setTitle(options.theme[string: .done], for: .normal)
        view.setTitleColor(.white, for: .normal)
        view.titleLabel?.font = .systemFont(ofSize: 16)
        view.contentEdgeInsets = UIEdgeInsets(top: 5, left: 12, bottom: 5, right: 12)
        return view
    }()
    let optionsView = UIView()
    private let stackView = UIStackView()
    private var buttons: [UIButton] = []
    
    private let options: EditorVideoOptionsInfo
    
    init(frame: CGRect, options: EditorVideoOptionsInfo) {
        self.options = options
        super.init(frame: frame)
        setupView()
    }
    
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupView() {
        addSubview(optionsView)
        optionsView.addSubview(stackView)
        addSubview(doneButton)

        optionsView.isHidden = options.toolOptions.isEmpty
        stackView.spacing = 8
        stackView.axis = .horizontal
        stackView.alignment = .fill
        stackView.distribution = .fillEqually
        for (idx, option) in options.toolOptions.enumerated() {
            let button = createButton(tag: idx, option: option)
            buttons.append(button)
            stackView.addArrangedSubview(button)
            options.theme.buttonConfiguration[.videoOptions(option)]?.configuration(button)
        }
        let appearance = options.appearance
        if appearance == .liquidGlass {
            doneButton.backgroundColor = .clear
            appearance.installBackground(on: optionsView)
            appearance.installBackground(on: doneButton, tint: options.theme[color: .primary])
        }
        options.theme.buttonConfiguration[.done]?.configuration(doneButton)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let layout = EditorLayout(bounds: bounds, safeArea: safeAreaInsets)
        let area = layout.area
        doneButton.frame = layout.doneFrame(intrinsicWidth: doneButton.intrinsicContentSize.width,
                                            glass: options.appearance == .liquidGlass)
        optionsView.frame = layout.optionsFrame(count: buttons.count, doneWidth: doneButton.bounds.width)
        stackView.axis = layout.mode == .regular ? .vertical : .horizontal
        stackView.frame = optionsView.bounds

        if effectiveUserInterfaceLayoutDirection == .rightToLeft {
            optionsView.frame.origin.x = 2 * area.midX - optionsView.frame.maxX
            doneButton.frame.origin.x = 2 * area.midX - doneButton.frame.maxX
        }
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if isHidden || !isUserInteractionEnabled || alpha < 0.01 {
            return nil
        }
        for subView in [optionsView, doneButton] {
            if let hitView = subView.hitTest(subView.convert(point, from: self), with: event) {
                return hitView
            }
        }
        return nil
    }
    
    private func createButton(tag: Int, option: EditorVideoToolOption) -> UIButton {
        let button = UIButton(type: .custom)
        let image = options.theme[icon: option.iconKey]?.withRenderingMode(.alwaysTemplate)
        button.tag = tag
        button.setImage(image, for: .normal)
        button.imageView?.tintColor = .white
        button.addTarget(self, action: #selector(optionButtonTapped(_:)), for: .touchUpInside)
        button.accessibilityLabel = options.theme[string: option.stringKey]
        return button
    }
    
    private func selectButton(_ button: UIButton) {
        currentOption = options.toolOptions[button.tag]
        for btn in buttons {
            let isSelected = btn == button
            btn.isSelected = isSelected
            btn.imageView?.tintColor = isSelected ? options.theme[color: .primary] : .white
        }
    }
}

// MARK: - Public
extension VideoEditorToolView {
    
    func selectOption(_ option: EditorVideoToolOption) -> Bool {
        guard let idx = options.toolOptions.firstIndex(of: option) else { return false }
        selectButton(buttons[idx])
        return true
    }
    
    func unselectButtons() {
        self.currentOption = nil
        for button in buttons {
            button.isSelected = false
            button.imageView?.tintColor = .white
        }
    }
}

// MARK: - Target
extension VideoEditorToolView {
    
    @objc private func optionButtonTapped(_ sender: UIButton) {
        if let current = currentOption, options.toolOptions[sender.tag] == current {
            unselectButtons()
        } else {
            selectButton(sender)
        }
        delegate?.videoEditorTool(self, optionDidChange: currentOption)
    }
}
