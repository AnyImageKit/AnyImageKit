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
    
    @MainActor
    func testPickerHistoryAcrossEntryPoints() throws {
        let manager = PickerManager()
        func open(_ manager: PickerManager, _ identifier: String) throws -> PhotoEditingStack {
            let options = manager.photoEditorOptions(for: identifier)
            XCTAssertTrue(options.cacheIdentifier.isEmpty)
            return PhotoEditingStack(identifier: options.cacheIdentifier, session: try XCTUnwrap(options.session))
        }
        let grid = try open(manager, "a")
        let stroke = DrawnPath(brush: Brush(), scale: 1, path: UIBezierPath())
        grid.appendBrushStroke(stroke)
        grid.appendMosaicStroke(stroke, index: 0)
        grid.undo()
        let preview = try open(manager, "a")
        XCTAssertEqual(preview.edit.brushData.count, 1)
        XCTAssertTrue(preview.edit.mosaicData.isEmpty)
        XCTAssertTrue(preview.canRedo)
        preview.redo()
        XCTAssertEqual(preview.edit.mosaicData.first?.drawnPaths, [stroke])
        preview.undo()
        preview.setCropData(CropData())
        XCTAssertTrue(preview.canRedo)
        preview.addTextData(TextData())
        XCTAssertFalse(preview.canRedo)
        XCTAssertFalse(try open(manager, "b").canUndo)
        XCTAssertFalse(try open(PickerManager(), "a").canUndo)
        manager.clearAll()
        XCTAssertFalse(try open(manager, "a").edit.isEdited)
    }

    @MainActor
    func testCancelledTextMoveRestoresOrderAndKeepsRedo() throws {
        let stack = PhotoEditingStack(identifier: "")
        let first = TextData()
        first.point = CGPoint(x: 10, y: 15)
        let second = TextData()
        stack.addTextData(first)
        stack.addTextData(second)
        stack.appendBrushStroke(DrawnPath(brush: Brush(), scale: 1, path: UIBezierPath()))
        stack.undo()
        stack.beginMoving(first)
        first.point = .zero
        first.rotation = 0.5
        first.scale = 2
        stack.cancelMoving()
        XCTAssertEqual(stack.edit.textData.map { $0.id }, [first.id, second.id])
        let restored = try XCTUnwrap(stack.edit.textData.first)
        XCTAssertEqual(restored.point, CGPoint(x: 10, y: 15))
        XCTAssertEqual(restored.rotation, 0)
        XCTAssertEqual(restored.scale, 1)
        stack.redo()
        XCTAssertEqual(stack.edit.brushData.count, 1)
        stack.undo()
        stack.undo()
        XCTAssertEqual(stack.edit.textData.count, 1)
    }

    @MainActor
    func testIncrementalMosaicHistoryPreservesLayerBoundaries() {
        let stack = PhotoEditingStack(identifier: "")
        let styles = [0, 0, 1, 1, 0]
        let paths = styles.map { _ in DrawnPath(brush: Brush(), scale: 1, path: UIBezierPath()) }
        for (index, path) in zip(styles, paths) {
            stack.appendMosaicStroke(path, index: index)
        }
        XCTAssertEqual(stack.edit.mosaicData.map { $0.drawnPaths.count }, [2, 2, 1])
        for count in styles.indices.reversed() {
            stack.undo()
            XCTAssertEqual(stack.edit.mosaicData.flatMap { $0.drawnPaths }, Array(paths.prefix(count)))
        }
        XCTAssertFalse(stack.canUndo)
        for _ in styles { stack.redo() }
        XCTAssertEqual(stack.edit.mosaicData.map { $0.idx }, [0, 1, 0])
        XCTAssertEqual(stack.edit.mosaicData.flatMap { $0.drawnPaths }, paths)
    }

    @MainActor
    func testHistoryRestoresTextOrderStyleAndTransform() throws {
        let stack = PhotoEditingStack(identifier: "")
        let first = TextData()
        let second = TextData()
        first.text = "Same"
        second.text = "Same"
        stack.setCanvasWidths(drawing: 200, text: 200)
        stack.addTextData(first)
        stack.addTextData(second)
        stack.beginMoving(first)
        first.point.x = 15
        first.scale = 2
        first.rotation = 1
        stack.addTextData(first)
        XCTAssertEqual(stack.edit.textData.last?.id, first.id)
        stack.undo()
        XCTAssertEqual(stack.edit.textData.first?.id, first.id)
        XCTAssertEqual(stack.edit.textData.first?.point, .zero)
        stack.setCanvasWidths(drawing: 200, text: 400)
        stack.redo()
        let moved = try XCTUnwrap(stack.edit.textData.last)
        XCTAssertEqual(moved.point.x, 30)
        XCTAssertEqual(moved.rotation, 1)
        XCTAssertEqual(moved.scale, 2)
        let replacement = moved.snapshot()
        replacement.text = "New"
        replacement.isTextSelected = false
        stack.addTextData(replacement)
        stack.addTextData(replacement, delete: true)
        stack.undo()
        XCTAssertEqual(stack.edit.textData.last?.text, "New")
        XCTAssertEqual(stack.edit.textData.last?.isTextSelected, false)
        stack.undo()
        XCTAssertEqual(stack.edit.textData.last?.text, "Same")
        XCTAssertEqual(stack.edit.textData.last?.isTextSelected, true)
        XCTAssertEqual(stack.edit.textData.count, 2)
    }

    @MainActor
    func testLongToolOptionsScrollFromLeadingEdge() throws {
        var options = EditorPhotoOptionsInfo()
        options.brushColors = Array(repeating: .custom(color: .red), count: 25)
        options.mosaicOptions = Array(repeating: .default, count: 25)
        options.textColors = Array(repeating: options.textColors[0], count: 25)
        let toolbar = EditorToolView(frame: CGRect(x: 0, y: 0, width: 320, height: 640),
                                     context: PhotoEditorContext(options: options))
        let text = EditorTextToolView(frame: CGRect(x: 0, y: 0, width: 320, height: 40),
                                      options: options, idx: 2, isTextSelected: true)
        text.layoutIfNeeded()
        for panel in [toolbar.brushToolView as UIView, toolbar.mosaicToolView, text] {
            panel.isHidden = false
            toolbar.layoutIfNeeded()
            let scroll = try XCTUnwrap(panel.subviews.compactMap { $0 as? UIScrollView }.first)
            let row = try XCTUnwrap(scroll.subviews.compactMap { $0 as? UIStackView }.first)
            XCTAssertEqual(row.arrangedSubviews.count, 25)
            XCTAssertTrue(row.arrangedSubviews.allSatisfy { $0.bounds.width == $0.bounds.height })
            XCTAssertEqual(row.frame.minX, panel === text ? 12 : 20, accuracy: 0.5)
            XCTAssertGreaterThan(scroll.contentSize.width, panel.bounds.width)
            XCTAssertTrue(row.arrangedSubviews.allSatisfy { !$0.isHidden })
            XCTAssertTrue(scroll.layer.mask is CAGradientLayer)
            scroll.contentOffset.x = 80
            scroll.layoutIfNeeded()
            XCTAssertEqual(scroll.layer.mask?.frame, scroll.bounds)
            scroll.contentOffset.x = scroll.contentSize.width - scroll.bounds.width
            scroll.layoutIfNeeded()
            XCTAssertNil(scroll.layer.mask)
            let last = try XCTUnwrap(row.arrangedSubviews.last)
            XCTAssertTrue(scroll.bounds.contains(last.convert(last.bounds, to: scroll)))
            if panel === text {
                let toggle = try XCTUnwrap(text.subviews.compactMap { $0 as? UIButton }.first)
                XCTAssertEqual(scroll.frame.minX, toggle.frame.maxX)
                XCTAssertTrue(try XCTUnwrap(row.arrangedSubviews[2] as? ColorButton).isSelected)
                XCTAssertEqual(toggle.frame.minX, 12)
            }
        }
    }

    @MainActor
    func testHistoryDoesNotKeepRendererOrSourceImage() throws {
        let manager = PickerManager()
        weak var source: UIImage?
        weak var renderer: PhotoEditingStack?
        try autoreleasepool {
            let stack = PhotoEditingStack(identifier: "", session: try XCTUnwrap(manager.photoEditorOptions(for: "a").session))
            renderer = stack
            stack.originImage = UIGraphicsImageRenderer(size: CGSize(width: 1000, height: 1000)).image { _ in }
            source = stack.originImage
            XCTAssertTrue(stack.configureMosaics([stack.originImage], fallback: 0))
            var crop = CropData()
            crop.rotateState = .landscapeLeft
            stack.setCropData(crop)
            stack.undo()
        }
        XCTAssertNil(renderer)
        XCTAssertNil(source)
        let reopened = PhotoEditingStack(identifier: "", session: try XCTUnwrap(manager.photoEditorOptions(for: "a").session))
        XCTAssertFalse(reopened.edit.isEdited)
        reopened.redo()
        XCTAssertEqual(reopened.edit.cropData.rotateState, .landscapeLeft)
    }

    @MainActor
    func testResizeWhilePlaceholderIsVisiblePreservesDraftCoordinates() throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 800, height: 600)).image { _ in }
        var options = PickerManager().photoEditorOptions(for: "asset")
        // An empty style list schedules completion on the next main queue turn.
        options.mosaicOptions = []
        let draft = PhotoEditingStack(identifier: "", session: try XCTUnwrap(options.session))
        let text = TextData()
        text.frame = CGRect(x: 100, y: 40, width: 60, height: 30)
        draft.setCanvasWidths(drawing: 400, text: 400)
        draft.addTextData(text)
        let editor = ImageEditorController(photo: image, placeholderImage: image, options: options,
                                           delegate: testImageEditorControllerDelegate)
        let root = try XCTUnwrap(editor.viewControllers.first)
        root.view.frame = CGRect(x: 0, y: 0, width: 400, height: 800)
        let resized = expectation(description: "Draft restored after resize")
        DispatchQueue.main.async {
            guard let canvas = root.view.subviews.compactMap({ $0 as? PhotoEditorContentView }).first else {
                XCTFail("Missing editor canvas")
                resized.fulfill()
                return
            }
            XCTAssertTrue(canvas.isHidden)
            root.view.frame.size.width = 600
            root.view.layoutIfNeeded()
            XCTAssertEqual(draft.edit.textCanvasWidth, 400)
            DispatchQueue.main.async {
                XCTAssertFalse(canvas.isHidden)
                XCTAssertEqual(canvas.textImageViews.first?.data.frame.minX, 150)
                XCTAssertEqual(draft.edit.textCanvasWidth, 600)
                XCTAssertEqual(draft.edit.drawingCanvasWidth, 400)
                root.view.frame.size.width = 500
                root.view.layoutIfNeeded()
                XCTAssertEqual(canvas.textImageViews.first?.data.frame.minX, 125)
                XCTAssertEqual(draft.edit.textCanvasWidth, 500)
                resized.fulfill()
            }
        }
        wait(for: [resized], timeout: 5)
        withExtendedLifetime(editor) {}
    }

    @MainActor
    func testPickerDoneAfterUndoKeepsRedoAndExportsOriginalGeometry() throws {
        let manager = PickerManager()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 320, height: 240), format: format).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 320, height: 240))
        }
        let options = manager.photoEditorOptions(for: "asset")
        let draft = PhotoEditingStack(identifier: "", session: try XCTUnwrap(options.session))
        var crop = CropData()
        crop.rotateState = .landscapeLeft
        crop.didCrop = true
        crop.sourceRect = CGRect(x: 0.25, y: 0, width: 0.5, height: 1)
        draft.setCropData(crop)
        let placeholder = UIGraphicsImageRenderer(size: CGSize(width: 240, height: 160)).image { _ in }
        let editor = ImageEditorController(photo: image, placeholderImage: placeholder,
                                           options: manager.photoEditorOptions(for: "asset"),
                                           delegate: testImageEditorControllerDelegate)
        let root = try XCTUnwrap(editor.viewControllers.first)
        root.loadViewIfNeeded()
        let preview = try XCTUnwrap(root.view.subviews.compactMap { $0 as? UIImageView }.first)
        XCTAssertTrue(preview.image === placeholder)
        XCTAssertFalse(preview.isHidden)
        root.view.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        func toolbar() -> EditorToolView? {
            root.view.subviews.compactMap { $0 as? EditorToolView }.first
        }
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            toolbar()?.undoButton.isEnabled == true
        }, object: nil)
        wait(for: [ready], timeout: 5)
        XCTAssertTrue(preview.isHidden)
        XCTAssertNil(preview.image)
        let controls = try XCTUnwrap(toolbar())
        let canvas = try XCTUnwrap(root.view.subviews.compactMap { $0 as? PhotoEditorContentView }.first)
        XCTAssertTrue(canvas.context.action(.undo))
        XCTAssertTrue(controls.redoButton.isEnabled)
        XCTAssertFalse(canvas.cropContext.lastCropData.didCropOrRotate)
        XCTAssertEqual(canvas.scrollView.transform, .identity)
        XCTAssertTrue(canvas.context.action(.done))
        let result = try XCTUnwrap(testImageEditorControllerDelegate.result)
        defer { try? FileManager.default.removeItem(at: result.mediaURL) }
        XCTAssertFalse(result.isEdited)
        XCTAssertEqual(UIImage(contentsOfFile: result.mediaURL.path)?.size, image.size)
        let reopened = PhotoEditingStack(identifier: "", session: try XCTUnwrap(manager.photoEditorOptions(for: "asset").session))
        XCTAssertNil(reopened.edit.outputImageData)
        XCTAssertTrue(reopened.canRedo)
        reopened.redo()
        XCTAssertEqual(reopened.edit.cropData, crop)
    }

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
            stack.appendMosaicStroke(stroke, index: 0)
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
        stack.appendMosaicStroke(stroke, index: 0)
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
            stack.appendMosaicStroke(stroke, index: index)
            XCTAssertFalse(stack.configureMosaics([], fallback: 0))
            XCTAssertNil(stack.output())
            XCTAssertTrue(stack.configureMosaics(mosaic.mosaicImage, fallback: 1))
            XCTAssertEqual(stack.edit.mosaicData.first?.idx, 1)
            mosaic.updateView(with: stack.edit)
            XCTAssertEqual(mosaic.contentViews.first?.idx, 1)
            XCTAssertEqual(mosaic.contentViews.first?.drawnPaths.first?.uuid, stroke.uuid)
            let repaired = try XCTUnwrap(stack.output()?.pngData())
            XCTAssertNotEqual(repaired, original)
            stack.undo()
            stack.appendMosaicStroke(stroke, index: 1)
            XCTAssertEqual(stack.output()?.pngData(), repaired)
            XCTAssertFalse(stack.configureMosaics([], fallback: 0))
            XCTAssertNil(stack.output())
            stack.undo()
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
                let replacement = data.snapshot()
                replacement.text = "Updated"
                canvas.updateTextView(with: .init(textData: [replacement]))
                XCTAssertTrue(canvas.textImageViews.first?.data === replacement)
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
    func testShortOptionStripHasNoFade() throws {
        let panel = EditorMosaicToolView(frame: CGRect(x: 0, y: 0, width: 402, height: 44), options: .init())
        panel.layoutIfNeeded()
        let scroll = try XCTUnwrap(panel.subviews.compactMap { $0 as? UIScrollView }.first)
        XCTAssertLessThan(scroll.contentSize.width, scroll.bounds.width)
        XCTAssertNil(scroll.layer.mask)
    }

    @MainActor
    func testPhotoEditorToolbarLayout() {
        for width: CGFloat in [320, 402] {
            let toolbar = EditorToolView(frame: CGRect(x: 0, y: 0, width: width, height: 874),
                                         context: PhotoEditorContext(options: .init()))
            toolbar.semanticContentAttribute = .forceLeftToRight
            toolbar.layoutIfNeeded()
            XCTAssertFalse(toolbar.cancelButton.currentTitle?.isEmpty ?? true)
            XCTAssertEqual(toolbar.cancelButton.frame.midY, toolbar.undoButton.frame.midY)
            XCTAssertEqual(toolbar.undoButton.frame.midY, toolbar.redoButton.frame.midY)
            XCTAssertEqual(toolbar.redoButton.frame.maxX, width - 24)
            XCTAssertEqual(toolbar.editOptionsView.frame.minX, 20)
            XCTAssertLessThan(toolbar.editOptionsView.frame.maxX, toolbar.doneButton.frame.minX)
            XCTAssertEqual(toolbar.editOptionsView.frame.midY, toolbar.doneButton.frame.midY)
            XCTAssertEqual(toolbar.doneButton.frame.maxX, width - 24)
            XCTAssertEqual(toolbar.doneButton.bounds.width, toolbar.doneButton.intrinsicContentSize.width, accuracy: 0.5)
            XCTAssertEqual(toolbar.doneButton.bounds.height, toolbar.doneButton.intrinsicContentSize.height, accuracy: 0.5)
            XCTAssertEqual(toolbar.undoButton.bounds.width, 44)
            XCTAssertEqual(toolbar.redoButton.bounds.width, 44)
            XCTAssertLessThan(toolbar.brushToolView.frame.maxY, toolbar.editOptionsView.frame.minY)
            XCTAssertGreaterThan(toolbar.brushToolView.frame.minY, toolbar.undoButton.frame.maxY)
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
        XCTAssertLessThan(toolbar.doneButton.frame.midX, toolbar.bounds.midX)
        XCTAssertLessThan(toolbar.redoButton.frame.maxX, toolbar.undoButton.frame.minX)
        XCTAssertLessThan(toolbar.undoButton.frame.maxX, toolbar.cancelButton.frame.minX)
        XCTAssertLessThan(toolbar.doneButton.frame.maxX, toolbar.editOptionsView.frame.minX)
        XCTAssertEqual(toolbar.editOptionsView.frame.maxX, toolbar.bounds.width - 20, accuracy: 0.5)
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
    func testPreviewMaskAppearsWithoutImplicitAnimation() {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 300)).image { _ in }
        let canvas = PhotoEditorContentView(frame: CGRect(x: 0, y: 0, width: 402, height: 874),
                                            image: image, context: PhotoEditorContext(options: .init()))
        let mask = canvas.cropLayerLeave
        var crop = CropData()
        crop.didCrop = true
        crop.sourceRect = CGRect(x: 0, y: 0.25, width: 1, height: 0.5)
        for data in [CropData(), crop] {
            UIView.animate(withDuration: 0.3) {
                canvas.restoreInitialEdit(.init(cropData: data))
            }
            XCTAssertEqual(mask.cropLayer.frame, mask.bounds)
            XCTAssertNotNil(mask.path)
            for key in ["bounds", "position", "path"] {
                XCTAssertNil(mask.cropLayer.action(forKey: key))
            }
            XCTAssertTrue((mask.cropLayer.animationKeys() ?? []).isEmpty)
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
    func testHalfHeightCropHistoryKeepsMosaicMaskAligned() throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 320, height: 800)).image { _ in }
        let canvas = PhotoEditorContentView(frame: CGRect(x: 0, y: 0, width: 402, height: 874),
                                            image: image, context: PhotoEditorContext(options: .init()))
        let mosaic = Mosaic(mosaicOptions: [.default], originalMosaicImage: image)
        canvas.mosaic = mosaic
        canvas.imageView.insertSubview(mosaic, belowSubview: canvas.canvas)
        canvas.layoutIfNeeded()
        let stack = PhotoEditingStack(identifier: "")
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 50, y: 300))
        path.addLine(to: CGPoint(x: 150, y: 350))
        let stroke = DrawnPath(brush: Brush(), scale: 1, path: path)
        stack.appendMosaicStroke(stroke, index: 0)
        var crop = CropData()
        crop.didCrop = true
        crop.sourceRect = CGRect(x: 0, y: 0.25, width: 1, height: 0.5)
        stack.setCropData(crop)
        canvas.restoreInitialEdit(stack.edit)
        canvas.layoutIfNeeded()
        CATransaction.flush()
        let content = try XCTUnwrap(mosaic.contentViews.first)
        let mask = try XCTUnwrap(content.subviews.first?.layer.mask)
        let croppedSize = mask.bounds.size

        for redo in [false, true] {
            if redo { stack.redo() } else { stack.undo() }
            canvas.restoreInitialEdit(stack.edit)
            XCTAssertEqual(mask.bounds.size == croppedSize, redo)
            XCTAssertEqual(mask.frame, content.bounds)
            XCTAssertEqual(mask.bounds.width, canvas.canvas.bounds.width, accuracy: 0.5)
            XCTAssertEqual(mask.bounds.height, canvas.canvas.bounds.height, accuracy: 0.5)
            XCTAssertTrue((mask.animationKeys() ?? []).isEmpty, "Unexpected mask animations: \(mask.animationKeys() ?? [])")
            CATransaction.flush()
        }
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
        stack.appendBrushStroke(DrawnPath(brush: brush, scale: 1, path: path))
        let mosaicPath = UIBezierPath()
        mosaicPath.move(to: CGPoint(x: 105, y: 140))
        mosaicPath.addLine(to: CGPoint(x: 195, y: 170))
        stack.appendMosaicStroke(DrawnPath(brush: brush, scale: 1, path: mosaicPath), index: 0)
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
        var result: EditorResult?
        
        func imageEditorDidCancel(_ editor: ImageEditorController) {
            
        }
        
        func imageEditor(_ editor: ImageEditorController, didFinishEditing result: EditorResult) {
            self.result = result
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
