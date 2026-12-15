//
//  ScaleTransition.swift
//  AnyImageKit
//
//  Created by linhey on 9/16/25.
//

import UIKit

public class ScaleTransition: NSObject, UIViewControllerTransitioningDelegate {
    
    public private(set) weak var presentationController: ScalePresentationController?
    public let fromView: (() -> UIView?)?
    public let toView: (() -> UIView?)?
    public let backgroundColor: UIColor
    
    public init(backgroundColor: UIColor, from: (() -> UIView?)? = nil, to: (() -> UIView?)? = nil) {
        self.fromView = from
        self.toView = to
        self.backgroundColor = backgroundColor
        super.init()
    }
    
    /// 提供进场动画
    public func animationController(forPresented presented: UIViewController, presenting: UIViewController, source: UIViewController) -> UIViewControllerAnimatedTransitioning? {
        return ScaleAnimator(direction: .presentation, fromView: fromView, toView: toView)
    }
    
    /// 提供退场动画
    public func animationController(forDismissed dismissed: UIViewController) -> UIViewControllerAnimatedTransitioning? {
        return ScaleAnimator(direction: .dismissal, fromView: fromView, toView: toView)
    }
    
    /// 提供转场协调器
    public func presentationController(forPresented presented: UIViewController, presenting: UIViewController?, source: UIViewController) -> UIPresentationController? {
        let controller = ScalePresentationController(presentedViewController: presented, presenting: presenting)
        controller.maskView.backgroundColor = backgroundColor
        presentationController = controller
        return controller
    }
}
