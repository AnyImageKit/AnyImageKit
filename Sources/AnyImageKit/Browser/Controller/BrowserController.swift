//
//  BrowserPreviewController.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2025/10/10.
//  Copyright © 2025 AnyImageKit.org. All rights reserved.
//

import UIKit
import Photos
import Combine
import SnapKit

public protocol BrowserControllerDelegate: AnyObject {
    
    func browser(_ browser: BrowserController, relatedViewAt index: Int) -> UIView?
    func browser(_ browser: BrowserController, singleTappedOnItem at: Int)
    func browserWillDismiss(_ browser: BrowserController)
    func browserDidDismiss(_ browser: BrowserController)
    func browser(_ browser: BrowserController, isLivePhotoEnabledFor identifier: String) -> Bool
    func browser(_ browser: BrowserController, didChangeLivePhotoEnabled enabled: Bool, for identifier: String)
}

extension BrowserControllerDelegate {
    
    public func browser(_ browser: BrowserController, relatedViewAt index: Int) -> UIView? { return nil }
    public func browser(_ browser: BrowserController, singleTappedOnItem at: Int) { }
    public func browserWillDismiss(_ browser: BrowserController) { }
    public func browserDidDismiss(_ browser: BrowserController) { }
    public func browser(_ browser: BrowserController, isLivePhotoEnabledFor identifier: String) -> Bool { true }
    public func browser(_ browser: BrowserController, didChangeLivePhotoEnabled enabled: Bool, for identifier: String) { }
}

open class BrowserController: AnyImageViewController, BrowserOptionsConfigurable {
    
    private class WeakBox {
        weak var controller: BrowserPreviewController?
        init(_ controller: BrowserPreviewController?) {
            self.controller = controller
        }
    }
    
    public var currentIndex: Int {
        get {
            pageManager.currentIndex
        } set {
            pageManager.currentIndex = newValue
        }
    }
    public var options: BrowserOptionsInfo
    public let pageManager: SKPageManager
    open weak var browserDelegate: BrowserControllerDelegate?
    private var cancellables = Set<AnyCancellable>()
    private struct TopChromeLayoutState: Equatable {
        let bounds: CGRect
        let safeArea: UIEdgeInsets
        let occlusions: [CGRect]
        let labelWidth: CGFloat
        let isLiquidGlass: Bool
        let isRTL: Bool
        let isCloseHidden: Bool
    }

    private var lastKnownSafeAreaInsets: UIEdgeInsets?
    private var lastTopChromeLayoutState: TopChromeLayoutState?
    private var hasCustomContentSafeArea = false
    private var isFirstLayout = true
    private var isFirstLoad = true
    private var viewControllers: [WeakBox] = []
    
    public private(set) lazy var transition = getTransition()
    
    private let contentSafeAreaLayoutGuide = UILayoutGuide()
    private var defaultGuideTopConstraint: Constraint?
    private var defaultGuideLeftConstraint: Constraint?
    private var defaultGuideRightConstraint: Constraint?
    private var defaultGuideBottomConstraint: Constraint?
    private var closeTopConstraint: Constraint?
    private var closeLeftConstraint: Constraint?
    private var closeWidthConstraint: Constraint?
    private var closeHeightConstraint: Constraint?
    private var pageCenterXConstraint: Constraint?
    
    private lazy var pageGlassView: UIVisualEffectView? = BrowserGlassAppearance.makeCapsuleGlassView(isHidden: false)
    
    public private(set) lazy var closeButton: UIButton = {
        let view = UIButton(type: .system)
        view.addTarget(self, action: #selector(closeButtonTapped(_:)), for: .touchUpInside)
        if #unavailable(iOS 15.0) {
            view.imageView?.contentMode = .scaleAspectFit
            view.imageEdgeInsets = UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        }
        return view
    }()
    public private(set) lazy var pageLabel: UILabel = {
        let view = UILabel(frame: .zero)
        view.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        return view
    }()
    
    public init(options: BrowserOptionsInfo, delegate: BrowserControllerDelegate) {
        self.options = options
        self.browserDelegate = delegate
        self.pageManager = .init()
        super.init(nibName: nil, bundle: nil)
        self.currentIndex = options.index
        self.modalPresentationStyle = .custom
        self.transitioningDelegate = transition
        self.modalPresentationCapturesStatusBarAppearance = true
    }
    
    public required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    public override func viewDidLoad() {
        super.viewDidLoad()
        setupView()
        update(options: options)
        if #available(iOS 17.0, *) {
            registerForTraitChanges(UITraitCollection.systemTraitsAffectingColorAppearance) { (controller: BrowserController, _) in
                controller.applyTopChromeAppearance(options: controller.options)
            }
        }
    }
    
    open override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let computedInsets = layoutTopChrome()
        syncLayoutGuide(insets: computedInsets, isAnimated: false)
    }

    open override var shouldAutorotate: Bool {
        return true
    }

    open override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return .all
    }

    open override var preferredInterfaceOrientationForPresentation: UIInterfaceOrientation {
        return ScreenHelper.interfaceOrientation
    }

    open override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: { _ in
            self.view.setNeedsLayout()
            self.view.layoutIfNeeded()
        })
    }
        
    // MARK: - Override Methods
    
    open func update(options: BrowserOptionsInfo) {
        self.options = options
        transition.presentationController?.maskView.backgroundColor = options.theme[color: .background]
        setStatusBar(hidden: !options.showStatusBar)
        viewControllers.forEach {
            $0.controller?.update(options: options)
        }
        pageLabel.text = "\(currentIndex + 1)/\(options.resourceCount)"
        applyTopChromeAppearance(options: options)
        
        viewControllers.forEach {
            if let controller = $0.controller {
                controller.previewView.config(options.resource(at: controller.index))
            }
        }
        view.setNeedsLayout()
    }
    
    /// Updates the safe area layout guide for content.
    open func updateContentSafeAreaLayoutGuide(isAnimated: Bool, _ closure: (_ make: ConstraintMaker) -> Void) {
        hasCustomContentSafeArea = true
        contentSafeAreaLayoutGuide.snp.remakeConstraints(closure)
        syncLayoutGuide(isAnimated: isAnimated)
    }
    
    /// Called when the browser's page index changes.
    open func browser(_ browser: BrowserController, didChangeIndex index: Int) {
        pageLabel.text = "\(index + 1)/\(options.resourceCount)"
    }
    
    /// Called when the pan gesture for dismissal begins.
    open func browserDidBeginPan(_ browser: BrowserController) {
        
    }
    
    /// Called during the pan gesture, provides the current dismissal scale.
    open func browser(_ browser: BrowserController, didPanScale scale: CGFloat) {
        let alpha = scale * scale
        transition.presentationController?.maskAlpha = alpha
        hideToolBar(isHidden: true, isAnimated: false)
    }
    
    /// Called when the pan gesture ends. The `isExit` parameter indicates whether the view should be dismissed.
    open func browser(_ browser: BrowserController, didEndPanWithExit isExit: Bool) {
        if isExit {
            dismiss()
        } else {
            hideToolBar(isHidden: false)
        }
    }
    
    /// Called when a single tap is detected in the browser.
    open func browserDidSingleTap(_ browser: BrowserController) {
        browserDelegate?.browser(self, singleTappedOnItem: currentIndex)
        switch options.singleTapAction {
        case .none:
            hideToolBar(isHidden: shouldHideToolBar(in: self), isAnimated: false)
        case .dismiss:
            dismiss()
        }
    }
    
    /// Asks the delegate whether the toolbar should be hidden.
    open func shouldHideToolBar(in browser: BrowserController) -> Bool {
        return false
    }
    
    open func browser(_ browser: BrowserController, isLivePhotoEnabledFor identifier: String) -> Bool {
        browserDelegate?.browser(self, isLivePhotoEnabledFor: identifier) ?? true
    }
    
    open func browser(_ browser: BrowserController, didChangeLivePhotoEnabled enabled: Bool, for identifier: String) {
        browserDelegate?.browser(self, didChangeLivePhotoEnabled: enabled, for: identifier)
    }
    
    open func hideToolBar(isHidden: Bool, isAnimated: Bool = true) {
        viewControllers.compactMap { $0.controller }.forEach({
            $0.hideToolBar(isHidden: isHidden, isAnimated: isAnimated)
        })
        let alpha: CGFloat = isHidden ? 0 : 1
        let apply = {
            self.closeButton.alpha = alpha
            self.pageLabel.alpha = alpha
            self.pageGlassView?.alpha = alpha
        }
        if isAnimated {
            UIView.animate(withDuration: 0.25, animations: apply)
        } else {
            apply()
        }
    }
}

// MARK: - UI
extension BrowserController {
    
    private func setupPageManager() {
        let child = SKPageManager.Child.withController { [weak self] context in
            guard let self = self else { return UIViewController() }
            let controller = self.options.previewClass.init(options: self.options)
            if let image = self.options.placeholdImage, self.isFirstLoad {
                self.isFirstLoad = false
                controller.placeholdImage = image
            }
            controller.config(self.options.resource(at: context.index))
            controller.index = context.index
            controller.hideToolBar(isHidden: self.shouldHideToolBar(in: self), isAnimated: false)
            controller.previewView.delegate = self
            controller.needSyncLayoutGuideEvent.delegate(on: self) { (self, _)  in
                self.syncLayoutGuide(isAnimated: false, force: true)
            }
            self.viewControllers.removeAll(where: { $0.controller == nil })
            self.viewControllers.append(.init(controller))
            return controller
        }
        pageManager.childs = Array(repeating: child, count: options.resourceCount)
    }
    
    private func setupView() {
        view.addLayoutGuide(contentSafeAreaLayoutGuide)
        contentSafeAreaLayoutGuide.snp.makeConstraints { make in
            defaultGuideTopConstraint = make.top.equalTo(view.snp.top).constraint
            defaultGuideLeftConstraint = make.left.equalTo(view.snp.left).constraint
            defaultGuideRightConstraint = make.right.equalTo(view.snp.right).constraint
            defaultGuideBottomConstraint = make.bottom.equalTo(view.snp.bottom).constraint
        }
        
        pageManager.spacing = 30
        setupPageManager()
        
        pageManager.$current
            .compactMap({ $0 })
            .sink { [weak self] content in
                guard let self = self else { return }
                self.browser(self, didChangeIndex: content.index)
            }.store(in: &cancellables)
        
        let pageController = SKPageViewController()
        pageController.set(manager: pageManager)
        addChild(pageController)
        view.addSubview(pageController.view)
        pageController.view.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        pageController.renderUI()
        view.backgroundColor = .clear
        
        view.addSubview(closeButton)
        if let pageGlassView {
            view.addSubview(pageGlassView)
        }
        view.addSubview(pageLabel)
        closeButton.snp.makeConstraints { make in
            closeTopConstraint = make.top.equalTo(view.snp.top).offset(8).constraint
            closeLeftConstraint = make.left.equalTo(view.snp.left).offset(8).constraint
            closeWidthConstraint = make.width.equalTo(35).constraint
            closeHeightConstraint = make.height.equalTo(35).constraint
        }
        pageLabel.snp.makeConstraints { make in
            pageCenterXConstraint = make.centerX.equalTo(view.snp.centerX).constraint
            make.centerY.equalTo(closeButton)
        }
        pageGlassView?.snp.makeConstraints { make in
            make.leading.equalTo(pageLabel).offset(-14)
            make.trailing.equalTo(pageLabel).offset(14)
            make.centerY.equalTo(pageLabel)
            make.height.greaterThanOrEqualTo(34)
            make.top.lessThanOrEqualTo(pageLabel).offset(-6)
            make.bottom.greaterThanOrEqualTo(pageLabel).offset(6)
        }
        
        pageLabel.publisher(for: \.isHidden)
            .sink { [weak self] _ in
                self?.syncPageGlassVisibility()
            }.store(in: &cancellables)
        pageLabel.publisher(for: \.alpha)
            .sink { [weak self] alpha in
                self?.pageGlassView?.alpha = alpha
            }.store(in: &cancellables)
    }

    private func applyTopChromeAppearance(options: BrowserOptionsInfo) {
        if #available(iOS 26.0, *), !options.designRequiresCompatibility {
            let appearance = BrowserGlassAppearance(options: options, traitCollection: traitCollection)
            closeButton.setImage(nil, for: .normal)
            var configuration = UIButton.Configuration.glass()
            configuration.cornerStyle = .capsule
            configuration.preferredSymbolConfigurationForImage = .init(pointSize: 16, weight: .medium)
            configuration.baseForegroundColor = appearance.foregroundColor
            configuration.image = options.theme[icon: .closeButton]?.withRenderingMode(.alwaysTemplate)
            closeButton.backgroundColor = .clear
            closeButton.layer.cornerRadius = 0
            closeButton.layer.masksToBounds = false
            closeButton.overrideUserInterfaceStyle = appearance.interfaceStyle
            closeButton.configuration = configuration
            pageGlassView?.overrideUserInterfaceStyle = appearance.interfaceStyle
            pageLabel.textColor = appearance.foregroundColor
            pageLabel.font = .monospacedDigitSystemFont(ofSize: 15, weight: .semibold)
        } else {
            closeButton.backgroundColor = UIColor.black.withAlphaComponent(0.3)
            closeButton.layer.cornerRadius = 16
            closeButton.layer.masksToBounds = true
            closeButton.overrideUserInterfaceStyle = .unspecified
            if #available(iOS 15.0, *) {
                var configuration = UIButton.Configuration.plain()
                configuration.preferredSymbolConfigurationForImage = .init(pointSize: 14, weight: .regular)
                configuration.baseForegroundColor = options.theme[color: .primary]
                configuration.image = options.theme[icon: .closeButton]
                closeButton.configuration = configuration
            } else {
                closeButton.tintColor = options.theme[color: .primary]
                closeButton.setImage(options.theme[icon: .closeButton], for: .normal)
            }
            pageLabel.textColor = options.theme[color: .primary]
            pageLabel.font = .systemFont(ofSize: 16, weight: .medium)
        }
        syncPageGlassVisibility()
        options.theme.buttonConfiguration[.close]?.configuration(closeButton)
        options.theme.labelConfiguration[.page]?.configuration(pageLabel)
    }

    private func layoutTopChrome() -> UIEdgeInsets? {
        guard !view.bounds.isEmpty else { return nil }
        let isLiquidGlass = !options.designRequiresCompatibility
        let occlusions = view.occlusionFrames
        let labelWidth = pageLabel.intrinsicContentSize.width
        let isRTL = view.effectiveUserInterfaceLayoutDirection == .rightToLeft
        let state = TopChromeLayoutState(
            bounds: view.bounds,
            safeArea: view.safeAreaInsets,
            occlusions: occlusions,
            labelWidth: labelWidth,
            isLiquidGlass: isLiquidGlass,
            isRTL: isRTL,
            isCloseHidden: closeButton.isHidden
        )
        let layout = BrowserLayout(
            bounds: view.bounds,
            safeArea: view.safeAreaInsets,
            isLiquidGlass: isLiquidGlass,
            occlusions: occlusions
        )
        let topInset = closeButton.isHidden ? view.safeAreaInsets.top : layout.topArea.maxY
        let computedInsets = hasCustomContentSafeArea ? nil : UIEdgeInsets(
            top: topInset,
            left: view.safeAreaInsets.left,
            bottom: view.safeAreaInsets.bottom,
            right: view.safeAreaInsets.right
        )

        guard state != lastTopChromeLayoutState else {
            return computedInsets
        }
        lastTopChromeLayoutState = state

        let closeFrame = layout.closeButtonFrame(isRTL: isRTL)
        closeTopConstraint?.update(offset: closeFrame.minY)
        closeLeftConstraint?.update(offset: closeFrame.minX)
        closeWidthConstraint?.update(offset: closeFrame.width)
        closeHeightConstraint?.update(offset: closeFrame.height)

        let pillWidth = isLiquidGlass ? labelWidth + 28 : labelWidth
        let centerX = layout.pageCenterX(in: view.bounds, width: pillWidth, isRTL: isRTL)
        pageCenterXConstraint?.update(offset: centerX - view.bounds.midX)

        if let computedInsets {
            defaultGuideTopConstraint?.update(offset: computedInsets.top)
            defaultGuideLeftConstraint?.update(offset: computedInsets.left)
            defaultGuideRightConstraint?.update(offset: -computedInsets.right)
            defaultGuideBottomConstraint?.update(offset: -computedInsets.bottom)
        }
        return computedInsets
    }

    private func syncPageGlassVisibility() {
        pageGlassView?.isHidden = options.designRequiresCompatibility || pageLabel.isHidden
        pageGlassView?.alpha = pageLabel.alpha
    }
    
    private func getTransition() -> ScaleTransition {
        ScaleTransition(backgroundColor: options.theme[color: .background]) { [weak self] in
            guard let self = self else { return nil }
            return browserDelegate?.browser(self, relatedViewAt: self.currentIndex)
        } to: { [weak self] in
            guard let self = self else { return nil }
            self.view.layoutIfNeeded()
            let view = (pageManager.currentModel?.controller as? BrowserChildController)?.contentView
            return view
        }
    }
    
    private func syncLayoutGuide(insets overrideInsets: UIEdgeInsets? = nil, isAnimated: Bool, force: Bool = false) {
        let insets: UIEdgeInsets
        if let overrideInsets {
            insets = overrideInsets
        } else {
            let guideFrame = contentSafeAreaLayoutGuide.layoutFrame
            insets = UIEdgeInsets(
                top: guideFrame.minY - view.bounds.minY,
                left: guideFrame.minX - view.bounds.minX,
                bottom: view.bounds.maxY - guideFrame.maxY,
                right: view.bounds.maxX - guideFrame.maxX
            )
        }

        if insets != lastKnownSafeAreaInsets || force {
            viewControllers.compactMap { $0.controller }.forEach { controller in
                controller.updateSafeArea(insets: insets, isAnimated: isAnimated)
            }
            self.lastKnownSafeAreaInsets = insets
        }
    }
    
    private func dismiss() {
        browserDelegate?.browserWillDismiss(self)
        dismiss(animated: true) { [weak self] in
            guard let self = self else { return }
            self.browserDelegate?.browserDidDismiss(self)
        }
    }
}

// MARK: - Target
extension BrowserController {
    
    @objc private func closeButtonTapped(_ sender: UIButton) {
        dismiss()
    }
}

// MARK: - BrowserPreviewViewDelegate
extension BrowserController: BrowserPreviewViewDelegate {
    
    public func previewDidBeginPan(_ preview: BrowserPreviewView) {
        browserDidBeginPan(self)
    }
    
    public func preview(_ preview: BrowserPreviewView, didPanScale scale: CGFloat) {
        browser(self, didPanScale: scale)
    }
    
    public func preview(_ preview: BrowserPreviewView, didEndPanWithExit isExit: Bool) {
        browser(self, didEndPanWithExit: isExit)
    }
    
    public func previewDidSingleTap(_ preview: BrowserPreviewView) {
        browserDidSingleTap(self)
    }
    
    public func preview(_ preview: BrowserPreviewView, isLivePhotoEnabledFor identifier: String) -> Bool {
        browser(self, isLivePhotoEnabledFor: identifier)
    }
    
    public func preview(_ preview: BrowserPreviewView, didChangeLivePhotoEnabled enabled: Bool, for identifier: String) {
        browser(self, didChangeLivePhotoEnabled: enabled, for: identifier)
    }
    
}
