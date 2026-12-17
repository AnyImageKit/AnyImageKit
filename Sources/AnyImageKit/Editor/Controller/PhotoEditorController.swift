//
//  PhotoEditorController.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2019/10/23.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit

protocol PhotoEditorControllerDelegate: AnyObject {
    
    func photoEditorDidCancel(_ editor: PhotoEditorController)
    func photoEditor(_ editor: PhotoEditorController, didFinishEditing photo: UIImage, isEdited: Bool)
}

final class PhotoEditorController: AnyImageViewController {
    
    private lazy var contentView: PhotoEditorContentView = {
        let view = PhotoEditorContentView(frame: self.view.bounds, image: image, context: context)
        view.canvas.setBrush(color: options.brushColors[options.defaultBrushIndex].color)
        return view
    }()
    private lazy var placeholderImageView: UIImageView = {
        let view = UIImageView(frame: .zero)
        view.backgroundColor = .black
        view.isHidden = true
        return view
    }()
    private lazy var toolView: EditorToolView = {
        let view = EditorToolView(frame: self.view.bounds, context: context)
        view.cropToolView.currentOption = stack.edit.cropData.resolvedOption(in: options.cropOptions)
        return view
    }()
    private var hasPendingEdit = false {
        didSet { refreshControls() }
    }

    private func refreshControls() {
        let ready = mosaicState != .loading && !hasPendingEdit
        toolView.setHistory(undo: ready && stack.canUndo, redo: ready && stack.canRedo, hidden: hasPendingEdit)
        toolView.doneButton.isEnabled = ready
    }

    private func rememberWidths() {
        stack.setCanvasWidths(drawing: contentView.baseImageBounds.width, text: contentView.imageView.bounds.width)
    }

    private enum MosaicState { case loading, ready, failed }
    private var mosaicState: MosaicState = .loading
    private var image = UIImage()
    private let resource: EditorPhotoResource
    private let options: EditorPhotoOptionsInfo
    private let context: PhotoEditorContext
    private let blurContext = CIContext()
    private weak var delegate: PhotoEditorControllerDelegate?
    private var lastOperationTime: TimeInterval = 0
    
    private lazy var stack: PhotoEditingStack = {
        let stack = PhotoEditingStack(identifier: options.cacheIdentifier, session: options.session ?? .init())
        stack.delegate = self
        return stack
    }()
    
    init(photo resource: EditorPhotoResource, placeholderImage: UIImage? = nil, options: EditorPhotoOptionsInfo, delegate: PhotoEditorControllerDelegate) {
        self.resource = resource
        self.options = options
        self.context = .init(options: options)
        self.delegate = delegate
        super.init(nibName: nil, bundle: nil)
        placeholderImageView.image = placeholderImage
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        bindAction()
        view.backgroundColor = .black
        view.addSubview(placeholderImageView)
        placeholderImageView.snp.makeConstraints { $0.edges.equalToSuperview() }
        if let placeholder = placeholderImageView.image {
            setPlaceholderImage(placeholder)
        }
        loadData()
        navigationController?.navigationBar.isHidden = true
    }
    
    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        if mosaicState == .loading { view.hud.show() }
        toolView.hiddenToolBarIfNeeded()
    }
    
    private func loadData() {
        resource.loadImage { [weak self] (result) in
            DispatchQueue.main.async {
                guard let self = self else { return }
                switch result {
                case .success(let image):
                    self.image = image
                    UIView.performWithoutAnimation {
                        self.setupView()
                        self.view.layoutIfNeeded()
                    }
                    self.setupMosaicView()
                case .failure(let error):
                    if error == .cannotFindInLocal {
                        self.view.hud.show()
                        return
                    }
                    _print("Fetch image failed: \(error.localizedDescription)")
                    self.delegate?.photoEditorDidCancel(self)
                }
            }
        }
    }
    
    private func setupView() {
        view.insertSubview(contentView, belowSubview: placeholderImageView)
        view.insertSubview(toolView, belowSubview: placeholderImageView)
        refreshControls()
        
        contentView.snp.makeConstraints { (maker) in
            maker.edges.equalToSuperview()
        }
        toolView.snp.makeConstraints { (maker) in
            maker.edges.equalToSuperview()
        }
        if placeholderImageView.image == nil, let data = stack.edit.outputImageData, let image = UIImage(data: data) {
            setPlaceholderImage(image)
        }
        contentView.isHidden = !placeholderImageView.isHidden || !stack.edit.mosaicData.isEmpty
        if !contentView.isHidden {
            restoreDraft()
        }
    }

    private func restoreDraft() {
        contentView.restoreInitialEdit(stack.edit)
        // Keep the saved coordinate space until the draft has been scaled to this viewport.
        rememberWidths()
        contentView.textLayoutChanged = { [weak self] in self?.rememberWidths() }
    }
    
    private func setupMosaicView() {
        contentView.setupMosaicView { [weak self] success in
            guard let self = self else { return }
            self.view.hud.hide()
            self.mosaicState = success ? .ready : .failed
            if !success {
                self.toolView.editOptionsView.disableMosaic()
            }
            let images = self.contentView.mosaic?.mosaicImage ?? []
            let fallback = self.options.mosaicOptions.firstIndex(of: .default)
                ?? self.toolView.mosaicToolView.currentIdx
            guard self.stack.configureMosaics(images, fallback: fallback) else {
                // Never expose the source photo if cached masks cannot be restored.
                self.contentView.isHidden = true
                self.delegate?.photoEditorDidCancel(self)
                return
            }
            self.contentView.layoutIfNeeded()
            if self.contentView.isHidden {
                self.restoreDraft()
            }
            self.stack.originImage = self.image
            self.stack.originImageViewBounds = self.contentView.baseImageBounds
            let tool = self.toolView.mosaicToolView
            tool.setMosaicIdx(self.stack.edit.mosaicData.last?.idx ?? tool.currentIdx)
            self.contentView.isHidden = false
            self.placeholderImageView.isHidden = true
            self.placeholderImageView.image = nil
            self.refreshControls()
            self.toolView.selectFirstItemIfNeeded()
        }
    }

    func showExportFailure(_ error: AnyImageError) {
        placeholderImageView.isHidden = true
        contentView.isHidden = false
        showAlert(message: error.localizedDescription, stringConfig: options.theme)
    }

    private func setPlaceholderImage(_ image: UIImage) {
        placeholderImageView.image = image
        placeholderImageView.isHidden = false
        placeholderImageView.contentMode = .scaleAspectFit
        placeholderImageView.clipsToBounds = true
    }
    
    override var prefersStatusBarHidden: Bool {
        return true
    }
}

// MARK: - Private
extension PhotoEditorController {
    
    /// 获取最终的图片
    private func getResultImage() -> UIImage? {
        // 由于 TextView 的位置是基于放大后图片的位置，所以在输出时要改回原始比例计算坐标位置
        let textScale = stack.originImageViewBounds.size.width / contentView.imageView.bounds.width
        contentView.calculateFinalFrame(with: textScale)
        
        return stack.output()
    }
    
    private func setTool(hidden: Bool, animated: Bool = true) {
        UIView.animate(withDuration: animated ? 0.25 : 0) {
            self.toolView.alpha = hidden ? 0 : 1
        }
    }
}

// MARK: - Crop
extension PhotoEditorController {
    
    /// 准备开始裁剪
    private func willBeginCrop() {
        hasPendingEdit = true
        contentView.scrollView.isScrollEnabled = true
        contentView.cropLayerLeave.isHidden = true
        contentView.deactivateAllTextView()
        let image = contentView.imageView.screenshot(self.image.size)
        contentView.cropLayerLeave.isHidden = false
        contentView.canvas.isHidden = true
        contentView.mosaic?.isHidden = true
        contentView.hiddenAllTextView()
        contentView.imageView.image = image
    }
    
    /// 已经结束裁剪
    private func didEndCropping() {
        toolView.isExitingCrop = false
        contentView.canvas.isHidden = false
        contentView.mosaic?.isHidden = false
        contentView.updateTextFrameWhenCropEnd()
        contentView.imageView.image = contentView.image
        hasPendingEdit = false
    }
}

// MARK: - InputText
extension PhotoEditorController {
    
    /// 打开文本编辑器
    private func openInputController(_ data: TextData? = nil) {
        let textData: TextData
        if let obj = data {
            textData = obj.snapshot()
        } else {
            textData = TextData()
            textData.isTextSelected = options.isTextSelected
        }
        
        willBeginInput()
        let coverImage = getInputCoverImage()
        let controller = InputTextViewController(context: context, data: textData, coverImage: coverImage)
        controller.modalPresentationStyle = .fullScreen
        present(controller, animated: true, completion: nil)
    }
    
    /// 获取输入界面的占位图
    private func getInputCoverImage() -> UIImage? {
        return contentView.screenshot().gaussianImage(context: blurContext, blur: 8)
    }
    
    /// 准备开始输入文本
    private func willBeginInput() {
        hasPendingEdit = true
        toolView.topCoverView.isHidden = true
        toolView.bottomCoverView.isHidden = true
        toolView.doneButton.isHidden = true
        toolView.editOptionsView.isHidden = true
        contentView.deactivateAllTextView()
    }
    
    /// 已经结束输入文本
    private func didEndInputting() {
        hasPendingEdit = false
        toolView.topCoverView.isHidden = false
        toolView.bottomCoverView.isHidden = false
        toolView.doneButton.isHidden = false
        toolView.editOptionsView.isHidden = false
        contentView.scrollView.isScrollEnabled = true
        toolView.editOptionsView.unselectButtons()
    }
}

// MARK: - Action

extension PhotoEditorController {
    
    private func bindAction() {
        context.didReceiveAction { [weak self] (action) in
            return self?.didReceive(action: action) ?? false
        }
    }
    
    private func didReceive(action: PhotoEditorAction) -> Bool {
        let currentTime = Date().timeIntervalSince1970
        if lastOperationTime > currentTime && action.duration > 0 {
            return false
        }
        lastOperationTime = currentTime + action.duration
        
        switch action {
        case .empty:
            if toolView.currentOption != .crop {
                setTool(hidden: toolView.alpha == 1)
            }
        case .back:
            delegate?.photoEditorDidCancel(self)
            trackObserver?.track(event: .editorBack, userInfo: [.page: AnyImagePage.editorPhoto])
        case .done:
            guard mosaicState != .loading, !hasPendingEdit else { return false }
            guard let image = getResultImage() else {
                showAlert(message: AnyImageError.exportFailed.localizedDescription, stringConfig: options.theme)
                return false
            }
            contentView.deactivateAllTextView()
            contentView.isHidden = true
            setPlaceholderImage(image)
            if !options.cacheIdentifier.isEmpty {
                stack.setOutputImage(image, textCanvasWidth: contentView.imageView.bounds.width)
                stack.save()
            }
            delegate?.photoEditor(self, didFinishEditing: image, isEdited: stack.edit.isEdited)
            trackObserver?.track(event: .editorDone, userInfo: [.page: AnyImagePage.editorPhoto])
        case .toolOptionChanged(let option):
            guard !hasPendingEdit, mosaicState != .loading else { return false }
            if option == .mosaic, mosaicState != .ready { return false }
            context.toolOption = option
            toolOptionsDidChanged(option: option)
        case .brushBeginDraw, .mosaicBeginDraw:
            hasPendingEdit = true
            setTool(hidden: true)
        case .undo, .redo:
            guard mosaicState != .loading, !hasPendingEdit else { return false }
            if case .undo = action {
                let brushCount = stack.edit.brushData.count
                let mosaicStroke = stack.edit.mosaicData.last?.drawnPaths.last?.uuid
                stack.undo()
                if brushCount != stack.edit.brushData.count {
                    trackObserver?.track(event: .editorPhotoBrushUndo, userInfo: [:])
                } else if mosaicStroke != stack.edit.mosaicData.last?.drawnPaths.last?.uuid {
                    trackObserver?.track(event: .editorPhotoMosaicUndo, userInfo: [:])
                }
            } else {
                stack.redo()
            }
        case .brushChangeColor(let color):
            contentView.canvas.setBrush(color: color)
        case .brushFinishDraw(let stroke):
            stack.appendBrushStroke(stroke)
            hasPendingEdit = false
            setTool(hidden: false)
        case .mosaicChangeImage(let idx):
            contentView.mosaic?.setMosaicCoverImage(idx)
        case .mosaicFinishDraw(let index, let stroke):
            stack.appendMosaicStroke(stroke, index: index)
            hasPendingEdit = false
            setTool(hidden: false)
        case .cropUpdateOption(let option):
            contentView.setCrop(option)
        case .cropRotate:
            contentView.rotate()
            trackObserver?.track(event: .editorPhotoCropRotation, userInfo: [:])
        case .cropReset:
            contentView.cropReset()
            trackObserver?.track(event: .editorPhotoCropReset, userInfo: [:])
        case .cropCancel:
            trackObserver?.track(event: .editorPhotoCropCancel, userInfo: [:])
            if options.toolOptions.count == 1 {
                context.action(.back)
                return true
            }
            toolView.cropToolView.currentOption = stack.edit.cropData.resolvedOption(in: options.cropOptions)
            toolView.isExitingCrop = true
            contentView.cropCancel { [weak self] (_) in
                self?.didEndCropping()
            }
        case .cropDone:
            trackObserver?.track(event: .editorPhotoCropDone, userInfo: [:])
            toolView.isExitingCrop = true
            contentView.cropDone { [weak self] (_) in
                guard let self = self else { return }
                self.didEndCropping()
                if self.options.toolOptions.count == 1 {
                    self.context.action(.done)
                }
            }
        case .cropFinish(let data):
            stack.setCropData(data)
        case .textWillBeginEdit(let data):
            openInputController(data)
        case .textWillBeginMove(let data):
            stack.beginMoving(data)
            hasPendingEdit = true
            setTool(hidden: true)
        case .textCancelMove:
            hasPendingEdit = false
            stack.cancelMoving()
            setTool(hidden: false)
        case .textDidFinishMove(let data, let delete):
            hasPendingEdit = false
            stack.addTextData(data, delete: delete)
            setTool(hidden: false)
        case .textCancel:
            didEndInputting()
            contentView.restoreHiddenTextView()
        case .textDone(let data):
            didEndInputting()
            let original = stack.edit.textData.first { $0.id == data.id }
            if let old = original,
               old.text == data.text, old.colorIdx == data.colorIdx, old.isTextSelected == data.isTextSelected {
                contentView.restoreHiddenTextView()
                return true
            }
            if !data.text.isEmpty {
                contentView.prepareText(data)
                if let old = original {
                    data.frame.origin = CGPoint(x: old.frame.midX - data.frame.width / 2,
                                                y: old.frame.midY - data.frame.height / 2)
                    data.point = old.point
                    data.rotation = old.rotation
                }
            }
            stack.addTextData(data, delete: data.text.isEmpty)
        }
        return true
    }
    
    private func toolOptionsDidChanged(option: EditorPhotoToolOption?) {
        contentView.canvas.isUserInteractionEnabled = false
        contentView.mosaic?.isUserInteractionEnabled = false
        contentView.scrollView.isScrollEnabled = option == nil
        guard let option = option else { return }
        switch option {
        case .brush:
            contentView.canvas.isUserInteractionEnabled = true
            trackObserver?.track(event: .editorPhotoBrush, userInfo: [:])
        case .text:
            openInputController()
            trackObserver?.track(event: .editorPhotoText, userInfo: [:])
        case .crop:
            willBeginCrop()
            let saved = stack.edit.cropData
            toolView.cropToolView.currentOption = saved.resolvedOption(in: options.cropOptions)
            contentView.cropStart(with: saved.optionForCropStart(in: options.cropOptions))
            trackObserver?.track(event: .editorPhotoCrop, userInfo: [:])
        case .mosaic:
            contentView.mosaic?.isUserInteractionEnabled = true
            trackObserver?.track(event: .editorPhotoMosaic, userInfo: [:])
        }
    }
}

extension PhotoEditorController: PhotoEditingStackDelegate {
    
    func editingStack(_ stack: PhotoEditingStack, needUpdatePreview edit: PhotoEditingStack.Edit) {
        refreshControls()
        // Crop confirmation already animates the viewport to the committed state.
        guard !hasPendingEdit else { return }
        if edit.cropData != contentView.cropContext.lastCropData {
            contentView.restoreInitialEdit(edit)
            rememberWidths()
            return
        }
        contentView.updateView(with: edit)
    }
}
