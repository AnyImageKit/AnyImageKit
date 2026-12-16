//
//  EditorAPITests.swift
//  APITests
//
//  Created by 蒋惠 on 2021/11/17.
//  Copyright © 2021-2022 AnyImageKit.org. All rights reserved.
//

import XCTest
@testable import AnyImageKit

class EditorAPITests: XCTestCase {

    let testImageEditorControllerDelegate = TestImageEditorControllerDelegate()
    let testImageKitDataTrackDelegate = TestImageKitDataTrackDelegate()
    
    func testOpenPhoto() {
        let editor = ImageEditorController(photo: UIImage(), options: .init(), delegate: testImageEditorControllerDelegate)
        editor.trackDelegate = testImageKitDataTrackDelegate
    }

    func testOpenVideo() {
        let editor = ImageEditorController(video: URL(fileURLWithPath: ""), placeholderImage: nil, options: .init(), delegate: testImageEditorControllerDelegate)
        editor.trackDelegate = testImageKitDataTrackDelegate
    }
    
    @MainActor
    func testCustomMosaicUsesCenteredAspectFill() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        for size in [CGSize(width: 80, height: 60), CGSize(width: 60, height: 80)] {
            let bounds = CGRect(origin: .zero, size: size)
            let renderer = UIGraphicsImageRenderer(bounds: bounds, format: format)
            let stack = PhotoEditingStack(identifier: "")
            stack.originImage = renderer.image { context in
                UIColor.yellow.setFill()
                context.fill(bounds)
            }
            stack.originImageViewBounds = bounds
            let path = UIBezierPath()
            path.move(to: CGPoint(x: 5, y: bounds.midY))
            path.addLine(to: CGPoint(x: size.width - 5, y: bounds.midY))
            var brush = Brush()
            brush.lineWidth = size.height - 10
            let stroke = DrawnPath(brush: brush, scale: 1, path: path)
            stack.setMosaicData([MosaicData(idx: 0, drawnPaths: [stroke])])
            func render(_ texture: UIImage) throws -> Data {
                XCTAssertTrue(stack.configureMosaics([texture], fallback: 0))
                return try XCTUnwrap(stack.output()?.pngData())
            }
            let expected = try render(renderer.image { context in
                UIColor.red.setFill()
                context.fill(bounds)
            })
            // Only the central red band should be visible after aspect fill.
            let wide = size.width > size.height
            let textureSize = wide ? CGSize(width: 160, height: 40) : CGSize(width: 40, height: 160)
            let texture = UIGraphicsImageRenderer(size: textureSize, format: format).image { context in
                UIColor.blue.setFill()
                context.fill(CGRect(origin: .zero, size: textureSize))
                UIColor.red.setFill()
                context.fill(wide ? CGRect(x: 48, y: 0, width: 64, height: 40)
                                  : CGRect(x: 0, y: 48, width: 40, height: 64))
            }
            XCTAssertEqual(try render(texture), expected)
        }
    }

    @MainActor
    func testFailedExportPreservesTextTransform() {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 300)).image { _ in }
        let canvas = PhotoEditorContentView(frame: CGRect(x: 0, y: 0, width: 400, height: 600),
                                            image: image, context: PhotoEditorContext(options: .init()))
        let data = TextData()
        data.frame = CGRect(x: 40, y: 30, width: 100, height: 40)
        data.point = CGPoint(x: 12, y: -8)
        data.scale = 1.5
        data.rotation = 0.42
        data.imageData = image.pngData() ?? Data()
        let view = canvas.addText(data: data)
        let transform = view.transform
        let stack = PhotoEditingStack(identifier: "")
        stack.originImage = image
        stack.originImageViewBounds = canvas.baseImageBounds
        stack.addTextData(data)
        let stroke = DrawnPath(brush: Brush(), scale: 1, path: UIBezierPath())
        stack.setMosaicData([MosaicData(idx: 0, drawnPaths: [stroke])])
        canvas.calculateFinalFrame(with: 2)
        XCTAssertNil(stack.output())
        XCTAssertEqual(data.finalFrame, CGRect(x: 54, y: 24, width: 300, height: 120))
        XCTAssertEqual(view.transform, transform)
        XCTAssertEqual(view.calculateTransform(), transform)
    }

    @MainActor
    func testMissingMosaicStyleUsesSameFallbackForPreviewAndOutput() throws {
        let bounds = CGRect(x: 0, y: 0, width: 80, height: 60)
        func solid(_ color: UIColor) -> UIImage {
            UIGraphicsImageRenderer(bounds: bounds).image { context in
                color.setFill()
                context.fill(bounds)
            }
        }
        let stack = PhotoEditingStack(identifier: "")
        stack.originImage = solid(.white)
        stack.originImageViewBounds = bounds
        let original = try XCTUnwrap(stack.output()?.pngData())
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 10, y: 30))
        path.addLine(to: CGPoint(x: 70, y: 30))
        var brush = Brush()
        brush.lineWidth = 12
        let stroke = DrawnPath(brush: brush, scale: 1, path: path)
        let mosaic = Mosaic(mosaicOptions: [.custom(icon: nil, mosaic: solid(.blue)), .default],
                            originalMosaicImage: solid(.red))
        for index in [-1, 3] {
            stack.setMosaicData([MosaicData(idx: index, drawnPaths: [stroke])])
            XCTAssertFalse(stack.configureMosaics([], fallback: 0))
            XCTAssertNil(stack.output())
            XCTAssertTrue(stack.configureMosaics(mosaic.mosaicImage, fallback: 1))
            XCTAssertEqual(stack.edit.mosaicData.first?.idx, 1)
            mosaic.updateView(with: stack.edit)
            XCTAssertEqual(mosaic.contentViews.first?.idx, 1)
            XCTAssertEqual(mosaic.contentViews.first?.drawnPaths.first?.uuid, stroke.uuid)
            let repaired = try XCTUnwrap(stack.output()?.pngData())
            XCTAssertNotEqual(repaired, original)
            stack.setMosaicData([MosaicData(idx: 1, drawnPaths: [stroke])])
            XCTAssertEqual(stack.output()?.pngData(), repaired)
            XCTAssertFalse(stack.configureMosaics([], fallback: 0))
            XCTAssertNil(stack.output())
            stack.mosaicUndo()
            XCTAssertEqual(stack.output()?.pngData(), original)
        }
    }

    @MainActor
    func testFixedCropReplacesUnavailableRatioOnlyOnEntry() {
        let square = EditorCropOption.custom(w: 1, h: 1)
        var options = EditorPhotoOptionsInfo()
        options.cropOptions = [square]
        let image = UIGraphicsImageRenderer(size: CGSize(width: 800, height: 600)).image { _ in }
        let canvas = PhotoEditorContentView(frame: CGRect(x: 0, y: 0, width: 430, height: 780),
                                            image: image, context: PhotoEditorContext(options: options))
        for ratio in [0.0, 9.0 / 16.0] as [CGFloat] {
            var saved = CropData()
            saved.didCrop = true
            saved.cropRatio = ratio
            saved.sourceRect = CGRect(x: 0.2, y: 0, width: 0.421875, height: 1)
            canvas.restoreCrop(saved)
            XCTAssertEqual(saved.resolvedOption(in: [square]), square)
            XCTAssertNil(saved.optionForCropStart(in: [.free, square]))
            UIView.performWithoutAnimation {
                canvas.cropStart(with: saved.optionForCropStart(in: options.cropOptions))
                let draft = canvas.currentCropData()
                XCTAssertEqual(draft.cropRatio, 1)
                XCTAssertEqual(draft.rect.width, draft.rect.height, accuracy: 0.01)
                canvas.cropCancel()
            }
            XCTAssertEqual(canvas.cropContext.lastCropData, saved)
        }
    }

    @MainActor
    func testUnavailableMosaicDoesNotActivateOrBlockOtherTools() {
        var options = EditorPhotoOptionsInfo()
        options.toolOptions = [.mosaic, .crop]
        options.mosaicOptions = []
        options.defaultMosaicIndex = -1
        let context = PhotoEditorContext(options: options)
        let toolbar = EditorToolView(frame: CGRect(x: 0, y: 0, width: 430, height: 780), context: context)
        toolbar.editOptionsView.disableMosaic()
        let stack = toolbar.editOptionsView.subviews.compactMap { $0 as? UIStackView }.first
        let buttons = stack?.arrangedSubviews.compactMap { $0 as? UIButton }
        XCTAssertEqual(buttons?.map { $0.isEnabled }, [false, true])
        toolbar.mosaicToolView.setMosaicIdx(-1)
        toolbar.mosaicToolView.setMosaicIdx(0)
        let editor = PhotoEditingStack(identifier: "")
        XCTAssertTrue(editor.configureMosaics([], fallback: 0))
    }

    @MainActor
    func testMosaicFailureCompletesOnMainThread() {
        let source = CIImage(color: .red).cropped(to: CGRect(x: 0, y: 0, width: 80, height: 60))
        let canvas = PhotoEditorContentView(frame: CGRect(x: 0, y: 0, width: 430, height: 780),
                                            image: UIImage(ciImage: source), context: PhotoEditorContext(options: .init()))
        let finished = expectation(description: "Mosaic creation failed")
        canvas.setupMosaicView { [canvas] success in
            XCTAssertTrue(Thread.isMainThread)
            XCTAssertFalse(success)
            XCTAssertNil(canvas.mosaic)
            finished.fulfill()
        }
        wait(for: [finished], timeout: 5)
    }

    @MainActor
    func testResizeDuringCornerDragPreservesSourceRect() {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 800, height: 600)).image { _ in }
        for rotation in [RotateState.portrait, .landscapeLeft, .upsideDown, .landscapeRight] {
            let canvas = PhotoEditorContentView(frame: CGRect(x: 0, y: 0, width: 430, height: 780),
                                                image: image, context: PhotoEditorContext(options: .init()))
            var data = CropData()
            data.rotateState = rotation
            data.didCrop = true
            data.sourceRect = CGRect(x: 0.1, y: 0.2, width: 0.6, height: 0.5)
            canvas.restoreCrop(data)
            UIView.performWithoutAnimation { canvas.cropStart() }
            let frame = canvas.cropContext.cropRect
            let dragged = CGRect(x: frame.minX + frame.width / 4, y: frame.minY + frame.height / 5,
                                 width: frame.width * 0.75, height: frame.height * 0.8)
            canvas.cropContext.cropRect = dragged
            let expected = canvas.imageView.convert(dragged, from: canvas)
            let size = canvas.imageView.bounds.size
            canvas.frame.size = CGSize(width: 951, height: 669)
            canvas.setNeedsLayout()
            canvas.layoutIfNeeded()
            let result = canvas.currentCropData().resolvedSourceRect
            XCTAssertEqual(result.minX, expected.minX / size.width, accuracy: 0.001)
            XCTAssertEqual(result.minY, expected.minY / size.height, accuracy: 0.001)
            XCTAssertEqual(result.width, expected.width / size.width, accuracy: 0.001)
            XCTAssertEqual(result.height, expected.height / size.height, accuracy: 0.001)
            XCTAssertEqual(canvas.cropContext.cropStartPanRect, canvas.cropContext.cropRect)
        }
    }

    func testCropRatioCacheSurvivesReorderingAndLegacyRecords() throws {
        let portrait = EditorCropOption.custom(w: 9, h: 16)
        let square = EditorCropOption.custom(w: 1, h: 1)
        let options: [EditorCropOption] = [.free, portrait, square]
        var data = CropData()
        data.didCrop = true
        data.rect = CGRect(x: 10, y: 20, width: 180, height: 320)
        func roundTrip() throws -> CropData {
            try JSONDecoder().decode(CropData.self, from: JSONEncoder().encode(data))
        }
        XCTAssertEqual(try roundTrip().resolvedOption(in: options), portrait)
        data.cropOptionIdx = 2
        data.cropRatio = portrait.ratioOfWidth
        let saved = try roundTrip()
        XCTAssertEqual(saved.resolvedOption(in: options), portrait)
        XCTAssertEqual(saved.resolvedOption(in: [.free, square]), .free)
        XCTAssertEqual(saved.resolvedOption(in: [.custom(w: 18, h: 32)]), .custom(w: 18, h: 32))
        data.cropRatio = 0
        XCTAssertEqual(try roundTrip().resolvedOption(in: options), .free)
    }

    @MainActor
    func testEditingExistingTextAcrossFoldAndUnfold() throws {
        let folded = CGSize(width: 466, height: 678)
        let unfolded = CGSize(width: 951, height: 669)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 800, height: 600)).image { _ in }
        let canvas = PhotoEditorContentView(frame: CGRect(origin: .zero, size: folded),
                                            image: image, context: PhotoEditorContext(options: .init()))
        canvas.layoutIfNeeded()
        let data = TextData()
        data.text = "Original"
        data.frame = CGRect(x: 40, y: 80, width: 100, height: 30)
        data.imageData = image.pngData() ?? Data()
        canvas.addText(data: data)

        for cancel in [true, false] {
            let original = try XCTUnwrap(canvas.textImageViews.first)
            original.isHidden = true
            for size in [unfolded, folded] {
                canvas.frame.size = size
                canvas.setNeedsLayout()
                canvas.layoutIfNeeded()
                let current = try XCTUnwrap(canvas.textImageViews.first)
                XCTAssertTrue(current.isHidden)
                XCTAssertTrue(current.data === data)
            }
            if cancel {
                canvas.restoreHiddenTextView()
            } else {
                canvas.removeHiddenTextView()
                XCTAssertTrue(canvas.textImageViews.isEmpty)
                data.text = "Updated"
                canvas.addText(data: data)
            }
            XCTAssertEqual(canvas.textImageViews.count, 1)
            XCTAssertFalse(try XCTUnwrap(canvas.textImageViews.first).isHidden)
        }
        UIView.performWithoutAnimation {
            canvas.hiddenAllTextView()
            canvas.cropStart()
            canvas.cropCancel()
            canvas.updateTextFrameWhenCropEnd()
        }
        XCTAssertFalse(try XCTUnwrap(canvas.textImageViews.first).isHidden)
    }

    @MainActor
    func testRotatedRatioSurvivesCropCancelAndReopen() throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 800, height: 600)).image { _ in }
        let options = EditorPhotoOptionsInfo()
        let canvas = PhotoEditorContentView(frame: CGRect(x: 0, y: 0, width: 430, height: 780),
                                            image: image, context: PhotoEditorContext(options: options))
        let landscape = EditorCropOption.custom(w: 16, h: 9)
        let index = try XCTUnwrap(options.cropOptions.firstIndex(of: landscape))
        UIView.performWithoutAnimation {
            canvas.cropStart()
            canvas.setCrop(.custom(w: 9, h: 16))
            canvas.rotate()
            canvas.cropDone()
        }
        let saved = canvas.cropContext.lastCropData
        XCTAssertEqual(saved.cropOptionIdx, index)
        XCTAssertEqual(saved.cropRatio, landscape.ratioOfWidth)
        XCTAssertEqual(saved.rect.width / saved.rect.height, 16.0 / 9.0, accuracy: 0.001)
        UIView.performWithoutAnimation {
            canvas.cropStart()
            canvas.setCrop(.custom(w: 1, h: 1))
            canvas.cropCancel()
            canvas.cropStart()
        }
        XCTAssertEqual(canvas.cropContext.cropOption, landscape)
        XCTAssertEqual(canvas.currentCropData().cropOptionIdx, index)
        XCTAssertEqual(canvas.cropContext.lastCropData, saved)
    }

    @MainActor
    func testReopenedCropMinimumZoomFitsAfterResize() {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 800, height: 600)).image { _ in }
        let canvas = PhotoEditorContentView(frame: CGRect(x: 0, y: 0, width: 430, height: 780),
                                            image: image, context: PhotoEditorContext(options: .init()))
        var crop = CropData()
        crop.didCrop = true
        crop.sourceRect = CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5)
        canvas.restoreCrop(crop)
        UIView.performWithoutAnimation { canvas.cropStart() }

        for size in [CGSize(width: 430, height: 780), CGSize(width: 1000, height: 600)] {
            canvas.frame.size = size
            canvas.setNeedsLayout()
            canvas.layoutIfNeeded()
            let scroll = canvas.scrollView
            let restored = scroll.zoomScale
            XCTAssertLessThan(scroll.minimumZoomScale, restored)
            scroll.zoomScale = scroll.minimumZoomScale
            XCTAssertEqual(canvas.imageView.frame.width, canvas.cropContext.cropRect.width, accuracy: 0.01)
            XCTAssertEqual(canvas.imageView.frame.height, canvas.cropContext.cropRect.height, accuracy: 0.01)
            scroll.zoomScale = restored
        }
    }

    @MainActor
    func testRightToLeftEditorToolbar() {
        let toolbar = EditorToolView(frame: CGRect(x: 0, y: 0, width: 430, height: 780),
                                     context: PhotoEditorContext(options: .init()))
        func forceRTL(_ view: UIView) {
            view.semanticContentAttribute = .forceRightToLeft
            view.subviews.forEach(forceRTL)
        }
        forceRTL(toolbar)
        toolbar.layoutIfNeeded()
        XCTAssertLessThanOrEqual(toolbar.doneButton.frame.maxX, toolbar.editOptionsView.frame.minX)
        let mosaic = toolbar.mosaicToolView
        XCTAssertLessThan(mosaic.undoButton.frame.maxX, mosaic.bounds.midX)
    }

    @MainActor
    func testRightAlignedCropExit() throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 800, height: 600)).image { _ in }
        let canvas = PhotoEditorContentView(frame: CGRect(x: 0, y: 0, width: 950, height: 660),
                                            image: image, context: PhotoEditorContext(options: .init()))
        canvas.layoutSubviews()
        for attempt in 0...1 {
            UIView.performWithoutAnimation {
                canvas.cropStart()
                if attempt == 0 {
                    canvas.setCrop(.custom(w: 9, h: 16))
                    canvas.scrollView.contentOffset.x = canvas.imageView.frame.width - canvas.cropContext.cropRect.width
                }
            }
            let mask = canvas.cropLayerLeave
            let opening = canvas.imageView.convert(canvas.cropContext.cropRect, from: canvas)
            XCTAssertEqual(opening.maxX, canvas.imageView.bounds.maxX, accuracy: 1)
            let finished = expectation(description: "Crop exit completed")
            canvas.cropDone { _ in finished.fulfill() }

            let animation = try XCTUnwrap(mask.cropLayer.animation(forKey: "path") as? CABasicAnimation)
            let path = try XCTUnwrap(animation.fromValue) as! CGPath
            let start = opening.offsetBy(dx: -mask.frame.minX, dy: -mask.frame.minY)
            for edge in [start.minX, start.maxX] {
                let inside = edge == start.minX ? 1.0 : -1.0
                XCTAssertFalse(path.contains(CGPoint(x: edge + inside, y: start.midY), using: .evenOdd))
                XCTAssertTrue(path.contains(CGPoint(x: edge - inside, y: start.midY), using: .evenOdd))
            }
            wait(for: [finished], timeout: 2)
        }
    }

    @MainActor
    func testCropCancelAnimatesBackToSavedPreview() {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 300)).image { _ in }
        let canvas = PhotoEditorContentView(frame: CGRect(x: 0, y: 0, width: 430, height: 780),
                                            image: image, context: PhotoEditorContext(options: .init()))
        canvas.layoutSubviews()
        var crop = CropData()
        crop.didCrop = true
        crop.sourceRect = CGRect(x: 0.2, y: 0.1, width: 0.6, height: 0.6)

        for saved in [CropData(), crop] {
            canvas.restoreCrop(saved)
            let preview = canvas.imageView.frame
            UIView.performWithoutAnimation {
                canvas.cropStart()
                canvas.cropReset()
            }

            let finished = expectation(description: "Cancel transition completed")
            canvas.cropCancel { _ in
                XCTAssertEqual(canvas.imageView.frame, preview)
                finished.fulfill()
            }
            let layer = canvas.scrollView.layer
            let animations = (layer.animationKeys() ?? []).compactMap { layer.animation(forKey: $0) }
            XCTAssertTrue(animations.contains { $0.duration == 0.25 })
            wait(for: [finished], timeout: 2)
        }
    }

    @MainActor
    func testCropResetRestoresUncroppedPreview() {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 800, height: 600)).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 800, height: 600))
        }
        let canvas = PhotoEditorContentView(frame: CGRect(x: 0, y: 0, width: 950, height: 660),
                                            image: image, context: PhotoEditorContext(options: .init()))
        canvas.layoutSubviews()
        let originalFrame = canvas.imageView.frame
        let originalMask = canvas.cropLayerLeave.displayRect

        var crop = CropData()
        crop.didCrop = true
        crop.sourceRect = CGRect(x: 0.23, y: 0.14, width: 0.60, height: 0.60)
        canvas.restoreCrop(crop)
        canvas.cropStart()
        canvas.cropReset()
        XCTAssertEqual(canvas.scrollView.contentOffset, .zero)
        canvas.cropDone()

        XCTAssertFalse(canvas.cropContext.lastCropData.didCropOrRotate)
        XCTAssertEqual(canvas.scrollView.contentOffset, .zero)
        XCTAssertEqual(canvas.imageView.frame, originalFrame)
        XCTAssertTrue(canvas.cropLayerLeave.superview === canvas.imageView)
        XCTAssertEqual(canvas.cropLayerLeave.displayRect, originalMask)
    }

    @MainActor
    func testPhotoCanvasPreservesCropAndOverlaysAcrossResize() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 800, height: 600), format: format).image { context in
            UIColor.yellow.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 800, height: 600))
            UIColor.blue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 425, height: 310))
        }
        let canvas = PhotoEditorContentView(frame: CGRect(x: 0, y: 0, width: 430, height: 780),
                                            image: image, context: PhotoEditorContext(options: .init()))
        let mosaic = Mosaic(mosaicOptions: [.default], originalMosaicImage: image)
        canvas.mosaic = mosaic
        canvas.imageView.insertSubview(mosaic, belowSubview: canvas.canvas)
        let host = UIView(frame: canvas.frame)
        host.addSubview(canvas)
        let stack = PhotoEditingStack(identifier: "")
        stack.originImage = image
        XCTAssertTrue(stack.configureMosaics([image], fallback: 0))
        stack.originImageViewBounds = canvas.baseImageBounds

        var crop = CropData()
        crop.didCrop = true
        crop.rotateState = .landscapeLeft
        crop.sourceRect = CGRect(x: 0.125, y: 0.25, width: 0.5, height: 0.625)
        stack.setCropData(crop)
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 110, y: 125))
        path.addLine(to: CGPoint(x: 180, y: 155))
        var brush = Brush()
        brush.color = .red
        brush.lineWidth = 8
        stack.setBrushData([BrushData(drawnPath: DrawnPath(brush: brush,
                                                         scale: 1, path: path))])
        let mosaicPath = UIBezierPath()
        mosaicPath.move(to: CGPoint(x: 105, y: 140))
        mosaicPath.addLine(to: CGPoint(x: 195, y: 170))
        stack.setMosaicData([MosaicData(idx: 0, drawnPaths: [DrawnPath(brush: brush, scale: 1, path: mosaicPath)])])
        let text = TextData()
        text.text = "Resize"
        text.frame = CGRect(x: 110, y: 120, width: 60, height: 20)
        text.point = CGPoint(x: 10, y: 5)
        text.rotation = 0.2
        text.imageData = UIGraphicsImageRenderer(size: CGSize(width: 60, height: 20), format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 60, height: 20))
        }.pngData() ?? Data()
        stack.addTextData(text)

        canvas.restoreInitialEdit(stack.edit)
        func output() throws -> UIImage {
            canvas.calculateFinalFrame(with: canvas.baseImageBounds.width / canvas.imageView.bounds.width)
            return try XCTUnwrap(stack.output())
        }
        let before = try output()
        XCTAssertEqual(before.size, CGSize(width: 375, height: 400))
        let textAnchor = text.frame.midX / canvas.imageView.bounds.width
        for size in [CGSize(width: 700, height: 900), CGSize(width: 1000, height: 580), CGSize(width: 430, height: 780)] {
            canvas.frame.size = size
            canvas.setNeedsLayout()
            host.layoutIfNeeded()
            XCTAssertEqual(canvas.scrollView.frame.size.width, size.width, accuracy: 0.001)
            XCTAssertEqual(canvas.scrollView.frame.size.height, size.height, accuracy: 0.001)
            let mask = canvas.cropLayerLeave
            let margin = hypot(size.width, size.height) / canvas.scrollView.zoomScale
            let coverage = canvas.imageView.bounds.insetBy(dx: -margin, dy: -margin)
            XCTAssertTrue(mask.frame.contains(coverage))
            XCTAssertTrue(try XCTUnwrap(mask.path).boundingBoxOfPath.contains(mask.bounds))
            let fittedContent = canvas.scrollView.contentSize
            let fittedImageCenter = canvas.imageView.center
            canvas.scrollViewDidZoom(canvas.scrollView)
            XCTAssertEqual(canvas.scrollView.contentSize, fittedContent)
            XCTAssertEqual(canvas.imageView.center.x, fittedImageCenter.x, accuracy: 0.001)
            XCTAssertEqual(canvas.imageView.center.y, fittedImageCenter.y, accuracy: 0.001)
            XCTAssertFalse(canvas.scrollView.bouncesZoom)
            XCTAssertEqual(text.frame.midX / canvas.imageView.bounds.width, textAnchor, accuracy: 0.0001)
            XCTAssertEqual(canvas.canvas.drawnPaths.first?.uuid, stack.edit.brushData.first?.drawnPath.uuid)
            XCTAssertEqual(mosaic.contentViews.first?.drawnPaths.first?.uuid, stack.edit.mosaicData.first?.drawnPaths.first?.uuid)
            let after = try output()
            XCTAssertEqual(after.size, before.size)
            XCTAssertEqual(after.pngData(), before.pngData())
        }

        canvas.cropStart()
        canvas.frame.size = CGSize(width: 750, height: 560)
        canvas.setNeedsLayout()
        host.layoutIfNeeded()
        let draft = canvas.currentCropData().resolvedSourceRect
        let original = crop.resolvedSourceRect
        XCTAssertEqual(draft.minX, original.minX, accuracy: 0.001)
        XCTAssertEqual(draft.minY, original.minY, accuracy: 0.001)
        XCTAssertEqual(draft.width, original.width, accuracy: 0.001)
        XCTAssertEqual(draft.height, original.height, accuracy: 0.001)
        canvas.cropCancel()
        canvas.updateTextFrameWhenCropEnd()
        let afterCancel = try output()
        XCTAssertEqual(afterCancel.pngData(), before.pngData())
    }

    class TestImageEditorControllerDelegate: ImageEditorControllerDelegate {
        
        func imageEditorDidCancel(_ editor: ImageEditorController) {
            
        }
        
        func imageEditor(_ editor: ImageEditorController, didFinishEditing result: EditorResult) {
            let _ = result.isEdited
            let _ = result.mediaURL
            
            switch result.type {
            case .photo:
                break
            case .video:
                break
            case .photoGIF:
                break
            case .photoLive:
                break
            }
        }
    }
    
    class TestImageKitDataTrackDelegate: ImageKitDataTrackDelegate {
        
        func dataTrack(page: AnyImagePage, state: AnyImagePageState) {
            switch page {
            case .editorPhoto: break
            case .editorInputText: break
            case .editorVideo: break
            default: break
            }
        }
        
        func dataTrack(event: AnyImageEvent, userInfo: [AnyImageEventUserInfoKey : Any]) {
            switch event {
            case .editorBack: break
            case .editorDone: break
            case .editorCancel: break
            case .editorPhotoBrushUndo: break
            case .editorPhotoMosaicUndo: break
            case .editorPhotoTextSwitch: break
            case .editorPhotoCropRotation: break
            case .editorPhotoCropCancel: break
            case .editorPhotoCropReset: break
            case .editorPhotoCropDone: break
            case .editorPhotoBrush: break
            case .editorPhotoMosaic: break
            case .editorPhotoText: break
            case .editorPhotoCrop: break
            case .editorVideoPlayPause: break
            default: break
            }
        }
    }

    func testPhotoOption() {
        var option = EditorPhotoOptionsInfo()
        option.toolOptions = [.brush, .text, .crop, .mosaic]
        option.brushColors = [.custom(color: .white), .colorWell(color: .white)]
        option.defaultBrushIndex = 0
        option.brushWidth = 0
        option.mosaicOptions = [.default, .custom(icon: nil, mosaic: UIImage())]
        option.mosaicWidth = 0
        option.mosaicLevel = 0
        option.textColors = [.init(color: .white, subColor: .white, shadow: .init(color: .white, alpha: 0, x: 0, y: 0, blur: 0, spread: 0))]
        option.textFont = .systemFont(ofSize: 10)
        option.isTextSelected = true
        option.calculateTextLastLineMask = true
        option.cropOptions = [.free, .custom(w: 1, h: 1)]
        option.rotationDirection = .turnOff
        option.rotationDirection = .turnLeft
        option.rotationDirection = .turnRight
        option.cacheIdentifier = ""
        option.enableDebugLog = true
    }
    
    func testVideoOption() {
        var option = EditorVideoOptionsInfo()
        option.toolOptions = [.clip]
        option.enableDebugLog = true
    }
    
    func testTheme() {
        let theme = EditorTheme()
        theme[color: .primary] = .white
        
        theme[icon: .checkMark] = UIImage()
        theme[icon: .xMark] = UIImage()
        theme[icon: .returnBackButton] = UIImage()
        theme[icon: .photoToolBrush] = UIImage()
        theme[icon: .photoToolText] = UIImage()
        theme[icon: .photoToolCrop] = UIImage()
        theme[icon: .photoToolMosaic] = UIImage()
        theme[icon: .photoToolUndo] = UIImage()
        theme[icon: .photoToolCropTurnLeft] = UIImage()
        theme[icon: .photoToolCropTurnRight] = UIImage()
        theme[icon: .photoToolMosaicDefault] = UIImage()
        theme[icon: .textNormalIcon] = UIImage()
        theme[icon: .trash] = UIImage()
        theme[icon: .videoCropLeft] = UIImage()
        theme[icon: .videoCropRight] = UIImage()
        theme[icon: .videoPauseFill] = UIImage()
        theme[icon: .videoPlayFill] = UIImage()
        theme[icon: .videoToolVideo] = UIImage()
        
        theme[string: .editorBrush] = ""
        theme[string: .editorCrop] = ""
        theme[string: .editorMosaic] = ""
        theme[string: .editorInputText] = ""
        theme[string: .editorFree] = ""
        theme[string: .editorDragHereToRemove] = ""
        theme[string: .editorReleaseToRemove] = ""
        
        theme.configurationLabel(for: .cropOption, configuration: { _ in })
        theme.configurationLabel(for: .trash, configuration: { _ in })
        theme.configurationLabel(for: .videoTimeline, configuration: { _ in })
        
        theme.configurationButton(for: .back, configuration: { _ in })
        theme.configurationButton(for: .cancel, configuration: { _ in })
        theme.configurationButton(for: .done, configuration: { _ in })
        theme.configurationButton(for: .photoOptions(.brush), configuration: { _ in })
        theme.configurationButton(for: .videoOptions(.clip), configuration: { _ in })
        theme.configurationButton(for: .brush(.custom(color: .white)), configuration: { _ in })
        theme.configurationButton(for: .mosaic(.default), configuration: { _ in })
        theme.configurationButton(for: .textColor(.init(color: .white, subColor: .white)), configuration: { _ in })
        theme.configurationButton(for: .undo, configuration: { _ in })
        theme.configurationButton(for: .textSwitch, configuration: { _ in })
        theme.configurationButton(for: .cropRotation, configuration: { _ in })
        theme.configurationButton(for: .cropCancel, configuration: { _ in })
        theme.configurationButton(for: .cropReset, configuration: { _ in })
        theme.configurationButton(for: .cropDone, configuration: { _ in })
        theme.configurationButton(for: .videoPlayPause, configuration: { _ in })
        theme.configurationButton(for: .videoCropLeft, configuration: { _ in })
        theme.configurationButton(for: .videoCropRight, configuration: { _ in })
    }
}
