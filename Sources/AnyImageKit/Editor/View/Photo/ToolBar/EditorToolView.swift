//
//  EditorToolView.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2019/10/24.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit

final class EditorToolView: UIView {
    
    var currentOption: EditorPhotoToolOption? {
        editOptionsView.currentOption
    }
    
    private(set) lazy var topCoverView: GradientView = {
        let view = GradientView(frame: .zero)
        view.layer.colors = [
            UIColor.black.withAlphaComponent(0.12).cgColor,
            UIColor.black.withAlphaComponent(0.12).cgColor,
            UIColor.black.withAlphaComponent(0).cgColor,
        ]
        view.layer.locations = [0, 0.5, 1]
        view.layer.startPoint = CGPoint(x: 0.5, y: 0)
        view.layer.endPoint = CGPoint(x: 0.5, y: 1)
        return view
    }()
    private(set) lazy var bottomCoverView: GradientView = {
        let view = GradientView(frame: .zero)
        view.layer.colors = [
            UIColor.black.withAlphaComponent(0.25).cgColor,
            UIColor.black.withAlphaComponent(0).cgColor,
        ]
        view.layer.locations = [0, 1]
        view.layer.startPoint = CGPoint(x: 0.5, y: 1)
        view.layer.endPoint = CGPoint(x: 0.5, y: 0)
        return view
    }()
    
    private(set) lazy var editOptionsView: EditorEditOptionsView = {
        let view = EditorEditOptionsView(frame: .zero, options: options)
        view.delegate = self
        return view
    }()
    private(set) lazy var brushToolView: EditorBrushToolView = {
        let view = EditorBrushToolView(frame: .zero, options: options)
        view.delegate = self
        view.isHidden = true
        return view
    }()
    private(set) lazy var cropToolView: EditorCropToolView = {
        let view = EditorCropToolView(frame: .zero, options: options)
        view.delegate = self
        view.isHidden = true
        return view
    }()
    private(set) lazy var mosaicToolView: EditorMosaicToolView = {
        let view = EditorMosaicToolView(frame: .zero, options: options)
        view.delegate = self
        view.isHidden = true
        return view
    }()
    private(set) lazy var doneButton: UIButton = {
        let view = UIButton(type: .custom)
        view.layer.cornerRadius = 2
        view.backgroundColor = options.theme[color: .primary]
        view.setTitle(options.theme[string: .done], for: .normal)
        view.setTitleColor(UIColor.white, for: .normal)
        view.titleLabel?.font = UIFont.systemFont(ofSize: 16)
        view.contentEdgeInsets = UIEdgeInsets(top: 5, left: 12, bottom: 5, right: 12)
        view.addTarget(self, action: #selector(doneButtonTapped), for: .touchUpInside)
        return view
    }()
    
    private(set) lazy var cancelButton: UIButton = {
        let button = UIButton(type: .system)
        button.setTitle(options.theme[string: .cancel], for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 16)
        button.contentEdgeInsets = UIEdgeInsets(top: 5, left: 12, bottom: 5, right: 12)
        button.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)
        return button
    }()
    private(set) lazy var undoButton = historyButton(redo: false)
    private(set) lazy var redoButton = historyButton(redo: true)

    private func historyButton(redo: Bool) -> UIButton {
        let button = UIButton(type: .system)
        let icon = options.theme[icon: .photoToolUndo]
        button.setImage(redo ? icon?.withHorizontallyFlippedOrientation() : icon, for: .normal)
        button.contentEdgeInsets = UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        button.imageView?.contentMode = .scaleAspectFit
        button.tintColor = .white
        button.isEnabled = false
        button.accessibilityLabel = options.theme[string: redo ? .redo : .undo]
        button.addTarget(self, action: #selector(historyTapped(_:)), for: .touchUpInside)
        return button
    }

    func setHistory(undo: Bool, redo: Bool, hidden: Bool) {
        undoButton.isEnabled = undo
        redoButton.isEnabled = redo
        undoButton.isHidden = hidden
        redoButton.isHidden = hidden
        cancelButton.isHidden = hidden
    }

    @objc private func cancelTapped() { context.action(.back) }

    @objc private func historyTapped(_ button: UIButton) {
        context.action(button === undoButton ? .undo : .redo)
    }

    /// Context
    private let context: PhotoEditorContext
    /// 配置项
    private var options: EditorPhotoOptionsInfo {
        return context.options
    }
    
    init(frame: CGRect, context: PhotoEditorContext) {
        self.context = context
        super.init(frame: frame)
        setupView()
    }
    
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupView() {
        addSubview(topCoverView)
        addSubview(bottomCoverView)
        addSubview(editOptionsView)
        addSubview(brushToolView)
        addSubview(cropToolView)
        addSubview(mosaicToolView)
        addSubview(doneButton)
        addSubview(cancelButton)
        addSubview(undoButton)
        addSubview(redoButton)
        
        topCoverView.snp.makeConstraints { maker in
            maker.top.left.right.equalToSuperview()
            if #available(iOS 11.0, *) {
                maker.bottom.equalTo(safeAreaLayoutGuide.snp.top).offset(140)
            } else {
                maker.height.equalTo(140)
            }
        }
        bottomCoverView.snp.makeConstraints { maker in
            maker.top.equalTo(brushToolView).offset(-20)
            maker.bottom.left.right.equalToSuperview()
        }
        editOptionsView.snp.makeConstraints { maker in
            maker.leading.equalTo(safeAreaLayoutGuide).inset(20)
            maker.trailing.lessThanOrEqualTo(doneButton.snp.leading).offset(-8)
            maker.bottom.lessThanOrEqualTo(safeAreaLayoutGuide)
            maker.bottom.lessThanOrEqualToSuperview().inset(20)
            maker.bottom.equalToSuperview().inset(20).priority(999)
            maker.height.equalTo(48)
        }
        brushToolView.snp.makeConstraints { maker in
            maker.leading.trailing.equalTo(safeAreaLayoutGuide)
            maker.bottom.equalTo(editOptionsView.snp.top).offset(-16)
            maker.height.equalTo(44)
        }
        mosaicToolView.snp.makeConstraints { maker in
            maker.edges.equalTo(brushToolView)
        }
        cropToolView.snp.makeConstraints { maker in
            maker.leading.trailing.equalTo(safeAreaLayoutGuide)
            maker.bottom.equalTo(safeAreaLayoutGuide).offset(1)
            maker.height.equalTo(40+10+60)
        }
        doneButton.snp.makeConstraints { maker in
            maker.centerY.equalTo(editOptionsView)
            maker.trailing.equalTo(safeAreaLayoutGuide).inset(24)
        }
        cancelButton.snp.makeConstraints { maker in
            maker.top.greaterThanOrEqualTo(safeAreaLayoutGuide)
            maker.top.equalToSuperview().offset(24).priority(999)
            maker.height.equalTo(48)
            maker.leading.equalTo(safeAreaLayoutGuide).inset(12)
        }
        undoButton.snp.makeConstraints { maker in
            maker.centerY.equalTo(cancelButton)
            maker.trailing.equalTo(redoButton.snp.leading).offset(-8)
            maker.width.height.equalTo(44)
        }
        redoButton.snp.makeConstraints { maker in
            maker.centerY.equalTo(cancelButton)
            maker.trailing.equalTo(safeAreaLayoutGuide).inset(24)
            maker.width.height.equalTo(44)
        }

        options.theme.buttonConfiguration[.cancel]?.configuration(cancelButton)
        options.theme.buttonConfiguration[.undo]?.configuration(undoButton)
        options.theme.buttonConfiguration[.redo]?.configuration(redoButton)
        options.theme.buttonConfiguration[.done]?.configuration(doneButton)
    }
}

// MARK: - Public
extension EditorToolView {
    
    public func selectFirstItemIfNeeded() {
        editOptionsView.selectFirstItemIfNeeded()
    }
    
    public func hiddenToolBarIfNeeded() {
        if currentOption == nil && options.toolOptions.count == 1 && options.toolOptions.first! == .crop {
            doneButton.isHidden = true
            editOptionsView.isHidden = true
        }
    }
}

// MARK: - Target
extension EditorToolView {
    
    @objc private func doneButtonTapped() {
        context.action(.done)
    }
}

// MARK: - EditorEditOptionsViewDelegate
extension EditorToolView: EditorEditOptionsViewDelegate {
    
    func editOptionsView(_ editOptionsView: EditorEditOptionsView, optionWillChange option: EditorPhotoToolOption?) -> Bool {
        let result = context.action(.toolOptionChanged(option))
        guard result else { return false }
        
        guard let option = option else {
            brushToolView.isHidden = true
            cropToolView.isHidden = true
            mosaicToolView.isHidden = true
            return true
        }
        
        brushToolView.isHidden = option != .brush
        cropToolView.isHidden = option != .crop
        mosaicToolView.isHidden = option != .mosaic
        
        switch option {
        case .crop:
            editOptionsView.isHidden = true
            topCoverView.isHidden = true
            doneButton.isHidden = true
            if let option = options.cropOptions.first, cropToolView.currentOption == nil {
                cropToolView.currentOption = option
            }
        default:
            break
        }
        return true
    }
}

// MARK: - EditorBrushToolViewDelegate
extension EditorToolView: EditorBrushToolViewDelegate {
    
    func brushToolView(_ brushToolView: EditorBrushToolView, colorDidChange color: UIColor) {
        context.action(.brushChangeColor(color))
    }
    
}

// MARK: - EditorMosaicToolViewDelegate
extension EditorToolView: EditorMosaicToolViewDelegate {
    
    func mosaicToolView(_ mosaicToolView: EditorMosaicToolView, mosaicDidChange idx: Int) {
        context.action(.mosaicChangeImage(idx))
    }
    
}

// MARK: - EditorCropToolViewDelegate
extension EditorToolView: EditorCropToolViewDelegate {
    
    func cropToolView(_ toolView: EditorCropToolView, didClickCropOption option: EditorCropOption) -> Bool {
        return context.action(.cropUpdateOption(option))
    }
    
    func cropToolViewCancelButtonTapped(_ cropToolView: EditorCropToolView) {
        let result = context.action(.cropCancel)
        guard result else { return }
        editOptionsView.isHidden = false
        topCoverView.isHidden = false
        doneButton.isHidden = false
        cropToolView.isHidden = true
        editOptionsView.unselectButtons()
    }
    
    func cropToolViewDoneButtonTapped(_ cropToolView: EditorCropToolView) {
        let result = context.action(.cropDone)
        guard result else { return }
        editOptionsView.isHidden = false
        topCoverView.isHidden = false
        doneButton.isHidden = false
        cropToolView.isHidden = true
        editOptionsView.unselectButtons()
    }
    
    func cropToolViewResetButtonTapped(_ cropToolView: EditorCropToolView) {
        context.action(.cropReset)
    }
    
    func cropToolViewRotateButtonTapped(_ cropToolView: EditorCropToolView) -> Bool {
        return context.action(.cropRotate)
    }
}

// MARK: - Event
extension EditorToolView {
    
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if isHidden || !isUserInteractionEnabled || alpha < 0.01 {
            return nil
        }
        let subViews = [editOptionsView, brushToolView, cropToolView, mosaicToolView, doneButton, cancelButton, undoButton, redoButton]
        for subView in subViews {
            if let hitView = subView.hitTest(subView.convert(point, from: self), with: event) {
                return hitView
            }
        }
        return nil
    }
}

private final class EditorOptionScrollView: UIScrollView {
    private let fade: CAGradientLayer = {
        let gradient = CAGradientLayer()
        gradient.colors = [UIColor.white.cgColor, UIColor.clear.cgColor]
        gradient.actions = ["position": NSNull(), "bounds": NSNull(), "startPoint": NSNull(), "endPoint": NSNull()]
        return gradient
    }()

    override func layoutSubviews() {
        super.layoutSubviews()
        let remaining = contentSize.width - bounds.maxX
        guard bounds.width > 0, contentSize.width > bounds.width, remaining > 0 else {
            layer.mask = nil
            return
        }

        // Match the thumbnail preview's 40–15 pt fade, easing it out at the last item.
        let shift = max(0, 40 - remaining)
        fade.frame = bounds
        fade.startPoint = CGPoint(x: 1 - (40 - shift) / bounds.width, y: 0.5)
        fade.endPoint = CGPoint(x: 1 - (15 - shift) / bounds.width, y: 0.5)
        if layer.mask !== fade { layer.mask = fade }
    }
}

extension UIView {
    func installOptionStrip(_ controls: [UIControl], spacing: CGFloat, width: CGFloat, after fixedView: UIView? = nil) {
        let scroll = EditorOptionScrollView()
        scroll.showsHorizontalScrollIndicator = false
        scroll.contentInsetAdjustmentBehavior = .never
        addSubview(scroll)
        scroll.snp.makeConstraints { make in
            make.top.bottom.trailing.equalToSuperview()
            if let fixedView = fixedView {
                make.leading.equalTo(fixedView.snp.trailing)
            } else {
                make.leading.equalToSuperview()
            }
        }
        let row = UIStackView(arrangedSubviews: controls)
        row.spacing = spacing
        row.alignment = .center
        scroll.addSubview(row)
        row.snp.makeConstraints { make in
            make.top.bottom.equalTo(scroll.contentLayoutGuide)
            make.leading.equalTo(scroll.contentLayoutGuide).inset(fixedView == nil ? 20 : 12)
            make.trailing.equalTo(scroll.contentLayoutGuide).inset(12)
            make.height.equalTo(scroll.frameLayoutGuide)
        }
        controls.forEach { control in
            control.snp.makeConstraints { $0.width.height.equalTo(width) }
        }
    }
}
