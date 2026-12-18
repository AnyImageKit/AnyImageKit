//
//  VideoIOComponent.swift
//  AnyImageKit
//
//  Created by 刘栋 on 2019/7/22.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit
import AVFoundation
import CoreImage

protocol VideoIOComponentDelegate: AnyObject {
    
    func videoIODidChangeSubjectArea(_ component: VideoIOComponent)
    func videoIODidCapturePhoto(_ component: VideoIOComponent)
    func videoIO(_ component: VideoIOComponent, didOutput photoData: Data, fileType: FileType)
    func videoIO(_ component: VideoIOComponent, didUpdate property: VideoIOComponent.ObservableProperty)
    func videoIO(_ component: VideoIOComponent, didOutput sampleBuffer: CMSampleBuffer)
}

final class VideoIOComponent: DeviceIOComponent {
    
    weak var delegate: VideoIOComponentDelegate?
    
    private(set) var orientation: DeviceOrientation
    private(set) var position: CapturePosition
    private(set) var flashMode: CaptureFlashMode
    
    private lazy var photoContext: CIContext = {
        if let mtlDevice = MTLCreateSystemDefaultDevice() {
            return CIContext(mtlDevice: mtlDevice)
        } else {
            return CIContext()
        }
    }()
    private lazy var photoOutput: AVCapturePhotoOutput = AVCapturePhotoOutput()
    private lazy var videoOutput: AVCaptureVideoDataOutput = AVCaptureVideoDataOutput()
    private let workQueue = DispatchQueue(label: "org.AnyImageKit.DispatchQueue.VideoCapture")
    
    private let options: CaptureOptionsInfo
    private let wideSelfie: Bool
    
    init(session: AVCaptureSession, options: CaptureOptionsInfo, wideSelfie: Bool) {
        self.options = options
        self.wideSelfie = wideSelfie
        self.orientation = .portrait
        self.position = options.preferredPositions.first ?? .back
        self.flashMode = options.flashMode
        super.init()
        do {
            // Add device input
            try setupInput(session: session)
            
            // Add photo output, if needed
            setupPhotoOutput(session: session)
            
            // Add video output, if needed
            setupVideoOutput(session: session)
        } catch {
            _print(error)
        }
        addNotifications()
    }
    
    deinit {
        if let camera = device {
            removeObserver(from: camera)
        }
        removeNotifications()
    }
    
    override func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey : Any]?, context: UnsafeMutableRawPointer?) {
        switch keyPath {
        case #keyPath(AVCaptureDevice.lensPosition):
            if let value = change?[.newKey] as? Float {
                delegate?.videoIO(self, didUpdate: .lensPosition(value))
            }
        case #keyPath(AVCaptureDevice.isAdjustingFocus):
            if let value = change?[.newKey] as? Bool {
                delegate?.videoIO(self, didUpdate: .isAdjustingFocus(value))
            }
        case #keyPath(AVCaptureDevice.exposureDuration):
            if let value = change?[.newKey] as? CMTime {
                delegate?.videoIO(self, didUpdate: .exposureDuration(value))
            }
        case #keyPath(AVCaptureDevice.iso):
            if let value = change?[.newKey] as? Float {
                delegate?.videoIO(self, didUpdate: .iso(value))
            }
        case #keyPath(AVCaptureDevice.isAdjustingExposure):
            if let value = change?[.newKey] as? Bool {
                delegate?.videoIO(self, didUpdate: .isAdjustingExposure(value))
            }
        case #keyPath(AVCaptureDevice.deviceWhiteBalanceGains):
            if let value = change?[.newKey] as? NSValue, let maxWhiteBalanceGain = device?.maxWhiteBalanceGain {
                var whiteBalanceGains: AVCaptureDevice.WhiteBalanceGains = .init()
                value.getValue(&whiteBalanceGains)
                // For each channel in the whiteBalanceGains struct, only values between 1.0 and -maxWhiteBalanceGain are supported.
                let minWhiteBalanceGain: Float = 1.0
                whiteBalanceGains.redGain = max(min(whiteBalanceGains.redGain, maxWhiteBalanceGain), minWhiteBalanceGain)
                whiteBalanceGains.greenGain = max(min(whiteBalanceGains.greenGain, maxWhiteBalanceGain), minWhiteBalanceGain)
                whiteBalanceGains.blueGain = max(min(whiteBalanceGains.blueGain, maxWhiteBalanceGain), minWhiteBalanceGain)
                if let temperatureAndTintValues = device?.temperatureAndTintValues(for: whiteBalanceGains) {
                    let whiteBalance = CaptureWhiteBalance(temperatureAndTintValues)
                    delegate?.videoIO(self, didUpdate: .whiteBalance(whiteBalance))
                }
            }
        case #keyPath(AVCaptureDevice.isAdjustingWhiteBalance):
            if let value = change?[.newKey] as? Bool {
                delegate?.videoIO(self, didUpdate: .isAdjustingWhiteBalance(value))
            }
        default:
            break
        }
    }
}

// MARK: - Private
extension VideoIOComponent {
    
    private func addNotifications() {
        NotificationCenter.default.addObserver(self, selector: #selector(deviceSubjectAreaDidChange(_:)), name: .AVCaptureDeviceSubjectAreaDidChange, object: nil)
    }
    
    private func removeNotifications() {
        NotificationCenter.default.removeObserver(self, name: .AVCaptureDeviceSubjectAreaDidChange, object: nil)
    }
    
    private func addObserver(to device: AVCaptureDevice) {
        device.addObserver(self, forKeyPath: #keyPath(AVCaptureDevice.lensPosition), options: [.new], context: nil)
        device.addObserver(self, forKeyPath: #keyPath(AVCaptureDevice.isAdjustingFocus), options: [.new], context: nil)
        device.addObserver(self, forKeyPath: #keyPath(AVCaptureDevice.exposureDuration), options: [.new], context: nil)
        device.addObserver(self, forKeyPath: #keyPath(AVCaptureDevice.iso), options: [.new], context: nil)
        device.addObserver(self, forKeyPath: #keyPath(AVCaptureDevice.isAdjustingExposure), options: [.new], context: nil)
        device.addObserver(self, forKeyPath: #keyPath(AVCaptureDevice.deviceWhiteBalanceGains), options: [.new], context: nil)
        device.addObserver(self, forKeyPath: #keyPath(AVCaptureDevice.isAdjustingWhiteBalance), options: [.new], context: nil)
    }
    
    private func removeObserver(from device: AVCaptureDevice) {
        device.removeObserver(self, forKeyPath: #keyPath(AVCaptureDevice.lensPosition))
        device.removeObserver(self, forKeyPath: #keyPath(AVCaptureDevice.isAdjustingFocus))
        device.removeObserver(self, forKeyPath: #keyPath(AVCaptureDevice.exposureDuration))
        device.removeObserver(self, forKeyPath: #keyPath(AVCaptureDevice.iso))
        device.removeObserver(self, forKeyPath: #keyPath(AVCaptureDevice.isAdjustingExposure))
        device.removeObserver(self, forKeyPath: #keyPath(AVCaptureDevice.deviceWhiteBalanceGains))
        device.removeObserver(self, forKeyPath: #keyPath(AVCaptureDevice.isAdjustingWhiteBalance))
    }
    
    private func cameraConfiguration() -> (AVCaptureDevice, CapturePreset, AVCaptureDevice.Format)? {
        // The portrait connection rotates sensor frames by 90°. Both Duo layouts
        // use a wide selfie buffer, including Compact split-screen panes.
        if wideSelfie, position == .front,
           let camera = AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .front) {
            #if compiler(>=6.2) && !targetEnvironment(macCatalyst)
            if #available(iOS 26.0, *), options.mediaOptions.contains(.photo),
               options.photoAspectRatio == .ratio4x3,
               let (preset, format) = frontPhotoFormat(for: camera) {
                return (camera, preset, format)
            }
            #endif
            let presets = options.preferredPresets.map {
                CapturePreset(width: $0.height, height: $0.width, frameRate: $0.frameRate)
            }
            let (preset, formats) = camera.preferredConfigs(for: presets)
            // preferredConfigs may fall back to a regular 1280x720 preset.
            if preset.width < preset.height,
               let format = formats.max(by: { $0.videoFieldOfView < $1.videoFieldOfView }) {
                return (camera, preset, format)
            }
        }
        let discovery = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera],
                                                         mediaType: .video, position: position.rawValue)
        guard let camera = discovery.devices.first else { return nil }
        let (preset, formats) = camera.preferredConfigs(for: options.preferredPresets)
        guard let format = formats.last else { return nil }
        return (camera, preset, format)
    }

    #if compiler(>=6.2) && !targetEnvironment(macCatalyst)
    @available(iOS 26.0, *)
    private func frontPhotoFormat(for camera: AVCaptureDevice) -> (CapturePreset, AVCaptureDevice.Format)? {
        // Square sensor formats can supply 3:4 before the portrait connection
        // rotates the buffer. Compare the FOV of that crop, not the square format.
        var preferredRates: [Int32] = []
        for preset in options.preferredPresets where !preferredRates.contains(preset.frameRate) {
            preferredRates.append(preset.frameRate)
        }
        let corrected = camera.isGeometricDistortionCorrectionEnabled
        for rate in preferredRates {
            var best: (CapturePreset, AVCaptureDevice.Format)?
            var widest: Float = 0
            for format in camera.formats {
                let size = format.formatDescription.dimensions
                guard size.width == size.height,
                      format.supportedDynamicAspectRatios.contains(.ratio3x4),
                      format.videoSupportedFrameRateRanges.contains(where: {
                          $0.minFrameRate <= Double(rate) && Double(rate) <= $0.maxFrameRate
                      }) else { continue }
                let fov = format.videoFieldOfView(for: .ratio3x4, geometricDistortionCorrected: corrected)
                guard fov > 0 else { continue }
                if fov > widest || (fov == widest && size.width > (best?.0.width ?? 0)) {
                    best = (CapturePreset(width: size.width, height: size.height, frameRate: rate), format)
                    widest = fov
                }
            }
            if let best = best {
                return best
            }
        }
        return nil
    }
    #endif

    private func setupInput(session: AVCaptureSession) throws {
        guard let (camera, preset, format) = cameraConfiguration() else {
            _print("Can't find a compatible camera format")
            return
        }
        if camera == device, format == camera.activeFormat { return }
        _print("Use preset=\(preset), format=\(format)")
        let newInput = try AVCaptureDeviceInput(device: camera)
        if let oldInput = input { session.removeInput(oldInput) }
        guard session.canAddInput(newInput) else {
            if let oldInput = input, session.canAddInput(oldInput) { session.addInput(oldInput) }
            _print("Can't add video device input")
            return
        }
        session.addInput(newInput)
        input = newInput
        if let oldCamera = device { removeObserver(from: oldCamera) }
        addObserver(to: camera)
        device = camera

        // config after add input
        updateProperty { camera in
            camera.isSubjectAreaChangeMonitoringEnabled = true
            if camera.isSmoothAutoFocusSupported {
                camera.isSmoothAutoFocusEnabled = true
            }
            // set format
            camera.activeFormat = format
            #if compiler(>=6.2) && !targetEnvironment(macCatalyst)
            if #available(iOS 26.0, *), preset.width == preset.height,
               format.supportedDynamicAspectRatios.contains(.ratio3x4) {
                camera.setDynamicAspectRatio(.ratio3x4, completionHandler: nil)
            }
            #endif
            camera.activeVideoMinFrameDuration = CMTime(value: 1, timescale: CMTimeScale(preset.frameRate))
            camera.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: CMTimeScale(preset.frameRate))
        }
    }
    
    private func setupPhotoOutput(session: AVCaptureSession) {
        guard session.canAddOutput(photoOutput) else {
            _print("Can't add photo output")
            return
        }
        photoOutput.isHighResolutionCaptureEnabled = true
        // TODO: add live photo support
        photoOutput.isLivePhotoCaptureEnabled = false //photoOutput.isLivePhotoCaptureSupported
        session.addOutput(photoOutput)
        
        setupOutputConnection(photoOutput)
    }
    
    private func setupVideoOutput(session: AVCaptureSession) {
        guard session.canAddOutput(videoOutput) else {
            _print("Can't add video output")
            return
        }
        videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey : kCVPixelFormatType_32BGRA] as [String : Any]
        videoOutput.setSampleBufferDelegate(self, queue: workQueue)
        session.addOutput(videoOutput)
        
        setupOutputConnection(videoOutput)
    }
    
    private func setupOutputConnection(_ output: AVCaptureOutput) {
        // setup connection
        if let connection = output.connection(with: .video) {
            // Set video mirrored
            if connection.isVideoMirroringSupported {
                connection.isVideoMirrored = position == .front
            }
            // Set video orientation
            if connection.isVideoOrientationSupported {
                connection.videoOrientation = .portrait
            }
            // Set video stabilization
            if connection.isVideoStabilizationSupported {
                // Avoid reserving stabilization margins in the Duo selfie preview.
                let size = device?.activeFormat.formatDescription.dimensions
                let dynamicSelfie = device?.deviceType == .builtInUltraWideCamera && position == .front
                    && size?.width == size?.height
                connection.preferredVideoStabilizationMode = dynamicSelfie ? .off : .standard
            }
        }
    }
}

// MARK: - Actions
extension VideoIOComponent {
    
    @objc private func deviceSubjectAreaDidChange(_ sender: Notification) {
        delegate?.videoIODidChangeSubjectArea(self)
    }
}

// MARK: - Writer Settings
extension VideoIOComponent {
    
    var recommendedWriterSettings: [String: Any]? {
        return videoOutput.recommendedVideoSettingsForAssetWriter(writingTo: .mp4)
    }
}

// MARK: - Camera Setup
extension VideoIOComponent {
    
    func configureCamera(session: AVCaptureSession, position: CapturePosition) {
        let previous = self.position
        self.position = position
        do {
            try setupInput(session: session)
            self.position = device.map { CapturePosition(rawValue: $0.position) } ?? previous
            setupOutputConnection(photoOutput)
            setupOutputConnection(videoOutput)
        } catch {
            self.position = previous
            _print(error)
        }
    }
}

// MARK: - Zoom
extension VideoIOComponent {
    
    var zoomFactor: CGFloat {
        return device?.videoZoomFactor ?? 0
    }
    
    var minZoomFactor: CGFloat {
        return 1.0
    }
    
    var maxZoomFactor: CGFloat {
        let max = device?.activeFormat.videoMaxZoomFactor ?? 2.0
        return max > 6.0 ? 6.0 : max
    }

    func setZoomFactor(_ zoomFactor: CGFloat, ramping: Bool = false, withRate: Float = 1.0) {
        updateProperty { camera in
            guard zoomFactor >= 1, zoomFactor < camera.activeFormat.videoMaxZoomFactor else { return }
            if ramping {
                camera.ramp(toVideoZoomFactor: zoomFactor, withRate: withRate)
            } else {
                camera.videoZoomFactor = zoomFactor
            }
        }
    }
}

// MARK: - Focus
extension VideoIOComponent {
    
    func setFocus(mode: AVCaptureDevice.FocusMode) {
        updateProperty { camera in
            if camera.isFocusModeSupported(mode) {
                camera.focusMode = mode
            }
        }
    }
    
    func setFocus(point: CGPoint) {
        updateProperty { camera in
            guard !camera.isAdjustingFocus else { return }
            if camera.isFocusPointOfInterestSupported {
                camera.focusPointOfInterest = point
            }
        }
    }
}

// MARK: - Exposure
extension VideoIOComponent {
    
    func setExposure(mode: AVCaptureDevice.ExposureMode) {
        updateProperty { camera in
            if camera.isExposureModeSupported(mode) {
                camera.exposureMode = mode
            }
        }
    }
    
    func setExposure(point: CGPoint) {
        updateProperty { camera in
            guard !camera.isAdjustingExposure else { return }
            if camera.isExposurePointOfInterestSupported {
                camera.exposurePointOfInterest = point
            }
            camera.setExposureTargetBias(0.0, completionHandler: nil)
        }
    }
    
    var maxExposureTargetBias: Float {
        return device?.maxExposureTargetBias ?? 0
    }

    var minExposureTargetBias: Float {
        return device?.minExposureTargetBias ?? 0
    }
    
    var exposureTargetBias: Float {
        return device?.exposureTargetBias ?? 0
    }
    
    func setExposure(bias: Float) {
        updateProperty { camera in
            camera.setExposureTargetBias(bias, completionHandler: nil)
        }
    }
}

extension VideoIOComponent {
    
    func setWhiteBalance(mode: AVCaptureDevice.WhiteBalanceMode) {
        updateProperty { camera in
            if camera.isWhiteBalanceModeSupported(mode) {
                camera.whiteBalanceMode = mode
            }
        }
    }
}

// MARK: - Photo
extension VideoIOComponent {
    
    var canCapturePhoto: Bool {
        guard let connection = photoOutput.connection(with: .video) else { return false }
        return connection.isEnabled && connection.isActive
    }

    @discardableResult
    func capturePhoto(orientation: DeviceOrientation) -> Bool {
        guard canCapturePhoto else { return false }
        self.orientation = orientation
        let settings = AVCapturePhotoSettings()
        settings.flashMode = flashMode.rawValue
        photoOutput.capturePhoto(with: settings, delegate: self)
        return true
    }
}

// MARK: - AVCaptureVideoDataOutputSampleBufferDelegate
extension VideoIOComponent: AVCaptureVideoDataOutputSampleBufferDelegate {
    
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        delegate?.videoIO(self, didOutput: sampleBuffer)
    }
}

// MARK: - AVCapturePhotoCaptureDelegate
extension VideoIOComponent: AVCapturePhotoCaptureDelegate {
    
    func photoOutput(_ output: AVCapturePhotoOutput, didCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings) {
        delegate?.videoIODidCapturePhoto(self)
    }
    
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard let photoData = photo.fileDataRepresentation() else { return }
        export(photoData: photoData)
    }
    
    private func export(photoData: Data) {
        guard let source = CGImageSourceCreateWithData(photoData as CFData, nil) else { return }
        guard let metadata = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] else { return }
        // Orient to up
        guard let cgOrientation = metadata[kCGImagePropertyOrientation as String] as? Int32 else { return }
        guard let orientedImage: CIImage = CIImage(data: photoData)?.oriented(forExifOrientation: cgOrientation) else { return }
        // fixed capture orientation
        let fixedImage = orientedImage.oriented(forExifOrientation: orientation.exifOrientation)
        // Crop to expected aspect ratio
        let rect = options.photoAspectRatio.cropRect(in: fixedImage.extent)
        let croppedImage: CIImage = fixedImage.cropped(to: rect)
        guard let cgImage: CGImage = photoContext.createCGImage(croppedImage, from: rect) else { return }
        // Output
        guard let photoData = cgImage.jpegData(compressionQuality: 1.0) else { return }
        delegate?.videoIO(self, didOutput: photoData, fileType: .jpeg)
    }
}

extension VideoIOComponent {
    
    enum ObservableProperty: Equatable, CustomStringConvertible {
        // F
        case lensPosition(Float)
        case isAdjustingFocus(Bool)
        // E
        case exposureDuration(CMTime)
        case iso(Float)
        case isAdjustingExposure(Bool)
        // WB
        case whiteBalance(CaptureWhiteBalance)
        case isAdjustingWhiteBalance(Bool)
        
        var description: String {
            switch self {
            case .lensPosition(let value):
                return "Lens Position: \(String(format: "%.2f", value))"
            case .isAdjustingFocus(let value):
                return "Focusing: \(value)"
            case .exposureDuration(let value):
                return "Exposure Duration: \(String(format: "%.2f", value.seconds))"
            case .iso(let value):
                return "ISO: \(String(format: "%.0f", value))"
            case .isAdjustingExposure(let value):
                return "Exposing: \(value)"
            case .whiteBalance(let value):
                return "White Balance: TEMP \(String(format: "%.0f", value.temperature)), TINT \(String(format: "%.0f", value.tint))"
            case .isAdjustingWhiteBalance(let value):
                return "White Balancing: \(value)"
            }
        }
    }
}
