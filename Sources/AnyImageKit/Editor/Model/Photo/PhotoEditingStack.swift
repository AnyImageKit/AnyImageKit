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
    
    // A Picker retains only this session. Rendering resources belong to the open editor.
    final class Session {
        fileprivate var edit = Edit()
        fileprivate var entries: [Entry] = []
        fileprivate var position = 0
    }

    fileprivate struct TextItem {
        let index: Int
        let data: TextData
        let width: CGFloat
    }

    fileprivate enum Entry {
        case brush(BrushData)
        case mosaic(Int, DrawnPath, newLayer: Bool)
        case crop(CropData, CropData)
        case text(TextItem?, TextItem?)
    }

    private let session: Session
    private var movingText: TextItem?
    var edit: Edit { session.edit }
    var canUndo: Bool { session.position > 0 }
    var canRedo: Bool { session.position < session.entries.count }

    func setCanvasWidths(drawing: CGFloat, text: CGFloat) {
        session.edit.drawingCanvasWidth = drawing
        session.edit.textCanvasWidth = text
    }
    
    // 以下字段是输出时用于计算的临时变量，不需要缓存
    var originImage: UIImage = .init()
    private var mosaicImages: [UIImage] = []
    var originImageViewBounds: CGRect = .zero
    
    private let identifier: String
    private let cache = CodableCacheTool(module: .editor(.default))
    
    init(identifier: String, session: Session = Session()) {
        self.session = session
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
            session.edit = model
            for item in edit.textData where item.id == nil { item.id = UUID() }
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
    
    private func record(_ entry: Entry, updatePreview: Bool = true) {
        session.entries.removeSubrange(session.position...)
        session.entries.append(entry)
        session.position += 1
        session.edit.outputImageData = nil
        if updatePreview { delegate?.editingStack(self, needUpdatePreview: edit) }
    }

    // The drawing view already displays the finished stroke.
    func appendBrushStroke(_ path: DrawnPath) {
        let stroke = BrushData(drawnPath: path)
        session.edit.brushData.append(stroke)
        record(.brush(stroke), updatePreview: false)
    }

    func appendMosaicStroke(_ path: DrawnPath, index: Int) {
        let newLayer = edit.mosaicData.last?.idx != index
        appendMosaic(path, index: index, newLayer: newLayer)
        record(.mosaic(index, path, newLayer: newLayer), updatePreview: false)
    }

    private func appendMosaic(_ path: DrawnPath, index: Int, newLayer: Bool) {
        if newLayer {
            session.edit.mosaicData.append(MosaicData(idx: index, drawnPaths: [path]))
        } else {
            let last = edit.mosaicData.count - 1
            session.edit.mosaicData[last].drawnPaths.append(path)
        }
    }

    func setCropData(_ data: CropData) {
        let old = edit.cropData
        let a = old.resolvedSourceRect
        let b = data.resolvedSourceRect
        let delta = [a.minX - b.minX, a.minY - b.minY, a.maxX - b.maxX, a.maxY - b.maxY]
        guard old.rotateState != data.rotateState || delta.contains(where: { abs($0) > 0.000001 }) else { return }
        session.edit.cropData = data
        record(.crop(old, data))
    }

    private func item(_ data: TextData) -> TextItem? {
        guard let index = edit.textData.firstIndex(where: { $0.id == data.id }) else { return nil }
        return TextItem(index: index, data: edit.textData[index].snapshot(), width: edit.textCanvasWidth ?? 0)
    }

    func beginMoving(_ data: TextData) {
        if movingText == nil { movingText = item(data) }
    }

    private func restoredText(_ item: TextItem) -> TextData {
        let scale = item.width > 0 ? (edit.textCanvasWidth ?? item.width) / item.width : 1
        return item.data.snapshot(scale: scale)
    }

    func cancelMoving() {
        guard let before = movingText else { return }
        movingText = nil
        // Only the view changed its stacking order during the gesture.
        session.edit.textData[before.index] = restoredText(before)
        delegate?.editingStack(self, needUpdatePreview: edit)
    }

    func addTextData(_ data: TextData, delete: Bool = false) {
        let before = movingText ?? item(data)
        movingText = nil
        if let old = before {
            if !delete && old.index == edit.textData.count - 1 && old.data == data { return }
            session.edit.textData.remove(at: old.index)
        } else if delete { return }
        if !delete { session.edit.textData.append(data) }
        record(.text(before, delete ? nil : item(data)))
    }

    func undo() {
        guard canUndo else { return }
        session.position -= 1
        apply(session.entries[session.position], forward: false)
    }

    func redo() {
        guard canRedo else { return }
        let entry = session.entries[session.position]
        session.position += 1
        apply(entry, forward: true)
    }

    private func apply(_ entry: Entry, forward: Bool) {
        switch entry {
        case .brush(let stroke):
            if forward { session.edit.brushData.append(stroke) } else { session.edit.brushData.removeLast() }
        case let .mosaic(index, stroke, newLayer):
            if forward {
                appendMosaic(stroke, index: index, newLayer: newLayer)
            } else if newLayer {
                session.edit.mosaicData.removeLast()
            } else {
                let last = edit.mosaicData.count - 1
                session.edit.mosaicData[last].drawnPaths.removeLast()
            }
        case let .crop(before, after):
            session.edit.cropData = forward ? after : before
        case let .text(before, after):
            if let old = forward ? before : after { session.edit.textData.remove(at: old.index) }
            if let new = forward ? after : before {
                session.edit.textData.insert(restoredText(new), at: new.index)
            }
        }
        session.edit.outputImageData = nil
        delegate?.editingStack(self, needUpdatePreview: edit)
    }

    func setOutputImage(_ image: UIImage, textCanvasWidth: CGFloat) {
        guard let data = image.pngData() else { return }
        session.edit.outputImageData = data
        session.edit.textCanvasWidth = textCanvasWidth
        session.edit.drawingCanvasWidth = originImageViewBounds.width
    }
    
}

extension PhotoEditingStack.Edit {
    
    var isEdited: Bool {
        return cropData.didCrop || cropData.rotateState != .portrait || !brushData.isEmpty || !mosaicData.isEmpty || !textData.isEmpty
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
        session.edit.mosaicData = edit.mosaicData.map { data in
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
