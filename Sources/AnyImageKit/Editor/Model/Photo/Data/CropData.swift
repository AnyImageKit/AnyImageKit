//
//  CropData.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2019/11/5.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit

struct CropData: Codable, Equatable {
    
    var cropOptionIdx: Int = 0
    // Width / height, zero for free cropping, nil for legacy records.
    var cropRatio: CGFloat?

    func resolvedOption(in options: [EditorCropOption]) -> EditorCropOption {
        matchingOption(in: options) ?? (options.contains(.free) ? .free : options.first ?? .free)
    }

    func optionForCropStart(in options: [EditorCropOption]) -> EditorCropOption? {
        if didCropOrRotate, matchingOption(in: options) != nil || options.contains(.free) {
            return nil // Keep the saved viewport unless a different fixed ratio is required.
        }
        return resolvedOption(in: options)
    }

    private func matchingOption(in options: [EditorCropOption]) -> EditorCropOption? {
        let ratio: CGFloat
        if let saved = cropRatio {
            guard saved > 0 else { return options.first { $0 == .free } }
            ratio = saved
        } else {
            let indexed = options.indices.contains(cropOptionIdx) ? options[cropOptionIdx] : nil
            guard !rect.isEmpty else { return indexed ?? options.first }
            // Older builds always wrote index zero, even for fixed ratios.
            if sourceRect != nil, indexed == .free { return .free }
            ratio = rect.width / rect.height
        }
        return options.first { option in
            guard case .custom = option else { return false }
            return abs(option.ratioOfWidth - ratio) <= ratio * 0.000001
        }
    }

    var didCrop: Bool = false
    var rect: CGRect = .zero
    var zoomScale: CGFloat = 1.0
    var contentSize: CGSize = .zero
    var contentOffset: CGPoint = .zero
    var imageViewFrame: CGRect = .zero
    var rotateState: RotateState = .portrait
    
    // Unit rectangle in the unrotated source image. Older caches can derive it
    // from the crop viewport saved at the time of confirmation.
    var sourceRect: CGRect?

    var resolvedSourceRect: CGRect {
        sourceRect ?? sourceRectFromViewport
    }

    var sourceRectFromViewport: CGRect {
        let imageSize = imageViewFrame.size
        guard didCrop, imageSize.width > 0, imageSize.height > 0 else {
            return CGRect(x: 0, y: 0, width: 1, height: 1)
        }
        let size = rect.size.reversed(!rotateState.isPortrait)
        let width = min(size.width / imageSize.width, 1)
        let height = min(size.height / imageSize.height, 1)
        return CGRect(x: min(max(contentOffset.x / imageSize.width, 0), 1 - width),
                      y: min(max(contentOffset.y / imageSize.height, 0), 1 - height),
                      width: width, height: height)
    }

    /// 图片已经裁剪或者旋转
    var didCropOrRotate: Bool {
        return didCrop || rotateState != .portrait
    }
}
