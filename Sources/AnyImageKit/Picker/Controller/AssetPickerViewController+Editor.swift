//
//  AssetPickerViewController+Editor.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2020/12/23.
//  Copyright © 2020-2022 AnyImageKit.org. All rights reserved.
//

import UIKit

#if ANYIMAGEKIT_ENABLE_EDITOR

extension AssetPickerViewController {

    func openEditor(with asset: Asset, skipLivePhotoConfirm: Bool = false) {
        guard let displayIndex = displayIndex(for: asset) else { return }
        if !skipLivePhotoConfirm && manager.shouldConfirmLivePhotoEdit(for: asset) {
            confirmLivePhotoEdit(theme: manager.options.theme) { [weak self] in
                self?.openEditor(with: asset, skipLivePhotoConfirm: true)
            }
            return
        }
        if asset.mediaType == .photo || asset.mediaType == .photoLive {
            if let image = asset._images[.initial] {
                showEditor(image, identifier: asset.identifier, tag: displayIndex)
            } else {
                view.hud.show(text: manager.options.theme[string: .loading])
                let options = _PhotoFetchOptions(sizeMode: .preview(manager.options.largePhotoMaxWidth)) { (progress, error, isAtEnd, info) in
                    DispatchQueue.main.async {
                        _print("Downloading photo from iCloud: \(progress)")
                        self.view.hud.show(text: self.manager.options.theme[string: .pickerDownloadingFromiCloud] + "\(Int(progress * 100))%")
                    }
                }
                manager.requestPhoto(for: asset.phAsset, options: options) { [weak self] result in
                    guard let self = self else { return }
                    DispatchQueue.main.async {
                        switch result {
                        case .success(let response):
                            if !response.isDegraded {
                                self.view.hud.hide()
                                self.showEditor(response.image, identifier: asset.identifier, tag: displayIndex)
                            }
                        case .failure(let error):
                            self.view.hud.hide()
                            _print(error)
                        }
                    }
                }
            }
        } else if asset.phAsset.mediaType == .video {
            manager.cancelFetch(for: asset.identifier)
            var videoOptions = manager.options.editorVideoOptions
            videoOptions.enableDebugLog = manager.options.enableDebugLog
            let image = asset._images[.initial]
            let controller = ImageEditorController(video: asset.phAsset, placeholderImage: image, options: videoOptions, delegate: self)
            present(controller, animated: false, completion: nil)
        }
    }
    
    private func showEditor(_ image: UIImage, identifier: String, tag: Int) {
        var options = manager.options.editorPhotoOptions
        options.enableDebugLog = manager.options.enableDebugLog
        options.cacheIdentifier = identifier.replacingOccurrences(of: "/", with: "-")
        let controller = ImageEditorController(photo: image, options: options, delegate: self)
        controller.tag = tag
        present(controller, animated: true, completion: nil)
    }
}

// MARK: - ImageEditorControllerDelegate
extension AssetPickerViewController: ImageEditorControllerDelegate {
    
    func imageEditorDidCancel(_ editor: ImageEditorController) {
        editor.dismiss(animated: true, completion: nil)
    }
    
    func imageEditor(_ editor: ImageEditorController, didFinishEditing result: EditorResult) {
        editor.dismiss(animated: true, completion: nil)
        guard result.type == .photo else { return }
        guard let photoData = try? Data(contentsOf: result.mediaURL) else { return }
        guard let photo = UIImage(data: photoData) else { return }
        guard let asset = section.asset(at: editor.tag) else { return }
        manager.applyPhotoEdit(photo, isEdited: result.isEdited, to: asset)
        if let cell = section.cellForItem(at: editor.tag) as? AssetCell {
            cell.config(.init(asset: asset, manager: manager))
        }
        if !asset.isSelected { // Select
            selectItem(editor.tag)
            if manager.options.selectLimit == 1 && manager.selectedAssets.count == 1 {
                doneButtonTapped(toolBar.doneButton)
            }
        }
    }
}

extension AnyImageViewController {
    
    func confirmLivePhotoEdit(theme: PickerTheme, confirm: @escaping () -> Void) {
        let alert = UIAlertController(title: theme[string: .pickerEditWillCloseLivePhoto], message: nil, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: theme[string: .cancel], style: .cancel))
        alert.addAction(UIAlertAction(title: theme[string: .pickerContinueEdit], style: .default, handler: { _ in
            confirm()
        }))
        present(alert, animated: true)
    }
}

#endif
