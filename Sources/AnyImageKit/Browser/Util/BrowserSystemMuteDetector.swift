//
//  BrowserSystemMuteDetector.swift
//  AnyImageKit
//

import Foundation
import AVFoundation
import AudioToolbox
import QuartzCore

/// Detects whether the device hardware silent switch is enabled by probing a short silent system sound.
final class BrowserSystemMuteDetector {
    static let shared = BrowserSystemMuteDetector()

    private let probeDuration: TimeInterval = 0.2
    private let mutedThreshold: TimeInterval = 0.1
    private let probeTimeout: TimeInterval = 0.5
    private var soundID: SystemSoundID = 0
    private var isProbing = false
    private var probeGeneration: UInt64 = 0
    private var pendingCompletions: [(Bool) -> Void] = []
    private(set) var lastDetectedMuted: Bool?

    private init() {}

    deinit {
        if soundID != 0 {
            AudioServicesDisposeSystemSoundID(soundID)
        }
    }

    func detect(completion: @escaping (Bool) -> Void) {
        #if targetEnvironment(simulator)
        DispatchQueue.main.async {
            self.lastDetectedMuted = false
            completion(false)
        }
        return
        #else
        DispatchQueue.main.async { [weak self] in
            guard let self else {
                completion(false)
                return
            }
            self.pendingCompletions.append(completion)
            guard !self.isProbing else { return }
            guard let soundID = self.prepareSoundID() else {
                self.finishProbe(isMuted: self.lastDetectedMuted ?? false, generation: self.probeGeneration)
                return
            }
            self.isProbing = true
            self.probeGeneration &+= 1
            let generation = self.probeGeneration
            let startTime = CACurrentMediaTime()

            DispatchQueue.main.asyncAfter(deadline: .now() + self.probeTimeout) { [weak self] in
                guard let self, self.isProbing, self.probeGeneration == generation else { return }
                self.finishProbe(isMuted: self.lastDetectedMuted ?? false, generation: generation)
            }

            AudioServicesPlaySystemSoundWithCompletion(soundID) { [weak self] in
                let elapsed = CACurrentMediaTime() - startTime
                DispatchQueue.main.async {
                    guard let self, self.isProbing, self.probeGeneration == generation else { return }
                    self.finishProbe(isMuted: elapsed < self.mutedThreshold, generation: generation)
                }
            }
        }
        #endif
    }

    private func finishProbe(isMuted: Bool, generation: UInt64) {
        guard generation == probeGeneration else { return }
        isProbing = false
        lastDetectedMuted = isMuted
        let completions = pendingCompletions
        pendingCompletions.removeAll()
        completions.forEach { $0(isMuted) }
    }

    private func prepareSoundID() -> SystemSoundID? {
        if soundID != 0 {
            return soundID
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("anyimagekit_mute_probe.wav")
        if let createdID = loadOrCreateSoundID(at: url, forceRewrite: false) {
            soundID = createdID
            return soundID
        }
        if let recreatedID = loadOrCreateSoundID(at: url, forceRewrite: true) {
            soundID = recreatedID
            return soundID
        }
        return nil
    }

    private func loadOrCreateSoundID(at url: URL, forceRewrite: Bool) -> SystemSoundID? {
        if forceRewrite {
            try? FileManager.default.removeItem(at: url)
        }
        if forceRewrite || !FileManager.default.fileExists(atPath: url.path) {
            let wavData = makeSilentWAVData(duration: probeDuration)
            do {
                try wavData.write(to: url, options: .atomic)
            } catch {
                return nil
            }
        }
        var createdID: SystemSoundID = 0
        let status = AudioServicesCreateSystemSoundID(url as CFURL, &createdID)
        guard status == kAudioServicesNoError, createdID != 0 else {
            return nil
        }
        return createdID
    }

    private func makeSilentWAVData(duration: TimeInterval) -> Data {
        let sampleRate: UInt32 = 8000
        let channels: UInt16 = 1
        let bitsPerSample: UInt16 = 8
        let byteRate = sampleRate * UInt32(channels) * UInt32(bitsPerSample / 8)
        let blockAlign = channels * (bitsPerSample / 8)
        let dataSize = UInt32(Double(sampleRate) * duration) * UInt32(blockAlign)
        let chunkSize = 36 + dataSize

        var data = Data()
        data.append(contentsOf: [0x52, 0x49, 0x46, 0x46]) // "RIFF"
        appendLittleEndian(chunkSize, to: &data)
        data.append(contentsOf: [0x57, 0x41, 0x56, 0x45]) // "WAVE"
        data.append(contentsOf: [0x66, 0x6D, 0x74, 0x20]) // "fmt "
        appendLittleEndian(UInt32(16), to: &data)
        appendLittleEndian(UInt16(1), to: &data) // PCM
        appendLittleEndian(channels, to: &data)
        appendLittleEndian(sampleRate, to: &data)
        appendLittleEndian(byteRate, to: &data)
        appendLittleEndian(blockAlign, to: &data)
        appendLittleEndian(bitsPerSample, to: &data)
        data.append(contentsOf: [0x64, 0x61, 0x74, 0x61]) // "data"
        appendLittleEndian(dataSize, to: &data)
        data.append(Data(repeating: 0x80, count: Int(dataSize)))
        return data
    }

    private func appendLittleEndian<T: FixedWidthInteger>(_ value: T, to data: inout Data) {
        var little = value.littleEndian
        withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
    }
}

/// Ref-counted AVAudioSession coordinator shared across video preview pages so page transitions never clobber an active page's audio session.
final class BrowserVideoAudioSessionManager {
    static let shared = BrowserVideoAudioSessionManager()

    private struct SessionConfig {
        let category: AVAudioSession.Category
        let mode: AVAudioSession.Mode
        let options: AVAudioSession.CategoryOptions
    }

    private var activeTokens = Set<ObjectIdentifier>()
    private var playbackTokens = Set<ObjectIdentifier>()
    private var previousConfig: SessionConfig?
    private var didActivatePlayback = false

    private init() {}

    func beginAmbient(token: ObjectIdentifier) {
        capturePreviousConfigIfNeeded()
        activeTokens.insert(token)
        playbackTokens.remove(token)
        guard playbackTokens.isEmpty else { return }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        } catch {
            _print(error)
        }
    }

    func activatePlayback(token: ObjectIdentifier) {
        capturePreviousConfigIfNeeded()
        activeTokens.insert(token)
        playbackTokens.insert(token)
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .moviePlayback, options: [])
            try session.setActive(true)
            didActivatePlayback = true
        } catch {
            _print(error)
        }
    }

    func end(token: ObjectIdentifier) {
        guard activeTokens.remove(token) != nil else { return }
        let removedPlayback = playbackTokens.remove(token) != nil
        let session = AVAudioSession.sharedInstance()
        if activeTokens.isEmpty {
            guard let previous = previousConfig else { return }
            previousConfig = nil
            let shouldDeactivate = didActivatePlayback
            didActivatePlayback = false
            do {
                try session.setCategory(previous.category, mode: previous.mode, options: previous.options)
                if shouldDeactivate {
                    try session.setActive(false, options: .notifyOthersOnDeactivation)
                }
            } catch {
                _print(error)
            }
        } else if removedPlayback && playbackTokens.isEmpty {
            let shouldDeactivate = didActivatePlayback
            didActivatePlayback = false
            do {
                try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
                if shouldDeactivate {
                    try session.setActive(false, options: .notifyOthersOnDeactivation)
                }
            } catch {
                _print(error)
            }
        }
    }

    private func capturePreviousConfigIfNeeded() {
        guard activeTokens.isEmpty, previousConfig == nil else { return }
        let session = AVAudioSession.sharedInstance()
        previousConfig = SessionConfig(
            category: session.category,
            mode: session.mode,
            options: session.categoryOptions
        )
    }
}
