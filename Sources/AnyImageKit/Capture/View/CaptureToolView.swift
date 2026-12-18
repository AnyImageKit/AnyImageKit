//
//  CaptureToolView.swift
//  AnyImageKit
//
//  Created by 刘栋 on 2019/12/12.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit

final class CaptureToolView: UIView {
    
    private(set) lazy var captureButton: CaptureButton = {
        let view = CaptureButton(frame: .zero, options: options)
        view.limitInterval = options.videoMaximumDuration
        view.isAccessibilityElement = true
        view.accessibilityTraits = .button
        view.accessibilityLabel = options.theme[string: options.mediaOptions.localizedTipsKey]
        return view
    }()
    
    private(set) lazy var cancelButton: UIButton = {
        let view = UIButton(frame: .zero)
        let title = options.theme[string: .cancel]
        view.setTitle(title, for: .normal)
        view.titleLabel?.font = UIFont.systemFont(ofSize: 18, weight: .regular)
        view.contentEdgeInsets = UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        return view
    }()
    
    private(set) lazy var switchButton: UIButton = {
        let view = UIButton(frame: .zero)
        let image = options.theme[icon: .cameraSwitch]
        view.setImage(image, for: .normal)
        return view
    }()
    
    private let options: CaptureOptionsInfo
    private var isVerticalLayout: Bool?
    
    init(frame: CGRect, options: CaptureOptionsInfo) {
        self.options = options
        super.init(frame: frame)
        setupView()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupView() {
        addSubview(captureButton)
        addSubview(cancelButton)
        addSubview(switchButton)
        updateLayout(isVertical: false)
        options.theme.buttonConfiguration[.cancel]?.configuration(cancelButton)
        options.theme.buttonConfiguration[.switchCamera]?.configuration(switchButton)
    }

    /// Updates the control arrangement used by wide (including iPhone Duo)
    /// windows. The controls remain the same instances so targets and state
    /// survive a window resize or rotation.
    func updateLayout(isVertical: Bool) {
        guard isVerticalLayout != isVertical else { return }
        isVerticalLayout = isVertical

        captureButton.snp.remakeConstraints { maker in
            maker.center.equalToSuperview()
            maker.width.equalTo(captureButton.snp.height)
            if isVertical {
                maker.left.right.equalToSuperview()
            } else {
                maker.top.bottom.equalToSuperview()
            }
        }
        cancelButton.snp.remakeConstraints { maker in
            if isVertical {
                maker.top.equalToSuperview().offset(16)
                maker.centerX.equalToSuperview()
            } else {
                maker.left.equalToSuperview().offset(16)
                maker.centerY.equalToSuperview()
            }
        }
        switchButton.snp.remakeConstraints { maker in
            maker.size.equalTo(CGSize(width: 48, height: 48))
            if isVertical {
                maker.bottom.equalToSuperview().offset(-16)
                maker.centerX.equalToSuperview()
            } else {
                maker.right.equalToSuperview().offset(-16)
                maker.centerY.equalToSuperview()
            }
        }
    }
}

// MARK: - Animation
extension CaptureToolView {
    
    func rotate(to orientation: DeviceOrientation, animated: Bool) {
        let duration = animated ? 0.25 : 0
        let timingParameters = UICubicTimingParameters(animationCurve: .easeInOut)
        let animator = UIViewPropertyAnimator(duration: duration, timingParameters: timingParameters)
        animator.addAnimations {
            self.cancelButton.transform = orientation.transformMirrored
            self.switchButton.transform = orientation.transformMirrored
        }
        animator.startAnimation()
    }
    
    func showButtons(animated: Bool) {
        let duration = animated ? 0.25 : 0
        let timingParameters = UICubicTimingParameters(animationCurve: .easeInOut)
        let animator = UIViewPropertyAnimator(duration: duration, timingParameters: timingParameters)
        animator.addAnimations {
            self.cancelButton.alpha = 1.0
            self.switchButton.alpha = 1.0
        }
        animator.addCompletion { _ in
            self.cancelButton.isEnabled = true
            self.switchButton.isEnabled = true
        }
        animator.startAnimation()
    }
    
    func hideButtons(animated: Bool) {
        let duration = animated ? 0.25 : 0
        let timingParameters = UICubicTimingParameters(animationCurve: .easeInOut)
        let animator = UIViewPropertyAnimator(duration: duration, timingParameters: timingParameters)
        animator.addAnimations {
            self.cancelButton.alpha = 0.0
            self.switchButton.alpha = 0.0
        }
        animator.addCompletion { _ in
            self.cancelButton.isEnabled = false
            self.switchButton.isEnabled = false
        }
        animator.startAnimation()
    }
}
