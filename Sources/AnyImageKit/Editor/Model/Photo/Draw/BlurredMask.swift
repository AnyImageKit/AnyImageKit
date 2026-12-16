//
//  BlurredMask.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2020/12/3.
//  Copyright © 2020-2022 AnyImageKit.org. All rights reserved.
//

import UIKit

struct BlurredMask {
    
    let paths: [DrawnPath]
    let scale: CGFloat
    let blurImage: UIImage
    
    init(paths: [DrawnPath], scale: CGFloat, blurImage: UIImage) {
        self.paths = paths
        self.scale = scale
        self.blurImage = blurImage
    }
}

extension BlurredMask {
    
    func draw(in context: CGContext, size: CGSize) -> Bool {
        guard !paths.isEmpty else { return true }
        guard
            let ciImage = CIImage(image: blurImage), !ciImage.extent.isEmpty, !ciImage.extent.isInfinite,
            let cgLayer = CGLayer(context, size: size, auxiliaryInfo: nil),
            let layerContext = cgLayer.context else {
            return false
        }
        
        UIGraphicsPushContext(layerContext)
        let ciContext = CIContext(cgContext: layerContext, options: [:])
        // Match the centered scaleAspectFill used by MosaicContentView.
        let blurScale = max(size.width / ciImage.extent.width, size.height / ciImage.extent.height)
        let offsetX = (ciImage.extent.size.width * blurScale - size.width) / 2
        let offsetY = (ciImage.extent.size.height * blurScale - size.height) / 2
        
        paths.forEach { path in
            layerContext.saveGState()
            layerContext.scaleBy(x: scale , y: scale)
            path.draw(in: layerContext, size: size)
            layerContext.restoreGState()
        }
        
        layerContext.saveGState()
        layerContext.setBlendMode(.sourceIn)
        layerContext.translateBy(x: -offsetX, y: size.height + offsetY)
        layerContext.scaleBy(x: blurScale, y: -blurScale)
        ciContext.draw(ciImage, in: CGRect(origin: .zero, size: ciImage.extent.size), from: ciImage.extent)
        layerContext.restoreGState()
        UIGraphicsPopContext()
        
        UIGraphicsPushContext(context)
        context.draw(cgLayer, at: .zero)
        UIGraphicsPopContext()
        return true
    }
}
