//
//  CaptureAspectRatio.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2021/4/16.
//  Copyright © 2021-2022 AnyImageKit.org. All rights reserved.
//

import UIKit

/// The ratio of take photo.
public enum CaptureAspectRatio: Equatable {
    
    case ratio1x1
    case ratio4x3
    case ratio16x9
}

extension CaptureAspectRatio {
    
    var value: Double {
        switch self {
        case .ratio1x1:
            return 1.0/1.0
        case .ratio4x3:
            return 3.0/4.0
        case .ratio16x9:
            return 9.0/16.0
        }
    }
    
    // Center-crop from the actual photo dimensions. A native 4:3 photo
    // already matches the default target and must not be cropped again.
    func cropRect(in extent: CGRect) -> CGRect {
        let ratio = CGFloat(value)
        let target = extent.width > extent.height ? 1 / ratio : ratio
        let width = min(extent.width, extent.height * target)
        let height = min(extent.height, extent.width / target)
        return CGRect(x: extent.midX - width / 2, y: extent.midY - height / 2, width: width, height: height)
    }
}
