//
//  BrowserPreviewView.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2025/10/10.
//  Copyright © 2025 AnyImageKit.org. All rights reserved.
//

import UIKit
import Photos
import SnapKit

public protocol BrowserPreviewViewDelegate: AnyObject {
    
    func previewDidBeginPan(_ preview: BrowserPreviewView)
    
    func preview(_ preview: BrowserPreviewView, didPanScale scale: CGFloat)
    
    func preview(_ preview: BrowserPreviewView, didEndPanWithExit isExit: Bool)
    
    func previewDidSingleTap(_ preview: BrowserPreviewView)
    
    func preview(_ preview: BrowserPreviewView, isLivePhotoEnabledFor identifier: String) -> Bool
    
    func preview(_ preview: BrowserPreviewView, didChangeLivePhotoEnabled enabled: Bool, for identifier: String)
}

extension BrowserPreviewViewDelegate {
    
    public func preview(_ preview: BrowserPreviewView, isLivePhotoEnabledFor identifier: String) -> Bool { true }
    
    public func preview(_ preview: BrowserPreviewView, didChangeLivePhotoEnabled enabled: Bool, for identifier: String) { }
}

open class BrowserPreviewView: UIView, BrowserOptionsConfigurable {
    
    weak var delegate: BrowserPreviewViewDelegate?
    
    var isDownloaded: Bool = false
    
    public private(set) lazy var scrollView: UIScrollView = {
        let view = UIScrollView()
        view.showsVerticalScrollIndicator = false
        view.showsHorizontalScrollIndicator = false
        view.contentInsetAdjustmentBehavior = .never
        return view
    }()
    
    /// 显示图像
    public internal(set) lazy var imageView: UIImageView = {
        let view = UIImageView(frame: .zero)
        view.clipsToBounds = true
        return view
    }()
    
    /// 下载进度
    public private(set) lazy var iCloudView: LoadingiCloudView = {
        let view = LoadingiCloudView(frame: .zero)
        view.isHidden = true
        return view
    }()
    
    /// Loading indicator for network images
    public private(set) lazy var loadingView: UIActivityIndicatorView = {
        let view: UIActivityIndicatorView
        view = UIActivityIndicatorView(style: .large)
        view.color = .white
        view.hidesWhenStopped = true
        view.isHidden = true
        return view
    }()
    
    private(set) lazy var reloadButton: UIButton = {
        let view = UIButton(type: .custom)
        view.isHidden = true
        view.layer.cornerRadius = 20
        view.addTarget(self, action: #selector(reloadButtonTapped(_:)), for: .touchUpInside)
        view.titleLabel?.font = .systemFont(ofSize: 18)
        return view
    }()
    
    /// 单击手势
    public private(set) lazy var singleTap: UITapGestureRecognizer = {
        return UITapGestureRecognizer(target: self, action: #selector(onSingleTap))
    }()
    
    /// 拖动手势
    public private(set) lazy var pan: UIPanGestureRecognizer = {
        let pan = UIPanGestureRecognizer(target: self, action: #selector(onPan(_:)))
        pan.delegate = self
        return pan
    }()
    
    /// 双击手势
    private lazy var doubleTap: UITapGestureRecognizer = {
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(onDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        return doubleTap
    }()
    
    /// 双击放大图片时的目标比例
    open var imageZoomScaleForDoubleTap: CGFloat = 2.0
    
    private var panStart: (center: CGPoint, transform: CGAffineTransform, touch: CGPoint)?
    
    private var isFirstLayout: Bool = true
    public var needLayout: Bool = false

    private var containerSize: CGSize = .zero
    private var isResourceFromPHAsset: Bool = false
    private var model: BrowserResource?
    private var iCloudHeightConstraint: Constraint?
    private var reloadHeightConstraint: Constraint?
    public var options: BrowserOptionsInfo = .init()
    public let contentSafeAreaLayoutGuide: UILayoutGuide
    public var isToolBarHidden = true
    
    init(_ contentSafeAreaLayoutGuide: UILayoutGuide) {
        self.contentSafeAreaLayoutGuide = contentSafeAreaLayoutGuide
        super.init(frame: .zero)
        backgroundColor = UIColor.clear
        setupView()
        isAccessibilityElement = true
        NotificationCenter.default.addObserver(self, selector: #selector(containerSizeDidChange(_:)), name: .containerSizeDidChange, object: nil)
        if #available(iOS 17.0, *) {
            registerForTraitChanges(UITraitCollection.systemTraitsAffectingColorAppearance) { (view: BrowserPreviewView, _) in
                view.applyReloadButtonAppearance(options: view.options)
            }
        }
    }
    
    required public init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    open override func layoutSubviews() {
        super.layoutSubviews()
        if isFirstLayout {
            isFirstLayout = false
            setupLayout()
        }
        
        let newContainerSize = bounds.size
        if needLayout || containerSize != newContainerSize {
            needLayout = false
            layout()
        }
        containerSize = newContainerSize
    }
    
    // MARK: - Override
    
    open func viewWillAppear() { }
    open func viewDidAppear() { }
    open func viewWillDisappear() { }
    
    open func viewDidDisappear() {
        if let panStart {
            imageView.transform = panStart.transform
            imageView.center = panStart.center
            self.panStart = nil
        }
        scrollView.setZoomScale(scrollView.minimumZoomScale, animated: false)
    }
    
    /// Updates the view with new browser options.
    open func update(options: BrowserOptionsInfo) {
        if self.options.fitsImageToViewport != options.fitsImageToViewport {
            needLayout = true
            setNeedsLayout()
        }
        self.options = options
        updateChildrenConfigurable(options: options)
        loadingView.color = options.theme[color: .loadingIndicator]
        iCloudHeightConstraint?.update(offset: options.designRequiresCompatibility ? 25 : 30)
        reloadHeightConstraint?.update(offset: options.designRequiresCompatibility ? 40 : 44)
        applyReloadButtonAppearance(options: options)
    }
    
    private func applyReloadButtonAppearance(options: BrowserOptionsInfo) {
        if #available(iOS 26.0, *), !options.designRequiresCompatibility {
            let appearance = BrowserGlassAppearance(options: options, traitCollection: traitCollection)
            var configuration = UIButton.Configuration.glass()
            configuration.cornerStyle = .capsule
            configuration.title = options.theme[string: .reload]
            configuration.baseForegroundColor = appearance.foregroundColor
            configuration.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 20, bottom: 10, trailing: 20)
            configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
                var outgoing = incoming
                outgoing.font = .systemFont(ofSize: 16, weight: .medium)
                return outgoing
            }
            reloadButton.backgroundColor = .clear
            reloadButton.layer.cornerRadius = 0
            reloadButton.layer.masksToBounds = false
            reloadButton.overrideUserInterfaceStyle = appearance.interfaceStyle
            reloadButton.configuration = configuration
        } else {
            if #available(iOS 15.0, *) {
                reloadButton.configuration = nil
            }
            reloadButton.overrideUserInterfaceStyle = .unspecified
            reloadButton.layer.cornerRadius = 20
            reloadButton.setTitle(options.theme[string: .reload], for: .normal)
            reloadButton.setTitleColor(options.theme[color: .primary], for: .normal)
            reloadButton.backgroundColor = options.theme[color: .primary].withAlphaComponent(0.1)
        }
        options.theme.buttonConfiguration[.reload]?.configuration(reloadButton)
    }
    
    /// Configures the view with a resource model.
    open func config(_ model: BrowserResource) {
        self.model = model
        switch model {
        case .phAsset:
            isResourceFromPHAsset = true
        case .remoteImage:
            if imageView.image == nil {
                loadingView.isHidden = false
                loadingView.startAnimating()
            }
        case .remoteVideo(_, let thumbnailURL):
            if imageView.image == nil {
                if thumbnailURL != nil {
                    loadingView.isHidden = false
                    loadingView.startAnimating()
                } else {
                    return
                }
            }
        default:
            break
        }
        
        model.loadImage { [weak self] result in
            guard let self else { return }
            if Thread.isMainThread {
                self.didLoadImage(result: result)
            } else {
                DispatchQueue.main.async {
                    self.didLoadImage(result: result)
                }
            }
        }
    }
    
    /// Sets up the initial layout constraints for the view.
    open func setupLayout() {
        iCloudView.snp.makeConstraints { maker in
            maker.top.equalTo(contentSafeAreaLayoutGuide).offset(16)
            maker.leading.equalTo(contentSafeAreaLayoutGuide).offset(16)
            iCloudHeightConstraint = maker.height.equalTo(options.designRequiresCompatibility ? 25 : 30).constraint
        }
        loadingView.snp.makeConstraints { maker in
            maker.center.equalTo(contentSafeAreaLayoutGuide)
        }
        reloadButton.snp.makeConstraints { maker in
            maker.center.equalTo(contentSafeAreaLayoutGuide)
            maker.width.greaterThanOrEqualTo(120)
            reloadHeightConstraint = maker.height.greaterThanOrEqualTo(options.designRequiresCompatibility ? 40 : 44).constraint
        }
    }
    
    /// Re-layouts the view and its subviews.
    open func layout() {
        scrollView.frame = bounds
        let frame = fitFrame
        let minZoomScale = getDefaultScale()
        let maxZoomScale = getMaxZoomScale(with: minZoomScale, fittedWidth: frame.width)
        if !options.fitsImageToViewport {
            imageView.frame = frame
        }
        scrollView.minimumZoomScale = minZoomScale
        scrollView.maximumZoomScale = maxZoomScale
        scrollView.setZoomScale(minZoomScale, animated: false)
        if options.fitsImageToViewport {
            imageView.frame = frame
            scrollView.contentSize = frame.size
            scrollView.contentOffset = .zero
        }
    }
    
    /// Hides or shows the toolbar and other UI elements.
    open func hideToolBar(isHidden: Bool, isAnimated: Bool = true) {
        isToolBarHidden = isHidden
        let animation = {
            self.iCloudView.alpha = isHidden ? 0 : 1
            self.layoutIfNeeded()
        }
        if isAnimated {
            UIView.animate(withDuration: 0.25, animations: animation)
        } else {
            animation()
        }
    }
    
    /// 计算contentSize应处于的中心位置
    open var centerOfContentSize: CGPoint {
        let deltaWidth = bounds.width - scrollView.contentSize.width
        let offsetX = deltaWidth > 0 ? deltaWidth * 0.5 : 0
        let deltaHeight = bounds.height - scrollView.contentSize.height
        let offsetY = deltaHeight > 0 ? deltaHeight * 0.5 : 0
        return CGPoint(x: scrollView.contentSize.width * 0.5 + offsetX,
                       y: scrollView.contentSize.height * 0.5 + offsetY)
    }
    
    open var imageSize: CGSize {
        guard let image = imageView.image, image.size != .zero else { return CGSize.zero }
        return image.size
    }
    
    /// 取图片适屏size
    open var fitSize: CGSize {
        let imageSize = self.imageSize
        if options.fitsImageToViewport {
            guard imageSize.width > 0, imageSize.height > 0, !bounds.isEmpty else { return .zero }
            let scale = min(bounds.width / imageSize.width, bounds.height / imageSize.height)
            return CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        }
        if imageSize == .zero { return .zero }
        let width = scrollView.bounds.width > 0 ? scrollView.bounds.width : ScreenHelper.mainBounds.width
        let scale = imageSize.height / imageSize.width
        return CGSize(width: width, height: scale * width)
    }
    
    /// 取图片适屏frame
    open var fitFrame: CGRect {
        let size = fitSize
        let x = (scrollView.bounds.width - size.width) > 0 ? (scrollView.bounds.width - size.width) * 0.5 : 0
        let y = (scrollView.bounds.height - size.height) > 0 ? (scrollView.bounds.height - size.height) * 0.5 : 0
        return CGRect(x: x, y: y, width: size.width, height: size.height)
    }
    
    open func loadFailed(error: Error) {
        DispatchQueue.main.async {
            self.loadingView.stopAnimating()
            self.iCloudView.isHidden = true
            self.reloadButton.isHidden = false
            Toast.show(message: error.localizedDescription, in: self)
        }
    }
}

// MARK: - Notification
extension BrowserPreviewView {
    
    @objc private func containerSizeDidChange(_ sender: Notification) {
        layout()
    }
}

// MARK: - Private function
extension BrowserPreviewView {
    
    private func setupView() {
        scrollView.delegate = self
        addSubview(scrollView)
        scrollView.addSubview(imageView)
        addSubview(iCloudView)
        addSubview(loadingView)
        addSubview(reloadButton)
        
        // 添加手势
        addGestureRecognizer(singleTap)
        // 必须加在scrollView上。不能加在contentView上，否则长图下拉不能触发
        scrollView.addGestureRecognizer(pan)
        addGestureRecognizer(doubleTap)
        singleTap.require(toFail: doubleTap)
    }
    
    /// 获取缩放比例
    private func getDefaultScale() -> CGFloat {
        return 1.0
    }
    
    private func getMaxZoomScale(with minZoomScale: CGFloat, fittedWidth: CGFloat) -> CGFloat {
        let imageSize = self.imageSize
        if imageSize == .zero { return 1.0 }
        let referenceWidth = options.fitsImageToViewport ? fittedWidth : ScreenHelper.mainBounds.width
        guard referenceWidth > 0 else { return 1.0 }
        var maxZoomScale = (imageSize.width / referenceWidth) * 2
        maxZoomScale = maxZoomScale / (1.0 / minZoomScale)
        return maxZoomScale < 1.0 ? 1.0 : maxZoomScale
    }
    
    func didLoadImage(result: Result<BrowserFetchResult, AnyImageError>) {
        switch result {
        case .success(let response):
            self.reloadButton.isHidden = true
            self.setDownloadingProgress(response.progress)
            if let image = response.image {
                self.imageView.image = image
                self.needLayout = true
                self.setNeedsLayout()
            }
        case .failure(let error):
            self.loadFailed(error: error)
        }
    }
    
    /// 设置 iCloud 下载进度
    internal func setDownloadingProgress(_ progress: Double) {
        isDownloaded = progress >= 1.0
        
        if isResourceFromPHAsset {
            iCloudView.isHidden = isDownloaded
            iCloudView.setProgress(progress)
            loadingView.stopAnimating()
        } else {
            iCloudView.isHidden = true
            loadingView.isHidden = false
            if isDownloaded {
                loadingView.stopAnimating()
                loadingView.isHidden = true
            }
        }
        
        if isDownloaded {
//            NotificationCenter.default.post(name: .previewCellDidDownloadResource, object: asset)
        }
    }
}

// MARK: - Target
extension BrowserPreviewView {
    
    /// 响应单击
    @objc private func onSingleTap() {
        delegate?.previewDidSingleTap(self)
    }
    
    /// 响应双击
    @objc private func onDoubleTap(_ dbTap: UITapGestureRecognizer) {
        // 如果当前没有任何缩放，则放大到目标比例
        // 否则重置到原比例
        if scrollView.zoomScale == 1.0 {
            if scrollView.minimumZoomScale == scrollView.zoomScale {
                // 以点击的位置为中心，放大
                let pointInView = dbTap.location(in: imageView)
                let w = scrollView.bounds.size.width / imageZoomScaleForDoubleTap
                let h = scrollView.bounds.size.height / imageZoomScaleForDoubleTap
                let x = pointInView.x - (w / 2.0)
                let y = pointInView.y - (h / 2.0)
                scrollView.zoom(to: CGRect(x: x, y: y, width: w, height: h), animated: true)
            } else {
                scrollView.setZoomScale(scrollView.minimumZoomScale, animated: true)
            }
        } else if scrollView.zoomScale == scrollView.minimumZoomScale {
            scrollView.setZoomScale(1.0, animated: true)
        } else {
            scrollView.setZoomScale(scrollView.minimumZoomScale, animated: true)
        }
    }
    
    /// 响应拖动
    @objc private func onPan(_ pan: UIPanGestureRecognizer) {
        switch pan.state {
        case .began:
            guard (imageView.image != nil || self is BrowserVideoPreviewView), !imageView.bounds.isEmpty, bounds.height > 0 else { return }
            panStart = (imageView.center, imageView.transform, pan.location(in: scrollView))
            delegate?.previewDidBeginPan(self)
        case .changed:
            updatePan(pan)
        case .ended:
            guard panStart != nil else { return }
            updatePan(pan)
            if pan.velocity(in: self).y > 0 {
                delegate?.preview(self, didEndPanWithExit: true)
            } else {
                endPan()
            }
        case .cancelled, .failed:
            endPan()
        default:
            break
        }
    }
    
    private func updatePan(_ pan: UIPanGestureRecognizer) {
        guard let panStart, bounds.height > 0 else { return }
        let translation = pan.translation(in: self)
        let currentTouch = pan.location(in: scrollView)
        let scale = min(1.0, max(0.3, 1 - translation.y / bounds.height))

        // 缩放整层内容，并让手指下的图片位置随拖动保持对齐。
        imageView.transform = panStart.transform.scaledBy(x: scale, y: scale)
        imageView.center = CGPoint(
            x: currentTouch.x + (panStart.center.x - panStart.touch.x) * scale,
            y: currentTouch.y + (panStart.center.y - panStart.touch.y) * scale
        )
        delegate?.preview(self, didPanScale: scale)
    }
    
    private func endPan() {
        guard let panStart else { return }
        self.panStart = nil
        delegate?.preview(self, didPanScale: 1.0)
        delegate?.preview(self, didEndPanWithExit: false)
        UIView.animate(withDuration: 0.25, delay: 0, options: .beginFromCurrentState) {
            self.imageView.transform = panStart.transform
            self.imageView.center = panStart.center
        }
    }
    
    @objc private func reloadButtonTapped(_ sender: UIButton) {
        if let model {
            reloadButton.isHidden = true
            config(model)
        }
    }
}

// MARK: - UIGestureRecognizerDelegate
extension BrowserPreviewView: UIGestureRecognizerDelegate {
    
    open override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        // 只响应pan手势
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer else {
            return true
        }
        let velocity = pan.velocity(in: self)
        // 向上滑动时，不响应手势
        if velocity.y < 0 {
            return false
        }
        // 横向滑动时，不响应pan手势
        if abs(Int(velocity.x)) > Int(velocity.y) {
            return false
        }
        // 向下滑动，如果图片顶部超出可视区域，不响应手势
        if scrollView.contentOffset.y > 0 {
            return false
        }
        // 响应允许范围内的下滑手势
        return true
    }
}

// MARK: - UIScrollViewDelegate
extension BrowserPreviewView: UIScrollViewDelegate {
    
    public func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        return imageView
    }
    
    public func scrollViewDidZoom(_ scrollView: UIScrollView) {
        imageView.center = centerOfContentSize
    }
}
