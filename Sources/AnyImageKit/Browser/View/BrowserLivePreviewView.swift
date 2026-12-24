//
//  BrowserLivePreviewView.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2025/10/13.
//  Copyright © 2025 AnyImageKit.org. All rights reserved.
//

import UIKit
import PhotosUI
import SnapKit

open class BrowserLivePreviewView: BrowserPreviewView {
    
    private lazy var livePhotoView: PHLivePhotoView = {
        let view = PHLivePhotoView()
        view.isUserInteractionEnabled = false
        return view
    }()
    
    private lazy var livePhotoTipView: LivePhotoTipView = {
        let view = LivePhotoTipView()
        view.isHidden = true
        return view
    }()
    
    private lazy var tipTap: UITapGestureRecognizer = {
        UITapGestureRecognizer(target: self, action: #selector(onTipTapped))
    }()
    
    private lazy var longPress: UILongPressGestureRecognizer = {
        let gr = UILongPressGestureRecognizer(target: self, action: #selector(onLongPress(_:)))
        gr.delaysTouchesBegan = true
        gr.minimumPressDuration = 0.3
        return gr
    }()
    
    private var assetIdentifier: String?
    private var isLivePhotoPlaybackEnabled = true
    private var livePhotoTipHeightConstraint: Constraint?
    
    override init(_ contentSafeAreaLayoutGuide: UILayoutGuide) {
        super.init(contentSafeAreaLayoutGuide)
        setupView()
    }
    
    required public init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupView() {
        imageView.addSubview(livePhotoView)
        addSubview(livePhotoTipView)
        livePhotoTipView.onAccessibilityActivate = { [weak self] in
            self?.onTipTapped()
        }
        livePhotoTipView.addGestureRecognizer(tipTap)
        singleTap.require(toFail: tipTap)
        addGestureRecognizer(longPress)
    }
    
    open override func setupLayout() {
        super.setupLayout()
        livePhotoTipView.snp.makeConstraints { maker in
            maker.top.equalTo(contentSafeAreaLayoutGuide).offset(16)
            maker.leading.equalTo(contentSafeAreaLayoutGuide).offset(16)
            livePhotoTipHeightConstraint = maker.height.equalTo(options.designRequiresCompatibility ? 25 : 30).constraint
        }
    }
    
    open override func layout() {
        super.layout()
        livePhotoView.frame = CGRect(origin: .zero, size: imageView.bounds.size)
    }
    
    open override func hideToolBar(isHidden: Bool, isAnimated: Bool = true) {
        isToolBarHidden = isHidden
        updateLivePhotoTipInteraction()
        let animation = {
            self.iCloudView.alpha = isHidden ? 0 : 1
            self.livePhotoTipView.alpha = isHidden ? 0 : 1
        }
        if isAnimated {
            UIView.animate(withDuration: 0.25, animations: animation)
        } else {
            animation()
        }
    }
    
    open override func update(options: BrowserOptionsInfo) {
        super.update(options: options)
        livePhotoTipHeightConstraint?.update(offset: options.designRequiresCompatibility ? 25 : 30)
        applyLivePhotoEnabledState()
    }
    
    open override func config(_ model: BrowserResource) {
        super.config(model)
        switch model {
        case .phAsset(let asset):
            assetIdentifier = asset.localIdentifier
            applyLivePhotoEnabledState()
            let options = PhotoLiveFetchOptions(targetSize: PHImageManagerMaximumSize)  { (progress, error, isAtEnd, info) in
                DispatchQueue.main.async {
                    self.setDownloadingProgress(progress)
                }
            }
            ExportTool.requestPhotoLive(for: asset, options: options) { (result, requestID) in
                DispatchQueue.main.async {
                    switch result {
                    case .success(let response):
                        self.livePhotoView.livePhoto = response.livePhoto
                        self.livePhotoTipView.isHidden = false
                        self.livePhotoTipView.alpha = self.isToolBarHidden ? 0 : 1
                        self.applyLivePhotoEnabledState()
                        self.updateLivePhotoTipInteraction()
                        self.setDownloadingProgress(1.0)
                    case .failure(let error):
                        _print(error.localizedDescription)
                    }
                }
            }
        default:
            break
        }
    }
    
    private func updateLivePhotoTipInteraction() {
        let isTipAvailable = !livePhotoTipView.isHidden && !isToolBarHidden
        livePhotoTipView.isUserInteractionEnabled = isTipAvailable
        livePhotoTipView.isAccessibilityElement = isTipAvailable
        isAccessibilityElement = !isTipAvailable
    }

    private func applyLivePhotoEnabledState() {
        guard let identifier = assetIdentifier else { return }
        isLivePhotoPlaybackEnabled = delegate?.preview(self, isLivePhotoEnabledFor: identifier) ?? true
        livePhotoTipView.isLivePhotoEnabled = isLivePhotoPlaybackEnabled
        if !isLivePhotoPlaybackEnabled {
            livePhotoView.stopPlayback()
        }
    }
    
}

// MARK: - Target
extension BrowserLivePreviewView {
    
    @objc private func onTipTapped() {
        guard let identifier = assetIdentifier else { return }
        isLivePhotoPlaybackEnabled.toggle()
        livePhotoTipView.isLivePhotoEnabled = isLivePhotoPlaybackEnabled
        delegate?.preview(self, didChangeLivePhotoEnabled: isLivePhotoPlaybackEnabled, for: identifier)
        if !isLivePhotoPlaybackEnabled {
            livePhotoView.stopPlayback()
        }
    }
    
    /// 长按播放 live photo
    @objc private func onLongPress(_ gr: UILongPressGestureRecognizer) {
        if livePhotoView.livePhoto == nil { return }
        if !isLivePhotoPlaybackEnabled { return }
        switch gr.state {
        case .began:
            livePhotoView.startPlayback(with: .full)
        case .ended, .cancelled:
            livePhotoView.stopPlayback()
        default:
            break
        }
    }
}
