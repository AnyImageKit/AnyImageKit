//
//  CaptureAPITests.swift
//  APITests
//
//  Created by 蒋惠 on 2021/11/17.
//  Copyright © 2021-2022 AnyImageKit.org. All rights reserved.
//

import XCTest
@testable import AnyImageKit

class CaptureAPITests: XCTestCase {

    let testImageCaptureControllerDelegate = TestImageCaptureControllerDelegate()
    let testCaptureViewControllerDelegate = TestCaptureViewControllerDelegate()
    let testImageKitDataTrackDelegate = TestImageKitDataTrackDelegate()
    
    func testOpen() {
        let capture = ImageCaptureController(options: .init(), delegate: testImageCaptureControllerDelegate)
        capture.trackDelegate = testImageKitDataTrackDelegate
    }

    func testCustomCaptureViewController() {
        var options = CaptureOptionsInfo()
        options.viewControllerFactory = { options in
            CustomCaptureViewController(options: options)
        }

        let capture = ImageCaptureController(options: options, delegate: testImageCaptureControllerDelegate)
        guard let controller = capture.viewControllers.first as? CustomCaptureViewController else {
            return XCTFail("The configured capture view controller factory was not used")
        }

        controller.delegate = testCaptureViewControllerDelegate
        XCTAssertEqual(controller.options.mediaOptions, options.mediaOptions)
        XCTAssertNotNil(controller.captureButton)
        XCTAssertNotNil(controller.cancelButton)
        XCTAssertNotNil(controller.switchCameraButton)
        XCTAssertNotNil(controller.tipsContentView)
        XCTAssertNotNil(controller.previewContentView)
        XCTAssertNotNil(controller.containerLayoutGuide)
        XCTAssertNotNil(controller.previewLayoutGuide)
        XCTAssertNotNil(controller.controlsLayoutGuide)
    }

    @MainActor
    func testDuoCompactPreview() throws {
        guard ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4" else {
            throw XCTSkip("Requires the iPhone Duo simulator")
        }
        for position in [CapturePosition.front, .back] {
            var options = CaptureOptionsInfo()
            options.preferredPositions = [position]
            let controller = LayoutOnlyCaptureController(options: options)
            let compact = CGSize(width: 466, height: 678)
            let pane = CGSize(width: 469, height: 669)
            controller.additionalSafeAreaInsets = UIEdgeInsets(top: 32, left: 22, bottom: 20, right: 12)
            for size in [compact, CGSize(width: 951, height: 669), pane, compact] {
                controller.view.frame = CGRect(origin: .zero, size: size)
                controller.view.setNeedsLayout()
                controller.view.layoutIfNeeded()
                controller.view.layoutIfNeeded()
                let preview = controller.previewLayoutGuide.layoutFrame
                let controls = controller.controlsLayoutGuide.layoutFrame
                XCTAssertFalse(preview.isEmpty)
                XCTAssertTrue(controller.view.bounds.contains(controls))
                if size == compact || size == pane {
                    XCTAssertEqual(controls.width, size.width, accuracy: 0.5)
                    XCTAssertEqual(controls.midX, size.width / 2, accuracy: 1)
                    XCTAssertEqual(controls.height, 88, accuracy: 1)
                    let safeBottom = controller.view.safeAreaLayoutGuide.layoutFrame.maxY
                    XCTAssertEqual(controls.maxY, safeBottom - 8, accuracy: 0.5)
                    let shutter = controller.captureButton.convert(controller.captureButton.bounds, to: controller.view)
                    XCTAssertEqual(shutter.midY, safeBottom - 8 - 44, accuracy: 0.5)
                    if position == .front {
                        XCTAssertEqual(preview.width, size.width, accuracy: 0.5)
                        XCTAssertEqual(preview.width / preview.height, 4.0 / 3.0, accuracy: 0.003)
                        let safeTop = controller.view.safeAreaLayoutGuide.layoutFrame.minY
                        let regionMidY = (safeTop + controls.minY - 12) / 2
                        XCTAssertGreaterThanOrEqual(preview.minY, safeTop - 0.5)
                        XCTAssertLessThanOrEqual(preview.maxY, controls.minY - 12 + 0.5)
                        XCTAssertEqual(preview.midY, regionMidY, accuracy: 1)
                        XCTAssertEqual(preview.midX, size.width / 2, accuracy: 1)
                        XCTAssertLessThan(preview.midY, size.height / 2)
                        XCTAssertLessThan(preview.maxY, controls.minY)
                        for recording in [true, false] {
                            controller.updateRecordingLayout(isRecording: recording)
                            controller.view.layoutIfNeeded()
                            XCTAssertEqual(controller.previewLayoutGuide.layoutFrame, preview)
                            XCTAssertEqual(controller.controlsLayoutGuide.layoutFrame, controls)
                        }
                    } else {
                        XCTAssertEqual(preview.height, size.height, accuracy: 0.5)
                        XCTAssertEqual(preview.width, size.height * 9 / 16, accuracy: 1)
                        XCTAssertEqual(preview.midX, size.width / 2, accuracy: 1)
                        XCTAssertEqual(preview.midY, size.height / 2, accuracy: 1)
                        let mask = try XCTUnwrap(controller.previewContentView.subviews.compactMap { $0 as? CapturePreviewMaskView }.first)
                        let photoHeight = mask.bottomMaskView.frame.minY - mask.topMaskView.frame.maxY
                        XCTAssertEqual(mask.bounds.width / photoHeight, 3.0 / 4.0, accuracy: 0.002)
                        for recording in [true, false] {
                            controller.updateRecordingLayout(isRecording: recording)
                            controller.view.layoutIfNeeded()
                            XCTAssertEqual(mask.alpha, recording ? 0 : 1)
                            XCTAssertEqual(controller.previewLayoutGuide.layoutFrame, preview)
                            XCTAssertEqual(controller.controlsLayoutGuide.layoutFrame, controls)
                        }
                    }
                } else if position == .front {
                    XCTAssertEqual(preview, controller.view.bounds)
                } else {
                    XCTAssertEqual(preview.width, size.height * 9 / 16, accuracy: 1)
                    XCTAssertEqual(preview.midX, size.width / 2, accuracy: 1)
                }
            }
        }
    }

    @MainActor
    func testStandardPhotoMask() throws {
        let preview = CapturePreviewView(frame: CGRect(x: 0, y: 0, width: 360, height: 640), options: .init())
        preview.setDisplayMode(.fillBounds, showsPhotoMask: true)
        preview.layoutIfNeeded()
        let mask = try XCTUnwrap(preview.subviews.compactMap { $0 as? CapturePreviewMaskView }.first)
        XCTAssertEqual(mask.frame, preview.bounds)
        XCTAssertEqual(mask.topMaskView.frame.height, 80, accuracy: 0.5)
        XCTAssertEqual(mask.bottomMaskView.frame.height, 80, accuracy: 0.5)
    }

    @MainActor
    func testPreviewDisplayModeRotation() throws {
        let preview = CapturePreviewView(frame: CGRect(x: 0, y: 0, width: 640, height: 360), options: .init())
        preview.setDisplayMode(.aspectFill(rotation: .degrees270), showsPhotoMask: true)
        preview.layoutIfNeeded()
        let mask = try XCTUnwrap(preview.subviews.compactMap { $0 as? CapturePreviewMaskView }.first)
        XCTAssertTrue(preview.clipsToBounds)
        XCTAssertEqual(mask.bounds.size, CGSize(width: 360, height: 640))
        XCTAssertEqual(mask.convert(mask.bounds, to: preview).size.width, 640, accuracy: 0.5)
        XCTAssertEqual(mask.convert(mask.bounds, to: preview).size.height, 360, accuracy: 0.5)
    }

    @MainActor
    func testDuoRegularRearRecordingMask() throws {
        guard ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] == "iPhone19,4" else {
            throw XCTSkip("Requires the iPhone Duo simulator")
        }
        let controller = LayoutOnlyCaptureController(options: .init())
        for size in [CGSize(width: 951, height: 669), CGSize(width: 669, height: 951)] {
            controller.view.frame = CGRect(origin: .zero, size: size)
            controller.view.setNeedsLayout()
            controller.view.layoutIfNeeded()
            controller.view.layoutIfNeeded()
            let preview = controller.previewLayoutGuide.layoutFrame
            let controls = controller.controlsLayoutGuide.layoutFrame
            let shutter = controller.captureButton.convert(controller.captureButton.bounds, to: controller.view)
            XCTAssertFalse(preview.intersects(controls))
            let mask = try XCTUnwrap(controller.previewContentView.subviews.compactMap { $0 as? CapturePreviewMaskView }.first)
            XCTAssertEqual(mask.bounds.width / mask.bounds.height, 9.0 / 16.0, accuracy: 0.002)
            XCTAssertEqual(mask.convert(mask.bounds, to: controller.view).width, preview.width, accuracy: 1)
            XCTAssertEqual(mask.convert(mask.bounds, to: controller.view).height, preview.height, accuracy: 1)
            let photoHeight = mask.bottomMaskView.frame.minY - mask.topMaskView.frame.maxY
            XCTAssertEqual(mask.bounds.width / photoHeight, 3.0 / 4.0, accuracy: 0.002)
            XCTAssertEqual(mask.topMaskView.bounds.height, mask.bottomMaskView.bounds.height, accuracy: 0.5)
            for recording in [true, false] {
                controller.updateRecordingLayout(isRecording: recording)
                controller.view.layoutIfNeeded()
                XCTAssertEqual(mask.alpha, recording ? 0 : 1)
                XCTAssertEqual(controller.previewLayoutGuide.layoutFrame, preview)
                XCTAssertEqual(controller.captureButton.convert(controller.captureButton.bounds, to: controller.view), shutter)
            }
        }
    }

    // Exercise the default constraints without requesting camera access.
    private final class LayoutOnlyCaptureController: CaptureViewController {
        override func viewDidLoad() {
            setupCaptureViews()
            setupCaptureConstraints()
        }
    }

    private final class CustomCaptureViewController: CaptureViewController {

        override func setupCaptureNavigation() {
            super.setupCaptureNavigation()
        }

        override func setupCaptureViews() {
            super.setupCaptureViews()
        }

        override func setupCaptureConstraints() {
            super.setupCaptureConstraints()
        }
    }

    class TestCaptureViewControllerDelegate: CaptureViewControllerDelegate {

        func captureDidCancel(_ capture: CaptureViewController) {

        }

        func capture(_ capture: CaptureViewController, didOutput mediaURL: URL, type: MediaType) {

        }
    }

    class TestImageCaptureControllerDelegate: ImageCaptureControllerDelegate {
        
        func imageCaptureDidCancel(_ capture: ImageCaptureController) {
            
        }
        
        func imageCapture(_ capture: ImageCaptureController, didFinishCapturing result: CaptureResult) {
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
            case .capture: break
            default: break
            }
        }
        
        func dataTrack(event: AnyImageEvent, userInfo: [AnyImageEventUserInfoKey : Any]) {
            switch event {
            case .capturePhoto: break
            case .captureVideo: break
            case .captureCancel: break
            case .captureSwitchCamera: break
            default: break
            }
        }
    }
    
    func testOption() {
        var option = CaptureOptionsInfo()
        option.mediaOptions = [.photo, .video]
        option.photoAspectRatio = .ratio1x1
        option.photoAspectRatio = .ratio4x3
        option.photoAspectRatio = .ratio16x9
        option.preferredPositions = [.back, .front]
        option.flashMode = .off
        option.flashMode = .on
        option.flashMode = .auto
        option.videoMaximumDuration = 0
        option.preferredPresets = [.hd1280x720_30, .hd1280x720_60, .hd1920x1080_30, .hd1920x1080_60, .hd3840x2160_30, .hd3840x2160_60]
        option.enableDebugLog = true
    }
    
    func testTheme() {
        let theme = CaptureTheme()
        
        theme[color: .primary] = .white
        theme[color: .focus] = .white
        
        theme[icon: .cameraSwitch] = UIImage()
        theme[icon: .captureSunlight] = UIImage()
        
        theme[string: .captureSwitchToFrontCamera] = ""
        theme[string: .captureSwitchToBackCamera] = ""
        theme[string: .captureTapForPhoto] = ""
        theme[string: .captureHoldForVideo] = ""
        theme[string: .captureHoldForVideoTapForPhoto] = ""
        
        theme.configurationLabel(for: .tips, configuration: { _ in })
        
        theme.configurationButton(for: .cancel, configuration: { _ in })
        theme.configurationButton(for: .switchCamera, configuration: { _ in })
    }
}
