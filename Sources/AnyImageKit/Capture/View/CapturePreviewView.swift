//
//  CapturePreviewView.swift
//  AnyImageKit
//
//  Created by 刘栋 on 2019/7/22.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit
import CoreMedia

protocol CapturePreviewViewDelegate: AnyObject {
    
    func previewView(_ previewView: CapturePreviewView, didFocusAt point: CGPoint)
    func previewView(_ previewView: CapturePreviewView, didUpdateExposure level: CGFloat)
    func previewView(_ previewView: CapturePreviewView, didPinchWith scale: CGFloat)
}

final class CapturePreviewView: UIView {
    
    private lazy var previewContentView: CapturePreviewContentView = {
        let view = CapturePreviewContentView(frame: .zero)
        return view
    }()
    
    private lazy var previewMaskView: CapturePreviewMaskView = {
        let view = CapturePreviewMaskView(frame: .zero, options: options)
        return view
    }()
    
    private lazy var blurView: UIVisualEffectView = {
        let effect = UIBlurEffect(style: .dark)
        let view = UIVisualEffectView(effect: effect)
        view.alpha = 0
        return view
    }()
    
    private lazy var focusView: CaptureFocusView = {
        let view = CaptureFocusView(frame: .zero, options: options)
        return view
    }()
    
    private let options: CaptureOptionsInfo
    
    weak var delegate: CapturePreviewViewDelegate?
    var isRunning: Bool = true {
        didSet {
            if !isRunning {
                pendingFrame = nil
            }
        }
    }
    
    init(frame: CGRect, options: CaptureOptionsInfo) {
        self.options = options
        super.init(frame: frame)
        setupView()
        setupGesture()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupView() {
        addSubview(previewContentView)
        addSubview(focusView)
        setDisplayMode(.fillBounds, showsPhotoMask: true)
        // Keep the transition cover outside the sample-buffer view. The latter
        // is resized during a Duo front/rear switch, while the cover must stay
        // over the whole current viewport to prevent a black edge from flashing.
        addSubview(blurView)
        blurView.snp.makeConstraints { maker in
            maker.edges.equalToSuperview()
        }
        focusView.snp.makeConstraints { maker in
            maker.edges.equalToSuperview()
        }
    }
    
    private var displayMode: DisplayMode = .fillBounds
    private var bufferSize = CGSize(width: 9, height: 16)
    private var needsFlushBeforeNextFrame = false
    private var isHoldingIncomingFrames = false
    private var pendingFrame: CMSampleBuffer?
    private var onFirstFrameAvailable: (() -> Void)?
    private(set) var isFlipping = false

    func setDisplayMode(_ mode: DisplayMode, showsPhotoMask: Bool) {
        displayMode = mode
        clipsToBounds = mode.usesBufferAspectFill
        let transform = CGAffineTransform(rotationAngle: mode.rotation.angle)
        if showsPhotoMask {
            if previewMaskView.superview == nil {
                previewMaskView.isHidden = isFlipping
                previewMaskView.alpha = isFlipping ? 0 : 1
                insertSubview(previewMaskView, belowSubview: focusView)
            }
            previewMaskView.transform = transform
        } else {
            previewMaskView.removeFromSuperview()
        }
        previewContentView.transform = transform
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        previewContentView.center = CGPoint(x: bounds.midX, y: bounds.midY)
        let viewport = displayMode.rotation.swapsAxes
            ? CGSize(width: bounds.height, height: bounds.width)
            : bounds.size
        if previewMaskView.superview != nil {
            previewMaskView.center = previewContentView.center
            previewMaskView.bounds.size = viewport
        }
        guard displayMode.usesBufferAspectFill else {
            previewContentView.bounds.size = bounds.size
            return
        }
        // Preserve the full buffer's coordinate space for tap-to-focus.
        let scale = max(viewport.width / bufferSize.width, viewport.height / bufferSize.height)
        previewContentView.bounds.size = CGSize(width: bufferSize.width * scale, height: bufferSize.height * scale)
    }

    private func setupGesture() {
        let tap = UITapGestureRecognizer(target: self, action: #selector(onTapped(_:)))
        addGestureRecognizer(tap)
        let pan = UIPanGestureRecognizer(target: self, action: #selector(onPan(_:)))
        addGestureRecognizer(pan)
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(onPinch(_:)))
        addGestureRecognizer(pinch)
    }
}

// MARK: - Action
extension CapturePreviewView {
    
    @objc private func onTapped(_ sender: UITapGestureRecognizer) {
        guard sender.state == .ended else { return }
        let touchPoint = sender.location(in: self)
        guard touchPoint.x > 0, touchPoint.x < frame.width else { return }
        guard touchPoint.y > 0, touchPoint.y < frame.height else { return }
        let point = CGPoint(x: touchPoint.x/frame.width, y: touchPoint.y/frame.height)
        focusView.focusing(at: point)
        let cameraPoint = sender.location(in: previewContentView)
        let size = previewContentView.bounds.size
        guard size.width > 0, size.height > 0 else { return }
        delegate?.previewView(self, didFocusAt: CGPoint(x: cameraPoint.x / size.width, y: cameraPoint.y / size.height))
    }
    
    @objc private func onPan(_ sender: UIPanGestureRecognizer) {
        guard focusView.isFocusing else { return }
        let point = sender.translation(in: self)
        sender.setTranslation(.zero, in: self)
        switch focusView.orientation {
        case .portrait:
            let difference = point.y / bounds.height
            focusView.setLight(focusView.value + difference)
        case .portraitUpsideDown:
            let difference = -point.y / bounds.height
            focusView.setLight(focusView.value + difference)
        case .landscapeLeft:
            let difference = -point.x / bounds.width
            focusView.setLight(focusView.value + difference)
        case .landscapeRight:
            let difference = point.x / bounds.width
            focusView.setLight(focusView.value + difference)
        }
        delegate?.previewView(self, didUpdateExposure: focusView.value)
    }
    
    @objc private func onPinch(_ sender: UIPinchGestureRecognizer) {
        let scale = sender.scale
        sender.scale = 1.0
        delegate?.previewView(self, didPinchWith: scale)
    }
}

// MARK: - Preview Buffer
extension CapturePreviewView {
    
    func clear() {
        previewContentView.clear()
    }
    
    private func updateBufferSize(_ sampleBuffer: CMSampleBuffer) {
        guard let format = CMSampleBufferGetFormatDescription(sampleBuffer) else { return }
        let dimensions = CMVideoFormatDescriptionGetDimensions(format)
        let size = CGSize(width: Int(dimensions.width), height: Int(dimensions.height))
        guard size != bufferSize, size.width > 0, size.height > 0 else { return }
        bufferSize = size
        setNeedsLayout()
    }

    func draw(_ sampleBuffer: CMSampleBuffer) {
        Thread.runOnMain {
            guard self.isRunning else { return }
            if self.isHoldingIncomingFrames {
                // Keep displaying the old camera throughout the flip. Retain only the latest incoming frame.
                self.pendingFrame = sampleBuffer
                if let callback = self.onFirstFrameAvailable {
                    self.onFirstFrameAvailable = nil
                    callback()
                }
                return
            }
            self.updateBufferSize(sampleBuffer)
            if self.needsFlushBeforeNextFrame {
                self.needsFlushBeforeNextFrame = false
                self.previewContentView.clear()
            }
            self.previewContentView.draw(sampleBuffer: sampleBuffer)
        }
    }
}

// MARK: - Animation
extension CapturePreviewView {
    
    func setPhotoMaskVisible(_ visible: Bool) {
        UIView.animate(withDuration: 0.25, delay: 0, options: [.beginFromCurrentState, .curveEaseInOut]) {
            self.previewMaskView.alpha = visible ? 1 : 0
        }
    }

    func transitionFlip(
        isIn: Bool,
        changeCamera: @escaping (@escaping () -> Void) -> Void,
        applyLayout: @escaping () -> Void,
        completion: @escaping () -> Void
    ) {
        guard !isFlipping else { return }
        isFlipping = true

        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        var flipFinished = reduceMotion
        var frameReady = false
        var finished = false

        let finishIfReady: () -> Void = { [weak self] in
            guard let self = self, !finished, flipFinished, frameReady else { return }
            finished = true
            self.isHoldingIncomingFrames = false
            self.onFirstFrameAvailable = nil
            let frame = self.pendingFrame
            self.pendingFrame = nil
            let previousFrame = self.frame
            // Settle the display layer before enqueueing a different camera format.
            // Animating its bounds can leave the video surface anchored at the top left.
            UIView.performWithoutAnimation {
                if let frame = frame { self.updateBufferSize(frame) }
                applyLayout()
                self.layoutIfNeeded()
                if let frame = frame { self.draw(frame) }
            }
            let duration = reduceMotion ? 0.2 : 0.35
            if !reduceMotion, previousFrame != self.frame, !previousFrame.isEmpty, !self.bounds.isEmpty {
                self.animateViewport(from: previousFrame, duration: duration)
            }
            UIView.animate(withDuration: duration, delay: 0, options: .curveEaseOut, animations: {
                self.blurView.alpha = 0
            }, completion: { _ in
                self.clipsToBounds = self.displayMode.usesBufferAspectFill
                // A reinserted photo mask still has its previous local center.
                // Reveal it only once the viewport has settled at its new center.
                if self.previewMaskView.superview != nil, self.previewMaskView.isHidden {
                    self.previewMaskView.isHidden = false
                    self.setPhotoMaskVisible(true)
                }
                self.isFlipping = false
                completion()
            })
        }

        changeCamera { [weak self] in
            guard let self = self else { return }
            self.needsFlushBeforeNextFrame = true
            self.isHoldingIncomingFrames = true
            let markFrameReady = { [weak self] in
                guard self != nil, !frameReady else { return }
                frameReady = true
                finishIfReady()
            }
            self.onFirstFrameAvailable = markFrameReady
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: markFrameReady)
        }

        UIView.animate(withDuration: 0.1) { self.blurView.alpha = 1 }
        if !reduceMotion {
            // Rotate the viewport, not the sensor layer: its axes may already be rotated.
            // Push the layer behind z = 0 so the 3D flip never intersects sibling controls.
            let depth = max(bounds.width, bounds.height, 1)
            var perspective = CATransform3DIdentity
            perspective.m34 = -1 / depth
            let angle: CGFloat = isIn ? .pi / 2 : -.pi / 2
            let flip = CAKeyframeAnimation(keyPath: "transform")
            flip.values = [CGFloat.zero, angle, -angle, 0].map {
                NSValue(caTransform3D: CATransform3DRotate(perspective, $0, 0, 1, 0))
            }
            flip.keyTimes = [0, 0.5, 0.5, 1]
            flip.timingFunctions = [
                CAMediaTimingFunction(name: .easeIn),
                CAMediaTimingFunction(name: .linear),
                CAMediaTimingFunction(name: .easeOut)
            ]
            flip.duration = 0.35
            layer.zPosition = -depth
            CATransaction.begin()
            CATransaction.setCompletionBlock { [weak self] in
                guard let self = self else { return }
                self.layer.zPosition = 0
                flipFinished = true
                finishIfReady()
            }
            layer.add(flip, forKey: "cameraFlip")
            CATransaction.commit()
        }
    }
    
    private func animateViewport(from previous: CGRect, duration: TimeInterval) {
        clipsToBounds = true
        // Keep oldBounds centered on bounds.midX/midY so centered subviews don't need separate position animations.
        let oldBounds = CGRect(x: bounds.midX - previous.width / 2,
                               y: bounds.midY - previous.height / 2,
                               width: previous.width, height: previous.height)
        let scale = max(previous.width / bounds.width, previous.height / bounds.height)

        func animate(_ target: CALayer, _ key: String, from value: Any) {
            let animation = CABasicAnimation(keyPath: key)
            animation.fromValue = value
            animation.toValue = target.value(forKeyPath: key)
            animation.duration = duration
            animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
            target.add(animation, forKey: "viewport.\(key)")
        }

        // Only the clipping window changes shape. Keep the feed centered and
        // uniformly scaled, including when the sensor axes are rotated.
        animate(layer, "position", from: NSValue(cgPoint: CGPoint(x: previous.midX, y: previous.midY)))
        animate(layer, "bounds", from: NSValue(cgRect: oldBounds))
        let transform = CATransform3DScale(previewContentView.layer.transform, scale, scale, 1)
        animate(previewContentView.layer, "transform", from: NSValue(caTransform3D: transform))
        // Scale the entire effect hierarchy. Animating only its outer bounds
        // leaves the backdrop at the final size, exposing a moving seam.
        let cover = CATransform3DMakeScale(scale, scale, 1)
        animate(blurView.layer, "transform", from: NSValue(caTransform3D: cover))
    }

    func autoFocus(isForce: Bool = false) {
        let point = CGPoint(x: 0.5, y: 0.5)
        focusView.focusing(at: point, isAuto: true, isForce: isForce)
    }
    
    func rotate(to orientation: DeviceOrientation, animated: Bool) {
        focusView.rotate(to: orientation, animated: animated)
    }
}

// MARK: - DisplayMode
extension CapturePreviewView {

    enum DisplayRotation: Equatable {
        case degrees0
        case degrees90
        case degrees180
        case degrees270

        var angle: CGFloat {
            switch self {
            case .degrees0:
                return 0
            case .degrees90:
                return .pi / 2
            case .degrees180:
                return .pi
            case .degrees270:
                return -.pi / 2
            }
        }

        var swapsAxes: Bool {
            self == .degrees90 || self == .degrees270
        }
    }

    enum DisplayMode: Equatable {
        case fillBounds
        case aspectFill(rotation: DisplayRotation)

        var rotation: DisplayRotation {
            switch self {
            case .fillBounds:
                return .degrees0
            case .aspectFill(let rotation):
                return rotation
            }
        }

        var usesBufferAspectFill: Bool {
            if case .aspectFill = self { return true }
            return false
        }
    }
}
