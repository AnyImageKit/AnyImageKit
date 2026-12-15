//
//  ScaleAnimator.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2019/9/17.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit

enum AnimatedTransitionDirection {
    case presentation
    case dismissal
}

/// 缩放动画
class ScaleAnimator: NSObject, UIViewControllerAnimatedTransitioning {
    
    private let direction: AnimatedTransitionDirection
    private let fromView: (() -> UIView?)?
    private let toView: (() -> UIView?)?

    init(direction: AnimatedTransitionDirection, fromView: (() -> UIView?)?, toView: (() -> UIView?)?) {
        self.direction = direction
        self.fromView = fromView
        self.toView = toView
    }

    // MARK: - UIViewControllerAnimatedTransitioning
    
    func transitionDuration(using transitionContext: UIViewControllerContextTransitioning?) -> TimeInterval {
        return 0.25
    }
    
    func animateTransition(using transitionContext: UIViewControllerContextTransitioning) {
        let containerView = transitionContext.containerView
        let isPresenting = direction == .presentation
        let presentedView = transitionContext.view(forKey: isPresenting ? .to : .from)

        if isPresenting,
           let presentedView,
           let controller = transitionContext.viewController(forKey: .to) {
            // Lay out the preview in its final container before resolving the image frame.
            presentedView.frame = transitionContext.finalFrame(for: controller)
            containerView.addSubview(presentedView)
            presentedView.layoutIfNeeded()
        }

        guard let fromView = fromView?(),
              let toView = toView?(),
              !toView.bounds.isEmpty else {
            FadeAnimator(direction: direction).animateTransition(using: transitionContext)
            return
        }

        let startView = isPresenting ? fromView : toView
        let endView = isPresenting ? toView : fromView
        let startFrame = startView.convert(startView.bounds, to: containerView)
        let targetFrame = endView.convert(endView.bounds, to: containerView)
        let targetIsVisible = containerView.bounds.intersects(targetFrame)
        let scaleView = makeScaleView(from: toView)

        let previousAlpha = presentedView?.alpha ?? 1
        presentedView?.alpha = 0.01
        scaleView.frame = startFrame
        containerView.addSubview(scaleView)

        UIView.animate(withDuration: transitionDuration(using: transitionContext), animations: {
            scaleView.alpha = targetIsVisible ? 1 : 0
            scaleView.frame = targetIsVisible ? targetFrame : startFrame
        }) { _ in
            let completed = !transitionContext.transitionWasCancelled
            presentedView?.alpha = previousAlpha
            if isPresenting && !completed {
                presentedView?.removeFromSuperview()
            }
            scaleView.removeFromSuperview()
            transitionContext.completeTransition(completed)
        }
    }

    private func makeScaleView(from view: UIView) -> UIImageView {
        let image: UIImage?
        if let imageView = view as? UIImageView {
            image = imageView.image
        } else {
            let renderer = UIGraphicsImageRenderer(size: view.bounds.size)
            image = renderer.image { _ in
                view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
            }
        }

        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        return imageView
    }
}
