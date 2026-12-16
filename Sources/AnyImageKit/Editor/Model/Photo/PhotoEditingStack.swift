//
//  PhotoEditingStack.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2020/11/9.
//  Copyright © 2020-2022 AnyImageKit.org. All rights reserved.
//

import UIKit
import CoreImage

protocol PhotoEditingStackDelegate: AnyObject {
    
    func editingStack(_ stack: PhotoEditingStack, needUpdatePreview edit: PhotoEditingStack.Edit)
}

final class PhotoEditingStack {
    
    weak var delegate: PhotoEditingStackDelegate?
    
    private(set) var edit: Edit = .init()
    
    // 以下字段是输出时用于计算的临时变量，不需要缓存
    var originImage: UIImage = .init()
    private var mosaicImages: [UIImage] = []
    var originImageViewBounds: CGRect = .zero
    
    private let identifier: String
    private let cache = CodableCacheTool(module: .editor(.default))
    
    init(identifier: String) {
        self.identifier = identifier
        load()
    }
}

// MARK: - Save & Load
extension PhotoEditingStack {
    
    func save() {
        if identifier.isEmpty { return }
        cache.store(edit, forKey: identifier)
    }
    
    func load() {
        if identifier.isEmpty { return }
        if let model: Edit = cache.retrieveModel(forKey: identifier) {
            edit = model
        }
    }
}

// MARK: - Edit
extension PhotoEditingStack {
    
    struct Edit: Codable {
        
        var brushData: [BrushData] = []
        var mosaicData: [MosaicData] = []
        var cropData: CropData = .init()
        var textData: [TextData] = []
        var outputImageData: Data?
        var textCanvasWidth: CGFloat?
        var drawingCanvasWidth: CGFloat?
    }
    
    func setBrushData(_ dataList: [BrushData]) {
        edit.brushData = dataList
        delegate?.editingStack(self, needUpdatePreview: edit)
    }
    
    func setMosaicData(_ dataList: [MosaicData]) {
        edit.mosaicData = dataList.filter { !$0.drawnPaths.isEmpty }
        delegate?.editingStack(self, needUpdatePreview: edit)
    }
    
    func setCropData(_ data: CropData) {
        edit.cropData = data
        delegate?.editingStack(self, needUpdatePreview: edit)
    }
    
    func addTextData(_ data: TextData) {
        edit.textData.append(data)
        delegate?.editingStack(self, needUpdatePreview: edit)
    }
    
    func removeTextData(_ data: TextData) {
        if let idx = edit.textData.firstIndex(of: data) {
            edit.textData.remove(at: idx)
            delegate?.editingStack(self, needUpdatePreview: edit)
        }
    }
    
    func updateTextData(_ data: TextData) {
        if let idx = edit.textData.firstIndex(of: data) {
            edit.textData.remove(at: idx)
            edit.textData.append(data)
        }
    }
    
    func moveTextDataToTop(_ data: TextData) {
        if let idx = edit.textData.firstIndex(of: data) {
            edit.textData.remove(at: idx)
            edit.textData.append(data)
        }
    }
    
    func setOutputImage(_ image: UIImage, textCanvasWidth: CGFloat) {
        guard let data = image.pngData() else { return }
        edit.outputImageData = data
        edit.textCanvasWidth = textCanvasWidth
        edit.drawingCanvasWidth = originImageViewBounds.width
    }
    
    func canvasUndo() {
        guard !edit.brushData.isEmpty else { return }
        edit.brushData.removeLast()
        delegate?.editingStack(self, needUpdatePreview: edit)
    }
    
    func mosaicUndo() {
        guard let data = edit.mosaicData.last else { return }
        if data.drawnPaths.count == 1 {
            edit.mosaicData.removeLast()
        } else {
            var paths = data.drawnPaths
            paths.removeLast()
            edit.mosaicData[edit.mosaicData.count-1] = MosaicData(idx: data.idx, drawnPaths: paths)
        }
        delegate?.editingStack(self, needUpdatePreview: edit)
    }
}

extension PhotoEditingStack.Edit {
    
    var isEdited: Bool {
        return cropData.didCrop || cropData.rotateState != .portrait || !brushData.isEmpty || !mosaicData.isEmpty || !textData.isEmpty
    }
    
    var canvasCanUndo: Bool {
        return !brushData.isEmpty
    }
    
    var mosaicCanUndo: Bool {
        return !mosaicData.flatMap { $0.drawnPaths }.isEmpty
    }
}

extension PhotoEditingStack.Edit: Equatable {
    
    static func == (lhs: PhotoEditingStack.Edit, rhs: PhotoEditingStack.Edit) -> Bool {
        return lhs.brushData == rhs.brushData
            && lhs.mosaicData == rhs.mosaicData
            && lhs.cropData == rhs.cropData
            && lhs.textData == rhs.textData
            && lhs.outputImageData == rhs.outputImageData
            && lhs.textCanvasWidth == rhs.textCanvasWidth
            && lhs.drawingCanvasWidth == rhs.drawingCanvasWidth
    }
}


// MARK: - Output
extension PhotoEditingStack {
    
    // Repair cached indices once, before either the preview or the exporter reads them.
    func configureMosaics(_ images: [UIImage], fallback: Int) -> Bool {
        mosaicImages = images
        guard !edit.mosaicData.isEmpty else { return true }
        guard images.indices.contains(fallback) else { return false }
        edit.mosaicData = edit.mosaicData.map { data in
            guard !images.indices.contains(data.idx) else { return data }
            return MosaicData(idx: fallback, drawnPaths: data.drawnPaths)
        }
        return true
    }

    private func cropImage(_ image: UIImage) -> UIImage {
        guard let source = image.cgImage else { return image }
        guard edit.cropData.didCrop else { return image }
        let unitRect = edit.cropData.resolvedSourceRect
        let pixels = CGRect(x: 0, y: 0, width: source.width, height: source.height)
        let rect = CGRect(x: unitRect.minX * pixels.width, y: unitRect.minY * pixels.height,
                          width: unitRect.width * pixels.width, height: unitRect.height * pixels.height)
        guard let resultImage = source.cropping(to: rect.integral.intersection(pixels)) else { return image }
        return UIImage(cgImage: resultImage)
    }
    
    private func rotateImage(_ image: UIImage) -> UIImage {
        guard edit.cropData.rotateState != .portrait, let cgImage = getCGImage(image) else { return image }
        let radians = edit.cropData.rotateState.angle
        var newSize = CGRect(origin: .zero, size: image.size).applying(CGAffineTransform(rotationAngle: radians)).size
        newSize.width = newSize.width.rounded()
        newSize.height = newSize.height.rounded()
        
        return UIGraphicsImageRenderer.init(size: newSize, format: getImageRendererFormat()).image { rendererContext in
            let context = rendererContext.cgContext
            context.translateBy(x: newSize.width/2, y: newSize.height/2)
            context.scaleBy(x: -1, y: 1)
            if radians != RotateState.upsideDown.angle {
                context.rotate(by: CGFloat(radians))
            }
            context.draw(cgImage, in: CGRect(x: -image.size.width/2, y: -image.size.height/2, width: image.size.width, height: image.size.height))
        }
    }
    
    func output() -> UIImage? {
        guard originImageViewBounds.width > 0,
              edit.mosaicData.allSatisfy({ mosaicImages.indices.contains($0.idx) }) else { return nil }
        guard let cgImage = getCGImage(originImage), let ciImage = CIImage(image: originImage) else { return nil }
        let canvasSize = ciImage.extent.size
        let scale = canvasSize.width / originImageViewBounds.width
        var masksRendered = false
        
        let image = UIGraphicsImageRenderer.init(size: canvasSize, format: getImageRendererFormat()).image { rendererContext in
            let context = rendererContext.cgContext
            
            // 绘制原图
            context.saveGState()
            context.translateBy(x: 0, y: canvasSize.height)
            context.scaleBy(x: 1, y: -1)
            context.draw(cgImage, in: CGRect(origin: .zero, size: canvasSize))
            context.restoreGState()
            
            // 绘制马赛克 & 画笔 & 文本
            for data in edit.mosaicData {
                let mask = BlurredMask(paths: data.drawnPaths, scale: scale, blurImage: mosaicImages[data.idx])
                guard mask.draw(in: context, size: canvasSize) else { return }
            }
            masksRendered = true
            CanvasMask(paths: edit.brushData.map { $0.drawnPath }, scale: scale).draw(in: context, size: canvasSize)
            for data in edit.textData {
                TextMask(data: data, scale: scale).draw(in: context, size: canvasSize)
            }
        }
        guard masksRendered else { return nil }
        return rotateImage(cropImage(image))
    }
}

// MARK: - Helper
extension PhotoEditingStack {
    
    private func getImageRendererFormat() -> UIGraphicsImageRendererFormat {
        let format: UIGraphicsImageRendererFormat
        if #available(iOS 11.0, *) {
            format = UIGraphicsImageRendererFormat.preferred()
        } else {
            format = UIGraphicsImageRendererFormat.default()
        }
        format.scale = 1
        format.opaque = true
        if #available(iOS 12.0, *) {
            format.preferredRange = .extended
        } else {
            format.prefersExtendedRange = false
        }
        return format
    }
    
    private func getCGImage(_ image: UIImage) -> CGImage? {
        guard let ciImage = CIImage(image: image) else { return nil }
        let ciContext = CIContext(options: [.useSoftwareRenderer : false, .highQualityDownsample : true])
        let colorSpace = ciImage.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpaceCreateDeviceRGB()
        return ciContext.createCGImage(ciImage, from: ciImage.extent, format: .RGBA8, colorSpace: colorSpace)
    }
}
