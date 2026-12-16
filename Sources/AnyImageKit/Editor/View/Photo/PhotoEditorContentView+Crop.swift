//
//  PhotoEditorContentView+Crop.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2019/10/29.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit

// MARK: - Public function
extension PhotoEditorContentView {

    /// 设置裁剪尺寸
    func setCrop(_ option: EditorCropOption) {
        cropOption = option
        let rect = getCropRect(by: option)
        if rect != .zero {
            UIView.animate(withDuration: 0.5) {
                self.layoutStartCrop(animated: false, setCrop: false)
                self.setCropRect(rect, animated: true)
                self.updateScrollViewAndCropRect(nil)
            }
        }
    }
    
    /// 开始裁剪
    func cropStart(with option: EditorCropOption? = nil) {
        isCrop = true
        lastImageViewBounds = imageView.bounds
        let restoring = cropOrRotate
        if cropOrRotate {
            cropLayerEnter.frame = cropLayerLeave.frame
            cropLayerEnter.path = cropLayerLeave.path
            imageView.addSubview(cropLayerEnter)
            cropLayerEnter.layoutIfNeeded()
            cropLayerLeave.removeFromSuperview()
        }
        UIView.animate(withDuration: 0.25, animations: {
            if !restoring {
                self.layoutStartCrop()
            } else {
                self.layoutStartCropped(with: option)
            }
            self.updateSubviewFrame()
        }, completion: { _ in
            self.gridView.bgLayer.opacity = 1.0
            self.cropLayerEnter.removeFromSuperview()
            self.cropLayerLeave.removeFromSuperview()
            self.setCropHidden(false, animated: true)
            if !restoring, let cropOption = option {
                self.setCrop(cropOption)
            }
        })
    }
    
    /// 取消裁剪
    func cropCancel(completion: ((Bool) -> Void)? = nil) {
        exitCrop(restoring: lastCropData, completion: completion)
    }

    /// 裁剪完成
    func cropDone(completion: ((Bool) -> Void)? = nil) {
        let data = currentCropData()
        context.action(.cropFinish(data))
        exitCrop(restoring: data, completion: completion)
    }

    private func exitCrop(restoring data: CropData, completion: ((Bool) -> Void)?) {
        // The preview can change the image transform. Capture the opening in
        // the current image coordinates before rebuilding the viewport.
        let opening = imageView.convert(cropRect, from: self)
        isCrop = false
        setCropHidden(true, animated: false)
        UIView.animate(withDuration: 0.25, animations: {
            self.restoreCrop(data, from: opening)
        }, completion: completion)
    }

    /// 重置裁剪
    func cropReset() {
        UIView.animate(withDuration: 0.5, animations: {
            self.layoutStartCrop(animated: true)
            self.updateSubviewFrame()
        })
    }
    
    /// 旋转
    func rotate() {
        setMirrorCropRect(cropRect)
        rotateState = RotateState.nextState(of: rotateState, direction: options.rotationDirection)
        if case let .custom(w, h) = cropOption {
            cropOption = .custom(w: h, h: w)
        }
        layoutRotation()
    }
}

// MARK: - Target
extension PhotoEditorContentView {
    
    /// 白色裁剪框4个角的pan手势
    @objc func panCropCorner(_ gr: UIPanGestureRecognizer) {
        guard let cornerView = gr.view as? CropCornerView else { return }
        let position = cornerView.position
        let point = gr.translation(in: self)
        gr.setTranslation(.zero, in: self)
        
        if gr.state == .began {
            cropStartPanRect = cropRect
        }
        
        if cropOption == .free {
            updateCropRect(point, position)
        } else {
            updateCropRectWithCropOption(point, position)
        }
        
        if gr.state == .ended {
            updateScrollViewAndCropRect(position)
        }
    }
}

// MARK: - Private function
extension PhotoEditorContentView {
    
    /// 设置裁剪相关控件
    internal func setupCropView() {
        addSubview(gridView)
        addSubview(topLeftCorner)
        addSubview(topRightCorner)
        addSubview(bottomLeftCorner)
        addSubview(bottomRightCorner)
    }
    
    /// 布局开始裁剪 - 未裁剪过
    private func layoutStartCrop(animated: Bool = false, setCrop: Bool = true) {
        scrollView.center = CGPoint(x: cropScrollViewFrame.midX, y: cropScrollViewFrame.midY)
        scrollView.bounds.size = cropMaxSize.reversed(!rotateState.isPortrait)
        scrollView.minimumZoomScale = 1.0
        scrollView.maximumZoomScale = maximumZoomScale
        scrollView.zoomScale = 1.0
        
        let cropFrame = self.cropFrame
        
        var imageFrame = CGRect(origin: .zero, size: cropSize.reversed(!rotateState.isPortrait))
        if self.rotateState.isPortrait {
            imageFrame.origin.x = cropFrame.origin.x - scrollView.frame.origin.x
            imageFrame.origin.y = cropFrame.origin.y - scrollView.frame.origin.y
        } else {
            imageFrame.origin.x = (scrollView.bounds.width - cropFrame.height) / 2
            imageFrame.origin.y = (scrollView.bounds.height - cropFrame.width) / 2
        }
        imageView.frame = imageFrame

        scrollView.contentSize = imageView.bounds.size
        
        if setCrop {
            setCropRect(cropFrame, animated: animated)
        }
        
        setupContentInset()
        scrollView.contentOffset = .zero
    }
    
    /// 布局开始裁剪 - 已裁剪过
    private func layoutStartCropped(with option: EditorCropOption?) {
        var draft = lastCropData
        var crop = draft.resolvedSourceRect
        // Fit the required aspect inside the saved region without changing the cancel target.
        if let option = option, case .custom = option {
            cropOption = option
            let aspect = rotateState.isPortrait ? option.ratioOfWidth : option.ratioOfHeight
            let unitAspect = aspect * image.size.height / image.size.width
            let width = min(crop.width, crop.height * unitAspect)
            let height = min(crop.height, crop.width / unitAspect)
            crop = CGRect(x: crop.midX - width / 2, y: crop.midY - height / 2, width: width, height: height)
            draft.sourceRect = crop
            draft.didCrop = width < 1 || height < 1
        }
        layoutCropViewport(draft)

        let imageBounds = imageView.bounds
        let cropInImage = CGRect(x: imageBounds.minX + crop.minX * imageBounds.width,
                                 y: imageBounds.minY + crop.minY * imageBounds.height,
                                 width: crop.width * imageBounds.width,
                                 height: crop.height * imageBounds.height)
        let cropInMask = cropInImage.offsetBy(dx: -cropLayerEnter.frame.minX,
                                              dy: -cropLayerEnter.frame.minY)
        let newCropPath = UIBezierPath(rect: cropLayerEnter.bounds)
        newCropPath.append(UIBezierPath(rect: cropInMask))
        let cropAnimation = CABasicAnimation.create(duration: 0.25, fromValue: cropLayerEnter.path, toValue: newCropPath.cgPath)
        cropLayerEnter.cropLayer.add(cropAnimation, forKey: "path")
        cropLayerEnter.path = newCropPath.cgPath
    }
    
    func currentCropData() -> CropData {
        var data = lastCropData
        data.rotateState = rotateState
        data.cropOptionIdx = options.cropOptions.firstIndex(of: cropOption) ?? 0
        data.cropRatio = cropOption == .free ? 0 : cropOption.ratioOfWidth
        data.rect = cropRect
        // A dragged corner moves before the scroll view adjusts its offset.
        let opening = imageView.convert(cropRect, from: self)
        data.contentOffset = opening.origin.multipliedBy(scrollView.zoomScale)
        data.imageViewFrame = imageView.frame
        let size = cropRect.size.reversed(!rotateState.isPortrait)
        let width = imageView.frame.width
        let height = imageView.frame.height
        guard size.width > 0, size.height > 0, width > 0, height > 0 else { return data }

        data.didCrop = width - size.width > 0.1 || height - size.height > 0.1
        data.sourceRect = data.sourceRectFromViewport
        return data
    }

    func restoreCrop(_ data: CropData, from opening: CGRect? = nil) {
        let wasCropping = isCrop
        isCrop = true // Suppress zoom delegate adjustments while rebuilding the viewport.
        lastCropData = data
        cropOption = data.resolvedOption(in: options.cropOptions)
        if data.didCropOrRotate {
            layoutEndCrop(from: opening)
        } else {
            didCrop = false
            rotateState = .portrait
            scrollView.transform = .identity
            cropLayerLeave.removeFromSuperview()
            layout()
            cropRealRect = imageView.frame
            setupUncroppedMask()
        }
        isCrop = wasCropping
        updateSubviewFrame()
    }

    // The scroll view uses source-image axes even when the crop box rotates
    // with the image. Only the box and viewport sizes need their axes swapped.
    func layoutCropViewport(_ data: CropData) {
        scrollView.bouncesZoom = true
        let unitRect = data.resolvedSourceRect
        let available = cropScrollViewFrame
        let isQuarterTurn = !data.rotateState.isPortrait
        let sourceSize = CGSize(width: image.size.width * unitRect.width, height: image.size.height * unitRect.height)
        let displayedSize = sourceSize.reversed(isQuarterTurn)
        let factor = min(available.width / displayedSize.width, available.height / displayedSize.height)
        let boxSize = displayedSize.multipliedBy(factor)
        let box = CGRect(x: available.midX - boxSize.width / 2, y: available.midY - boxSize.height / 2,
                         width: boxSize.width, height: boxSize.height)
        let viewportSize = available.size.reversed(isQuarterTurn)
        let holeSize = box.size.reversed(isQuarterTurn)
        let imageSize = image.size.multipliedBy(factor)
        let zoom = imageSize.width / max(1, baseImageBounds.width)
        let offset = CGPoint(x: unitRect.minX * imageSize.width, y: unitRect.minY * imageSize.height)

        rotateState = data.rotateState
        didCrop = data.didCrop
        scrollView.transform = CGAffineTransform(rotationAngle: rotateState.angle)
        scrollView.center = CGPoint(x: available.midX, y: available.midY)
        scrollView.bounds.size = viewportSize
        scrollView.maximumZoomScale = max(zoom, maximumZoomScale)
        scrollView.minimumZoomScale = zoom * max(holeSize.width / imageSize.width,
                                                 holeSize.height / imageSize.height)
        scrollView.zoomScale = zoom
        imageView.frame = CGRect(x: (viewportSize.width - holeSize.width) / 2,
                                 y: (viewportSize.height - holeSize.height) / 2,
                                 width: imageSize.width, height: imageSize.height)
        scrollView.contentSize = imageSize
        setCropRect(box)
        cropStartPanRect = box
        setupContentInset()
        scrollView.contentOffset = offset
    }

    /// 布局裁剪结束
    private func layoutEndCrop(from opening: CGRect?) {
        layoutCropViewport(lastCropData)
        let scale = scrollView.zoomScale
        let isPortrait = rotateState.isPortrait
        let boundsSize = bounds.size.reversed(!isPortrait)
        let reversedCropRect = cropRect.size.reversed(!isPortrait)
        let imageFrameSize = imageView.frame.size
        let previewWidth = bounds.width > bounds.height
            ? min(bounds.width, bounds.height * cropRect.width / cropRect.height)
            : bounds.width
        let contentSize = CGSize(width: previewWidth, height: previewWidth * cropRect.height / cropRect.width).reversed(!isPortrait)
        let imageSize = CGSize(width: contentSize.width * imageFrameSize.width / reversedCropRect.width,
                               height: contentSize.height * imageFrameSize.height / reversedCropRect.height)

        let contentOffset = scrollView.contentOffset
        let offsetX = contentOffset.x * imageSize.width / imageFrameSize.width
        let offsetY = contentOffset.y * imageSize.height / imageFrameSize.height
        let x = (boundsSize.width - contentSize.width) > 0 ? (boundsSize.width - contentSize.width) * 0.5 : 0
        let y = (boundsSize.height - contentSize.height) > 0 ? (boundsSize.height - contentSize.height) * 0.5 : 0
        
        // Set
        scrollView.minimumZoomScale = cropOrRotate ? scale : 1.0
        scrollView.bouncesZoom = !cropOrRotate
        cropRealRect = CGRect(origin: CGPoint(x: x, y: y), size: contentSize)
        cropContext.contentSize = contentSize
        scrollView.center = CGPoint(x: bounds.midX, y: bounds.midY)
        scrollView.bounds.size = boundsSize
        scrollView.contentInset = .zero

        imageView.frame.origin = CGPoint(x: x - offsetX, y: y - offsetY)
        imageView.frame.size = imageSize
        scrollView.contentSize = contentSize
        scrollView.contentOffset = .zero
        cropContext.imageViewFrame = imageView.frame
        cropContext.croppedSize = CGSize(width: cropRealRect.minX - imageView.frame.minX,
                                         height: cropRealRect.minY - imageView.frame.minY)

        // CropLayer
        guard cropOrRotate else { return }
        let padding = preparePreviewMask()
        let newRectPathRect = CGRect(origin: CGPoint(x: (cropRealRect.minX - imageView.frame.minX) / scale + padding,
                                                     y: (cropRealRect.minY - imageView.frame.minY) / scale + padding),
                                     size: CGSize(width: cropRealRect.width / scale,
                                                  height: cropRealRect.height / scale))
        let newCropPath = UIBezierPath(rect: cropLayerLeave.bounds)
        let newRectPath = UIBezierPath(rect: newRectPathRect)
        newCropPath.append(newRectPath)
        if let opening = opening {
            let startPath = UIBezierPath(rect: cropLayerLeave.bounds)
            startPath.append(UIBezierPath(rect: opening.offsetBy(dx: padding, dy: padding)))
            let cropAnimation = CABasicAnimation.create(duration: 0.25, fromValue: startPath.cgPath, toValue: newCropPath.cgPath)
            cropLayerLeave.cropLayer.add(cropAnimation, forKey: "path")
        }
        cropLayerLeave.displayRect = newRectPathRect
        cropLayerLeave.path = newCropPath.cgPath
    }
    
    /// 旋转
    private func layoutRotation() {
        setCropHidden(true, animated: false, inRotation: true)
        mirrorCropView.isHidden = false

        let scrollViewCenter = self.scrollView.center
        let contentOffset = self.scrollView.contentOffset
        let imageViewFrame = self.imageView.frame
        
        let newCropRect: CGRect = {
            let r = cropRect
            var rect: CGRect = .zero
            let scaleX = cropMaxSize.width / r.size.height
            let scaleY = cropMaxSize.height / r.size.width
            let scale = min(scaleX, scaleY)
            rect.size.width = r.size.height * scale
            rect.size.height = r.size.width * scale
            rect.origin.x = scrollViewCenter.x - rect.size.width / 2.0
            rect.origin.y = scrollViewCenter.y - rect.size.height / 2.0
            return rect
        }()
        
        UIView.animate(withDuration: 0.25) {
            self.scrollView.transform = CGAffineTransform(rotationAngle: self.rotateState.angle)
            self.scrollView.bounds = CGRect(origin: .zero, size: self.scrollView.bounds.size.reversed())
            
            // Image frame
            var newImageFrame: CGRect = .zero
            newImageFrame.size.width = imageViewFrame.width / self.cropRect.width * newCropRect.height
            newImageFrame.size.height = imageViewFrame.height / self.cropRect.height * newCropRect.width
            if self.rotateState.isPortrait {
                newImageFrame.origin.x = newCropRect.origin.x - self.scrollView.frame.origin.x
                newImageFrame.origin.y = newCropRect.origin.y - self.scrollView.frame.origin.y
            } else {
                newImageFrame.origin.x = (self.scrollView.bounds.width - newCropRect.height) / 2
                newImageFrame.origin.y = (self.scrollView.bounds.height - newCropRect.width) / 2
            }
            
            // Zoom Scale
            let newZoomScale = newImageFrame.width / newCropRect.width
            if newZoomScale > self.scrollView.maximumZoomScale {
                self.scrollView.maximumZoomScale = newZoomScale
            }
            if newZoomScale < self.scrollView.minimumZoomScale {
                self.scrollView.minimumZoomScale = newZoomScale
            }
            self.scrollView.zoomScale = newZoomScale
            
            // Content Offset
            var newContentOffset: CGPoint = .zero
            newContentOffset.x = contentOffset.x / imageViewFrame.width * newImageFrame.width
            newContentOffset.y = contentOffset.y / imageViewFrame.height * newImageFrame.height

            // Set
            self.imageView.frame = newImageFrame
            self.scrollView.center = scrollViewCenter
            self.scrollView.contentSize = newImageFrame.size
            self.scrollView.contentOffset = newContentOffset
            self.scrollView.minimumZoomScale = self.getMinimumZoomScale(with: newCropRect.size, imageSize: newImageFrame.size)
            self.scrollView.maximumZoomScale = self.maximumZoomScale
            self.setMirrorCropRect(newCropRect, animated: true)
            self.setCropRect(newCropRect)
        } completion: { _ in
            guard self.isCrop else { return }
            self.setCropHidden(false, animated: true, inRotation: true)
            self.mirrorCropView.isHidden = true
            self.setupContentInset()
        }
    }
    
    /// 设置无裁剪状态时的遮罩
    internal func setupCropLayer() {
        guard !cropOrRotate && !cropContext.isCrop && cropLayerLeave.superview == nil else { return }
        setupUncroppedMask()
    }

    private func preparePreviewMask() -> CGFloat {
        // Keep a symmetric margin in image coordinates through rotation and zoom.
        let diagonal = hypot(bounds.width, bounds.height)
        let padding = ceil(2 * diagonal / min(1, scrollView.zoomScale))
        UIView.performWithoutAnimation {
            cropLayerLeave.frame = imageView.bounds.insetBy(dx: -padding, dy: -padding)
            imageView.addSubview(cropLayerLeave)
            cropLayerLeave.layoutIfNeeded()
        }
        return padding
    }

    private func setupUncroppedMask() {
        let padding = preparePreviewMask()
        let rectPathRect = CGRect(origin: CGPoint(x: padding, y: padding),
                                  size: scrollView.contentSize)
        let cropPath = UIBezierPath(rect: cropLayerLeave.bounds)
        let rectPath = UIBezierPath(rect: rectPathRect)
        cropPath.append(rectPath)
        cropLayerLeave.displayRect = rectPathRect
        cropLayerLeave.path = cropPath.cgPath
    }
    
    /// 设置白色裁剪框的frame
    private func setCropRect(_ rect: CGRect, animated: Bool = false) {
        cropRect = rect
        let origin = rect.origin
        let size = rect.size
        topLeftCorner.center = origin
        topRightCorner.center = CGPoint(x: origin.x + size.width, y: origin.y)
        bottomLeftCorner.center = CGPoint(x: origin.x, y: origin.y + size.height)
        bottomRightCorner.center = CGPoint(x: origin.x + size.width, y: origin.y + size.height)
        gridView.setRect(rect, animated: animated)
    }
    
    /// 设置 imageView 中的蒙版，用于旋转时保持周围有黑色蒙层
    private func setMirrorCropRect(_ rect: CGRect, animated: Bool = false) {
        let rectSize = rect.size.reversed(!rotateState.isPortrait)
        let rectPathRect = CGRect(origin: scrollView.contentOffset.multipliedBy(1/scrollView.zoomScale),
                                  size: CGSize(width: rectSize.width / imageView.frame.width * imageView.bounds.width,
                                               height: rectSize.height / imageView.frame.height * imageView.bounds.height))
        mirrorCropView.setRect(rectPathRect)
        layoutIfNeeded()
    }
    
    /// 显示/隐藏白色裁剪框
    private func setCropHidden(_ hidden: Bool, animated: Bool, inRotation: Bool = false) {
        if inRotation {
            gridView.alpha = hidden ? 0 : 1
        } else {
            gridView.setHidden(hidden, animated: animated)
        }
        UIView.animate(withDuration: animated ? 0.25 : 0) {
            self.topLeftCorner.alpha = hidden ? 0 : 1
            self.topRightCorner.alpha = hidden ? 0 : 1
            self.bottomLeftCorner.alpha = hidden ? 0 : 1
            self.bottomRightCorner.alpha = hidden ? 0 : 1
        }
    }
    
    /// 设置contentInset
    private func setupContentInset() {
        if rotateState.isPortrait {
            let rightInset = scrollView.bounds.width - cropRect.width + 0.1
            let bottomInset = scrollView.bounds.height - cropRect.height + 0.1
            scrollView.contentInset = UIEdgeInsets(top: 0.1, left: 0.1, bottom: bottomInset, right: rightInset)
        } else {
            let rightInset = scrollView.bounds.width - cropRect.height + 0.1
            let bottomInset = scrollView.bounds.height - cropRect.width + 0.1
            scrollView.contentInset = UIEdgeInsets(top: 0.1, left: 0.1, bottom: bottomInset, right: rightInset)
        }
    }
}

// MARK: - Calculate
extension PhotoEditorContentView {
    
    /// 计算最小缩放比例
    private func getMinimumZoomScale(with cropSize: CGSize, imageSize: CGSize) -> CGFloat {
        let maxSize = cropMaxSize
        let imageSize = imageSize.reversed(!rotateState.isPortrait)
        let imageOriginSize = imageView.bounds.size.reversed(!rotateState.isPortrait)
        let isHorizontal = cropSize.height * (maxSize.width / cropSize.width) <  maxSize.height
         
        if isHorizontal {
            let imageFitSize = CGSize(width: cropSize.width, height: imageSize.height / imageSize.width * cropSize.width)
            return imageFitSize.height < cropSize.height ? (cropSize.height / imageOriginSize.height) : (cropSize.width / imageOriginSize.width)
        } else {
            let imageFitSize = CGSize(width: imageSize.width / imageSize.height * cropSize.height, height: cropSize.height)
            return imageFitSize.width < cropSize.width ? (cropSize.width / imageOriginSize.width) : (cropSize.height / imageOriginSize.height)
        }
    }
    
    /// pan手势移动中，计算新的裁剪框的位置
    private func updateCropRect(_ point: CGPoint, _ position: CropCornerPosition) {
        let limit: CGFloat = 55
        var rect = cropRect
        
        let isXUp: Bool
        let isXDown: Bool
        let isYUp: Bool
        let isYDown: Bool
        let imageFrame = imageView.frame
        let contentOffset = scrollView.contentOffset
        
        // 第一个条件控制最小边界；第二个条件控制最大边界
        if rotateState.isPortrait {
            let offsetX = rotateState == .portrait ? contentOffset.x : imageFrame.width - cropStartPanRect.width - contentOffset.x
            let offsetY = rotateState == .portrait ? contentOffset.y : imageFrame.height - cropStartPanRect.height - contentOffset.y
            
            isXUp = rect.width - point.x > limit && rect.minX + point.x > imageFrame.minX + scrollView.frame.minX - offsetX
            isYUp = rect.height - point.y > limit && rect.minY + point.y > imageFrame.minY + scrollView.frame.minY - offsetY
            isXDown = rect.width + point.x > limit && rect.width + point.x < imageFrame.width - offsetX
            isYDown = rect.height + point.y > limit && rect.height + point.y < imageFrame.height - offsetY
        } else {
            let offsetX = rotateState == .landscapeLeft ? contentOffset.y : imageFrame.height - cropStartPanRect.width - contentOffset.y
            let offsetYUp = rotateState == .landscapeLeft ? contentOffset.x : imageFrame.width - cropStartPanRect.height - contentOffset.x
            let offsetYDown = rotateState == .landscapeLeft ? imageFrame.width - cropStartPanRect.height - contentOffset.x : contentOffset.x
            
            isXUp = rect.width - point.x > limit && rect.minX + point.x > imageFrame.minY + scrollView.frame.minX - offsetX
            isYUp = rect.height - point.y > limit && rect.height - point.y < imageFrame.width - offsetYUp
            isXDown = rect.width + point.x > limit && rect.width + point.x < imageFrame.height - offsetX
            isYDown = rect.height + point.y > limit && rect.height + point.y < imageFrame.width - offsetYDown
        }
        
        switch position {
        case .topLeft: // x+ y+
            if isXUp {
                rect.origin.x += point.x
                rect.size.width -= point.x
            }
            if isYUp  {
                rect.origin.y += point.y
                rect.size.height -= point.y
            }
        case .topRight: // x- y+
            if isXDown {
                rect.size.width += point.x
            }
            if isYUp {
                rect.origin.y += point.y
                rect.size.height -= point.y
            }
        case .bottomLeft: // x+ y-
            if isXUp {
                rect.origin.x += point.x
                rect.size.width -= point.x
            }
            if isYDown {
                rect.size.height += point.y
            }
        case .bottomRight: // x- y-
            if isXDown {
                rect.size.width += point.x
            }
            if isYDown {
                rect.size.height += point.y
            }
        }
        setCropRect(rect)
    }
    
    /// pan手势移动中，计算新的裁剪框的位置，用设置了裁剪比例的情况下
    private func updateCropRectWithCropOption(_ point: CGPoint, _ position: CropCornerPosition) {
        let limit: CGFloat = 55
        var rect = cropRect
        let ratio: CGPoint
        if point.x != 0 {
            ratio = CGPoint(x: point.x, y: point.x / cropOption.ratioOfWidth)
        } else if point.y != 0 {
            ratio = CGPoint(x: point.y / cropOption.ratioOfHeight, y: point.y)
        } else {
            ratio = point
        }
        switch position {
        case .topLeft: // x+ y+
            if point.x != 0 {
                rect.origin.x += point.x
                rect.origin.y += ratio.y
                rect.size.width -= point.x
                rect.size.height -= ratio.y
            } else if point.y != 0 {
                rect.origin.x += ratio.x
                rect.origin.y += point.y
                rect.size.width -= ratio.x
                rect.size.height -= point.y
            }
        case .topRight: // x- y+
            if point.x != 0 {
                rect.origin.y -= ratio.y
                rect.size.width += point.x
                rect.size.height += ratio.y
            } else if point.y != 0 {
                rect.origin.y += point.y
                rect.size.width -= ratio.x
                rect.size.height -= point.y
            }
        case .bottomLeft: // x+ y-
            if point.x != 0 {
                rect.origin.x += point.x
                rect.size.width -= point.x
                rect.size.height -= ratio.y
            } else if point.y != 0 {
                rect.origin.x -= ratio.x
                rect.size.width += ratio.x
                rect.size.height += point.y
            }
        case .bottomRight: // x- y-
            if point.x != 0 {
                rect.size.width += point.x
                rect.size.height += ratio.y
            } else if point.y != 0 {
                rect.size.width += ratio.x
                rect.size.height += point.y
            }
        }
        
        let isXUp: Bool
        let isXDown: Bool
        let isYUp: Bool
        let isYDown: Bool
        let imageFrame = imageView.frame
        let contentOffset = scrollView.contentOffset
        
        // 第一个条件控制最小边界；第二个条件控制最大边界
        if rotateState.isPortrait {
            let offsetX = rotateState != .upsideDown ? contentOffset.x : imageFrame.width - cropStartPanRect.width - contentOffset.x
            let offsetY = rotateState != .upsideDown ? contentOffset.y : imageFrame.height - cropStartPanRect.height - contentOffset.y
            
            isXUp = rect.width < limit || rect.minX < imageFrame.minX + scrollView.frame.minX - offsetX
            isYUp = rect.height < limit || rect.minY < imageFrame.minY + scrollView.frame.minY - offsetY
            isXDown = rect.width < limit || rect.width > imageFrame.width - offsetX
            isYDown = rect.height < limit || rect.height > imageFrame.height - offsetY
        } else {
            let offsetX = rotateState == .landscapeLeft ? contentOffset.y : imageFrame.height - cropStartPanRect.width - contentOffset.y
            let offsetYUp = rotateState == .landscapeLeft ? contentOffset.x : imageFrame.width - cropStartPanRect.height - contentOffset.x
            let offsetYDown = rotateState == .landscapeLeft ? imageFrame.width - cropStartPanRect.height - contentOffset.x : contentOffset.x
            
            isXUp = rect.width < limit || rect.minX < imageFrame.minY + scrollView.frame.minX - offsetX
            isYUp = rect.height < limit || rect.height > imageFrame.width - offsetYUp
            isXDown = rect.width < limit || rect.width > imageFrame.height - offsetX
            isYDown = rect.height < limit || rect.height > imageFrame.width - offsetYDown
        }
        
        switch position {
        case .topLeft: // x+ y+
            if isXUp || isYUp {
                return
            }
        case .topRight: // x- y+
            if isXDown || isYUp {
                return
            }
        case .bottomLeft: // x+ y-
            if isXUp || isYDown {
                return
            }
        case .bottomRight: // x- y-
            if isXDown || isYDown {
                return
            }
        }
        setCropRect(rect)
    }
    
    /// pan手势移动结束，根据裁剪框位置，计算scrollView的zoomScale、minimumZoomScale、contentOffset，以及新的裁剪框的位置
    private func updateScrollViewAndCropRect(_ position: CropCornerPosition?) {
        // zoomScale
        let maxZoom = scrollView.maximumZoomScale
        let contentOffset = scrollView.contentOffset
        let scrollViewBounds = scrollView.bounds.size.reversed(!rotateState.isPortrait)
        
        let zoom: CGFloat
        let zoomH = scrollViewBounds.width / (cropRect.width / scrollView.zoomScale)
        let zoomV = scrollViewBounds.height / (cropRect.height / scrollView.zoomScale)
        let isVertical = cropRect.height * (scrollViewBounds.width / cropRect.width) > scrollViewBounds.height
        if !isVertical {
            zoom = zoomH > maxZoom ? maxZoom : zoomH
        } else {
            zoom = zoomV > maxZoom ? maxZoom : zoomV
        }
        
        // contentOffset
        let zoomScale = zoom / scrollView.zoomScale
        let offset: CGPoint
        if let _position = position {
            let position = RotateState.getCropCornerPosition(by: rotateState, position: _position)
            let offsetX: CGFloat
            let offsetY: CGFloat
            if rotateState.isPortrait {
                offsetX = (contentOffset.x * zoomScale) + ((cropStartPanRect.width - cropRect.width) * zoomScale)
                offsetY = (contentOffset.y * zoomScale) + ((cropStartPanRect.height - cropRect.height) * zoomScale)
            } else {
                offsetX = (contentOffset.x * zoomScale) + ((cropStartPanRect.height - cropRect.height) * zoomScale)
                offsetY = (contentOffset.y * zoomScale) + ((cropStartPanRect.width - cropRect.width) * zoomScale)
            }
            
            switch position {
            case .topLeft:
                offset = CGPoint(x: offsetX, y: offsetY)
            case .topRight:
                offset = CGPoint(x: contentOffset.x * zoomScale, y: offsetY)
            case .bottomLeft:
                offset = CGPoint(x: offsetX, y: contentOffset.y * zoomScale)
            case .bottomRight:
                offset = CGPoint(x: contentOffset.x * zoomScale, y: contentOffset.y * zoomScale)
            }
        } else { // 设置指定裁剪尺寸分支
            let cropSize = cropRect.size.reversed(!rotateState.isPortrait)
            let offsetX = (scrollView.contentSize.width - cropSize.width) / 2 * zoomScale
            let offsetY = (scrollView.contentSize.height - cropSize.height) / 2 * zoomScale
            offset = CGPoint(x: offsetX, y: offsetY)
        }
        
        // New CropRect
        let newCropRect: CGRect
        if (zoom == maxZoom && !isVertical) || zoom == zoomH { // 横向
            let scale = scrollViewBounds.width / cropRect.width
            let height = cropRect.height * scale
            let y = (scrollViewBounds.height - height) / 2 + scrollView.frame.origin.y
            newCropRect = CGRect(x: scrollView.frame.origin.x, y: y, width: scrollViewBounds.width, height: height)
        } else { // 竖向
            let scale = scrollViewBounds.height / cropRect.height
            let width = cropRect.width * scale
            let x = (scrollViewBounds.width - width) / 2 + scrollView.frame.origin.x
            newCropRect = CGRect(x: x, y: scrollView.frame.origin.y, width: width, height: scrollViewBounds.height)
        }
        
        // set
        UIView.animate(withDuration: 0.5, animations: {
            self.setCropRect(newCropRect, animated: true)
            
            var newImageFrame = self.imageView.frame
            if self.rotateState.isPortrait {
                newImageFrame.origin.x = newCropRect.origin.x - self.scrollView.frame.origin.x
                newImageFrame.origin.y = newCropRect.origin.y - self.scrollView.frame.origin.y
            } else {
                newImageFrame.origin.y = newCropRect.origin.x - self.scrollView.frame.origin.x
                newImageFrame.origin.x = newCropRect.origin.y - self.scrollView.frame.origin.y
            }
            newImageFrame.size = newImageFrame.size.multipliedBy(zoomScale)
            
            self.scrollView.zoomScale = zoom
            self.scrollView.contentOffset = offset
            self.imageView.frame = newImageFrame
        }) { _ in
            guard self.cropRect == newCropRect, self.isCrop else { return }
            self.setupContentInset()
            self.scrollView.contentSize = self.imageView.frame.size
            self.scrollView.minimumZoomScale = self.getMinimumZoomScale(with: newCropRect.size, imageSize: self.imageView.frame.size)
        }
    }
    
    // 根据裁剪比例计算实际裁剪大小
    private func getCropRect(by option: EditorCropOption) -> CGRect {
        switch option {
        case .free:
            return .zero
        case .custom(let w, let h):
            let w = CGFloat(w), h = CGFloat(h)
            let cropFrame = self.cropFrame
            var newCrop: CGRect = .zero
            if w / h >= cropFrame.width / cropFrame.height {
                newCrop.size.width = cropFrame.width
                newCrop.size.height = newCrop.width * h / w
            } else {
                newCrop.size.height = cropFrame.height
                newCrop.size.width = newCrop.height * w / h
            }
            newCrop.origin.x = (cropFrame.width - newCrop.width) / 2 + cropFrame.origin.x
            newCrop.origin.y = (cropFrame.height - newCrop.height) / 2 + cropFrame.origin.y
            return newCrop
        }
    }
}

// MARK: - Getter & Setter
extension PhotoEditorContentView {
    
    /// 正在裁剪
    fileprivate var isCrop: Bool {
        get { return cropContext.isCrop }
        set { cropContext.isCrop = newValue }
    }
    /// 图片已经裁剪
    fileprivate var didCrop: Bool {
        get { return cropContext.didCrop }
        set { cropContext.didCrop = newValue }
    }
    /// 图片已经裁剪或者旋转
    fileprivate var cropOrRotate: Bool {
        return didCrop || rotateState != .portrait
    }
    /// 裁剪框的位置
    fileprivate var cropRect: CGRect {
        get { return cropContext.cropRect }
        set { cropContext.cropRect = newValue }
    }
    /// pan手势开始时裁剪框的位置
    fileprivate var cropStartPanRect: CGRect {
        get { return cropContext.cropStartPanRect }
        set { cropContext.cropStartPanRect = newValue }
    }
    /// 裁剪框与imageView真实的位置
    fileprivate var cropRealRect: CGRect {
        get { return cropContext.cropRealRect }
        set { cropContext.cropRealRect = newValue }
    }
    /// 裁剪尺寸
    fileprivate var cropOption: EditorCropOption {
        get { return cropContext.cropOption }
        set { cropContext.cropOption = newValue }
    }
    /// 上次裁剪开始时图片的Bounds
    fileprivate var lastImageViewBounds: CGRect {
        get { return cropContext.lastImageViewBounds }
        set { cropContext.lastImageViewBounds = newValue }
    }
    /// 上次裁剪的数据，用于再次进入裁剪
    fileprivate var lastCropData: CropData {
        get { return cropContext.lastCropData }
        set { cropContext.lastCropData = newValue }
    }
    /// 旋转方向
    fileprivate var rotateState: RotateState {
        get { return cropContext.rotateState }
        set { cropContext.rotateState = newValue }
    }
}
