//
//  Capture.swift
//  AnyImageKit
//
//  Created by 刘栋 on 2019/7/22.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import AVFoundation
import UIKit

protocol CaptureDelegate: AnyObject {
    
    func captureDidCapturePhoto(_ capture: Capture)
    func captureDidChangeSubjectArea(_ capture: Capture)
    func capture(_ capture: Capture, didUpdate audioProperty: AudioIOComponent.ObservableProperty)
    func capture(_ capture: Capture, didUpdate videoProperty: VideoIOComponent.ObservableProperty)
    func capture(_ capture: Capture, didOutput photoData: Data, fileType: FileType)
    func capture(_ capture: Capture, didOutput sampleBuffer: CMSampleBuffer, type: CaptureBufferType)
}

final class Capture {
    
    weak var delegate: CaptureDelegate?
    
    private let options: CaptureOptionsInfo
    private let sessionQueue = DispatchQueue(label: "org.AnyImageKit.Capture.session")
    private let session: AVCaptureSession
    private let audioIO: AudioIOComponent
    private let videoIO: VideoIOComponent
    
    var orientation: DeviceOrientation = .portrait
    // The UI changes cameras on the main thread while video arrives on a
    // separate output queue.
    private let switchLock = NSLock()
    private var switching = false
    private(set) var isSwitchingCamera: Bool {
        get {
            switchLock.lock()
            defer { switchLock.unlock() }
            return switching
        }
        set {
            switchLock.lock()
            switching = newValue
            switchLock.unlock()
        }
    }

    var canCapturePhoto: Bool {
        !isSwitchingCamera && session.isRunning && videoIO.canCapturePhoto
    }
    
    init(options: CaptureOptionsInfo, wideSelfie: Bool) {
        self.options = options
        self.session = AVCaptureSession()
        self.session.beginConfiguration()
        self.audioIO = AudioIOComponent(session: session, options: options)
        self.videoIO = VideoIOComponent(session: session, options: options, wideSelfie: wideSelfie)
        self.session.commitConfiguration()
        self.audioIO.delegate = self
        self.videoIO.delegate = self
    }
}

// MARK: - Session
extension Capture {
    
    func startRunning() {
        #if !targetEnvironment(simulator)
        sessionQueue.async {
            self.session.startRunning()
        }
        #endif
    }
    
    func stopRunning() {
        #if !targetEnvironment(simulator)
        sessionQueue.async {
            self.session.stopRunning()
        }
        #endif
    }
}

// MARK: - Camera
extension Capture {
    
    func configureCamera(position: CapturePosition, completion: @escaping (CapturePosition) -> Void) {
        isSwitchingCamera = true
        sessionQueue.async {
            self.session.beginConfiguration()
            self.videoIO.configureCamera(session: self.session, position: position)
            self.session.commitConfiguration()
            let actual = self.videoIO.position
            DispatchQueue.main.async {
                self.isSwitchingCamera = false
                completion(actual)
            }
        }
    }

    private func updateVideoIO(_ work: @escaping (VideoIOComponent) -> Void) {
        guard !isSwitchingCamera else { return }
        sessionQueue.async { [weak self] in
            guard let self, !self.isSwitchingCamera else { return }
            work(self.videoIO)
        }
    }

    func zoom(_ scale: CGFloat = 1.0) {
        updateVideoIO { videoIO in
            var zoomFactor = videoIO.zoomFactor * scale
            let minZoomFactor = videoIO.minZoomFactor
            let maxZoomFactor = videoIO.maxZoomFactor
            if zoomFactor < minZoomFactor {
                zoomFactor = minZoomFactor
            }
            if zoomFactor > maxZoomFactor {
                zoomFactor = maxZoomFactor
            }
            videoIO.setZoomFactor(zoomFactor)
        }
    }
    
    func focus(at point: CGPoint = CGPoint(x: 0.5, y: 0.5)) {
        updateVideoIO { videoIO in
            videoIO.setFocus(point: point)
        }
    }
    
    func exposure(at point: CGPoint = CGPoint(x: 0.5, y: 0.5)) {
        updateVideoIO { videoIO in
            videoIO.setExposure(point: point)
        }
    }
    
    func exposure(bias level: CGFloat) {
        let level = Float(level)
        updateVideoIO { videoIO in
            let base: Float = 0.0
            if level < 0.5 { // [minExposureTargetBias, exposureBiasBaseline)
                let systemMin = videoIO.minExposureTargetBias
                let availableRange: Float = 0.5
                let min = systemMin + (base - systemMin) * availableRange
                let newBias = min + (base - min) * (level / 0.5)
                videoIO.setExposure(bias: newBias)
            } else { // [exposureBiasBaseline, maxExposureTargetBias]
                let systemMax = videoIO.maxExposureTargetBias
                let availableRange: Float = 0.4
                let max = base + (systemMax - base) * availableRange
                let newBias = base + (max - base) * ((level - 0.5) / 0.5)
                videoIO.setExposure(bias: newBias)
            }
        }
    }
}

// MARK: - Photo
extension Capture {
    
    @discardableResult
    func capturePhoto() -> Bool {
        guard !isSwitchingCamera, session.isRunning else { return false }
        return videoIO.capturePhoto(orientation: orientation)
    }
}

// MARK: - Asset Writer Settings
extension Capture {
    
    var recommendedAudioSetting: [String: Any]? {
        return audioIO.recommendedWriterSettings
    }
    
    var recommendedVideoSetting: [String: Any]? {
        return videoIO.recommendedWriterSettings
    }
}

// MARK: - AudioIOComponentDelegate
extension Capture: AudioIOComponentDelegate {
    
    func audioIO(_ component: AudioIOComponent, didUpdate property: AudioIOComponent.ObservableProperty) {
        delegate?.capture(self, didUpdate: property)
    }
    
    func audioIO(_ component: AudioIOComponent, didOutput sampleBuffer: CMSampleBuffer) {
        delegate?.capture(self, didOutput: sampleBuffer, type: .audio)
    }
}

// MARK: - VideoIOComponentDelegate
extension Capture: VideoIOComponentDelegate {
    
    func videoIODidCapturePhoto(_ component: VideoIOComponent) {
        delegate?.captureDidCapturePhoto(self)
    }
    
    func videoIODidChangeSubjectArea(_ component: VideoIOComponent) {
        delegate?.captureDidChangeSubjectArea(self)
    }
    
    func videoIO(_ component: VideoIOComponent, didUpdate property: VideoIOComponent.ObservableProperty) {
        delegate?.capture(self, didUpdate: property)
    }
    
    func videoIO(_ component: VideoIOComponent, didOutput photoData: Data, fileType: FileType) {
        delegate?.capture(self, didOutput: photoData, fileType: fileType)
    }
    
    func videoIO(_ component: VideoIOComponent, didOutput sampleBuffer: CMSampleBuffer) {
        guard !isSwitchingCamera else { return }
        delegate?.capture(self, didOutput: sampleBuffer, type: .video)
    }
}
