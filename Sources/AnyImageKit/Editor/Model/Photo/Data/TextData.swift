//
//  TextData.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2019/12/17.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit

final class TextData: Codable {
    
    // Optional for caches written before text items had an identity.
    var id: UUID? = UUID()

    func snapshot(scale factor: CGFloat = 1) -> TextData {
        let copy = TextData()
        copy.id = id
        copy.frame = frame.applying(CGAffineTransform(scaleX: factor, y: factor))
        copy.point = CGPoint(x: point.x * factor, y: point.y * factor)
        copy.text = text
        copy.colorIdx = colorIdx
        copy.isTextSelected = isTextSelected
        copy.imageData = imageData
        copy.scale = scale
        copy.rotation = rotation
        return copy
    }

    var frame: CGRect = .zero
    var finalFrame: CGRect = .zero
    
    var text: String = ""
    var colorIdx: Int = 0
    var isTextSelected: Bool = true
    var imageData: Data = Data()
    
    var point: CGPoint = .zero
    var scale: CGFloat = 1.0
    var rotation: CGFloat = 0.0
    
    var pointBeforePan: CGPoint = .zero
}

extension TextData {
    
    var image: UIImage {
        return UIImage(data: imageData, scale: UIScreen.main.scale) ?? UIImage()
    }
}

extension TextData: Equatable {
    
    static func == (lhs: TextData, rhs: TextData) -> Bool {
        return lhs.frame == rhs.frame
            && lhs.text == rhs.text
            && lhs.isTextSelected == rhs.isTextSelected
            && lhs.colorIdx == rhs.colorIdx
            && lhs.point == rhs.point
            && lhs.scale == rhs.scale
            && lhs.rotation == rhs.rotation
    }
}
