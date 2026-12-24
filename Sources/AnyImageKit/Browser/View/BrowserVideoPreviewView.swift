//
//  BrowserVideoPreviewView.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2025/10/11.
//  Copyright © 2025 AnyImageKit.org. All rights reserved.
//

import UIKit
import AVFoundation
import Photos
import MediaPlayer
import Combine

open class BrowserVideoPreviewView: BrowserPreviewView {
    
    public var isPlaying: Bool {
        return (player?.rate ?? 0) != 0
    }
    
    public private(set)  var player: AVPlayer?
    public private(set)  var playerLayer: AVPlayerLayer?
    
    public private(set) lazy var playPauseButton: UIButton = createButton()
    public private(set) lazy var muteUnmuteButton: UIButton = createButton()
    
    public private(set) lazy var currentTimeLabel: UILabel = createTimeLabel(textAlignment: .left)
    public private(set) lazy var remainingTimeLabel: UILabel = createTimeLabel(textAlignment: .right)
    
    public private(set) lazy var progress: ElasticVideoProgressView = {
        let view = ElasticVideoProgressView(frame: .zero)
        view.trackColor = .gray
        view.progressColor = .white
        view.onPanBegan = { [weak self] in self?.handlePanBegan() }
        view.onValueChanged = { [weak self] value in self?.handleProgressChanged(value) }
        view.onDragEnd = { [weak self] value in self?.handleDragEnded(value) }
        addShadow(with: view)
        return view
    }()
    
    internal let controlsContainerView: UIView = {
        let view = UIView(frame: .zero)
        view.backgroundColor = .clear
        return view
    }()
    
    private lazy var controlsGlassView: UIVisualEffectView? = BrowserGlassAppearance.makeCapsuleGlassView()
    
    private var timeObserver: Any?
    private var cancellables = Set<AnyCancellable>()
    private var dragEndSubject = PassthroughSubject<Void, Never>()
    
    private var isDraggingProgress = false
    private var playWhenLoaded = false
    private var isViewVisible = false
    private var hasUserToggledMute = false
    private var audioSessionToken: ObjectIdentifier { ObjectIdentifier(self) }
    
    private var _imageSize: CGSize? {
        didSet {
            needLayout = true
            setNeedsLayout()
            layoutIfNeeded()
        }
    }
    
    open override var imageSize: CGSize {
        return _imageSize ?? super.imageSize
    }
    
    override init(_ contentSafeAreaLayoutGuide: UILayoutGuide) {
        super.init(contentSafeAreaLayoutGuide)
        setupView()
        if #available(iOS 17.0, *) {
            registerForTraitChanges(UITraitCollection.systemTraitsAffectingColorAppearance) { (view: BrowserVideoPreviewView, _) in
                view.applyControlsAppearance(options: view.options)
            }
        }
    }
    
    required public init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    deinit {
        removeObservers()
        restoreAudioSessionIfNeeded()
    }
    
    // MARK: - override
    
    open override func viewDidAppear() {
        super.viewDidAppear()
        isViewVisible = true
        syncAudioSessionForAppear()
        playWhenViewAppear()
    }
    
    open override func viewDidDisappear() {
        super.viewDidDisappear()
        isViewVisible = false
        if isPlaying {
            playPauseButtonTapped()
            playerLayer?.player?.seek(to: .zero)
        }
        restoreAudioSessionIfNeeded()
    }
    
    override open func layoutSubviews() {
        super.layoutSubviews()
        syncPlayerLayerFrame()
    }
    
    open override func layout() {
        super.layout()
        syncPlayerLayerFrame()
    }
    
    open override func update(options: BrowserOptionsInfo) {
        super.update(options: options)
        applyControlsAppearance(options: options)
        options.theme.buttonConfiguration[.playPause]?.configuration(playPauseButton)
        options.theme.buttonConfiguration[.mute]?.configuration(muteUnmuteButton)
    }
    
    open override func config(_ model: BrowserResource) {
        super.config(model)
        
        switch model {
        case .phAsset(let asset):
            let options = VideoFetchOptions(isNetworkAccessAllowed: true) { (progress, error, isAtEnd, info) in
                DispatchQueue.main.async { [weak self] in
                    guard let self = self else { return }
                    _print("Download video from iCloud: \(progress)")
                    self.setDownloadingProgress(progress)
                }
            }
            ExportTool.requestVideo(for: asset, options: options) { (result, requestID) in
                switch result {
                case .success(let response):
                    DispatchQueue.main.async { [weak self] in
                        guard let self = self else { return }
                        self.setPlayerItem(response.playerItem)
                        self.setDownloadingProgress(1.0)
                    }
                case .failure(let error):
                    _print(error)
                }
            }
            
        case .localFile(let url):
            let item = AVPlayerItem(url: url)
            self.setPlayerItem(item)
            self.setDownloadingProgress(1.0)
            
        case .remoteVideo(let url, _):
            loadingView.isHidden = false
            loadingView.startAnimating()
            hideToolBar(isHidden: true, isAnimated: false)
            let asset = AVAsset(url: url)
            
            // 第一步：异步加载 tracks
            asset.loadValuesAsynchronously(forKeys: ["tracks"]) { [weak self] in
                guard let self = self else { return }
                var error: NSError?
                let status = asset.statusOfValue(forKey: "tracks", error: &error)
                
                // 确保 track 加载完成
                guard status == .loaded, let track = asset.tracks(withMediaType: .video).first else {
                    self.loadFailed(error: AnyImageError.invalidData)
                    return
                }
                
                // 第二步：异步加载 track 的 naturalSize / preferredTransform
                track.loadValuesAsynchronously(forKeys: ["naturalSize", "preferredTransform"]) { [weak self] in
                    guard let self = self else { return }
                    var videoSize: CGSize?
                    var error: NSError?
                    
                    let sizeStatus = track.statusOfValue(forKey: "naturalSize", error: &error)
                    let transformStatus = track.statusOfValue(forKey: "preferredTransform", error: &error)
                    
                    if let error {
                        self.loadFailed(error: error)
                        return
                    }
                    
                    if sizeStatus == .loaded, transformStatus == .loaded {
                        let transformed = track.naturalSize.applying(track.preferredTransform)
                        videoSize = CGSize(width: abs(transformed.width), height: abs(transformed.height))
                    }
                    DispatchQueue.main.async {
                        if let size = videoSize {
                            self._imageSize = size
                        }
                        let item = AVPlayerItem(asset: asset)
                        self.setPlayerItem(item)
                        self.setDownloadingProgress(1.0)
                    }
                }
            }
        default:
            _print("BrowserVideoPreviewView received an unsupported resource type: \(model)")
            break
        }
    }
    
    open override func hideToolBar(isHidden: Bool, isAnimated: Bool = true) {
        isToolBarHidden = isHidden
        if !isHidden && loadingView.isAnimating && !loadingView.isHidden {
            return
        }
        let animation = {
            self.iCloudView.alpha = isHidden ? 0 : 1
            self.controlsContainerView.alpha = isHidden ? 0 : 1
            self.currentTimeLabel.alpha = 0
            self.remainingTimeLabel.alpha = 0
            self.layoutIfNeeded()
        }
        if isAnimated {
            UIView.animate(withDuration: 0.25, animations: animation)
        } else {
            animation()
        }
    }
    
    // MARK: - Public
    
    public func setPlayerItem(_ item: AVPlayerItem) {
        removeObservers()
        player?.pause()
        playerLayer?.removeFromSuperlayer()
        cancellables.forEach { $0.cancel() }
        cancellables = Set<AnyCancellable>()
        hasUserToggledMute = false
        let newPlayer = AVPlayer(playerItem: item)
        let initialMuted = BrowserSystemMuteDetector.shared.lastDetectedMuted ?? false
        newPlayer.isMuted = initialMuted
        player = newPlayer
        updateMuteButton(isMuted: initialMuted)
        playerLayer = AVPlayerLayer(player: newPlayer)
        if let playerLayer = playerLayer {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            CATransaction.setAnimationDuration(0)
            imageView.layer.addSublayer(playerLayer)
            playerLayer.frame = imageView.bounds
            CATransaction.commit()
            playerLayer.actions = [
                "bounds": NSNull(),
                "position": NSNull(),
                "contents": NSNull()
            ]
        }
        addObservers()
        if isViewVisible {
            syncAudioSessionForAppear()
        }
        loadingView.stopAnimating()
        hideToolBar(isHidden: isToolBarHidden)
    }
    
    // MARK: - Setup
    
    private func setupView() {
        addSubview(controlsContainerView)
        if let controlsGlassView {
            controlsContainerView.addSubview(controlsGlassView)
        }
        controlsContainerView.addSubview(playPauseButton)
        controlsContainerView.addSubview(progress)
        controlsContainerView.addSubview(muteUnmuteButton)
        addSubview(currentTimeLabel)
        addSubview(remainingTimeLabel)
        
        playPauseButton.addTarget(self, action: #selector(playPauseButtonTapped), for: .touchUpInside)
        muteUnmuteButton.addTarget(self, action: #selector(muteUnmuteButtonTapped), for: .touchUpInside)
        
        playPauseButton.layer.masksToBounds = false
        muteUnmuteButton.layer.masksToBounds = false
        currentTimeLabel.layer.masksToBounds = false
        remainingTimeLabel.layer.masksToBounds = false
        progress.layer.masksToBounds = false
        
        updateControls(isDragging: false, animated: false)
    }

    open override func setupLayout() {
        super.setupLayout()
        controlsContainerView.snp.makeConstraints { make in
            make.centerX.equalTo(contentSafeAreaLayoutGuide)
            make.width.lessThanOrEqualTo(BrowserLayout.videoControlMaxWidth)
            make.width.equalTo(contentSafeAreaLayoutGuide).offset(-32).priority(999)
            make.bottom.equalTo(contentSafeAreaLayoutGuide).offset(-12)
            make.height.equalTo(44)
        }
        
        controlsGlassView?.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        
        playPauseButton.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(6)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(36)
        }
        
        muteUnmuteButton.snp.makeConstraints { make in
            make.trailing.equalToSuperview().offset(-6)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(36)
        }
        
        progress.snp.makeConstraints { make in
            make.leading.equalTo(playPauseButton.snp.trailing).offset(8)
            make.trailing.equalTo(muteUnmuteButton.snp.leading).offset(-8)
            make.centerY.equalToSuperview()
            make.height.equalTo(30)
        }
        
        currentTimeLabel.snp.makeConstraints { make in
            make.leading.equalTo(controlsContainerView).offset(12)
            make.bottom.equalTo(controlsContainerView.snp.top).offset(-8)
        }
        
        remainingTimeLabel.snp.makeConstraints { make in
            make.trailing.equalTo(controlsContainerView).offset(-12)
            make.bottom.equalTo(controlsContainerView.snp.top).offset(-8)
        }
    }
    
    private func playWhenViewAppear() {
        if let player, player.currentItem?.status == .readyToPlay {
            player.play()
        } else {
            playWhenLoaded = true
        }
    }
    
    // MARK: - Observers
    
    private func addObservers() {
        guard let player = player else { return }
        
        // 监听播放状态
        player.publisher(for: \.rate)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] rate in
                self?.updatePlayButton(isPlaying: rate > 0)
            }
            .store(in: &cancellables)
        
        // 监听播放时间
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.1, preferredTimescale: 600), queue: .main) { [weak self] time in
            guard let self = self, let duration = self.player?.currentItem?.duration, !self.isDraggingProgress else { return }
            let progressValue = CGFloat(time.seconds / duration.seconds)
            self.progress.value = progressValue
        }
        
        // 监听加载状态
        player.currentItem?.publisher(for: \.duration)
            .sink(receiveValue: { [weak self] duration in
                guard let self = self else { return }
                self.currentTimeLabel.text = self.formatTime(for: 0)
                self.remainingTimeLabel.text = self.formatTime(for: duration.seconds)
            })
            .store(in: &cancellables)

        // 监听播放到结尾
        NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime, object: player.currentItem)
            .sink { [weak self] _ in
                self?.player?.seek(to: .zero)
                self?.updatePlayButton(isPlaying: false)
            }
            .store(in: &cancellables)
        
        dragEndSubject
            .debounce(for: .seconds(1), scheduler: RunLoop.main)
            .sink { [weak self] in
                guard let self = self else { return }
                if !self.isDraggingProgress {
                    self.updateControls(isDragging: false)
                }
            }
            .store(in: &cancellables)
            
        // 监听状态
        player.currentItem?.publisher(for: \.status)
            .filter { $0 == .readyToPlay }
            .sink(receiveValue: { [weak self] _ in
                guard let self = self else { return }
                if self.playWhenLoaded {
                    self.player?.play()
                    self.playWhenLoaded = false
                }
            })
            .store(in: &cancellables)
    }
    
    private func removeObservers() {
        if let observer = timeObserver {
            player?.removeTimeObserver(observer)
            timeObserver = nil
        }
    }
    
    // MARK: - Actions & Handlers
    
    @objc func playPauseButtonTapped() {
        guard let player else { return }
        let targetPlaying = !isPlaying
        if targetPlaying {
            player.play()
        } else {
            player.pause()
        }
        updatePlayButton(isPlaying: targetPlaying)
    }
    
    @objc private func muteUnmuteButtonTapped() {
        guard let player = player else { return }
        hasUserToggledMute = true
        player.isMuted.toggle()
        if !player.isMuted {
            activatePlaybackAudioSession()
        }
        updateMuteButton(isMuted: player.isMuted)
    }
    
    private func handlePanBegan() {
        isDraggingProgress = true
        player?.pause()
        updateControls(isDragging: true)
    }
    
    private func handleProgressChanged(_ value: CGFloat) {
        guard isDraggingProgress, let duration = player?.currentItem?.duration.seconds else { return }
        let currentTime = duration * Double(value)
        let remainingTime = duration - currentTime
        
        currentTimeLabel.text = formatTime(for: currentTime)
        remainingTimeLabel.text = formatTime(for: remainingTime)
        
        if let duration = player?.currentItem?.duration.seconds {
            let seekTime = CMTime(seconds: Double(value) * duration, preferredTimescale: 600)
            player?.seek(to: seekTime, toleranceBefore: .zero, toleranceAfter: .zero)
        }
    }
    
    private func handleDragEnded(_ value: CGFloat) {
        isDraggingProgress = false
        let seekTime = CMTime(seconds: Double(value) * (player?.currentItem?.duration.seconds ?? 0), preferredTimescale: 600)
        player?.seek(to: seekTime, toleranceBefore: .zero, toleranceAfter: .zero)
        dragEndSubject.send()
    }
    
    // MARK: - Helpers
    
    private func updateControls(isDragging: Bool, animated: Bool = true) {
        let duration = animated ? 0.25 : 0
        UIView.animate(withDuration: duration) {
            self.currentTimeLabel.alpha = isDragging ? 1 : 0
            self.remainingTimeLabel.alpha = isDragging ? 1 : 0
        }
    }
    
    private func updatePlayButton(isPlaying: Bool) {
        let image = isPlaying ? options.theme[icon: .pauseButton] : options.theme[icon: .playButton]
        setButtonImage(image, on: playPauseButton)
    }
    
    private func updateMuteButton(isMuted: Bool) {
        let image = isMuted ? options.theme[icon: .unmuteButton] : options.theme[icon: .muteButton]
        setButtonImage(image, on: muteUnmuteButton)
    }
    
    private func syncInitialSystemMuteState() {
        BrowserSystemMuteDetector.shared.detect { [weak self] isSystemMuted in
            guard let self, !self.hasUserToggledMute, let player = self.player else { return }
            player.isMuted = isSystemMuted
            self.updateMuteButton(isMuted: isSystemMuted)
        }
    }
    
    private func syncAudioSessionForAppear() {
        guard let player else { return }
        if hasUserToggledMute {
            if !player.isMuted {
                activatePlaybackAudioSession()
            }
        } else {
            configureInitialAmbientAudioSession()
            syncInitialSystemMuteState()
        }
    }
    
    private func configureInitialAmbientAudioSession() {
        BrowserVideoAudioSessionManager.shared.beginAmbient(token: audioSessionToken)
    }
    
    private func activatePlaybackAudioSession() {
        BrowserVideoAudioSessionManager.shared.activatePlayback(token: audioSessionToken)
    }
    
    private func restoreAudioSessionIfNeeded() {
        BrowserVideoAudioSessionManager.shared.end(token: audioSessionToken)
    }
    
    private func syncPlayerLayerFrame() {
        guard let playerLayer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.frame = imageView.bounds
        CATransaction.commit()
    }
    
    private func applyControlsAppearance(options: BrowserOptionsInfo) {
        let isLiquidGlass = !options.designRequiresCompatibility
        let playImage = isPlaying ? options.theme[icon: .pauseButton] : options.theme[icon: .playButton]
        let muteImage = (player?.isMuted ?? false) ? options.theme[icon: .unmuteButton] : options.theme[icon: .muteButton]

        if isLiquidGlass {
            let appearance = BrowserGlassAppearance(options: options, traitCollection: traitCollection)
            controlsGlassView?.overrideUserInterfaceStyle = appearance.interfaceStyle
            controlsGlassView?.isHidden = false
            configureControlButton(playPauseButton, image: playImage, foregroundColor: appearance.foregroundColor, showShadow: false)
            configureControlButton(muteUnmuteButton, image: muteImage, foregroundColor: appearance.foregroundColor, showShadow: false)
            progress.trackColor = appearance.isDarkBackground ? UIColor.white.withAlphaComponent(0.3) : UIColor.label.withAlphaComponent(0.2)
            progress.progressColor = appearance.foregroundColor
            progress.layer.shadowOpacity = 0
            currentTimeLabel.textColor = appearance.foregroundColor
            remainingTimeLabel.textColor = appearance.foregroundColor
            currentTimeLabel.layer.shadowOpacity = appearance.isDarkBackground ? 0.5 : 0
            remainingTimeLabel.layer.shadowOpacity = appearance.isDarkBackground ? 0.5 : 0
        } else {
            let foregroundColor = options.theme[color: .primary]
            controlsGlassView?.isHidden = true
            configureControlButton(playPauseButton, image: playImage, foregroundColor: foregroundColor, showShadow: true)
            configureControlButton(muteUnmuteButton, image: muteImage, foregroundColor: foregroundColor, showShadow: true)
            progress.trackColor = .gray
            progress.progressColor = foregroundColor
            addShadow(with: progress)
            currentTimeLabel.textColor = foregroundColor
            remainingTimeLabel.textColor = foregroundColor
            addShadow(with: currentTimeLabel)
            addShadow(with: remainingTimeLabel)
        }
    }
    
    private func configureControlButton(_ button: UIButton, image: UIImage?, foregroundColor: UIColor, showShadow: Bool) {
        if #available(iOS 15.0, *) {
            button.configuration = nil
        }
        button.tintColor = foregroundColor
        button.setImage(image?.withRenderingMode(.alwaysTemplate), for: .normal)
        if showShadow {
            addShadow(with: button)
        } else {
            button.layer.shadowOpacity = 0
        }
    }
    
    private func setButtonImage(_ image: UIImage?, on button: UIButton) {
        button.setImage(image?.withRenderingMode(.alwaysTemplate), for: .normal)
    }
    
    private func formatTime(for seconds: Double) -> String {
        guard !seconds.isNaN, !seconds.isInfinite else { return "00:00:00" }
        let totalSeconds = Int(seconds)
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let secs = totalSeconds % 60
        return String(format: "%02d:%02d:%02d", hours, minutes, secs)
    }
    
    private func createButton() -> UIButton {
        let button = UIButton(type: .system)
        button.tintColor = .white
        addShadow(with: button)
        return button
    }
    
    private func createTimeLabel(textAlignment: NSTextAlignment) -> UILabel {
        let label = UILabel()
        label.textColor = .white
        label.font = .systemFont(ofSize: 14, weight: .bold)
        label.textAlignment = textAlignment
        label.text = "00:00:00"
        addShadow(with: label)
        return label
    }
    
    private func addShadow(with view: UIView) {
        view.layer.masksToBounds = false
        view.layer.applySketchShadow(color: .black, alpha: 0.5, x: 0, y: 2, blur: 8, spread: 0)
    }
}
