//
//  PhotoEditorContentView+InputText.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2019/12/10.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit

// MARK: - Internal
extension PhotoEditorContentView {
    
    @discardableResult
    func addText(data: TextData, add: Bool = true) -> TextImageView {
        prepareText(data)
        let textView = TextImageView(data: data)
        textView.transform = textView.calculateTransform()
        if add {
            imageView.insertSubview(textView, belowSubview: cropLayerLeave)
            textImageViews.append(textView)
            addTextGestureRecognizer(textView)
        }
        return textView
    }

    func prepareText(_ data: TextData) {
        if data.frame.isEmpty {
            calculateTextFrame(data: data)
            if cropContext.rotateState != .portrait {
                data.rotation = cropContext.rotateState.toPortraitAngle
            }
        }
    }
    
    /// 裁剪结束时更新UI
    func updateTextFrameWhenCropEnd() {
        guard cropContext.lastImageViewBounds.width > 0 else { return }
        let scale = imageView.bounds.width / cropContext.lastImageViewBounds.width
        resetTextView(with: scale)
        restoreHiddenTextView()
    }
    
    /// 更新UI
    func resetTextView(with scale: CGFloat) {
        defer { textLayoutChanged?() }
        var newTextImageViews: [TextImageView] = []
        for textView in textImageViews {
            let originPoint = textView.data.point
            let originScale = textView.data.scale
            let originRotation = textView.data.rotation
            textView.data.point = .zero
            textView.data.scale = 1.0
            textView.data.rotation = 0.0
            textView.transform = textView.calculateTransform()
            
            var frame = textView.frame
            frame.origin.x *= scale
            frame.origin.y *= scale
            frame.size.width *= scale
            frame.size.height *= scale
            textView.data.frame = frame
            
            let newTextView = addText(data: textView.data, add: false)
            newTextView.isHidden = textView.isHidden
            newTextView.data.point = CGPoint(x: originPoint.x * scale, y: originPoint.y * scale)
            newTextView.data.scale = originScale
            newTextView.data.rotation = originRotation
            newTextView.transform = textView.calculateTransform()
            newTextImageViews.append(newTextView)
        }
        
        textImageViews.forEach { $0.removeFromSuperview() }
        textImageViews.removeAll()
        newTextImageViews.forEach {
            imageView.insertSubview($0, belowSubview: cropLayerLeave)
            self.textImageViews.append($0)
            self.addTextGestureRecognizer($0)
        }
    }
    
    func calculateFinalFrame(with scale: CGFloat) {
        for textView in textImageViews {
            let data = textView.data
            // TextMask applies rotation around this center when rendering.
            let size = data.frame.size.multipliedBy(data.scale * scale)
            data.finalFrame = CGRect(x: (data.frame.midX + data.point.x) * scale - size.width / 2,
                                     y: (data.frame.midY + data.point.y) * scale - size.height / 2,
                                     width: size.width, height: size.height)
        }
    }
    
    /// 删除所有TextView
    func removeAllTextView() {
        textImageViews.forEach { $0.removeFromSuperview() }
        textImageViews.removeAll()
    }
    
    /// 显示所有TextView
    func restoreHiddenTextView() {
        textImageViews.forEach{ $0.isHidden = false }
    }
    
    /// 隐藏所有TextView
    func hiddenAllTextView() {
        textImageViews.forEach{ $0.isHidden = true }
    }
    
    /// 取消激活所有TextView
    func deactivateAllTextView() {
        textImageViews.forEach{ $0.setActive(false) }
    }
    
    func updateTextView(with edit: PhotoEditingStack.Edit) {
        guard textImageViews.count != edit.textData.count ||
                zip(textImageViews, edit.textData).contains(where: { $0.data !== $1 }) else { return }
        removeAllTextView()
        edit.textData.forEach { addText(data: $0) }
    }
}

// MARK: - Private
extension PhotoEditorContentView {
    
    /// 计算视图位置
    private func calculateTextFrame(data: TextData) {
        let image = data.image
        let scale = scrollView.zoomScale
        let inset: CGFloat = 0
        let size = CGSize(width: (image.size.width + inset * 2) / scale, height: (image.size.height + inset * 2) / scale)
        
        var x: CGFloat
        var y: CGFloat
        if !cropContext.didCropOrRotate {
            if scrollView.zoomScale == scrollView.minimumZoomScale {
                x = (imageView.bounds.width - size.width) / 2
                y = (imageView.bounds.height - size.height) / 2
            } else {
                let width = bounds.width * imageView.bounds.width / imageView.frame.width
                x = abs(scrollView.contentOffset.x) / scale
                x = x + (width - size.width) / 2
                
                var height = bounds.height * imageView.bounds.height / imageView.frame.height
                let screenHeight = bounds.height / scale
                height = height > screenHeight ? screenHeight : height
                y = scrollView.contentOffset.y / scale
                y = y + (height - size.height) / 2
            }
        } else {
            let crop = cropContext.lastCropData.resolvedSourceRect
            x = crop.midX * imageView.bounds.width - size.width / 2
            y = crop.midY * imageView.bounds.height - size.height / 2
        }
        data.frame = CGRect(origin: CGPoint(x: x, y: y), size: size)
    }
    
    /// 添加手势
    private func addTextGestureRecognizer(_ textView: TextImageView) {
        let tap = UITapGestureRecognizer(target: self, action: #selector(onTextSingleTap(_:)))
        let pan = UIPanGestureRecognizer(target: self, action: #selector(onTextPan(_:)))
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(onTextPinch(_:)))
        let rotation = UIRotationGestureRecognizer(target: self, action: #selector(onTextRotation(_:)))
        tap.require(toFail: pan)
        tap.delegate = self
        pan.delegate = self
        pinch.delegate = self
        rotation.delegate = self
        textView.addGestureRecognizer(tap)
        textView.addGestureRecognizer(pan)
        textView.addGestureRecognizer(pinch)
        textView.addGestureRecognizer(rotation)
    }
    
    /// 允许开始响应手势
    private func shouldBeginGesture(in textView: TextImageView) -> Bool {
        return textImageViews.allSatisfy { $0 === textView || $0.isGestureEnded }
    }

    private func movingView(for gesture: UIGestureRecognizer) -> TextImageView? {
        guard let view = gesture.view as? TextImageView, shouldBeginGesture(in: view) else { return nil }
        if gesture.state == .began {
            if view.activeTransforms.isEmpty {
                context.action(.textWillBeginMove(view.data))
                activeTextViewIfPossible(view)
                bringTextViewToFront(view)
            }
            view.activeTransforms.insert(ObjectIdentifier(gesture))
        }
        return view.activeTransforms.contains(ObjectIdentifier(gesture)) ? view : nil
    }

    /// 激活视图
    @discardableResult
    private func activeTextViewIfPossible(_ textView: TextImageView) -> Bool {
        if !shouldBeginGesture(in: textView) { return false }
        for view in textImageViews {
            view.setActive(view == textView)
        }
        return true
    }
    
    private func bringTextViewToFront(_ textView: TextImageView) {
        imageView.insertSubview(textView, belowSubview: cropLayerLeave)
        if let idx = textImageViews.firstIndex(of: textView) {
            textImageViews.remove(at: idx)
            textImageViews.append(textView)
        }
    }
}

// MARK: - Target
extension PhotoEditorContentView {
    
    /// 单击手势
    @objc private func onTextSingleTap(_ tap: UITapGestureRecognizer) {
        guard let textView = tap.view as? TextImageView else { return }
        if !shouldBeginGesture(in: textView) { return }
        if !textView.isActive {
            activeTextViewIfPossible(textView)
        } else {
            // 隐藏当前TextView，进入编辑页面
            textView.isHidden = true
            context.action(.textWillBeginEdit(textView.data))
        }
    }
    
    /// 拖拽手势
    @objc private func onTextPan(_ pan: UIPanGestureRecognizer) {
        guard let textView = movingView(for: pan) else { return }
        
        if pan.state == .cancelled || pan.state == .failed {
            hideTrashView()
            finishGesture(pan, view: textView)
            return
        }
        if pan.state == .began {
            textView.data.pointBeforePan = textView.data.point
        }
        
        let scale = scrollView.zoomScale
        let point = textView.data.point
        let newPoint = pan.translation(in: self)
        switch cropContext.rotateState {
        case .portrait:
            textView.data.point = CGPoint(x: point.x + newPoint.x / scale, y: point.y + newPoint.y / scale)
        case .upsideDown:
            textView.data.point = CGPoint(x: point.x - newPoint.x / scale, y: point.y - newPoint.y / scale)
        case .landscapeLeft:
            textView.data.point = CGPoint(x: point.x - newPoint.y / scale, y: point.y + newPoint.x / scale)
        case .landscapeRight:
            textView.data.point = CGPoint(x: point.x + newPoint.y / scale, y: point.y - newPoint.x / scale)
        }
        textView.transform = textView.calculateTransform()
        pan.setTranslation(.zero, in: self)
        
        switch pan.state {
        case .began:
            showTrashView()
        case .changed:
            check(targetView: textView, inTrashView: pan.location(in: self))
        default:
            var delete = false
            if textTrashView.state == .remove && textTrashView.frame.contains(pan.location(in: self)) { // 判断在删除区域
                delete = true
            } else if !cropLayerLeave.displayRect.contains(pan.location(in: cropLayerLeave)) { // 判断超出图片区域
                UIView.animate(withDuration: 0.25) {
                    textView.data.point = textView.data.pointBeforePan
                    textView.transform = textView.calculateTransform()
                } completion: { (_) in
                    self.imageView.bringSubviewToFront(self.cropLayerLeave)
                }
            } else {
                imageView.bringSubviewToFront(cropLayerLeave)
            }
            hideTrashView()
            finishGesture(pan, view: textView, delete: delete)
        }
    }
    
    /// 捏合手势
    @objc private func onTextPinch(_ pinch: UIPinchGestureRecognizer) {
        guard let textView = movingView(for: pinch) else { return }
        
        let scale = textView.data.scale + (pinch.scale - 1.0)
        if scale < textView.data.scale || textView.frame.width < imageView.bounds.width*2.0 {
            textView.data.scale = scale
            textView.transform = textView.calculateTransform()
        }
        pinch.scale = 1.0
        finishGesture(pinch, view: textView)
    }
    
    /// 旋转手势
    @objc private func onTextRotation(_ rotation: UIRotationGestureRecognizer) {
        guard let textView = movingView(for: rotation) else { return }
        
        textView.data.rotation += rotation.rotation
        textView.transform = textView.calculateTransform()
        rotation.rotation = 0.0
        finishGesture(rotation, view: textView)
    }

    private func finishGesture(_ gesture: UIGestureRecognizer, view: TextImageView, delete: Bool = false) {
        guard gesture.state == .ended || gesture.state == .cancelled || gesture.state == .failed else { return }
        view.activeTransforms.remove(ObjectIdentifier(gesture))
        // Pan, pinch and rotation form one edit. Any cancellation rolls all of it back.
        if gesture.state != .ended { view.transformCancelled = true }
        if delete { view.pendingDeletion = true }
        guard view.isGestureEnded else { return }
        if view.transformCancelled {
            context.action(.textCancelMove)
        } else {
            context.action(.textDidFinishMove(data: view.data, delete: view.pendingDeletion))
        }
        view.transformCancelled = false
        view.pendingDeletion = false
    }
}

// MARK: - UIGestureRecognizerDelegate
extension PhotoEditorContentView: UIGestureRecognizerDelegate {
    
    /// 允许多个手势同时响应
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let view = gestureRecognizer.view as? TextImageView,
            let otherView = otherGestureRecognizer.view as? TextImageView
            else { return false }
        guard view == otherView, view.isActive else { return false }
        return true
    }
}

// MARK: - Trash view
extension PhotoEditorContentView {
    
    private func showTrashView() {
        textTrashView.snp.remakeConstraints { maker in
            if #available(iOS 11.0, *) {
                maker.top.equalTo(self.safeAreaLayoutGuide.snp.bottom).offset(50)
            } else {
                maker.top.equalTo(self.snp.bottom)
            }
            maker.centerX.equalToSuperview()
            maker.width.greaterThanOrEqualTo(160)
            maker.height.equalTo(80)
        }
        self.layoutIfNeeded()
        
        UIView.animate(withDuration: 0.25) {
            self.textTrashView.alpha = 1
            self.textTrashView.snp.updateConstraints { update in
                if #available(iOS 11.0, *) {
                    update.top.equalTo(self.safeAreaLayoutGuide.snp.bottom).offset(-80-30)
                } else {
                    update.top.equalTo(self.snp.bottom).offset(-80-30)
                }
            }
            self.layoutIfNeeded()
        }
    }
    
    private func hideTrashView() {
        UIView.animate(withDuration: 0.25) {
            self.textTrashView.alpha = 0
        } completion: { _ in
            self.textTrashView.state = .idle
        }
    }
    
    private func check(targetView: UIView, inTrashView point: CGPoint) {
        guard textTrashView.alpha == 1 else { return }
        if textTrashView.frame.contains(point) { // move in
            textTrashView.state = .remove
            UIView.animate(withDuration: 0.25) {
                targetView.alpha = 0.25
            }
        } else if textTrashView.state == .remove { // move out
            hideTrashView()
            UIView.animate(withDuration: 0.25) {
                targetView.alpha = 1.0
            }
        }
    }
}
