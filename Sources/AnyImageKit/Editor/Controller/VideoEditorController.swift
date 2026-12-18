//
//  VideoEditorController.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2019/12/18.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit
import Photos

protocol VideoEditorControllerDelegate: AnyObject {
    
    func videoEditorDidCancel(_ editor: VideoEditorController)
    func videoEditor(_ editor: VideoEditorController, didFinishEditing video: URL, clipRange: ClosedRange<CGFloat>, isEdited: Bool)
}

final class VideoEditorController: AnyImageViewController {
    
    private let resource: EditorVideoResource
    private let placeholderImage: UIImage?
    private let options: EditorVideoOptionsInfo
    private weak var delegate: VideoEditorControllerDelegate?
    
    private var url: URL?
    private var didAddPlayerObserver = false
    private var progressImage: UIImage?
    private var thumbnailGenerator: AVAssetImageGenerator?
    private var progressImageCount = 0
    private var isExporting = false
    private var exportGeneration: UInt = 0
    private var exportSession: AVAssetExportSession?
    
    private lazy var backButton: UIButton = {
        let view = UIButton(type: .custom)
        view.contentEdgeInsets = UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        view.setImage(options.theme[icon: .returnBackButton], for: .normal)
        view.addTarget(self, action: #selector(backButtonTapped(_:)), for: .touchUpInside)
        view.accessibilityLabel = options.theme[string: .back]
        return view
    }()
    private lazy var videoPreview: VideoPreview = {
        let view = VideoPreview(frame: .zero, image: placeholderImage)
        view.delegate = self
        return view
    }()
    private lazy var toolView: VideoEditorToolView = {
        let view = VideoEditorToolView(frame: .zero, options: options)
        view.delegate = self
        view.isHidden = true
        view.doneButton.addTarget(self, action: #selector(doneButtonTapped(_:)), for: .touchUpInside)
        return view
    }()
    private lazy var cropToolView: VideoEditorCropToolView = {
        let view = VideoEditorCropToolView(frame: .zero, options: options)
        view.delegate = self
        view.isHidden = true
        return view
    }()
    
    init(resource: EditorVideoResource, placeholderImage: UIImage?, options: EditorVideoOptionsInfo, delegate: VideoEditorControllerDelegate) {
        self.resource = resource
        self.placeholderImage = placeholderImage
        self.options = options
        self.delegate = delegate
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    deinit {
        thumbnailGenerator?.cancelAllCGImageGeneration()
        exportSession?.cancelExport()
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupView()
        loadData()
        navigationController?.navigationBar.isHidden = true
    }
    
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let layout = EditorLayout(bounds: view.bounds, safeArea: view.safeAreaInsets,
                                  occlusions: view.editorOcclusionFrames)
        let area = layout.area
        let topArea = layout.topArea
        let regular = layout.mode == .regular
        let rtl = view.effectiveUserInterfaceLayoutDirection == .rightToLeft
        backButton.frame = CGRect(x: rtl ? topArea.maxX - 48 : topArea.minX, y: topArea.minY, width: 48, height: 48)
        toolView.frame = view.bounds

        // Keep time horizontal. Compact reserves another row for the tools and Done.
        let strip = regular ? area.insetBy(dx: 60, dy: 0) : area
        let stripBottom = area.maxY - (regular ? 0 : 60)
        cropToolView.frame = CGRect(x: strip.minX, y: stripBottom - 50, width: strip.width, height: 50)
        let previewTop = area.minY + 60
        let previewBottom = cropToolView.isHidden ? stripBottom : cropToolView.frame.minY - 12
        let preview = regular ? strip : view.bounds
        videoPreview.frame = CGRect(x: preview.minX, y: previewTop, width: preview.width,
                                    height: max(0, previewBottom - previewTop))
        cropToolView.layoutIfNeeded()
        updateProgressImageLayoutIfNeeded()
    }

    private func setupView() {
        view.backgroundColor = .black
        view.addSubview(videoPreview)
        view.addSubview(toolView)
        view.addSubview(cropToolView)
        view.addSubview(backButton)

        if options.appearance == .liquidGlass {
            backButton.setImage(options.theme[icon: .xMark], for: .normal)
            backButton.accessibilityLabel = options.theme[string: .cancel]
            options.appearance.installBackground(on: backButton)
        }
        options.theme.buttonConfiguration[.back]?.configuration(backButton)
    }
    
    private func loadData() {
        resource.loadURL { [weak self] (result) in
            DispatchQueue.main.async {
                guard let self = self else { return }
                switch result {
                case .success(let url):
                    self.view.hud.hide()
                    self.url = url
                    self.toolView.isHidden = false
                    if self.toolView.selectOption(.clip) {
                        self.cropToolView.isHidden = false
                    }
                    self.view.setNeedsLayout()
                    self.getProgressImage(url: url) { [weak self] (image) in
                        guard let self else { return }
                        self.videoPreview.setThumbnail(image)
                        self.videoPreview.setupPlayer(url: url)
                        self.progressImage = image
                        self.view.setNeedsLayout()
                        self.cropToolView.progressView.setCropProgress(self.options.clipRange)
                    }
                case .failure(let error):
                    if error == .cannotFindInLocal {
                        self.view.hud.show()
                        return
                    }
                    _print("Fetch URL failed: \(error.localizedDescription)")
                    self.delegate?.videoEditorDidCancel(self)
                }
            }
        }
    }
    
    override var prefersStatusBarHidden: Bool {
        return true
    }
}

// MARK: - Target
extension VideoEditorController {
    
    @objc private func backButtonTapped(_ sender: UIButton) {
        exportGeneration &+= 1
        isExporting = false
        exportSession?.cancelExport()
        exportSession = nil
        toolView.doneButton.isEnabled = true
        view.hud.hide()
        delegate?.videoEditorDidCancel(self)
        trackObserver?.track(event: .editorBack, userInfo: [.page: AnyImagePage.editorVideo])
    }
    
    @objc private func doneButtonTapped(_ sender: UIButton) {
        guard let url = url, !isExporting else { return }
        let start = cropToolView.progressView.leftProgress
        let end = cropToolView.progressView.rightProgress
        let clipRange = start...end
        let isEdited = clipRange.lowerBound.distance(to: clipRange.upperBound) != 1
        if let url = resource as? URL, !isEdited {
            _print("Export video at \(url)")
            delegate?.videoEditor(self, didFinishEditing: url, clipRange: clipRange, isEdited: isEdited)
            trackObserver?.track(event: .editorDone, userInfo: [.page: AnyImagePage.editorVideo])
            return
        }
        if videoPreview.isPlaying {
            videoPreview.playOrPause()
            cropToolView.playButton.isSelected = videoPreview.isPlaying
        }
        isExporting = true
        exportGeneration &+= 1
        let generation = exportGeneration
        toolView.doneButton.isEnabled = false
        view.hud.show()
        let itemDuration = videoPreview.player?.currentItem?.duration
        clipVideo(url: url, duration: itemDuration, start: start, end: end, generation: generation) { [weak self] (result) in
            guard let self = self, self.exportGeneration == generation else { return }
            self.isExporting = false
            self.exportSession = nil
            self.toolView.doneButton.isEnabled = true
            self.view.hud.hide()
            switch result {
            case .success(let url):
                _print("Export video at \(url)")
                self.delegate?.videoEditor(self, didFinishEditing: url, clipRange: clipRange, isEdited: isEdited)
                self.trackObserver?.track(event: .editorDone, userInfo: [.page: AnyImagePage.editorVideo])
            case .failure(let error):
                _print(error.localizedDescription)
            }
        }
    }
}

// MARK: - VideoPreviewDelegate
extension VideoEditorController: VideoPreviewDelegate {
    
    func previewPlayerDidPlayToEndTime(_ view: VideoPreview) {
        cropToolView.playButton.isSelected = view.isPlaying
        view.setProgress(cropToolView.progressView.leftProgress)
    }
}

// MARK: - VideoEditorToolViewDelegate
extension VideoEditorController: VideoEditorToolViewDelegate {
    
    func videoEditorTool(_ tool: VideoEditorToolView, optionDidChange option: EditorVideoToolOption?) {
        cropToolView.isHidden = option != .clip
        view.setNeedsLayout()
    }
}

// MARK: - VideoEditorCropToolViewDelegate
extension VideoEditorController: VideoEditorCropToolViewDelegate {
    
    func cropTool(_ view: VideoEditorCropToolView, playButtonTapped button: UIButton) {
        videoPreview.playOrPause()
        button.isSelected = videoPreview.isPlaying
        addPlayerObserver()
        trackObserver?.track(event: .editorVideoPlayPause, userInfo: [.isOn: videoPreview.isPlaying])
    }
    
    func cropTool(_ view: VideoEditorCropToolView, didUpdate progress: CGFloat) {
        if videoPreview.isPlaying {
            videoPreview.playOrPause()
            view.playButton.isSelected = videoPreview.isPlaying
        }
        videoPreview.setProgress(progress)
    }
    
    func cropToolDurationOfVideo(_ view: VideoEditorCropToolView) -> CGFloat {
        return CGFloat(videoPreview.player?.currentItem?.duration.seconds ?? 0)
    }
}

// MARK: - Private
extension VideoEditorController {
    
    /// 获取进度条上第一张缩略图
    private func getProgressImage(url: URL, completion: @escaping (UIImage) -> Void) {
        if let image = placeholderImage {
            completion(image)
            return
        }
        getVideoThumbnailImage(url: url, count: 1) { _, image in completion(image) }
    }
    
    /// 设置进度条上的缩略图
    private func updateProgressImageLayoutIfNeeded() {
        guard !cropToolView.isHidden, let url, let image = progressImage,
              image.size.width > 0, image.size.height > 0 else { return }
        let progress = cropToolView.progressView
        let size = progress.thumbnailSize
        guard size.width > 0, size.height > 0 else { return }
        let width = max(1, image.size.width * size.height / image.size.height)
        let count = max(1, Int((size.width / width).rounded()))
        guard count != progressImageCount else { return }
        progressImageCount = count
        progress.setupProgressImages(count, image: image)
        let scale = max(1, view.traitCollection.displayScale)
        let limit = CGSize(width: width * scale, height: size.height * scale)
        getVideoThumbnailImage(url: url, count: count, maximumSize: limit) { [weak progress] idx, image in
            progress?.setProgressImage(image, idx: idx)
        }
    }
    
    /// 获取缩略图
    private func getVideoThumbnailImage(url: URL, count: Int, maximumSize: CGSize = .zero,
                                        completion: @escaping (Int, UIImage) -> Void) {
        thumbnailGenerator?.cancelAllCGImageGeneration()
        let asset = AVAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = maximumSize
        thumbnailGenerator = generator
        asset.loadValuesAsynchronously(forKeys: ["duration"]) { [weak self, weak generator] in
            guard let generator, asset.duration.seconds.isFinite, asset.duration.seconds > 0 else { return }
            let times = (0..<count).map { index in
                NSValue(time: CMTimeMultiplyByRatio(asset.duration, multiplier: Int32(index), divisor: Int32(count)))
            }
            generator.generateCGImagesAsynchronously(forTimes: times) { requested, image, _, result, _ in
                guard result == .succeeded, let image,
                      let index = times.firstIndex(where: { $0.timeValue == requested }) else { return }
                DispatchQueue.main.async {
                    guard self?.thumbnailGenerator === generator else { return }
                    completion(index, UIImage(cgImage: image))
                }
            }
        }
    }
    
    /// 监听播放过程，实时更新进度条
    private func addPlayerObserver() {
        if videoPreview.player != nil && !didAddPlayerObserver {
            didAddPlayerObserver = true
            videoPreview.player?.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 60), queue: nil, using: { [weak self] (time) in
                guard let self = self else { return }
                guard self.videoPreview.isPlaying else { return }
                guard let current = self.videoPreview.player?.currentItem?.currentTime() else { return }
                guard let total = self.videoPreview.player?.currentItem?.duration else { return }
                let progress = CGFloat(current.seconds / total.seconds)
                let progressView = self.cropToolView.progressView
                self.cropToolView.progressView.setProgress(progress)
                if progress >= progressView.rightProgress {
                    self.videoPreview.player?.pause()
                    self.cropToolView.playButton.isSelected = self.videoPreview.isPlaying
                    self.cropToolView.progressView.setProgress(self.cropToolView.progressView.leftProgress)
                    self.videoPreview.setProgress(self.cropToolView.progressView.leftProgress)
                }
            })
        }
    }
    
    /// 剪辑视频
    private func clipVideo(url: URL, duration itemDuration: CMTime?, start: CGFloat, end: CGFloat, generation: UInt, completion: @escaping (Result<URL, Error>) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let asset = AVURLAsset(url: url)
            let duration: CMTime
            if let itemDuration, itemDuration.isValid, itemDuration.seconds.isFinite, itemDuration.seconds > 0 {
                duration = itemDuration
            } else {
                duration = asset.duration
            }
            guard duration.isValid, duration.seconds.isFinite, duration.seconds > 0 else {
                DispatchQueue.main.async { completion(.failure(AnyImageError.invalidVideo)) }
                return
            }
            let startTime = CMTime(seconds: duration.seconds * Double(start), preferredTimescale: duration.timescale)
            let captureDuration = CMTime(seconds: duration.seconds * Double(end - start), preferredTimescale: duration.timescale)
            let timeRange = CMTimeRange(start: startTime, duration: captureDuration)
            
            let composition = AVMutableComposition()
            let videoComposition = self.addVideoComposition(composition, timeRange: timeRange, asset: asset)
            self.addAudioComposition(composition, timeRange: timeRange, asset: asset)
            self.exportVideo(composition, videoComposition: videoComposition, metadata: asset.metadata, generation: generation, completion: completion)
        }
    }
    
    /// 增加视频轨道
    private func addVideoComposition(_ composition: AVMutableComposition, timeRange: CMTimeRange, asset: AVURLAsset) -> AVVideoComposition? {
        guard let compositionTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            return nil
        }
        guard let assetVideoTrack = asset.tracks(withMediaType: .video).first else {
            return nil
        }
        do {
            try compositionTrack.insertTimeRange(timeRange, of: assetVideoTrack, at: .zero)
        } catch {
            _print(error)
            return nil
        }
        compositionTrack.preferredTransform = assetVideoTrack.preferredTransform
        
        let videoLayerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: compositionTrack)
        videoLayerInstruction.setOpacity(0.0, at: asset.duration)
        
        let videoCompositionInstruction = AVMutableVideoCompositionInstruction()
        videoCompositionInstruction.timeRange = CMTimeRange(start: .zero, duration: compositionTrack.asset!.duration)
        videoCompositionInstruction.layerInstructions = [videoLayerInstruction]
        
        let videoComposition = AVMutableVideoComposition()
        videoComposition.renderSize = compositionTrack.naturalSize
        videoComposition.frameDuration = CMTime(seconds: 1, preferredTimescale: 30)
        videoComposition.instructions = [videoCompositionInstruction]
        return videoComposition
    }
    
    /// 增加音频轨道
    private func addAudioComposition(_ composition: AVMutableComposition, timeRange: CMTimeRange, asset: AVURLAsset) {
        let audioAssetTracks = asset.tracks(withMediaType: .audio)
        guard let audioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { return }
        for track in audioAssetTracks {
            do {
                try audioTrack.insertTimeRange(timeRange, of: track, at: .zero)
            } catch {
                _print(error)
            }
        }
    }
    
    /// 导出视频
    private func exportVideo(_ composition: AVMutableComposition, videoComposition: AVVideoComposition?, metadata: [AVMetadataItem], generation: UInt, completion: @escaping (Result<URL, Error>) -> Void) {
        let tmpPath = FileHelper.temporaryDirectory(for: .video)
        let dateString = FileHelper.dateString()
        let filePath = tmpPath.appending("Video-\(dateString).mp4")
        FileHelper.createDirectory(at: tmpPath)
        let outputURL = URL(fileURLWithPath: filePath)
        
        guard let exportSession = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough) else {
            DispatchQueue.main.async { completion(.failure(AnyImageError.invalidExportSession)) }
            return
        }
        exportSession.metadata = metadata
        exportSession.outputURL = outputURL
        exportSession.outputFileType = .mp4
        exportSession.shouldOptimizeForNetworkUse = true
        if videoComposition != nil {
            exportSession.videoComposition = videoComposition
        }
        
        DispatchQueue.main.async { [weak self] in
            guard let self, self.exportGeneration == generation else { return }
            self.exportSession = exportSession
            exportSession.exportAsynchronously {
                DispatchQueue.main.async {
                    if exportSession.status == .completed {
                        completion(.success(outputURL))
                    } else if exportSession.status == .cancelled {
                        completion(.failure(AnyImageError.exportCanceled))
                    } else {
                        completion(.failure(exportSession.error ?? AnyImageError.exportFailed))
                    }
                }
            }
        }
    }
}
