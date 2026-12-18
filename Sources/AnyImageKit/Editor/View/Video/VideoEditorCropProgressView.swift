//
//  VideoEditorCropProgressView.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2019/12/19.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit

protocol VideoEditorCropProgressViewDelegate: AnyObject {
    
    func cropProgress(_ view: VideoEditorCropProgressView, didUpdate progress: CGFloat)
    func cropProgressDurationOfVideo(_ view: VideoEditorCropProgressView) -> CGFloat
}

final class VideoEditorCropProgressView: UIView {

    public weak var delegate: VideoEditorCropProgressViewDelegate?
    private let options: EditorVideoOptionsInfo
    
    private(set) var leftProgress: CGFloat = 0
    private(set) var rightProgress: CGFloat = 1
    private var clipRange: ClosedRange<CGFloat> = 0...1
    private let minClipLength: CGFloat = 0.2
    
    private(set) var progress: CGFloat = 0
    private let handleWidth: CGFloat = 20
    var thumbnailSize: CGSize {
        CGSize(width: max(0, bounds.width - 2 * handleWidth), height: max(0, bounds.height - 10))
    }
    
    private var videoDuration: CGFloat = 0
    
    private lazy var contentView: UIView = {
        let view = UIView(frame: .zero)
        view.layer.cornerRadius = 5
        return view
    }()
    private lazy var progressContentView: UIView = {
        let view = UIView(frame: .zero)
        let pan = UIPanGestureRecognizer(target: self, action: #selector(progressViewPan(_:)))
        view.addGestureRecognizer(pan)
        return view
    }()
    private(set) lazy var progressView: UIView = {
        let view = UIView(frame: .zero)
        view.layer.cornerRadius = 2.5
        view.backgroundColor = UIColor.white
        return view
    }()
    private lazy var leftButton: UIButton = {
        let view = UIButton(type: .custom)
        view.setImage(options.theme[icon: .videoCropLeft], for: .normal)
        let pan = UIPanGestureRecognizer(target: self, action: #selector(leftButtonPan(_:)))
        view.addGestureRecognizer(pan)
        return view
    }()
    private lazy var rightButton: UIButton = {
        let view = UIButton(type: .custom)
        view.setImage(options.theme[icon: .videoCropRight], for: .normal)
        let pan = UIPanGestureRecognizer(target: self, action: #selector(rightButtonPan(_:)))
        view.addGestureRecognizer(pan)
        return view
    }()
    private lazy var contentLayer: CAShapeLayer = {
        let layer = CAShapeLayer()
        layer.isHidden = true
        layer.frame = bounds
        layer.fillRule = .evenOdd
        layer.fillColor = options.theme[color: .primary].cgColor
        return layer
    }()
    private lazy var darkLayer: CAShapeLayer = {
        let layer = CAShapeLayer()
        layer.frame = bounds
        layer.fillRule = .evenOdd
        layer.fillColor = UIColor.black.withAlphaComponent(0.6).cgColor
        return layer
    }()
    private lazy var timeline: UIView = {
        let view = UIView(frame: .zero)
        view.isHidden = true
        view.backgroundColor = UIColor.white
        return view
    }()
    private lazy var timelineLabel: UILabel = {
        let view = UILabel(frame: .zero)
        view.isHidden = true
        view.textColor = UIColor.white
        view.font = UIFont.systemFont(ofSize: 12)
        return view
    }()
    
    /// 预览图
    private var previews: [UIImageView] = []
    private var previewStackView: UIStackView?
    
    init(frame: CGRect, options: EditorVideoOptionsInfo) {
        self.options = options
        super.init(frame: frame)
        layer.cornerRadius = 5
        setupView()
    }
    
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func layoutSubviews() {
        super.layoutSubviews()
        let width = thumbnailSize.width
        let selection = (rightProgress - leftProgress) * width
        previewStackView?.frame = CGRect(origin: CGPoint(x: handleWidth, y: 5), size: thumbnailSize)
        contentView.frame = CGRect(x: leftProgress * width, y: 0, width: selection + handleWidth * 2, height: bounds.height)
        leftButton.frame = CGRect(x: 0, y: 0, width: handleWidth, height: bounds.height)
        rightButton.frame = leftButton.frame.offsetBy(dx: selection + handleWidth, dy: 0)
        progressContentView.frame = CGRect(x: contentView.frame.minX + handleWidth, y: 0,
                                           width: selection, height: bounds.height)
        layoutPlayhead()
        let isSelected = rightProgress - leftProgress != 1
        leftButton.isSelected = isSelected
        rightButton.isSelected = isSelected
        contentLayer.isHidden = !isSelected
        contentLayer.frame = contentView.bounds
        darkLayer.frame = bounds
        updateContentLayer()
        updateDarkLayer()
    }
    
    private func setupView() {
        layer.addSublayer(darkLayer)
        contentView.layer.addSublayer(contentLayer)
        
        addSubview(contentView)
        addSubview(progressContentView)
        contentView.addSubview(leftButton)
        contentView.addSubview(rightButton)
        progressContentView.addSubview(progressView)
        progressContentView.addSubview(timeline)
        progressContentView.addSubview(timelineLabel)
        
        options.theme.labelConfiguration[.videoTimeline]?.configuration(timelineLabel)
        options.theme.buttonConfiguration[.videoCropLeft]?.configuration(leftButton)
        options.theme.buttonConfiguration[.videoCropRight]?.configuration(rightButton)
    }
    
    private func layoutPlayhead() {
        let length = rightProgress - leftProgress
        let fraction = length > 0 ? (progress - leftProgress) / length : 0
        let x = fraction * max(0, progressContentView.bounds.width - 5)
        progressView.frame = CGRect(x: x, y: 3, width: 5, height: max(0, bounds.height - 6))
        timeline.frame = CGRect(x: progressView.center.x - 0.5, y: -20, width: 1, height: 15)
        timelineLabel.sizeToFit()
        timelineLabel.center = CGPoint(x: timeline.center.x, y: timeline.frame.minY - 8 - timelineLabel.bounds.midY)
    }
    
    private func updateContentLayer() {
        let contentPath = UIBezierPath(roundedRect: contentView.bounds, cornerRadius: 5)
        let rect = contentView.bounds.insetBy(dx: handleWidth, dy: 5)
        if !rect.isNull {
            contentPath.append(UIBezierPath(rect: rect))
        }
        contentLayer.path = contentPath.cgPath
    }
    
    private func updateDarkLayer() {
        let darkPath = UIBezierPath(rect: bounds)
        let rectPath = UIBezierPath(rect: contentView.frame)
        darkPath.append(rectPath)
        darkLayer.path = darkPath.cgPath
    }
}

// MARK: - Public
extension VideoEditorCropProgressView {
    
    public func setupProgressImages(_ count: Int, image: UIImage?) {
        previewStackView?.removeFromSuperview()
        previews = (0..<count).map { _ in
            let preview = UIImageView(image: image)
            preview.contentMode = .scaleAspectFill
            preview.clipsToBounds = true
            return preview
        }
        let stackView = UIStackView(arrangedSubviews: previews)
        stackView.spacing = 0
        stackView.axis = .horizontal
        stackView.distribution = .fillEqually
        stackView.alignment = .fill
        previewStackView = stackView
        insertSubview(stackView, at: 0)
        setNeedsLayout()
    }
    
    public func setProgressImage(_ image: UIImage, idx: Int) {
        guard idx < previews.count else { return }
        self.previews[idx].setImage(image, animated: true)
    }
    
    public func setProgress(_ progress: CGFloat) {
        guard progress.isFinite else { return }
        self.progress = min(rightProgress, max(leftProgress, progress))
        
        // Label
        if videoDuration == 0 || videoDuration.isNaN {
            videoDuration = delegate?.cropProgressDurationOfVideo(self) ?? 0.0
        }
        if videoDuration != 0 && !timeline.isHidden && !videoDuration.isNaN {
            let time = Int(videoDuration * self.progress)
            let min = time / 60
            let sec = time % 60
            timelineLabel.text = String(format: "%02ld:%02ld", min, sec)
        }
        layoutPlayhead()
    }
    
    func setCropProgress(_ range: ClosedRange<CGFloat>) {
        clipRange = range
        leftProgress = range.lowerBound
        rightProgress = range.upperBound
        setProgress(leftProgress)
        setNeedsLayout()
        delegate?.cropProgress(self, didUpdate: leftProgress)
    }
}

// MARK: - Target
extension VideoEditorCropProgressView {
    
    @objc private func progressViewPan(_ pan: UIPanGestureRecognizer) {
        let point = pan.location(in: self)
        let progress = (point.x - handleWidth) / max(1, thumbnailSize.width)
        setProgress(progress)
        if progress < leftProgress || progress > rightProgress {
            return
        }
        delegate?.cropProgress(self, didUpdate: progress)
        setTimeline(hidden: pan.state != .changed)
    }
    
    @objc private func leftButtonPan(_ pan: UIPanGestureRecognizer) {
        let point = pan.location(in: self)
        let tmpLeft = max(0, point.x - handleWidth / 2) / max(1, thumbnailSize.width)

        let clipLength = clipRange.upperBound - clipRange.lowerBound
        if clipLength == 1 {
            if rightProgress - tmpLeft < minClipLength {
                setLeftButton(tmpLeft, clipLength: minClipLength)
                setRightButton(tmpLeft + minClipLength, clipLength: minClipLength)
            } else {
                setLeftButton(tmpLeft, clipLength: minClipLength)
            }
        } else {
            setLeftButton(tmpLeft, clipLength: clipLength)
            setRightButton(tmpLeft + clipLength, clipLength: clipLength)
        }
        
        setProgress(leftProgress)
        setNeedsLayout()
        delegate?.cropProgress(self, didUpdate: leftProgress)
        setTimeline(hidden: pan.state != .changed)
    }
    
    @objc private func rightButtonPan(_ pan: UIPanGestureRecognizer) {
        let point = pan.location(in: self)
        let tmpRight = min(1, (point.x - 1.5 * handleWidth) / max(1, thumbnailSize.width))

        let clipLength = clipRange.upperBound - clipRange.lowerBound
        if clipLength == 1 {
            if tmpRight - leftProgress < minClipLength {
                setLeftButton(tmpRight - minClipLength, clipLength: minClipLength)
                setRightButton(tmpRight, clipLength: minClipLength)
            } else {
                setRightButton(tmpRight, clipLength: minClipLength)
            }
        } else {
            setLeftButton(tmpRight - clipLength, clipLength: clipLength)
            setRightButton(tmpRight, clipLength: clipLength)
        }
        
        setProgress(rightProgress)
        setNeedsLayout()
        delegate?.cropProgress(self, didUpdate: rightProgress)
        setTimeline(hidden: pan.state != .changed)
        if pan.state == .ended || pan.state == .cancelled {
            setProgress(leftProgress)
            delegate?.cropProgress(self, didUpdate: leftProgress)
        }
    }
    
    private func setLeftButton(_ offset: CGFloat, clipLength: CGFloat) {
        leftProgress = max(0, min(offset, 1 - clipLength))
    }
    
    private func setRightButton(_ offset: CGFloat, clipLength: CGFloat) {
        rightProgress = min(1, max(offset, clipLength))
    }
}

// MARK: - Private
extension VideoEditorCropProgressView {
    
    private func setTimeline(hidden: Bool) {
        timeline.isHidden = hidden
        timelineLabel.isHidden = hidden
    }
}
