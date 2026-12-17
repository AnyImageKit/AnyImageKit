//
//  EditorToolView.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2019/10/24.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit

struct EditorLayout {
    enum Mode { case compact, regular }

    let mode: Mode
    let area: CGRect
    let cropFrame: CGRect

    // Keep the fitted image clear of both side palettes, including after cropping.
    func previewWidth(for size: CGSize, in viewport: CGSize) -> CGFloat {
        if mode == .regular {
            let width = max(1, area.width - 2 * (48 + 12))
            // A narrow photo fits between the top actions in phone landscape.
            let aspect = size.width / size.height
            let betweenActions = max(0, area.width - 2 * (48 + 12 + 104 + 12))
            if area.height * aspect <= betweenActions { return area.height * aspect }
            return min(width, max(1, area.height - 120) * aspect)
        }
        return viewport.width > viewport.height
            ? min(viewport.width, viewport.height * size.width / size.height)
            : viewport.width
    }

    init(bounds: CGRect, safeArea: UIEdgeInsets, options: EditorPhotoOptionsInfo) {
        let width = bounds.width
        // Wide phones in landscape can also accommodate the side tools.
        mode = width >= 600 ? .regular : .compact
        let bottom = bounds.maxY - max(24, safeArea.bottom)
        let side: CGFloat = width < 350 ? 12 : 24
        let top: CGFloat = mode == .compact && width >= 390 ? 24 : max(24, safeArea.top)
        area = CGRect(x: bounds.minX + side, y: top,
                      width: max(0, width - side * 2), height: max(0, bottom - top))
        let hasOptions = options.cropOptions.count > 1 || options.rotationDirection != .turnOff
        let height: CGFloat = mode == .compact && hasOptions ? 108 : 48
        let cropTop = mode == .regular ? area.minY : bottom - height
        cropFrame = CGRect(x: area.minX, y: cropTop, width: area.width, height: height)
    }
}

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
    private let history = UIView()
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

    var isExitingCrop = false {
        didSet {
            cancelButton.isEnabled = !isExitingCrop
            if isExitingCrop {
                setHistory(undo: false, redo: false, hidden: false)
            }
        }
    }

    func setHistory(undo: Bool, redo: Bool, hidden: Bool) {
        undoButton.isEnabled = undo
        redoButton.isEnabled = redo
        history.isHidden = hidden && !isExitingCrop
        cancelButton.isHidden = hidden && !isExitingCrop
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
        addSubview(history)
        history.addSubview(undoButton)
        history.addSubview(redoButton)

        let appearance = options.appearance
        if appearance == .liquidGlass {
            cancelButton.accessibilityLabel = options.theme[string: .cancel]
            cancelButton.setTitle(nil, for: .normal)
            cancelButton.setImage(options.theme[icon: .xMark], for: .normal)
            cancelButton.tintColor = .white
            doneButton.backgroundColor = .clear
            for view in [editOptionsView, history, cancelButton, brushToolView, mosaicToolView] {
                appearance.installBackground(on: view)
            }
            appearance.installBackground(on: doneButton, tint: options.theme[color: .primary])
        }

        options.theme.buttonConfiguration[.cancel]?.configuration(cancelButton)
        options.theme.buttonConfiguration[.undo]?.configuration(undoButton)
        options.theme.buttonConfiguration[.redo]?.configuration(redoButton)
        options.theme.buttonConfiguration[.done]?.configuration(doneButton)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let layout = EditorLayout(bounds: bounds, safeArea: safeAreaInsets, options: options)
        let area = layout.area
        let regular = layout.mode == .regular
        let glass = options.appearance == .liquidGlass
        let cancelWidth = glass ? 48 : max(48, cancelButton.intrinsicContentSize.width)
        let doneWidth = max(glass ? 68 : 48, doneButton.intrinsicContentSize.width + (glass ? 32 : 0))
        cancelButton.frame = CGRect(x: area.minX, y: area.minY, width: cancelWidth, height: 48)
        history.frame = CGRect(x: regular ? cancelButton.frame.maxX + 12 : area.maxX - 104,
                               y: area.minY, width: 104, height: 48)
        undoButton.frame = CGRect(x: 2, y: 0, width: 48, height: 48)
        redoButton.frame = CGRect(x: 54, y: 0, width: 48, height: 48)
        doneButton.frame = CGRect(x: area.maxX - doneWidth, y: regular ? area.minY : area.maxY - 48,
                                  width: doneWidth, height: 48)
        let length = CGFloat(options.toolOptions.count * 56 - 8)
        editOptionsView.axis = regular ? .vertical : .horizontal
        let available = regular ? area.height - 64 : area.width - doneWidth - 12
        editOptionsView.frame = toolFrame(length: max(0, min(length, available)), area: area,
                                         regular: regular, palette: false)
        for strip in [brushToolView, mosaicToolView] as [EditorPaletteView] {
            let limit = regular ? area.height - 64 : area.width
            strip.frame = toolFrame(length: max(0, min(limit, strip.scroll.preferredLength)), area: area,
                                    regular: regular, palette: true)
            strip.scroll.vertical = regular
        }
        if effectiveUserInterfaceLayoutDirection == .rightToLeft {
            for view in [cancelButton, history, doneButton, editOptionsView, brushToolView, mosaicToolView] {
                view.frame.origin.x = 2 * area.midX - view.frame.maxX
            }
            undoButton.frame.origin.x = 54
            redoButton.frame.origin.x = 2
        }
        cropToolView.regular = regular
        cropToolView.frame = layout.cropFrame
        topCoverView.frame = CGRect(x: 0, y: 0, width: bounds.width, height: area.minY + 100)
        let y = area.maxY - (regular ? 80 : 130)
        bottomCoverView.frame = CGRect(x: 0, y: y, width: bounds.width, height: bounds.height - y)
    }

    private func toolFrame(length: CGFloat, area: CGRect, regular: Bool, palette: Bool) -> CGRect {
        if regular {
            return CGRect(x: palette ? area.maxX - 48 : area.minX,
                          y: max(area.minY + 64, area.midY - length / 2), width: 48, height: length)
        }
        return CGRect(x: area.minX,
                      y: area.maxY - (palette ? 108 : 48), width: length, height: 48)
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
        // Consume taps during the transition so they cannot toggle the canvas toolbar.
        if isExitingCrop { return bounds.contains(point) ? self : nil }
        let subViews = [editOptionsView, brushToolView, cropToolView, mosaicToolView, doneButton, cancelButton, history]
        for subView in subViews {
            if let hitView = subView.hitTest(subView.convert(point, from: self), with: event) {
                return hitView
            }
        }
        return nil
    }
}

class EditorPaletteView: UIView {
    let scroll = EditorOptionScrollView()
}

extension UIScrollView {
    func updateEditorEdgeFade(vertical: Bool = false) {
        let length = vertical ? bounds.height : bounds.width
        let content = vertical ? contentSize.height + contentInset.top + contentInset.bottom
                               : contentSize.width + contentInset.left + contentInset.right
        guard length > 0, content > length else {
            layer.mask = nil
            return
        }

        let fade = layer.mask as? CAGradientLayer ?? CAGradientLayer()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if fade.colors == nil {
            let clear = UIColor.clear.cgColor
            let opaque = UIColor.white.cgColor
            fade.colors = [clear, opaque, opaque, clear]
        }
        if fade.bounds.size != bounds.size {
            let edge = min(20 / length, 0.5)
            fade.locations = [0, NSNumber(value: Double(edge)), NSNumber(value: Double(1 - edge)), 1]
        }
        fade.frame = bounds
        fade.startPoint = vertical ? CGPoint(x: 0.5, y: 0) : CGPoint(x: 0, y: 0.5)
        fade.endPoint = vertical ? CGPoint(x: 0.5, y: 1) : CGPoint(x: 1, y: 0.5)
        if layer.mask !== fade { layer.mask = fade }
        CATransaction.commit()
    }
}

final class EditorOptionScrollView: UIScrollView {
    var fadesBothEdges = true
    let row = UIStackView()
    var preferredLength: CGFloat = 0
    var vertical = false {
        didSet {
            guard oldValue != vertical else { return }
            row.axis = vertical ? .vertical : .horizontal
            contentOffset = CGPoint(x: contentOffset.y, y: contentOffset.x)
            setNeedsLayout()
        }
    }

    private let fade: CAGradientLayer = {
        let gradient = CAGradientLayer()
        gradient.colors = [UIColor.white.cgColor, UIColor.clear.cgColor]
        gradient.actions = ["position": NSNull(), "bounds": NSNull(), "startPoint": NSNull(), "endPoint": NSNull()]
        return gradient
    }()

    override func layoutSubviews() {
        super.layoutSubviews()
        let length = vertical ? bounds.height : bounds.width
        let inset: CGFloat = 12
        let size = vertical ? CGSize(width: bounds.width, height: preferredLength)
                            : CGSize(width: preferredLength, height: bounds.height)
        if contentSize != size { contentSize = size }
        row.frame = CGRect(origin: .zero, size: size).insetBy(dx: vertical ? 0 : inset, dy: vertical ? inset : 0)
        if fadesBothEdges {
            updateEditorEdgeFade(vertical: vertical)
            return
        }
        let remaining = preferredLength - (vertical ? bounds.maxY : bounds.maxX)
        guard length > 0, preferredLength > length, remaining > 0 else {
            layer.mask = nil
            return
        }

        // Match the thumbnail preview's 40–15 pt fade, easing it out at the last item.
        let shift = max(0, 40 - remaining)
        fade.frame = bounds
        let start = 1 - (40 - shift) / length
        let end = 1 - (15 - shift) / length
        fade.startPoint = vertical ? CGPoint(x: 0.5, y: start) : CGPoint(x: start, y: 0.5)
        fade.endPoint = vertical ? CGPoint(x: 0.5, y: end) : CGPoint(x: end, y: 0.5)
        if layer.mask !== fade { layer.mask = fade }
    }
}

extension UIView {
    func installOptionStrip(_ controls: [UIControl], spacing: CGFloat, width: CGFloat,
                            scroll: EditorOptionScrollView = EditorOptionScrollView(), after fixedView: UIView? = nil) {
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
        scroll.showsVerticalScrollIndicator = false
        scroll.preferredLength = 24 + CGFloat(controls.count) * width + CGFloat(max(0, controls.count - 1)) * spacing
        scroll.row.spacing = spacing
        scroll.row.distribution = .fillEqually
        scroll.row.alignment = .center
        scroll.addSubview(scroll.row)
        for control in controls {
            scroll.row.addArrangedSubview(control)
            control.snp.makeConstraints { $0.width.height.equalTo(width) }
        }
    }
}
