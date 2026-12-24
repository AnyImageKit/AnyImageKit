//
//  PickerAPITests.swift
//  APITests
//
//  Created by 蒋惠 on 2021/11/17.
//  Copyright © 2021-2022 AnyImageKit.org. All rights reserved.
//

import XCTest
import ObjectiveC
@testable import AnyImageKit

class PickerAPITests: XCTestCase {

    let testImagePickerControllerDelegate = TestImagePickerControllerDelegate()
    let testImageKitDataTrackDelegate = TestImageKitDataTrackDelegate()
    
    func testOpen() {
        let picker = ImagePickerController(options: .init(), delegate: testImagePickerControllerDelegate)
        picker.trackDelegate = testImageKitDataTrackDelegate
    }

    @MainActor
    func testPickerPreviewFitsImagesInsideDuoViewport() {
        let browser = PhotoPreviewController(
            manager: PickerManager(),
            sourceType: .album,
            assetProvider: PickerArrayAssetProvider(assets: []),
            options: .init(),
            browserDelegate: TestBrowserControllerDelegate()
        )
        let host = UIView()
        let guide = UILayoutGuide()
        host.addLayoutGuide(guide)
        let preview = SizedBrowserPhotoPreviewView(guide)
        host.addSubview(preview)
        preview.update(options: browser.options)

        let imageSizes: [CGSize] = [
            CGSize(width: 4032, height: 3024),
            CGSize(width: 3024, height: 4032),
            CGSize(width: 666, height: 5967),
            CGSize(width: 5967, height: 666)
        ]
        let viewports: [(CGSize, [Bool])] = [
            (CGSize(width: 951, height: 669), [false, false, false, true]),
            (CGSize(width: 669, height: 951), [true, true, false, true])
        ]

        for (imageIndex, imageSize) in imageSizes.enumerated() {
            preview.testImageSize = imageSize
            for (viewport, fillsWidth) in viewports {
                preview.frame.size = viewport
                preview.layoutIfNeeded()

                let frame = preview.imageView.frame
                XCTAssertLessThanOrEqual(frame.width, viewport.width + 0.001)
                XCTAssertLessThanOrEqual(frame.height, viewport.height + 0.001)
                XCTAssertEqual(frame.width / frame.height, imageSize.width / imageSize.height, accuracy: 0.001)
                XCTAssertEqual(frame.midX, viewport.width / 2, accuracy: 0.001)
                XCTAssertEqual(frame.midY, viewport.height / 2, accuracy: 0.001)
                if fillsWidth[imageIndex] {
                    XCTAssertEqual(frame.width, viewport.width, accuracy: 0.001)
                } else {
                    XCTAssertEqual(frame.height, viewport.height, accuracy: 0.001)
                }
            }
        }
    }

    @MainActor
    func testStandaloneBrowserSupportsRotationAndFitsViewport() {
        let options = BrowserOptionsInfo()
        XCTAssertTrue(options.fitsImageToViewport)

        let browser = BrowserController(options: options, delegate: TestBrowserControllerDelegate())
        XCTAssertTrue(browser.shouldAutorotate)
        XCTAssertEqual(browser.supportedInterfaceOrientations, .all)

        browser.loadViewIfNeeded()
        browser.view.frame = CGRect(x: 0, y: 0, width: 951, height: 669)
        browser.view.setNeedsLayout()
        browser.view.layoutIfNeeded()

        if #available(iOS 26.0, *), !options.designRequiresCompatibility {
            XCTAssertEqual(browser.closeButton.bounds.size, CGSize(width: 44, height: 44))
            XCTAssertNotNil(browser.closeButton.configuration)
        } else {
            XCTAssertEqual(browser.closeButton.bounds.size, CGSize(width: 35, height: 35))
        }
    }

    @MainActor
    func testBrowserLayoutAvoidsEdgeOcclusionsWithoutAffectingCenteredIsland() {
        let bounds = CGRect(x: 0, y: 0, width: 466, height: 678)
        let insets = UIEdgeInsets(top: 24, left: 0, bottom: 34, right: 0)

        let leftCamera = CGRect(x: 16, y: 12, width: 52, height: 44)
        let leftLayout = BrowserLayout(bounds: bounds, safeArea: insets, isLiquidGlass: true, occlusions: [leftCamera])
        XCTAssertEqual(leftLayout.topArea.minX, leftCamera.maxX + 8)
        XCTAssertEqual(leftLayout.closeButtonFrame(isRTL: false).minX, leftCamera.maxX + 8)

        let rightCamera = CGRect(x: 392, y: 12, width: 52, height: 44)
        let rightLayout = BrowserLayout(bounds: bounds, safeArea: insets, isLiquidGlass: true, occlusions: [rightCamera])
        XCTAssertEqual(rightLayout.topArea.maxX, rightCamera.minX - 8)
        XCTAssertEqual(rightLayout.closeButtonFrame(isRTL: true).maxX, rightCamera.minX - 8)

        let centeredIsland = CGRect(x: 170, y: 11, width: 126, height: 37)
        let islandLayout = BrowserLayout(bounds: bounds, safeArea: insets, isLiquidGlass: true, occlusions: [centeredIsland])
        XCTAssertEqual(islandLayout.topArea.minX, 16)
        XCTAssertEqual(islandLayout.topArea.maxX, bounds.maxX - 16)
    }

    @MainActor
    func testBrowserVideoPreviewCapsControlWidthOnWideDuoViewport() {
        let host = UIView(frame: CGRect(x: 0, y: 0, width: 951, height: 669))
        let guide = UILayoutGuide()
        host.addLayoutGuide(guide)
        NSLayoutConstraint.activate([
            guide.topAnchor.constraint(equalTo: host.topAnchor),
            guide.bottomAnchor.constraint(equalTo: host.bottomAnchor),
            guide.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            guide.trailingAnchor.constraint(equalTo: host.trailingAnchor)
        ])

        let options = BrowserOptionsInfo()
        let videoPreview = BrowserVideoPreviewView(guide)
        host.addSubview(videoPreview)
        videoPreview.frame = host.bounds
        videoPreview.update(options: options)
        host.setNeedsLayout()
        host.layoutIfNeeded()

        XCTAssertEqual(videoPreview.controlsContainerView.bounds.width, BrowserLayout.videoControlMaxWidth, accuracy: 0.5)
        XCTAssertEqual(videoPreview.controlsContainerView.center.x, host.bounds.midX, accuracy: 0.5)
        XCTAssertEqual(videoPreview.playPauseButton.center.y, videoPreview.progress.center.y, accuracy: 0.5)
        XCTAssertEqual(videoPreview.muteUnmuteButton.center.y, videoPreview.progress.center.y, accuracy: 0.5)
        XCTAssertLessThan(videoPreview.playPauseButton.frame.maxX, videoPreview.progress.frame.minX)
        XCTAssertLessThan(videoPreview.progress.frame.maxX, videoPreview.muteUnmuteButton.frame.minX)

        host.frame.size = CGSize(width: 390, height: 844)
        videoPreview.frame = host.bounds
        host.setNeedsLayout()
        host.layoutIfNeeded()

        XCTAssertEqual(videoPreview.controlsContainerView.bounds.width, 358, accuracy: 0.5)
    }

    private final class SizedBrowserPhotoPreviewView: BrowserPhotoPreviewView {
        var testImageSize = CGSize.zero
        override var imageSize: CGSize { testImageSize }
    }

    private final class TestBrowserControllerDelegate: BrowserControllerDelegate {}

    @MainActor
    func testDuoColumnCountFollowsPickerBounds() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4")

        let manager = PickerManager()
        manager.options.columnNumber = 4
        let picker = AssetPickerViewController(manager: manager)
        picker.loadViewIfNeeded()

        // The unfolded Duo display measures 669 × 951 points at 3× scale.
        picker.view.frame = CGRect(x: 0, y: 0, width: 669, height: 951)
        picker.view.setNeedsLayout()
        picker.view.layoutIfNeeded()
        XCTAssertEqual(picker.section.columnCount, 5)

        picker.view.frame.size = CGSize(width: 951, height: 669)
        picker.view.setNeedsLayout()
        picker.view.layoutIfNeeded()
        XCTAssertEqual(picker.section.columnCount, 6)

        picker.view.frame.size = CGSize(width: 669, height: 500)
        picker.view.setNeedsLayout()
        picker.view.layoutIfNeeded()
        XCTAssertEqual(picker.section.columnCount, 5)

        picker.view.frame.size.width = 500
        picker.view.setNeedsLayout()
        picker.view.layoutIfNeeded()
        XCTAssertEqual(picker.section.columnCount, 4)

        picker.view.frame.size = CGSize(width: 951, height: 669)
        manager.options.autoCalculateColumnNumber = false
        picker.view.setNeedsLayout()
        picker.view.layoutIfNeeded()
        XCTAssertEqual(picker.section.columnCount, 4)
    }

    @MainActor
    func testZoomDeltaPreservesAdaptiveColumnCount() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4")

        let manager = PickerManager()
        manager.options.columnNumber = 4
        let picker = AssetPickerViewController(manager: manager)
        picker.loadViewIfNeeded()

        picker.view.frame = CGRect(x: 0, y: 0, width: 951, height: 669)
        picker.view.setNeedsLayout()
        picker.view.layoutIfNeeded()
        XCTAssertEqual(picker.section.columnCount, 6)

        picker.changeLGColumnNumber(by: -1)
        XCTAssertEqual(picker.section.columnCount, 5)
        XCTAssertTrue(manager.options.autoCalculateColumnNumber)

        picker.view.frame.size = CGSize(width: 669, height: 951)
        picker.view.setNeedsLayout()
        picker.view.layoutIfNeeded()
        XCTAssertEqual(picker.section.columnCount, 4)

        picker.view.frame.size = CGSize(width: 390, height: 844)
        picker.view.setNeedsLayout()
        picker.view.layoutIfNeeded()
        XCTAssertEqual(picker.section.columnCount, 3)

        picker.view.frame.size = CGSize(width: 951, height: 669)
        picker.view.setNeedsLayout()
        picker.view.layoutIfNeeded()
        XCTAssertEqual(picker.section.columnCount, 5)
    }

    @MainActor
    func testLiquidGlassToolBarPassesThroughEmptyTouches() {
        let manager = PickerManager()
        manager.options.selectOptions = [.photo]
        let picker = AssetPickerViewController(manager: manager)
        picker.loadViewIfNeeded()
        picker.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        picker.view.setNeedsLayout()
        picker.view.layoutIfNeeded()

        let centerPoint = CGPoint(x: picker.lgView.toolBar.bounds.midX, y: picker.lgView.toolBar.bounds.midY)
        XCTAssertNil(picker.lgView.toolBar.hitTest(centerPoint, with: nil))
    }

    @MainActor
    func testPreviewLGToolBarExpandsForLongTitle() {
        var options = PickerOptionsInfo()
        options.allowUseOriginalImage = true
        options.theme[string: .pickerOriginalImage] = "Original Image"

        let toolBar = PreviewLGToolBar(frame: CGRect(x: 0, y: 0, width: 390, height: 56))
        toolBar.update(options: options)
        toolBar.setShowsOriginal(true)
        toolBar.setNeedsLayout()
        toolBar.layoutIfNeeded()

        XCTAssertGreaterThan(toolBar.originalButton.bounds.width, 82)
    }

    class TestImagePickerControllerDelegate: ImagePickerControllerDelegate {
        
        func imagePickerDidCancel(_ picker: ImagePickerController) {
            
        }
        
        func imagePicker(_ picker: ImagePickerController, didFinishPicking result: PickerResult) {
            let _ = result.assets
            let _ = result.useOriginalImage
        }
    }
    
    class TestImageKitDataTrackDelegate: ImageKitDataTrackDelegate {
        
        func dataTrack(page: AnyImagePage, state: AnyImagePageState) {
            switch page {
            case .pickerAlbum: break
            case .pickerAsset: break
            case .pickerPreview: break
            default: break
            }
        }
        
        func dataTrack(event: AnyImageEvent, userInfo: [AnyImageEventUserInfoKey : Any]) {
            switch event {
            case .pickerCancel: break
            case .pickerDone: break
            case .pickerSelect: break
            case .pickerSwitchAlbum: break
            case .pickerPreview: break
            case .pickerEdit: break
            case .pickerOriginalImage: break
            case .pickerBackInPreview: break
            case .pickerLimitedLibrary: break
            case .pickerTakePhoto: break
            case .pickerTakeVideo: break
            default: break
            }
        }
    }
    
    func testOption() {
        var option = PickerOptionsInfo()
        option.selectLimit = 0
        option.columnNumber = 0
        option.autoCalculateColumnNumber = true
        option.photoMaxWidth = 0
        option.largePhotoMaxWidth = 0
        option.allowUseOriginalImage = true
        option.albumOptions = [.smart, .userCreated]
        option.selectOptions = [.photo, .video, .photoGIF, .photoLive]
        option.selectionTapAction = .preview
        option.selectionTapAction = .openEditor
        option.selectionTapAction = .quickPick
        option.orderByDate = .asc
        option.orderByDate = .desc
        option.preselectAssets = []
        option.disableRules = []
        option.enableDebugLog = true
        option.saveEditedAsset = true
        option.editorOptions = [.photo]
        option.useSameEditorOptionsInCapture = true
    }
    
    func testTheme() {
        let theme = PickerTheme(style: .auto)
        
        theme[color: .primary] = .white
        theme[color: .text] = .white
        theme[color: .subText] = .white
        theme[color: .toolBar] = .white
        theme[color: .background] = .white
        theme[color: .selectedCell] = .white
        theme[color: .separatorLine] = .white
        
        theme[icon: .albumArrow] = UIImage()
        theme[icon: .arrowRight] = UIImage()
        theme[icon: .camera] = UIImage()
        theme[icon: .checkOff] = UIImage()
        theme[icon: .checkOn] = UIImage()
        theme[icon: .iCloud] = UIImage()
        theme[icon: .livePhoto] = UIImage()
        theme[icon: .livePhotoSlash] = UIImage()
        theme[icon: .photoEdited] = UIImage()
        theme[icon: .pickerCircle] = UIImage()
        theme[icon: .returnButton] = UIImage()
        theme[icon: .returnButtonLiquidGlass] = UIImage()
        theme[icon: .video] = UIImage()
        theme[icon: .videoPlay] = UIImage()
        theme[icon: .warning] = UIImage()
        
        theme[string: .pickerOriginalImage] = ""
        theme[string: .pickerSelectPhoto] = ""
        theme[string: .pickerUnselectPhoto] = ""
        theme[string: .pickerTakePhoto] = ""
        theme[string: .pickerSelectMaximumOfPhotos] = ""
        theme[string: .pickerSelectMaximumOfVideos] = ""
        theme[string: .pickerSelectMaximumOfPhotosOrVideos] = ""
        theme[string: .pickerDownloadingFromiCloud] = ""
        theme[string: .pickerFetchFailedPleaseRetry] = ""
        theme[string: .pickerA11ySwitchAlbumTips] = ""
        theme[string: .pickerLimitedPhotosPermissionTips] = ""
        
        theme.configurationLabel(for: .permissionLimitedTips, configuration: { _ in })
        theme.configurationLabel(for: .permissionDeniedTips, configuration: { _ in })
        theme.configurationLabel(for: .albumTitle, configuration: { _ in })
        theme.configurationLabel(for: .albumCellTitle, configuration: { _ in })
        theme.configurationLabel(for: .albumCellSubTitle, configuration: { _ in })
        theme.configurationLabel(for: .assetCellVideoDuration, configuration: { _ in })
        theme.configurationLabel(for: .assetCellGIFMark, configuration: { _ in })
        theme.configurationLabel(for: .selectedNumber, configuration: { _ in })
        theme.configurationLabel(for: .selectedNumberInPreview, configuration: { _ in })
        theme.configurationLabel(for: .livePhotoMark, configuration: { _ in })
        theme.configurationLabel(for: .loadingFromiCloudTips, configuration: { _ in })
        theme.configurationLabel(for: .loadingFromiCloudProgress, configuration: { _ in })
        
        theme.configurationButton(for: .preview, configuration: { _ in })
        theme.configurationButton(for: .edit, configuration: { _ in })
        theme.configurationButton(for: .originalImage, configuration: { _ in })
        theme.configurationButton(for: .done, configuration: { _ in })
        theme.configurationButton(for: .backInPreview, configuration: { _ in })
        theme.configurationButton(for: .goSettings, configuration: { _ in })
        
        theme.configurationBarButton(for: .close, configuration: { _ in })
        theme.configurationBarButton(for: .done, configuration: { _ in })
        theme.configurationBarButton(for: .preview, configuration: { _ in })
        theme.configurationBarButton(for: .more, configuration: { _ in })
        
        theme.configurationGlassButton(for: .album, configuration: { _ in })
        theme.configurationGlassButton(for: .limitedPermission, configuration: { _ in })
        theme.configurationGlassButton(for: .edit, configuration: { _ in })
        theme.configurationGlassButton(for: .originalImage, configuration: { _ in })
        theme.configurationGlassButton(for: .done, configuration: { _ in })
        theme.configurationGlassButton(for: .back, configuration: { _ in })
        theme.configurationGlassButton(for: .select, configuration: { _ in })
    }
    
    func testGlassButtonConfigurationIsLastWriter() {
        guard #available(iOS 26.0, *) else { return }
        
        let theme = PickerTheme(style: .light)
        theme[string: .pickerA11ySwitchAlbumTips] = "Album %@"
        theme.configurationGlassButton(for: .album) { button in
            button.menu = nil
            button.showsMenuAsPrimaryAction = false
            button.accessibilityLabel = "custom-album"
            var config = button.configuration ?? .clearGlass()
            config.title = "pinned-album"
            button.configuration = config
        }
        theme.configurationGlassButton(for: .limitedPermission) { button in
            button.accessibilityLabel = "custom-limited"
            var config = button.configuration ?? .glass()
            config.title = "pinned-limited"
            button.configuration = config
        }
        let checkOff = UIImage(systemName: "circle")
        let checkOn = UIGraphicsImageRenderer(size: CGSize(width: 16, height: 16)).image { context in
            UIColor.black.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 16, height: 16))
        }.withRenderingMode(.alwaysTemplate)
        let primaryColor = UIColor.magenta
        theme[color: .primary] = primaryColor
        theme[icon: .checkOff] = checkOff
        theme[icon: .checkOn] = checkOn
        theme.configurationGlassButton(for: .originalImage) { button in
            var config = button.configuration ?? .glass()
            config.image = UIImage(systemName: "xmark")
            button.configuration = config
        }
        theme.configurationGlassButton(for: .select) { button in
            button.accessibilityIdentifier = "select-configured"
            button.accessibilityLabel = "custom-select"
        }
        var options = PickerOptionsInfo()
        options.theme = theme
        
        let view = AssetLGView(frame: .zero)
        view.update(options: options)
        let albumMenu = UIMenu(title: "albums", children: [])
        view.albumButton.menu = albumMenu
        view.albumButton.showsMenuAsPrimaryAction = true
        view.setAlbumTitle("Trip")
        XCTAssertEqual(view.albumButton.configuration?.title, "Trip")
        XCTAssertEqual(view.albumButton.accessibilityLabel, "Album Trip")
        XCTAssertTrue(view.albumButton.showsMenuAsPrimaryAction)
        XCTAssertEqual(view.albumButton.menu?.title, "albums")
        XCTAssertEqual(view.limitedButton.accessibilityLabel, "custom-limited")
        
        view.collapseLimitedButtonTitle()
        XCTAssertEqual(view.limitedButton.accessibilityLabel, "custom-limited")
        XCTAssertNil(view.limitedButton.configuration?.title)
        
        let selectButton = NumberCircleLGButton(type: .system)
        selectButton.configuration = .glass()
        selectButton.update(options: options)
        selectButton.setNum(2, isSelected: true, animated: false)
        XCTAssertEqual(selectButton.accessibilityIdentifier, "select-configured")
        XCTAssertEqual(selectButton.accessibilityLabel, "custom-select")
        
        let toolBar = PreviewLGToolBar(frame: .zero)
        toolBar.update(options: options)
        XCTAssertEqual(toolBar.editButton.configuration?.titleTextAttributesTransformer?(AttributeContainer()).font, .systemFont(ofSize: 18))
        XCTAssertEqual(toolBar.originalButton.configuration?.titleTextAttributesTransformer?(AttributeContainer()).font, .systemFont(ofSize: 16))
        XCTAssertTrue(toolBar.originalButton.configuration?.image === checkOff)
        toolBar.setOriginalSelected(true)
        let selectedImage = toolBar.originalButton.configuration?.image
        let expectedImage = checkOn.withTintColor(primaryColor, renderingMode: .alwaysOriginal)
        XCTAssertEqual(selectedImage?.renderingMode, .alwaysOriginal)
        XCTAssertEqual(selectedImage?.pngData(), expectedImage.pngData())
        XCTAssertEqual(toolBar.originalButton.configuration?.baseForegroundColor, theme[color: .text])
        toolBar.setOriginalSelected(false)
        XCTAssertTrue(toolBar.originalButton.configuration?.image === checkOff)
        XCTAssertEqual(toolBar.doneButton.configuration?.titleTextAttributesTransformer?(AttributeContainer()).font, .systemFont(ofSize: 18, weight: .bold))
    }
    
    func testGlassButtonConfigurationRespectsCompatibilityMode() {
        guard #available(iOS 26.0, *) else { return }
        
        BundleInfoDictionaryStub.compatibility = true
        BundleInfoDictionaryStub.swizzle()
        defer {
            BundleInfoDictionaryStub.swizzle()
            BundleInfoDictionaryStub.compatibility = nil
        }
        
        let theme = PickerTheme(style: .light)
        theme.configurationGlassButton(for: .album) { button in
            button.accessibilityIdentifier = "album-ran"
        }
        theme.configurationGlassButton(for: .limitedPermission) { button in
            button.accessibilityIdentifier = "limited-ran"
        }
        var options = PickerOptionsInfo()
        options.theme = theme
        
        let view = AssetLGView(frame: .zero)
        view.update(options: options)
        view.setAlbumTitle("Trip")
        view.collapseLimitedButtonTitle()
        
#if compiler(>=6.4)
        if #available(iOS 27.0, *) {
            XCTAssertFalse(options.designRequiresCompatibility)
            XCTAssertEqual(view.albumButton.accessibilityIdentifier, "album-ran")
            XCTAssertEqual(view.limitedButton.accessibilityIdentifier, "limited-ran")
            return
        }
#endif
        XCTAssertTrue(options.designRequiresCompatibility)
        XCTAssertNil(view.albumButton.accessibilityIdentifier)
        XCTAssertNil(view.limitedButton.accessibilityIdentifier)
        XCTAssertEqual(view.albumButton.title(for: .normal), "Trip")
    }
}

private enum BundleInfoDictionaryStub {
    static var compatibility: Bool?
    private static var didSwizzle = false
    
    static func swizzle() {
        let original = class_getInstanceMethod(Bundle.self, #selector(Bundle.object(forInfoDictionaryKey:)))
        let stub = class_getInstanceMethod(Bundle.self, #selector(Bundle.aik_test_object(forInfoDictionaryKey:)))
        guard let original, let stub else { return }
        if !didSwizzle {
            method_exchangeImplementations(original, stub)
            didSwizzle = true
        } else {
            method_exchangeImplementations(original, stub)
            didSwizzle = false
        }
    }
}

private extension Bundle {
    @objc func aik_test_object(forInfoDictionaryKey key: String) -> Any? {
        if key == "UIDesignRequiresCompatibility", let compatibility = BundleInfoDictionaryStub.compatibility {
            return compatibility
        }
        return aik_test_object(forInfoDictionaryKey: key)
    }
}
