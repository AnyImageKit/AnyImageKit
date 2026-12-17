//
//  EditorCropToolView.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2019/10/29.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit

protocol EditorCropToolViewDelegate: AnyObject {
    
    @discardableResult
    func cropToolView(_ toolView: EditorCropToolView, didClickCropOption option: EditorCropOption) -> Bool
    func cropToolViewCancelButtonTapped(_ cropToolView: EditorCropToolView)
    func cropToolViewDoneButtonTapped(_ cropToolView: EditorCropToolView)
    func cropToolViewResetButtonTapped(_ cropToolView: EditorCropToolView)
    @discardableResult
    func cropToolViewRotateButtonTapped(_ cropToolView: EditorCropToolView) -> Bool
}

final class EditorCropToolView: UIView {
    
    weak var delegate: EditorCropToolViewDelegate?
    
    var currentOptionIdx: Int {
        get {
            if let idx = options.cropOptions.firstIndex(where: { $0 == currentOption }) {
                return idx
            }
            return 0
        } set {
            if newValue < options.cropOptions.count {
                currentOption = options.cropOptions[newValue]
            }
        }
    }
    var currentOption: EditorCropOption? = nil {
        didSet {
            collectionView.reloadData()
            guard let idx = options.cropOptions.firstIndex(where: { $0 == currentOption }) else {
                collectionView.selectItem(at: nil, animated: false, scrollPosition: [])
                return
            }
            collectionView.selectItem(at: IndexPath(row: idx, section: 0), animated: true, scrollPosition: .left)
        }
    }
    
    private(set) lazy var rotateButton: UIButton = {
        let view = UIButton(type: .custom)
        view.setImage(options.theme[icon: options.rotationDirection.iconKey], for: .normal)
        view.addTarget(self, action: #selector(rotateButtonTapped(_:)), for: .touchUpInside)
        return view
    }()
    private lazy var collectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.minimumLineSpacing = 15
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: 40, height: 40)
        let view = CropRatioCollectionView(frame: .zero, collectionViewLayout: layout)
        view.backgroundColor = .clear
        view.accessibilityIdentifier = "EditorCropRatios"
        view.showsHorizontalScrollIndicator = false
        view.registerCell(EditorCropOptionCell.self)
        view.contentInsetAdjustmentBehavior = .never
        view.contentInset = UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
        view.dataSource = self
        view.delegate = self
        return view
    }()
    private let ratios = UIView()
    var regular = false {
        didSet { if regular != oldValue { setNeedsLayout() } }
    }

    private(set) lazy var cancelButton: UIButton = {
        let view = UIButton(type: .custom)
        view.setImage(options.theme[icon: .xMark], for: .normal)
        view.accessibilityLabel = options.theme[string: .cancel]
        view.addTarget(self, action: #selector(cancelButtonTapped(_:)), for: .touchUpInside)
        return view
    }()
    private(set) lazy var doneButton: UIButton = {
        let view = UIButton(type: .custom)
        view.setImage(options.theme[icon: .checkMark], for: .normal)
        view.accessibilityLabel = options.theme[string: .done]
        view.addTarget(self, action: #selector(doneButtonTapped(_:)), for: .touchUpInside)
        return view
    }()
    private(set) lazy var resetButton: UIButton = {
        let view = UIButton(type: .custom)
        view.setTitle(options.theme[string: .reset], for: .normal)
        view.setTitleColor(UIColor.white, for: .normal)
        view.setTitleColor(UIColor.lightGray, for: .highlighted)
        view.titleLabel?.font = UIFont.systemFont(ofSize: 14)
        view.addTarget(self, action: #selector(resetButtonTapped(_:)), for: .touchUpInside)
        return view
    }()
    
    private let options: EditorPhotoOptionsInfo
    
    init(frame: CGRect, options: EditorPhotoOptionsInfo) {
        self.options = options
        super.init(frame: frame)
        setupView()
    }
    
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupView() {
        addSubview(rotateButton)
        addSubview(ratios)
        ratios.addSubview(collectionView)
        addSubview(cancelButton)
        addSubview(doneButton)
        addSubview(resetButton)
        rotateButton.isHidden = options.rotationDirection == .turnOff
        ratios.isHidden = options.cropOptions.count <= 1
        let appearance = options.appearance
        for view in [cancelButton, resetButton, rotateButton, ratios] {
            appearance.installBackground(on: view)
        }
        appearance.installBackground(on: doneButton, tint: options.theme[color: .primary])
        if appearance == .liquidGlass {
            doneButton.setImage(options.theme[icon: .checkMark]?.withRenderingMode(.alwaysTemplate), for: .normal)
            doneButton.tintColor = .white
        }

        options.theme.buttonConfiguration[.cropRotation]?.configuration(rotateButton)
        options.theme.buttonConfiguration[.cropCancel]?.configuration(cancelButton)
        options.theme.buttonConfiguration[.cropReset]?.configuration(resetButton)
        options.theme.buttonConfiguration[.cropDone]?.configuration(doneButton)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let y = bounds.maxY - 48
        cancelButton.frame = CGRect(x: 0, y: y, width: 48, height: 48)
        doneButton.frame = CGRect(x: bounds.maxX - 48, y: y, width: 48, height: 48)
        let resetWidth = min(120, max(68, resetButton.intrinsicContentSize.width + 28))
        resetButton.frame = CGRect(x: regular ? 60 : bounds.midX - resetWidth / 2,
                                   y: y, width: resetWidth, height: 48)
        rotateButton.frame = CGRect(x: regular ? bounds.maxX - 108 : 0, y: 0, width: 48, height: 48)
        let left = regular ? resetButton.frame.maxX + 16 : (rotateButton.isHidden ? 0 : 60)
        let right = regular ? (rotateButton.isHidden ? doneButton : rotateButton).frame.minX - 16 : bounds.maxX
        let width = max(0, min(right - left, CGFloat(options.cropOptions.count * 55 + 9)))
        let x = min(right - width, max(left, bounds.midX - width / 2))
        ratios.frame = CGRect(x: x, y: 0, width: width, height: 48)
        let resized = collectionView.bounds.size != ratios.bounds.size
        collectionView.frame = ratios.bounds
        if resized, !ratios.isHidden, let selected = collectionView.indexPathsForSelectedItems?.first {
            collectionView.scrollToItem(at: selected, at: .centeredHorizontally, animated: false)
        }
    }
}

// MARK: - Target
extension EditorCropToolView {
    
    @objc private func cancelButtonTapped(_ sender: UIButton) {
        delegate?.cropToolViewCancelButtonTapped(self)
    }
    
    @objc private func resetButtonTapped(_ sender: UIButton) {
        if currentOption == .free {
            delegate?.cropToolViewResetButtonTapped(self)
        } else {
            delegate?.cropToolView(self, didClickCropOption: currentOption ?? .free)
        }
    }
    
    @objc private func doneButtonTapped(_ sender: UIButton) {
        delegate?.cropToolViewDoneButtonTapped(self)
    }
    
    @objc private func rotateButtonTapped(_ sender: UIButton) {
        let result = delegate?.cropToolViewRotateButtonTapped(self) ?? false
        guard result, let cropOption = currentOption else { return }
        if case let .custom(w, h) = cropOption {
            if let idx = options.cropOptions.firstIndex(of: .custom(w: h, h: w)) {
                currentOptionIdx = idx
            }
        }
    }
}

// MARK: - UICollectionViewDataSource
extension EditorCropToolView: UICollectionViewDataSource {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return options.cropOptions.count
    }
    
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(EditorCropOptionCell.self, for: indexPath)
        cell.set(options, option: options.cropOptions[indexPath.row], selectColor: options.theme[color: .primary])
        return cell
    }
}

// MARK: - UICollectionViewDelegate
extension EditorCropToolView: UICollectionViewDelegate {
    
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard currentOption != options.cropOptions[indexPath.row] else { return }
        let nextOption = options.cropOptions[indexPath.row]
        let result = delegate?.cropToolView(self, didClickCropOption: nextOption) ?? false
        if result {
            currentOption = nextOption
        } else {
            collectionView.selectItem(at: IndexPath(row: currentOptionIdx, section: 0), animated: true, scrollPosition: .left)
        }
    }
}

private final class CropRatioCollectionView: UICollectionView {
    override func layoutSubviews() {
        super.layoutSubviews()
        updateEditorEdgeFade()
    }
}
