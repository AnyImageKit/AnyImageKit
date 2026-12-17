//
//  EditorBrushToolView.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2019/10/24.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit

protocol EditorBrushToolViewDelegate: AnyObject {
    
    func brushToolView(_ brushToolView: EditorBrushToolView, colorDidChange color: UIColor)
    
}

final class EditorBrushToolView: EditorPaletteView {
    
    weak var delegate: EditorBrushToolViewDelegate?
    
    private(set) var currentIdx: Int
    
    private let options: EditorPhotoOptionsInfo
    private let colorOptions: [EditorBrushColorOption]
    private var colorButtons: [UIControl] = []
    private let spacing: CGFloat = 10
    private let itemWidth: CGFloat = 24
    private let buttonWidth: CGFloat = 34
    
    init(frame: CGRect, options: EditorPhotoOptionsInfo) {
        self.colorOptions = options.brushColors
        self.currentIdx = options.defaultBrushIndex
        self.options = options
        super.init(frame: frame)
        setupView()
    }
    
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func updateSelection() {
        for (idx, colorView) in colorButtons.enumerated() {
            let scale: CGFloat = idx == currentIdx ? 1.25 : 1.0
            if let button = colorView as? ColorButton {
                button.setColorSelected(idx == currentIdx)
            }
            if #available(iOS 14.0, *) {
                if let colorWell = colorView as? ColorWell {
                    colorWell.transform = CGAffineTransform(scaleX: scale, y: scale)
                }
            }
        }
    }
    
    private func setupView() {
        for (idx, option) in colorOptions.enumerated() {
            colorButtons.append(createColorButton(by: option, idx: idx))
        }
        installOptionStrip(colorButtons, spacing: spacing, width: buttonWidth, scroll: scroll)
        updateSelection()
    }

    private func createColorButton(by option: EditorBrushColorOption, idx: Int) -> UIControl {
        switch option {
        case .custom(let color):
            let button = ColorButton(tag: idx, size: itemWidth, color: color, borderWidth: 2, borderColor: UIColor.white)
            button.addTarget(self, action: #selector(colorButtonTapped(_:)), for: .touchUpInside)
            options.theme.buttonConfiguration[.brush(option)]?.configuration(button.colorView)
            return button
        case .colorWell(let color):
            if #available(iOS 14.0, *) {
                let colorWell = ColorWell(itemSize: itemWidth, borderWidth: 2)
                colorWell.backgroundColor = .clear
                colorWell.tag = idx
                colorWell.selectedColor = color
                colorWell.supportsAlpha = false
                colorWell.addTarget(self, action: #selector(colorWellTapped(_:)), for: .touchUpInside)
                colorWell.addTarget(self, action: #selector(colorWellValueChanged(_:)), for: .valueChanged)
                return colorWell
            } else {
                let button = ColorButton(tag: idx, size: itemWidth, color: color, borderWidth: 2, borderColor: UIColor.white)
                button.addTarget(self, action: #selector(colorButtonTapped(_:)), for: .touchUpInside)
                options.theme.buttonConfiguration[.brush(option)]?.configuration(button.colorView)
                return button
            }
        }
    }
}

// MARK: - Target
extension EditorBrushToolView {
    
    @objc private func colorButtonTapped(_ sender: UIButton) {
        if currentIdx != sender.tag {
            currentIdx = sender.tag
            updateSelection()
        }
        delegate?.brushToolView(self, colorDidChange: colorOptions[currentIdx].color)
    }
    
    @available(iOS 14, *)
    @objc private func colorWellTapped(_ sender: ColorWell) {
        if currentIdx != sender.tag {
            currentIdx = sender.tag
            updateSelection()
        }
        delegate?.brushToolView(self, colorDidChange: sender.selectedColor ?? .white)
    }
    
    @available(iOS 14, *)
    @objc private func colorWellValueChanged(_ sender: ColorWell) {
        delegate?.brushToolView(self, colorDidChange: sender.selectedColor ?? .white)
    }
}
