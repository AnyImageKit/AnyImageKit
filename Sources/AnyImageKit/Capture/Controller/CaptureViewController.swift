//
//  CaptureViewController.swift
//  AnyImageKit
//
//  Created by 刘栋 on 2019/12/4.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit
import AVFoundation

public protocol CaptureViewControllerDelegate: AnyObject {
    
    func captureDidCancel(_ capture: CaptureViewController)
    func capture(_ capture: CaptureViewController, didOutput mediaURL: URL, type: MediaType)
}

open class CaptureViewController: AnyImageViewController {
    
    public weak var delegate: CaptureViewControllerDelegate?

    /// The options used to configure this capture session.
    public private(set) var options: CaptureOptionsInfo

    /// The layout guide containing the default capture interface.
    public let containerLayoutGuide = UILayoutGuide()

    /// The layout guide matching the camera preview view.
    public let previewLayoutGuide = UILayoutGuide()

    /// The layout guide matching the default capture controls.
    public let controlsLayoutGuide = UILayoutGuide()

    /// The default capture control.
    public var captureButton: UIControl {
        toolView.captureButton
    }

    /// The default cancel button.
    public var cancelButton: UIButton {
        toolView.cancelButton
    }

    /// The default camera switching button.
    public var switchCameraButton: UIButton {
        toolView.switchButton
    }

    /// The view containing the default capture tips.
    public var tipsContentView: UIView {
        tipsView
    }

    /// The view containing the camera preview.
    public var previewContentView: UIView {
        previewView
    }
    
    private lazy var previewView: CapturePreviewView = {
        let view = CapturePreviewView(frame: .zero, options: options)
        view.delegate = self
        return view
    }()
    
    private lazy var toolView: CaptureToolView = {
        let view = CaptureToolView(frame: .zero, options: options)
        view.cancelButton.addTarget(self, action: #selector(cancelButtonTapped(_:)), for: .touchUpInside)
        view.switchButton.addTarget(self, action: #selector(switchButtonTapped(_:)), for: .touchUpInside)
        view.switchButton.isHidden = options.preferredPositions.count <= 1
        if let stringKey = options.preferredPositions.first?.localizedTipsKey {
            view.switchButton.accessibilityLabel = options.theme[string: stringKey]
        }
        view.captureButton.delegate = self
        return view
    }()
    
    private lazy var tipsView: CaptureTipsView = {
        let view = CaptureTipsView(frame: .zero, options: options)
        view.isHidden = true
        view.isAccessibilityElement = false
        return view
    }()
    
    private lazy var capture: Capture = {
        let capture = Capture(options: options, wideSelfie: usesDefaultLayout && ScreenHelper.isFoldable)
        capture.delegate = self
        return capture
    }()
    
    private lazy var recorder: Recorder = {
        let recorder = Recorder()
        recorder.delegate = self
        return recorder
    }()
    
    private lazy var orientationUtil: DeviceOrientationUtil = {
        let util = DeviceOrientationUtil()
        util.delegate = self
        return util
    }()
    
    private let expandedPreviewReferenceGuide = UILayoutGuide()
    private let controlsRegionGuide = UILayoutGuide()

    private var permissionsChecked: Bool = false
    private var usesDefaultLayout = false
    private var captureLayout: CaptureLayout?
    private var cameraPosition: CapturePosition

    private enum LayoutMetrics {
        static let standardAspectRatio: CGFloat = 9.0 / 16.0
        static let toolBarThickness: CGFloat = 88
        static let expandedMinDimension: CGFloat = 600
        static let compactToolBottomInset: CGFloat = 8
        static let compactPreviewToolSpacing: CGFloat = 12
        static let expandedToolEdgeInset: CGFloat = 24
        static let expandedToolMinSafeInset: CGFloat = 16
        static let tipsSpacing: CGFloat = 8
    }

    private enum CaptureLayout: Equatable {
        case standard
        case duoCompact(isFront: Bool)
        case expanded(wide: Bool, rotation: CapturePreviewView.DisplayRotation, fullScreen: Bool)

        var isExpanded: Bool {
            if case .expanded = self { return true }
            return false
        }
    }
    
    public init(options: CaptureOptionsInfo) {
        self.options = options
        cameraPosition = options.preferredPositions.first ?? .back
        super.init(nibName: nil, bundle: nil)
    }
    
    @available(*, unavailable)
    required public init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    open override func viewDidLoad() {
        super.viewDidLoad()
        setupCaptureNavigation()
        setupCaptureViews()
        setupCaptureConstraints()
        var permissions: [Permission] = [.camera]
        if options.mediaOptions.contains(.video) {
            permissions.append(.microphone)
        }
        check(permissions: permissions, stringConfig: options.theme, authorized: { [weak self] in
            guard let self = self else { return }
            self.permissionsChecked = true
            self.capture.startRunning()
            self.orientationUtil.startRunning()
        }, canceled: { [weak self] _ in
            guard let self = self else { return }
            self.delegate?.captureDidCancel(self)
        })
    }
    
    open override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        UIApplication.shared.isIdleTimerDisabled = true
    }
    
    open override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        UIApplication.shared.isIdleTimerDisabled = false
    }
    
    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        tipsView.showTips(hideAfter: 3, animated: true)
        if permissionsChecked {
            capture.focus()
            capture.exposure()
            previewView.autoFocus(isForce: true)
        }
    }

    open override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateCaptureLayoutIfNeeded()
    }

    open override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: { [weak self] _ in
            self?.updateCaptureLayoutIfNeeded()
            self?.view.layoutIfNeeded()
        })
    }
    
    /// Configures the default navigation appearance.
    open func setupCaptureNavigation() {
        navigationController?.navigationBar.isHidden = true
    }
    
    /// Adds the default capture views and public layout guides.
    ///
    /// Call `super` when overriding to retain the built-in capture interface.
    open func setupCaptureViews() {
        view.backgroundColor = .black
        view.addLayoutGuide(containerLayoutGuide)
        view.addLayoutGuide(previewLayoutGuide)
        view.addLayoutGuide(controlsLayoutGuide)
        view.addLayoutGuide(expandedPreviewReferenceGuide)
        view.addLayoutGuide(controlsRegionGuide)
        view.addSubview(previewView)
        view.addSubview(toolView)
        view.addSubview(tipsView)
    }

    /// Installs constraints for the default capture interface.
    ///
    /// Call `super` when overriding to retain the built-in layout.
    open func setupCaptureConstraints() {
        usesDefaultLayout = true
        previewLayoutGuide.snp.makeConstraints { maker in
            maker.edges.equalTo(previewView)
        }
        controlsLayoutGuide.snp.makeConstraints { maker in
            maker.edges.equalTo(toolView)
        }
        updateCaptureLayoutIfNeeded()
    }

    func updateRecordingLayout(isRecording: Bool) {
        previewView.setPhotoMaskVisible(!isRecording)
    }

    private func resolvedCaptureLayout(for size: CGSize) -> CaptureLayout {
        guard ScreenHelper.isFoldable else { return .standard }
        if min(size.width, size.height) >= LayoutMetrics.expandedMinDimension {
            // The Duo's portrait camera feed is upright in landscapeLeft on the inner display.
            let wide = size.width > size.height
            let orientation = view.window?.windowScene?.interfaceOrientation
            let rotation: CapturePreviewView.DisplayRotation
            if wide {
                rotation = orientation == .landscapeRight ? .degrees180 : .degrees0
            } else {
                rotation = orientation == .portraitUpsideDown ? .degrees90 : .degrees270
            }
            return .expanded(wide: wide, rotation: rotation, fullScreen: cameraPosition == .front)
        }
        return .duoCompact(isFront: cameraPosition == .front)
    }

    private func updateCaptureLayoutIfNeeded() {
        guard usesDefaultLayout, view.bounds.width > 0, view.bounds.height > 0 else { return }
        let layout = resolvedCaptureLayout(for: view.bounds.size)
        guard layout != captureLayout else { return }
        let wasExpanded = captureLayout?.isExpanded ?? false
        captureLayout = layout
        if wasExpanded != layout.isExpanded, #available(iOS 16.0, *) {
            setNeedsUpdateOfSupportedInterfaceOrientations()
        }

        switch layout {
        case .standard:
            applyStandardLayout()
        case let .duoCompact(isFront):
            applyDuoCompactLayout(isFront: isFront)
        case let .expanded(wide, rotation, fullScreen):
            applyExpandedLayout(wide: wide, rotation: rotation, fullScreen: fullScreen)
        }
        tipsView.snp.remakeConstraints { maker in
            maker.centerX.equalToSuperview()
            switch layout {
            case .expanded, .duoCompact(isFront: true):
                maker.bottom.equalTo(previewView.snp.bottom).offset(-LayoutMetrics.tipsSpacing)
            case .standard, .duoCompact(isFront: false):
                maker.bottom.equalTo(toolView.snp.top).offset(-LayoutMetrics.tipsSpacing)
            }
        }
    }

    private func applyStandardLayout() {
        expandedPreviewReferenceGuide.snp.removeConstraints()
        controlsRegionGuide.snp.removeConstraints()
        previewView.setDisplayMode(.fillBounds, showsPhotoMask: true)
        containerLayoutGuide.snp.remakeConstraints { maker in
            maker.left.right.centerY.equalToSuperview()
            maker.width.equalTo(containerLayoutGuide.snp.height).multipliedBy(LayoutMetrics.standardAspectRatio)
        }
        previewView.snp.remakeConstraints { maker in
            maker.edges.equalTo(containerLayoutGuide)
        }
        toolView.snp.remakeConstraints { maker in
            maker.left.right.equalToSuperview()
            maker.bottom.equalTo(containerLayoutGuide.snp.bottom)
            maker.height.equalTo(LayoutMetrics.toolBarThickness)
        }
        toolView.updateLayout(isVertical: false)
        toolView.rotate(to: orientationUtil.orientation, animated: false)
    }

    private func applyDuoCompactLayout(isFront: Bool) {
        expandedPreviewReferenceGuide.snp.removeConstraints()
        containerLayoutGuide.snp.remakeConstraints { maker in
            maker.edges.equalToSuperview()
        }
        toolView.snp.remakeConstraints { maker in
            maker.left.right.equalToSuperview()
            maker.height.equalTo(LayoutMetrics.toolBarThickness)
            maker.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom).offset(-LayoutMetrics.compactToolBottomInset)
        }
        if isFront {
            // Long press records the existing selfie feed without changing its format.
            let heightToWidth = options.mediaOptions.contains(.photo)
                ? CGFloat(options.photoAspectRatio.value) : LayoutMetrics.standardAspectRatio
            previewView.setDisplayMode(.aspectFill(rotation: .degrees0), showsPhotoMask: false)
            controlsRegionGuide.snp.remakeConstraints { maker in
                maker.left.right.equalToSuperview()
                maker.top.equalTo(view.safeAreaLayoutGuide.snp.top)
                maker.bottom.equalTo(toolView.snp.top).offset(-LayoutMetrics.compactPreviewToolSpacing)
            }
            previewView.snp.remakeConstraints { maker in
                maker.left.right.equalToSuperview()
                maker.height.equalTo(previewView.snp.width).multipliedBy(heightToWidth)
                maker.centerY.equalTo(controlsRegionGuide).priority(.high)
                maker.top.greaterThanOrEqualTo(controlsRegionGuide.snp.top).priority(998)
                maker.bottom.lessThanOrEqualTo(controlsRegionGuide.snp.bottom).priority(999)
            }
        } else {
            controlsRegionGuide.snp.removeConstraints()
            previewView.setDisplayMode(.fillBounds, showsPhotoMask: true)
            previewView.snp.remakeConstraints { maker in
                maker.center.equalToSuperview()
                maker.width.equalTo(previewView.snp.height).multipliedBy(LayoutMetrics.standardAspectRatio)
                maker.width.lessThanOrEqualToSuperview()
                maker.height.lessThanOrEqualToSuperview()
                maker.height.equalToSuperview().priority(.high)
            }
        }
        toolView.updateLayout(isVertical: false)
        toolView.rotate(to: orientationUtil.orientation, animated: false)
    }

    private func applyExpandedLayout(wide: Bool, rotation: CapturePreviewView.DisplayRotation, fullScreen: Bool) {
        // Keep the entire video viewport fixed. Only the photo mask fades
        // when recording starts or ends.
        previewView.setDisplayMode(.aspectFill(rotation: rotation), showsPhotoMask: !fullScreen)
        containerLayoutGuide.snp.remakeConstraints { maker in
            maker.edges.equalToSuperview()
        }
        expandedPreviewReferenceGuide.snp.remakeConstraints { maker in
            maker.center.equalToSuperview()
            if wide {
                maker.height.equalToSuperview()
                maker.width.equalTo(expandedPreviewReferenceGuide.snp.height).multipliedBy(LayoutMetrics.standardAspectRatio)
            } else {
                maker.width.equalToSuperview()
                maker.height.equalTo(expandedPreviewReferenceGuide.snp.width).multipliedBy(LayoutMetrics.standardAspectRatio)
            }
        }
        previewView.snp.remakeConstraints { maker in
            if fullScreen {
                maker.edges.equalToSuperview()
            } else {
                maker.edges.equalTo(expandedPreviewReferenceGuide)
            }
        }
        controlsRegionGuide.snp.remakeConstraints { maker in
            if wide {
                maker.top.bottom.equalTo(view.safeAreaLayoutGuide).inset(LayoutMetrics.expandedToolEdgeInset)
                maker.left.equalTo(expandedPreviewReferenceGuide.snp.right)
                maker.right.equalTo(view.safeAreaLayoutGuide.snp.right)
            } else {
                maker.left.right.equalTo(view.safeAreaLayoutGuide).inset(LayoutMetrics.expandedToolEdgeInset)
                maker.top.equalTo(expandedPreviewReferenceGuide.snp.bottom)
                maker.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom)
            }
        }
        toolView.snp.remakeConstraints { maker in
            if wide {
                maker.top.bottom.equalTo(controlsRegionGuide)
                maker.width.equalTo(LayoutMetrics.toolBarThickness)
                maker.centerX.equalTo(controlsRegionGuide).priority(.high)
                maker.right.lessThanOrEqualTo(view.safeAreaLayoutGuide.snp.right).offset(-LayoutMetrics.expandedToolMinSafeInset)
            } else {
                maker.left.right.equalTo(controlsRegionGuide)
                maker.height.equalTo(LayoutMetrics.toolBarThickness)
                maker.centerY.equalTo(controlsRegionGuide).priority(.high)
                maker.bottom.lessThanOrEqualTo(view.safeAreaLayoutGuide.snp.bottom).offset(-LayoutMetrics.expandedToolMinSafeInset)
            }
        }
        toolView.updateLayout(isVertical: wide)
        toolView.rotate(to: .portrait, animated: false)
        previewView.rotate(to: .portrait, animated: false)
    }

    open override var shouldAutorotate: Bool {
        if case .expanded = captureLayout { return true }
        return super.shouldAutorotate
    }

    open override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        if case .expanded = captureLayout { return .all }
        return super.supportedInterfaceOrientations
    }

    open override var prefersStatusBarHidden: Bool {
        return true
    }
}

// MARK: - Target
extension CaptureViewController {
    
    @objc private func cancelButtonTapped(_ sender: UIButton) {
        delegate?.captureDidCancel(self)
        trackObserver?.track(event: .captureCancel, userInfo: [:])
    }
    
    @objc private func switchButtonTapped(_ sender: UIButton) {
        guard !capture.isSwitchingCamera, !previewView.isFlipping else { return }
        impactFeedback()
        view.layoutIfNeeded()
        var next = cameraPosition
        next.toggle()
        toolView.captureButton.isUserInteractionEnabled = false
        previewView.transitionFlip(
            isIn: sender.isSelected,
            changeCamera: { [weak self] ready in
                guard let self = self else { return }
                self.capture.configureCamera(position: next) { [weak self] actual in
                    guard let self = self else { return }
                    next = actual
                    self.toolView.switchButton.accessibilityLabel = self.options.theme[string: actual.localizedTipsKey]
                    ready()
                }
            },
            applyLayout: { [weak self] in
                guard let self = self else { return }
                self.cameraPosition = next
                self.updateCaptureLayoutIfNeeded()
                self.view.layoutIfNeeded()
            },
            completion: { [weak self] in
                self?.toolView.captureButton.isUserInteractionEnabled = true
            }
        )
        sender.isSelected.toggle()
        trackObserver?.track(event: .captureSwitchCamera, userInfo: [:])
    }
}

// MARK: - Impact Feedback
extension CaptureViewController {
    
    private func impactFeedback() {
        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
        impactFeedback.prepare()
        impactFeedback.impactOccurred()
    }
}

// MARK: - CaptureButtonDelegate
extension CaptureViewController: CaptureButtonDelegate {
    
    func captureButtonDidTapped(_ button: CaptureButton) {
        guard !capture.isSwitchingCamera, capture.canCapturePhoto else { return }
        impactFeedback()
        guard capture.capturePhoto() else { return }
        button.startProcessing()
    }
    
    func captureButtonDidBeganLongPress(_ button: CaptureButton) {
        impactFeedback()
        toolView.hideButtons(animated: true)
        updateRecordingLayout(isRecording: true)
        tipsView.hideTips(afterDelay: 0, animated: true)
        recorder.preferredAudioSettings = capture.recommendedAudioSetting
        recorder.preferredVideoSettings = capture.recommendedVideoSetting
        recorder.startRunning()
    }
    
    func captureButtonDidEndedLongPress(_ button: CaptureButton) {
        if recorder.isRunning {
            recorder.stopRunning()
            button.startProcessing()
        }
    }
}

// MARK: - CapturePreviewViewDelegate
extension CaptureViewController: CapturePreviewViewDelegate {
    
    func previewView(_ previewView: CapturePreviewView, didFocusAt point: CGPoint) {
        capture.focus(at: point)
        capture.exposure(at: point)
    }
    
    func previewView(_ previewView: CapturePreviewView, didUpdateExposure level: CGFloat) {
        capture.exposure(bias: 1-level)
    }
    
    func previewView(_ previewView: CapturePreviewView, didPinchWith scale: CGFloat) {
        capture.zoom(scale)
    }
}

// MARK: - CaptureDelegate
extension CaptureViewController: CaptureDelegate {
    
    func captureDidCapturePhoto(_ capture: Capture) {
        previewView.isRunning = false
    }
    
    func captureDidChangeSubjectArea(_ capture: Capture) {
        previewView.autoFocus()
        capture.focus()
        capture.exposure()
    }
    
    func capture(_ capture: Capture, didUpdate audioProperty: AudioIOComponent.ObservableProperty) {
           
    }
    
    func capture(_ capture: Capture, didUpdate videoProperty: VideoIOComponent.ObservableProperty) {
        
    }
    
    func capture(_ capture: Capture, didOutput photoData: Data, fileType: FileType) {
        trackObserver?.track(event: .capturePhoto, userInfo: [:])
        guard UIDevice.current.userInterfaceIdiom == .phone else {
            if let url = FileHelper.write(photoData: photoData, fileType: fileType) {
                toolView.captureButton.stopProcessing()
                delegate?.capture(self, didOutput: url, type: .photo)
            }
            return
        }
        
        #if ANYIMAGEKIT_ENABLE_EDITOR
        guard let image = UIImage(data: photoData) else { return }
        var editorOptions = options.editorPhotoOptions
        editorOptions.enableDebugLog = options.enableDebugLog
        let controller = ImageEditorController(photo: image, options: editorOptions, delegate: self)
        present(controller, animated: false) { [weak self] in
            guard let self = self else { return }
            self.toolView.captureButton.stopProcessing()
            self.capture.stopRunning()
            self.orientationUtil.stopRunning()
        }
        #else
        if let url = FileHelper.write(photoData: photoData, utType: fileType.utType) {
            delegate?.capture(self, didOutput: url, type: .photo)
        }
        #endif
    }
    
    func capture(_ capture: Capture, didOutput sampleBuffer: CMSampleBuffer, type: CaptureBufferType) {
        switch type {
        case .audio:
            recorder.append(sampleBuffer: sampleBuffer, mediaType: .audio)
        case .video:
            recorder.append(sampleBuffer: sampleBuffer, mediaType: .video)
            previewView.draw(sampleBuffer)
        }
    }
}

// MARK: - RecorderDelegate
extension CaptureViewController: RecorderDelegate {
    
    func recorder(_ recorder: Recorder, didCreateMovieFileAt url: URL, thumbnail: UIImage?) {
        trackObserver?.track(event: .captureVideo, userInfo: [:])
        toolView.showButtons(animated: true)
        updateRecordingLayout(isRecording: false)
        
        guard UIDevice.current.userInterfaceIdiom == .phone else {
            toolView.captureButton.stopProcessing()
            delegate?.capture(self, didOutput: url, type: .video)
            return
        }
        
        #if ANYIMAGEKIT_ENABLE_EDITOR
        var editorOptions = options.editorVideoOptions
        editorOptions.enableDebugLog = options.enableDebugLog
        let controller = ImageEditorController(video: url, placeholderImage: thumbnail, options: editorOptions, delegate: self)
        present(controller, animated: false) { [weak self] in
            guard let self = self else { return }
            self.toolView.captureButton.stopProcessing()
            self.capture.stopRunning()
            self.orientationUtil.stopRunning()
        }
        #else
        delegate?.capture(self, didOutput: url, type: .video)
        #endif
    }
}

// MARK: - DeviceOrientationUtilDelegate
extension CaptureViewController: DeviceOrientationUtilDelegate {
    
    func device(_ util: DeviceOrientationUtil, didUpdate orientation: DeviceOrientation) {
        capture.orientation = orientation
        recorder.orientation = orientation
        if case .expanded = captureLayout { return }
        toolView.rotate(to: orientation, animated: true)
        previewView.rotate(to: orientation, animated: true)
    }
}

#if ANYIMAGEKIT_ENABLE_EDITOR

// MARK: - ImageEditorControllerDelegate
extension CaptureViewController: ImageEditorControllerDelegate {
    
    public func imageEditorDidCancel(_ editor: ImageEditorController) {
        capture.startRunning()
        orientationUtil.startRunning()
        previewView.isRunning = true
        editor.dismiss(animated: false, completion: nil)
    }
    
    public func imageEditor(_ editor: ImageEditorController, didFinishEditing result: EditorResult) {
        delegate?.capture(self, didOutput: result.mediaURL, type: result.type)
    }
}

#endif
