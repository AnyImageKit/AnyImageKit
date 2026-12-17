//
//  PickerUITests.swift
//  AnyImageKitUITests
//
//  Created by 蒋惠 on 2020/1/3.
//  Copyright © 2020-2022 AnyImageKit.org. All rights reserved.
//

import XCTest

class PickerUITests: XCTestCase {
    
    var app: XCUIApplication!
    
    override func setUp() {
        app = XCUIApplication()
        app.launchArguments = [
            "-inUITest",
            "-AppleLanguages",
            "(en)",
        ]
        app.launch()
        continueAfterFailure = false
    }

    /// 测试进出控制器
    func testExit() {
        openPreviewController()
        exitToHomeController()
        sleep(0.5)
        openPreviewController()
        exitPreviewControllerBySwipe()
        exitToHomeController()
    }
    
    /// 切换相册
    func testSwitchAlbum() {
        openAlbumController()
        selectLastAlbum()
        openAlbumController(false)
        selectAlbum(idx: 0)
    }
    
    /// 选择照片
    func testSelectPhoto() {
        openPreviewController()
        selectPhotoBySelectButton(count: 3)
        tapDoneButton()
        sleep(2.0)
        openOptionController()
        setOption("Use Original Image", value: nil)
        openPreviewController(false)
        selectPhotoByOriginalImage()
        exitPreviewController()
        tapDoneButton()
        sleep(2.0)
        openPreviewController()
        tapDoneButton()
    }
    
    /// 取消选择图片
    func testUnselectPhoto() {
        openPreviewController()
        selectPhotoBySelectButton(count: 3)
        exitPreviewController()
        let cells = app.collectionViews.children(matching: .cell)
        for i in cells.count-3..<cells.count {
            sleep(0.5)
            selectPhoto(idx: i)
            exitPreviewController()
        }
    }
    
    /// 在已选图片预览中测试跳转
    func testPreviewTool() {
        openPreviewController()
        selectPhotoBySelectButton(count: 3)
        exitPreviewController()
        app.buttons["Preview"].tap()
        sleep(0.5)
        let cells = app.collectionViews.element(boundBy: 1).cells
        for i in 0..<cells.count {
            sleep(0.5)
            cells.element(boundBy: i).tap()
        }
    }
    
    /// 测试预览时滑动
    func testSwipeInPreviewController() {
        openPreviewController()
        let collectionView = app.collectionViews.firstMatch
        for _ in 0...5 {
            collectionView.swipeRight()
        }
        for _ in 0...5 {
            collectionView.swipeLeft()
        }
    }
    
    /// 测试选择上限
    func testSelectLimit() {
        openOptionController()
        setOption("Select Limit", value: "2")
        openPreviewController(false)
        selectPhotoBySelectButton(count: 3)
        app.alerts["Alert"].scrollViews.otherElements.buttons["OK"].tap()
    }
    
    /// 测试播放视频
    func testPlayVideo() {
        openOptionController()
        setOption("Select Options", value: "Video")
        openPreviewController(false)
        app.collectionViews.firstMatch.tap()
        sleep(5.0)
    }
    
    /// 测试选择视频
    func testSelectVideo() {
        openOptionController()
        setOption("Select Options", value: "Video")
        openPreviewController(false)
        selectPhotoBySelectButton(count: 3)
        exitPreviewController()
        tapDoneButton()
    }
}

// MARK: - Function
extension PickerUITests {
    
    /// 点击完成
    func tapDoneButton() {
        app.buttons["Done"].firstMatch.tapAfter(0.5)
    }
    
    /// 切换相册
    func selectAlbum(idx: Int) {
        app.tables.cells.element(boundBy: idx).tapIfElementExists()
    }
    
    /// 选择最后一个相册
    func selectLastAlbum() {
        let cells = app.tables.cells
        cells.element(boundBy: cells.count-1).tap()
    }
    
    /// 选择照片
    func selectPhoto(idx: Int) {
        app.collectionViews.children(matching: .cell).element(boundBy: idx).tap() // Cell
        sleep(0.5)
        app.buttons.element(boundBy: 3).tap() // Select button
    }
    
    /// 通过选择按钮选择图片
    func selectPhotoBySelectButton(count: Int) {
        for i in 0..<count {
            app.buttons.element(boundBy: 3).tap() // Select button
            if i != count-1 {
                app.collectionViews.firstMatch.swipeRight()
            }
        }
    }
    
    /// 通过原图选择图片
    func selectPhotoByOriginalImage() {
        let app = XCUIApplication()
        app.buttons["Original image"].firstMatch.tap()
    }
    
    /// 设置配置项
    func setOption(_ option: String, value: String?) {
        app.tables.staticTexts[option].tap()
        if let value = value {
            app.alerts[option].scrollViews.otherElements.buttons[value].tap()
        }
    }
}

// MARK: - Open/Exit Controller
extension PickerUITests {
    
    /// 退回到主控制器
    func exitToHomeController() {
        exitPreviewController()
        exitPickerController()
        exitResultController()
        exitOptionController()
    }
    
    /// 退出结果控制器 - Example
    func exitResultController() {
        app.navigationBars.firstMatch.buttons["Picker"].tapIfElementExists()
    }
    
    /// 退出配置控制器
    func exitOptionController() {
        app.navigationBars.firstMatch.buttons["AnyImageKit"].tapIfElementExists()
    }
    
    /// 退出相册控制器
    func exitPickerController() {
        let bar = app.navigationBars.firstMatch
        if bar.exists {
            bar.buttons["Cancel"].tapIfElementExists()
        }
    }
    
    /// 退出预览控制器
    func exitPreviewController() {
        app.buttons["Back"].tapIfElementExists()
    }
    
    /// 滑动退出预览控制器
    func exitPreviewControllerBySwipe() {
        app.collectionViews.firstMatch.swipeDown()
    }
    
    /// 进入配置控制器
    func openOptionController(_ exit: Bool = true) {
        if exit {
            exitToHomeController()
        }
        app.tables.staticTexts["Picker"].tapIfElementExists()
    }
    
    /// 进入相册控制器
    func openPickerController(_ exit: Bool = true) {
        if exit {
            exitToHomeController()
        }
        openOptionController(exit)
        let bar = app.navigationBars["Picker"]
        bar.buttons["Open Picker"].tapIfElementExists()
    }
    
    /// 进入预览控制器
    func openPreviewController(_ exit: Bool = true) {
        if exit {
            exitToHomeController()
        }
        openPickerController(exit)
        let cells = app.collectionViews.children(matching: .cell)
        cells.element(boundBy: cells.count-1).tapIfElementExists()
        sleep(0.5)
    }
    
    /// 进入切换相册控制器
    func openAlbumController(_ exit: Bool = true) {
        if exit {
            exitToHomeController()
        }
        openPickerController(exit)
        let bar = app.navigationBars.firstMatch
        bar.buttons.element(boundBy: 1).tap()
    }
}

final class PhotoEditorRotationUITests: XCTestCase {
    private func waitForSize(_ app: XCUIApplication, _ size: CGSize) {
        let resized = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            app.windows.firstMatch.frame.size == size
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [resized], timeout: 5), .completed, "Expected \(size), got \(app.windows.firstMatch.frame.size)")
    }

    // A device orientation change can leave the window unchanged on a foldable.
    // Phone editors stay in portrait even when the host allows landscape.
    private func openEditor() -> (app: XCUIApplication, portrait: CGSize, landscape: CGSize) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)"]
        app.launch()
        let device = XCUIDevice.shared
        device.orientation = .landscapeLeft
        // iPad can report the previous frame while the orientation animation is running.
        func settledWindowSize() -> CGSize {
            var last = app.windows.firstMatch.frame.size
            var since = Date()
            let stable = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                let current = app.windows.firstMatch.frame.size
                if last != current {
                    last = current
                    since = Date()
                }
                return Date().timeIntervalSince(since) >= 0.6
            }, object: app)
            XCTAssertEqual(XCTWaiter.wait(for: [stable], timeout: 5), .completed)
            return last
        }
        let landscape = settledWindowSize()
        device.orientation = .portrait
        let portrait = settledWindowSize()
        let editor = app.cells.containing(.staticText, identifier: "ImageEditor").firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.tap()
        let open = app.buttons["Open Editor"]
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        open.tap()
        XCTAssertTrue(app.buttons["Crop"].waitForExistence(timeout: 10))
        waitForSize(app, portrait)
        return (app, portrait, UIDevice.current.userInterfaceIdiom == .phone ? portrait : landscape)
    }

    func testAdaptiveToolbars() throws {
        let (app, portrait, landscape) = openEditor()
        defer { XCUIDevice.shared.orientation = .portrait }
        func checkTools(_ size: CGSize) {
            let brush = app.buttons["Brush"].frame
            let crop = app.buttons["Crop"].frame
            let done = app.buttons["Done"].frame
            if size.width >= 740 {
                XCTAssertEqual(brush.midX, crop.midX, accuracy: 1)
                XCTAssertLessThan(done.midY, brush.midY)
            } else if size.width < 600 {
                XCTAssertEqual(brush.midY, crop.midY, accuracy: 1)
                XCTAssertEqual(done.midY, brush.midY, accuracy: 1)
            }
        }
        checkTools(portrait)
        app.buttons["Brush"].tap()
        XCUIDevice.shared.orientation = .landscapeLeft
        waitForSize(app, landscape)
        checkTools(landscape)
        XCTAssertTrue(app.buttons["Brush"].isSelected)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "Landscape"
        attachment.lifetime = .keepAlways
        add(attachment)
        app.buttons["Crop"].tap()
        XCTAssertTrue(app.buttons["Reset"].waitForExistence(timeout: 5))
        if landscape.width >= 600 {
            XCTAssertLessThan(app.buttons["Reset"].frame.midY, landscape.height / 4)
            XCTAssertEqual(app.buttons["Reset"].frame.midY, app.staticTexts["1:1"].frame.midY, accuracy: 2)
        }
    }

    func testHistoryControls() {
        let (app, _, _) = openEditor()
        let undo = app.buttons["Undo"]
        let redo = app.buttons["Redo"]
        func capture(_ name: String) {
            let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        XCTAssertFalse(undo.isEnabled)
        XCTAssertFalse(redo.isEnabled)
        capture("Initial")
        app.buttons["Brush"].tap()
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.45))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.55))
        start.press(forDuration: 0.1, thenDragTo: end)
        XCTAssertTrue(undo.isEnabled)
        XCTAssertFalse(redo.isEnabled)
        capture("Brush")
        app.buttons["Mosaic"].tap()
        end.press(forDuration: 0.1, thenDragTo: start)
        undo.tap()
        XCTAssertTrue(undo.isEnabled)
        XCTAssertTrue(redo.isEnabled)
        capture("Both")
        app.buttons["Crop"].tap()
        XCTAssertTrue(app.buttons["Reset"].waitForExistence(timeout: 5))
        XCTAssertFalse(undo.exists)
        let reset = app.buttons["Reset"].frame
        let window = app.windows.firstMatch.frame
        if window.width < 600 {
            XCTAssertGreaterThan(reset.midY, window.height * 0.75)
            XCTAssertLessThan(app.staticTexts["1:1"].frame.maxY, reset.minY)
        } else {
            XCTAssertLessThan(reset.midY, window.height / 4)
            XCTAssertEqual(reset.midY, app.staticTexts["1:1"].frame.midY, accuracy: 2)
        }
        capture("Crop")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(redo.waitForExistence(timeout: 5))
        redo.tap()
        XCTAssertFalse(redo.isEnabled)
        undo.tap()
        undo.tap()
        XCTAssertFalse(undo.isEnabled)
        XCTAssertTrue(redo.isEnabled)
    }

    func testCancelRestoresSelectedRatio() {
        let (app, _, _) = openEditor()
        let crop = app.buttons["Crop"]
        let portrait = app.staticTexts["9:16"]
        let square = app.staticTexts["1:1"]

        func select(_ ratio: XCUIElement, towardEnd: Bool = false) {
            // The editor ignores taps during crop entry and ratio changes.
            let selected = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                if ratio.isSelected { return true }
                if !ratio.isHittable {
                    let ratios = app.collectionViews["EditorCropRatios"]
                    if towardEnd { ratios.swipeLeft() } else { ratios.swipeRight() }
                    return false
                }
                ratio.tap()
                return false
            }, object: ratio)
            XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed)
        }
        crop.tap()
        select(portrait, towardEnd: true)
        app.buttons["Done"].tap()
        crop.tap()
        select(square)
        app.buttons["Cancel"].tap()
        crop.tap()
        XCTAssertTrue(portrait.isSelected)
        select(square)
    }

    func testFixedWindowKeepsEditorUsable() throws {
        let (app, portrait, landscape) = openEditor()
        try XCTSkipUnless(portrait == landscape, "Window changes size on rotation")
        checkTextInput(app, landscape: landscape)
        XCUIDevice.shared.orientation = .portrait
        checkCrop(app, portrait: portrait, landscape: landscape)
    }

    func testRotateWhileEnteringText() throws {
        let (app, portrait, landscape) = openEditor()
        try XCTSkipIf(portrait == landscape, "Covered by the fixed-window test")
        checkTextInput(app, landscape: landscape)
    }

    private func checkTextInput(_ app: XCUIApplication, landscape: CGSize) {
        defer { XCUIDevice.shared.orientation = .portrait }
        let input = app.buttons["Input text"]
        XCTAssertTrue(input.waitForExistence(timeout: 10))
        input.tap()
        let text = app.textViews.firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        let message = "Editing a photo on iPhone Duo"
        text.typeText(message)
        let initialFrame = text.frame
        func captureText(_ name: String) {
            let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        captureText("Text before rotation")
        XCUIDevice.shared.orientation = .landscapeLeft
        waitForSize(app, landscape)
        XCTAssertEqual(text.value as? String, message)
        captureText("Text after rotation before typing")
        if initialFrame.width < 420 && text.frame.width > 600 {
            XCTAssertLessThan(text.frame.height, initialFrame.height)
        }
        text.typeText(" again")
        XCTAssertEqual(text.value as? String, message + " again")
        app.windows.firstMatch.buttons["Done"].tap()
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Crop"].isHittable)
    }

    func testOpenEditorCropAndRotateDevice() throws {
        let (app, portrait, landscape) = openEditor()
        try XCTSkipIf(portrait == landscape, "Fixed window cannot exercise resizing")
        checkCrop(app, portrait: portrait, landscape: landscape)
    }

    private func checkCrop(_ app: XCUIApplication, portrait: CGSize, landscape: CGSize) {
        defer { XCUIDevice.shared.orientation = .portrait }
        let crop = app.buttons["Crop"]
        crop.tap()
        XCTAssertTrue(app.buttons["Reset"].waitForExistence(timeout: 5))
        XCUIDevice.shared.orientation = .landscapeLeft
        waitForSize(app, landscape)
        XCTAssertTrue(app.buttons["Reset"].isHittable)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "Photo editor crop after device rotation"
        attachment.lifetime = .keepAlways
        add(attachment)

        app.buttons["Done"].tap()
        XCTAssertTrue(crop.waitForExistence(timeout: 5))
        XCUIDevice.shared.orientation = .portrait
        waitForSize(app, portrait)
        XCTAssertTrue(crop.isHittable)
        app.buttons["Done"].tap()
        let editorClosed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: crop)
        XCTAssertEqual(XCTWaiter.wait(for: [editorClosed], timeout: 8), .completed)
    }
}
