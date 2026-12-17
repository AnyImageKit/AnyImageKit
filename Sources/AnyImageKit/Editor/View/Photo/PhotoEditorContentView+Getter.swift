//
//  PhotoEditorContentView+Getter.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2019/10/29.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit

extension PhotoEditorContentView {
    
    /// 计算contentSize应处于的中心位置
    var centerOfContentSize: CGPoint {
        let deltaWidth = scrollView.bounds.width - scrollView.contentSize.width
        let offsetX = deltaWidth > 0 ? deltaWidth * 0.5 : 0
        let deltaHeight = scrollView.bounds.height - scrollView.contentSize.height
        let offsetY = deltaHeight > 0 ? deltaHeight * 0.5 : 0
        return CGPoint(x: scrollView.contentSize.width * 0.5 + offsetX,
                       y: scrollView.contentSize.height * 0.5 + offsetY)
    }
    var editorLayout: EditorLayout {
        EditorLayout(bounds: bounds, safeArea: safeAreaInsets, options: options)
    }

    /// 取图片适屏size
    var fitSize: CGSize {
        guard let image = imageView.image else { return CGSize.zero }
        let viewport = scrollView.bounds.size
        let size = image.size.reversed(!cropContext.rotateState.isPortrait)
        let width = editorLayout.previewWidth(for: size, in: viewport)
        return CGSize(width: width, height: size.height / size.width * width)
    }
    /// 取图片适屏frame
    var fitFrame: CGRect {
        let size = fitSize
        let x = (scrollView.bounds.width - size.width) > 0 ? (scrollView.bounds.width - size.width) * 0.5 : 0
        let y = (scrollView.bounds.height - size.height) > 0 ? (scrollView.bounds.height - size.height) * 0.5 : 0
        return CGRect(x: x, y: y, width: size.width, height: size.height)
    }
    /// 全面屏的顶部边距
    var topMargin: CGFloat {
        if #available(iOS 11.0, *) {
            return safeAreaInsets.top
        } else {
            return 0
        }
    }
    /// 最大缩放比例
    var maximumZoomScale: CGFloat {
        if cropContext.rotateState.isPortrait {
            return (image.size.width / scrollView.bounds.width) * 4
        } else {
            return (image.size.height / scrollView.bounds.width) * 4
        }
    }
}

// MARK: - Crop
extension PhotoEditorContentView {
    /// 裁剪 X 的偏移量
    var cropX: CGFloat {
        return 15
    }
    /// 裁剪 Y 的偏移量
    var cropY: CGFloat {
        if editorLayout.mode == .regular { return editorLayout.cropFrame.maxY + 16 }
        let topOffset: CGFloat = topMargin == 0 ? 25 : 0
        return topMargin + topOffset + 15
    }
    /// 裁剪底部的偏移量
    var cropBottomOffset: CGFloat {
        if editorLayout.mode == .regular { return max(24, safeAreaInsets.bottom) }
        return bounds.maxY - editorLayout.cropFrame.minY + 16
    }
    /// 裁剪的scrollView frame
    var cropScrollViewFrame: CGRect {
        let y = cropY
        let height = max(1, bounds.height - y - cropBottomOffset)
        let width = max(1, bounds.width - 2 * cropX)
        return CGRect(x: cropX, y: y, width: width, height: height)
    }
    /// 裁剪区最大的Size
    var cropMaxSize: CGSize {
        cropScrollViewFrame.size
    }
    /// 裁剪的图片size
    var cropSize: CGSize {
        guard let image = imageView.image else { return CGSize.zero }
        return fittedCropSize(for: image.size.reversed(!cropContext.rotateState.isPortrait))
    }

    /// Keep the crop box inside the toolbar clearance and slightly smaller than the preview.
    func fittedCropSize(for size: CGSize) -> CGSize {
        let available = cropMaxSize
        var scale = min(available.width / size.width, available.height / size.height)
        let layout = editorLayout
        if layout.mode == .regular {
            let previewWidth = layout.previewWidth(for: size, in: bounds.size)
            scale = min(scale, previewWidth * 0.95 / size.width)
        }
        return size.multipliedBy(scale)
    }
    /// 裁剪的图片frame
    var cropFrame: CGRect {
        let maxSize = cropMaxSize
        let size = cropSize
        let x = ((maxSize.width - size.width) > 0 ? (maxSize.width - size.width) * 0.5 : 0) + cropX
        let y = ((maxSize.height - size.height) > 0 ? (maxSize.height - size.height) * 0.5 : 0) + cropY
        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }
}
