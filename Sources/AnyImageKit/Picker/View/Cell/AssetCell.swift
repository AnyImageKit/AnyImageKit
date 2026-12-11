//
//  AssetCell.swift
//  AnyImageKit
//
//  Created by 刘栋 on 2019/9/17.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit

private extension CAGradientLayer {
    
    func aik_setFrameWithoutAnimation(_ frame: CGRect) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.frame = frame
        CATransaction.commit()
    }
}

final class AssetCell: UICollectionViewCell, SKLoadViewProtocol {
    
    let selectEvent: Delegate<Void, Void> = .init()
    
    private(set) lazy var imageView: UIImageView = {
        let view = UIImageView(frame: .zero)
        view.contentMode = .scaleAspectFill
        view.layer.masksToBounds = true
        return view
    }()
    private lazy var gifView: GIFView = {
        let view = GIFView()
        view.isHidden = true
        return view
    }()
    private lazy var videoView: VideoView = {
        let view = VideoView()
        view.isHidden = true
        return view
    }()
    private lazy var editedView: EditedView = {
        let view = EditedView()
        view.isHidden = true
        return view
    }()
    private lazy var livePhotoView: LivePhotoView = {
        let view = LivePhotoView()
        view.isHidden = true
        return view
    }()
    private lazy var selectedCoverView: UIView = {
        let view = UIView(frame: .zero)
        view.isHidden = true
        view.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        return view
    }()
    private lazy var disableCoverView: UIView = {
        let view = UIView(frame: .zero)
        view.isHidden = true
        view.backgroundColor = UIColor.white.withAlphaComponent(0.5)
        return view
    }()
    private(set) lazy var boxCoverView: UIView = {
        let view = UIView(frame: .zero)
        view.isHidden = true
        view.layer.borderWidth = 4
        return view
    }()
    private(set) lazy var selectButton: NumberCircleButton = {
        let view = NumberCircleButton(frame: .zero, style: .default)
        view.addTarget(self, action: #selector(selectButtonTapped(_:)), for: .touchUpInside)
        return view
    }()
    
    private var identifier: String = ""
    private(set) var model: Model?
    
    override func prepareForReuse() {
        super.prepareForReuse()
        identifier = ""
        selectedCoverView.isHidden = true
        gifView.isHidden = true
        videoView.isHidden = true
        editedView.isHidden = true
        livePhotoView.isHidden = true
        disableCoverView.isHidden = true
        boxCoverView.isHidden = true
    }
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupView()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupView() {
        contentView.addSubview(imageView)
        contentView.addSubview(selectedCoverView)
        contentView.addSubview(gifView)
        contentView.addSubview(videoView)
        contentView.addSubview(editedView)
        contentView.addSubview(livePhotoView)
        contentView.addSubview(disableCoverView)
        contentView.addSubview(boxCoverView)
        contentView.addSubview(selectButton)
        
        imageView.snp.makeConstraints { maker in
            maker.edges.equalToSuperview()
        }
        selectedCoverView.snp.makeConstraints { maker in
            maker.edges.equalToSuperview()
        }
        gifView.snp.makeConstraints { maker in
            maker.edges.equalToSuperview()
        }
        videoView.snp.makeConstraints { maker in
            maker.edges.equalToSuperview()
        }
        editedView.snp.makeConstraints { maker in
            maker.edges.equalToSuperview()
        }
        livePhotoView.snp.makeConstraints { maker in
            maker.left.bottom.equalToSuperview().inset(5)
            maker.width.height.equalTo(20)
        }
        disableCoverView.snp.makeConstraints { maker in
            maker.edges.equalToSuperview()
        }
        boxCoverView.snp.makeConstraints { maker in
            maker.edges.equalToSuperview()
        }
        selectButton.snp.makeConstraints { maker in
            maker.top.right.equalToSuperview().inset(0)
            maker.width.height.equalTo(40)
        }
    }
}

// MARK: - PickerOptionsConfigurable
extension AssetCell: PickerOptionsConfigurable {
    
    func update(options: PickerOptionsInfo) {
        boxCoverView.layer.borderColor = options.theme[color: .primary].cgColor
        selectButton.isHidden = options.selectionTapAction.hideToolBar && options.selectLimit == 1
        updateChildrenConfigurable(options: options)
    }
}

extension AssetCell {
    
    var image: UIImage? {
        return imageView.image
    }
}

// MARK: - Action
extension AssetCell {
    
    @objc private func selectButtonTapped(_ sender: NumberCircleButton) {
        selectEvent.call()
    }
}

// MARK: - SKConfigurableView
extension AssetCell: SKConfigurableView {
    
    struct Model {
        let asset: Asset
        let manager: PickerManager
        let isPreview: Bool
        
        init(asset: Asset, manager: PickerManager, isPreview: Bool = false) {
            self.asset = asset
            self.manager = manager
            self.isPreview = isPreview
        }
    }
    
    static func preferredSize(limit size: CGSize, model: Model?) -> CGSize {
        return CGSize(width: 64, height: 64)
    }
    
    func config(_ model: Model) {
        self.model = model
        if let image = model.asset._images[.edited] {
            self.imageView.image = image
            updateState(model.asset, manager: model.manager, isPreview: model.isPreview)
            return
        }
        
        let options = _PhotoFetchOptions(sizeMode: .thumbnail(100*UIScreen.main.nativeScale), needCache: false)
        identifier = model.asset.identifier
        model.manager.requestPhoto(for: model.asset.phAsset, options: options, completion: { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .success(let response):
                guard self.identifier == model.asset.identifier else { return }
                model.asset._images[.thumbnail] = response.image
                self.imageView.image = model.asset._image ?? response.image
                if model.asset.mediaType == .video && !model.isPreview {
                    self.videoView.setVideoTime(model.asset.durationDescription)
                }
            case .failure(let error):
                _print(error)
            }
        })
        
        updateState(model.asset, manager: model.manager, isPreview: model.isPreview)
    }
    
    func updateState(_ asset: Asset, manager: PickerManager, animated: Bool = false, isPreview: Bool = false) {
        if !manager.isDraggingScrollIndicator {
            asset.check(disable: manager.options.disableRules, assetList: manager.selectedAssets)
        }
        update(options: manager.options)
        gifView.isHidden = true
        videoView.isHidden = true
        editedView.isHidden = true
        livePhotoView.isHidden = true
        if asset._images[.edited] != nil {
            editedView.isHidden = false
        } else {
            switch asset.mediaType {
            case .photoGIF:
                gifView.isHidden = false
            case .video:
                videoView.isHidden = false
            case .photoLive:
                livePhotoView.isHidden = false
                livePhotoView.setLivePhotoEnabled(manager.isLivePhotoEnabled(for: asset.identifier))
            default:
                break
            }
        }
        
        if isPreview {
            selectedCoverView.isHidden = asset.isSelected
        } else {
            selectButton.setNum(asset.selectedNum, isSelected: asset.isSelected, animated: animated)
            selectedCoverView.isHidden = !asset.isSelected
            if asset.isDisable {
                disableCoverView.isHidden = false
            } else {
                disableCoverView.isHidden = !(manager.isUpToLimit && !asset.isSelected)
            }
        }
    }
}


// MARK: - VideoView
private class VideoView: UIView {
    
    private lazy var videoImageView: UIImageView = {
        let view = UIImageView(frame: .zero)
        return view
    }()
    private lazy var videoLabel: UILabel = {
        let view = UILabel(frame: .zero)
        view.isHidden = true
        view.textColor = UIColor.white
        view.font = UIFont.systemFont(ofSize: 12)
        return view
    }()
    private lazy var coverLayer: CAGradientLayer = {
        let layer = CAGradientLayer()
        layer.aik_setFrameWithoutAnimation(CGRect(x: 0, y: self.bounds.height-35, width: self.bounds.width, height: 35))
        layer.colors = [
            UIColor.black.withAlphaComponent(0.5).cgColor,
            UIColor.black.withAlphaComponent(0).cgColor]
        layer.locations = [0, 1]
        layer.startPoint = CGPoint(x: 0.5, y: 1)
        layer.endPoint = CGPoint(x: 0.5, y: 0)
        return layer
    }()
    
    override func layoutSubviews() {
        super.layoutSubviews()
        coverLayer.aik_setFrameWithoutAnimation(CGRect(x: 0, y: self.bounds.height-35, width: self.bounds.width, height: 35))
    }
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupView()
    }
    
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupView() {
        layer.addSublayer(coverLayer)
        addSubview(videoImageView)
        addSubview(videoLabel)
        
        videoImageView.snp.makeConstraints { maker in
            maker.left.bottom.equalToSuperview().inset(8)
            maker.width.equalTo(24)
            maker.height.equalTo(15)
        }
        videoLabel.snp.makeConstraints { maker in
            maker.left.equalTo(videoImageView.snp.right).offset(3)
            maker.centerY.equalTo(videoImageView)
        }
    }
    
}

extension VideoView {
    
    /// 设置视频时间，单位：秒
    func setVideoTime(_ time: String) {
        videoLabel.isHidden = false
        videoLabel.text = time
    }
}

// MARK: - PickerOptionsConfigurable
extension VideoView: PickerOptionsConfigurable {
    
    func update(options: PickerOptionsInfo) {
        videoImageView.image = options.theme[icon: .video]
        updateChildrenConfigurable(options: options)
        options.theme.labelConfiguration[.assetCellVideoDuration]?.configuration(videoLabel)
    }
}


// MARK: - GIF View
private class GIFView: UIView {

    private lazy var gifLabel: UILabel = {
        let view = UILabel(frame: .zero)
        view.text = "GIF"
        view.textColor = UIColor.white
        view.font = UIFont.systemFont(ofSize: 12, weight: .semibold)
        return view
    }()
    private lazy var coverLayer: CAGradientLayer = {
        let layer = CAGradientLayer()
        layer.aik_setFrameWithoutAnimation(CGRect(x: 0, y: self.bounds.height-35, width: self.bounds.width, height: 35))
        layer.colors = [
            UIColor.black.withAlphaComponent(0.5).cgColor,
            UIColor.black.withAlphaComponent(0).cgColor]
        layer.locations = [0, 1]
        layer.startPoint = CGPoint(x: 0.5, y: 1)
        layer.endPoint = CGPoint(x: 0.5, y: 0)
        return layer
    }()
    
    override func layoutSubviews() {
        super.layoutSubviews()
        coverLayer.aik_setFrameWithoutAnimation(CGRect(x: 0, y: self.bounds.height-35, width: self.bounds.width, height: 35))
    }
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupView()
    }
    
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupView() {
        layer.addSublayer(coverLayer)
        addSubview(gifLabel)
        
        gifLabel.snp.makeConstraints { maker in
            maker.left.bottom.equalToSuperview().inset(8)
            maker.height.equalTo(15)
        }
    }
}

// MARK: - PickerOptionsConfigurable
extension GIFView: PickerOptionsConfigurable {
    
    func update(options: PickerOptionsInfo) {
        options.theme.labelConfiguration[.assetCellGIFMark]?.configuration(gifLabel)
    }
}

// MARK: - Live Photo View
private class LivePhotoView: UIView {

    private var isLivePhotoEnabled = true
    private var theme: PickerTheme?
    
    private lazy var imageView: UIImageView = {
        let view = UIImageView(frame: .zero)
        view.contentMode = .scaleAspectFit
        return view
    }()
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupView()
    }
    
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupView() {
        addSubview(imageView)
        imageView.snp.makeConstraints { maker in
            maker.edges.equalToSuperview()
        }
    }
    
    func setLivePhotoEnabled(_ enabled: Bool) {
        isLivePhotoEnabled = enabled
        applyIcon()
    }
    
    private func applyIcon() {
        let icon = theme?[icon: isLivePhotoEnabled ? .livePhoto : .livePhotoSlash]
        imageView.image = icon?.withTintColor(.white)
    }
}

// MARK: - PickerOptionsConfigurable
extension LivePhotoView: PickerOptionsConfigurable {
    
    func update(options: PickerOptionsInfo) {
        theme = options.theme
        applyIcon()
        updateChildrenConfigurable(options: options)
    }
}

// MARK: - Edited View
private class EditedView: UIView {

    private lazy var imageView: UIImageView = {
        let view = UIImageView(frame: .zero)
        return view
    }()
    
    private lazy var coverLayer: CAGradientLayer = {
        let layer = CAGradientLayer()
        layer.aik_setFrameWithoutAnimation(CGRect(x: 0, y: self.bounds.height-35, width: self.bounds.width, height: 35))
        layer.colors = [
            UIColor.black.withAlphaComponent(0.5).cgColor,
            UIColor.black.withAlphaComponent(0).cgColor]
        layer.locations = [0, 1]
        layer.startPoint = CGPoint(x: 0.5, y: 1)
        layer.endPoint = CGPoint(x: 0.5, y: 0)
        return layer
    }()
    
    override func layoutSubviews() {
        super.layoutSubviews()
        coverLayer.aik_setFrameWithoutAnimation(CGRect(x: 0, y: self.bounds.height-35, width: self.bounds.width, height: 35))
    }
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupView()
    }
    
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupView() {
        layer.addSublayer(coverLayer)
        addSubview(imageView)
        
        imageView.snp.makeConstraints { maker in
            maker.left.bottom.equalToSuperview().inset(6)
        }
    }
}

// MARK: - PickerOptionsConfigurable
extension EditedView: PickerOptionsConfigurable {
    
    func update(options: PickerOptionsInfo) {
        imageView.image = options.theme[icon: .photoEdited]
        updateChildrenConfigurable(options: options)
    }
}
