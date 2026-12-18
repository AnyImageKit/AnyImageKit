//
//  AssetPickerViewController+LiquidGlass.swift
//  AnyImageKit
//
//  Created by Ray Jiang on 2025/10/21.
//  Copyright © 2025 AnyImageKit.org. All rights reserved.
//

import UIKit
import Photos

struct LGScrollAnchor {
    let indexPath: IndexPath
    let relativePositionInCell: CGFloat
    let viewportAnchorY: CGFloat
}

extension AssetPickerViewController {
    
    func lgSetupNavigation() {
        guard #available(iOS 26.0, *), !manager.options.designRequiresCompatibility else { return }
        
        lgView.closeButton = UIBarButtonItem(image: manager.options.theme[icon: .closeButton], landscapeImagePhone: nil, style: .plain, target: self, action: #selector(cancelButtonTapped(_:)))
        navigationItem.leftBarButtonItem = lgView.closeButton
        
        lgView.doneButton = UIBarButtonItem(image: manager.options.theme[icon: .doneButton], landscapeImagePhone: nil, style: .prominent, target: self, action: #selector(lgDoneButtonTapped(_:)))
        lgView.doneButton.isEnabled = false
        navigationItem.rightBarButtonItem = lgView.doneButton
        
        navigationItem.titleView = lgView.albumButton
        #if canImport(UIKit, _version: 9127.0.84)
        if #available(iOS 27.0, *), ScreenHelper.isFoldable {
            navigationItem.navigationBarMinimization.minimizationBehavior = .never
        }
        #endif
        lgUpdateBarButtonAppearance(options: manager.options)
    }
    
    func lgSetupAlbumMenu() {
        guard #available(iOS 26.0, *), !manager.options.designRequiresCompatibility else { return }
        
        let children: [UIMenuElement] = albums.map { album in
            let action = UIAction(title: "\(album.title) (\(album.count.description))", image: nil, state: self.album == album ? .on : .off) { [weak self] _ in
                guard let self = self else { return }
                self.displayAlbum(album)
                self.lgSetupAlbumMenu()
                self.lgView.setAlbumTitle(album.title)
            }
            return action
        }
        
        lgView.albumButton.menu = UIMenu(title: "", children: children)
    }
    
}

extension AssetPickerViewController {
    
    func lgSetupToolBar() {
        guard #available(iOS 26.0, *), !manager.options.designRequiresCompatibility else { return }
        
        let safeArea = view.safeAreaLayoutGuide
        view.addSubview(lgView.toolBar)
        lgView.toolBar.snp.makeConstraints { make in
            make.leading.trailing.bottom.equalTo(safeArea)
            make.height.equalTo(48)
        }

        lgView.toolBar.addSubview(lgView.previewToolBar)
        lgView.previewToolBar.snp.makeConstraints { make in
            make.leading.centerY.equalToSuperview()
            make.width.equalTo(72)
        }
        lgView.toolBar.addSubview(lgView.moreToolBar)
        lgView.moreToolBar.snp.makeConstraints { make in
            make.centerY.width.equalTo(lgView.previewToolBar)
            make.trailing.equalToSuperview()
        }

        if showsMediaTypeFilterBar {
            filterBar.update(options: manager.options)
            lgView.toolBar.addSubview(filterBar)
            filterBar.snp.makeConstraints { make in
                make.center.equalToSuperview()
                make.leading.greaterThanOrEqualTo(lgView.previewToolBar.snp.trailing)
                make.trailing.lessThanOrEqualTo(lgView.moreToolBar.snp.leading)
                make.width.lessThanOrEqualTo(280)
                make.width.equalTo(280).priority(.high)
            }
        }

        lgView.limitedButton.addTarget(self, action: #selector(limitedButtonTapped), for: .touchUpInside)
        view.addSubview(lgView.limitedButton)
        lgView.limitedButton.snp.makeConstraints { make in
            make.centerX.equalTo(safeArea)
            make.leading.greaterThanOrEqualTo(safeArea).offset(15)
            make.trailing.lessThanOrEqualTo(safeArea).offset(-15)
            make.width.equalTo(safeArea).offset(-30).priority(.high)
            make.width.lessThanOrEqualTo(420)
            make.bottom.equalTo(lgView.toolBar.snp.top).offset(-16)
            make.height.equalTo(48)
        }
        
        lgSetupToolBarMenu()
    }
    
    func lgSetupToolBarMenu() {
        guard #available(iOS 26.0, *), !manager.options.designRequiresCompatibility else { return }
        
        lgView.previewButton = UIBarButtonItem(image: manager.options.theme[icon: .previewButton], landscapeImagePhone: nil, style: .plain, target: self, action: #selector(previewButtonTapped))
        lgView.previewButton.isEnabled = false
        lgView.previewButton.width = 44
        lgView.moreButton = UIBarButtonItem(image: manager.options.theme[icon: .moreButton], primaryAction: nil, menu: makeLGToolBarMenu())
        lgView.moreButton.width = 44
        lgView.limitedBarButton.target = self
        lgView.limitedBarButton.action = #selector(limitedButtonTapped)
        lgUpdateBarButtonAppearance(options: manager.options)
        lgView.previewToolBar.items = [lgView.previewButton]
        lgView.moreToolBar.items = [lgView.moreButton]

        // The vertical bar APIs first shipped in the iOS 27.1 SDK.
        #if canImport(UIKit, _version: 9127.0.85)
        if #available(iOS 27.1, *), ScreenHelper.isFoldable {
            registerForTraitChanges(UITraitCollection.systemTraitsAffectingVerticalBarEdge) { (picker: AssetPickerViewController, _) in
                picker.view.setNeedsLayout()
            }
        }
        #endif
    }

    func lgUpdateToolBarPlacement() {
        #if canImport(UIKit, _version: 9127.0.85)
        guard #available(iOS 27.1, *), ScreenHelper.isFoldable, !manager.options.designRequiresCompatibility else { return }
        let usesVerticalBar = traitCollection.verticalBarEdge != .unspecified
        if usesVerticalBar != lgView.previewToolBar.isHidden {
            if usesVerticalBar {
                lgView.previewToolBar.items = nil
                lgView.moreToolBar.items = nil
                lgView.previewButton.axisBehavior = .verticalPreferred
                lgView.moreButton.axisBehavior = .verticalPreferred
                toolbarItems = lgVerticalToolBarItems()
            } else {
                toolbarItems = nil
                lgView.previewButton.axisBehavior = .automatic
                lgView.moreButton.axisBehavior = .automatic
                lgView.previewToolBar.items = [lgView.previewButton]
                lgView.moreToolBar.items = [lgView.moreButton]
            }

            lgView.previewToolBar.isHidden = usesVerticalBar
            lgView.moreToolBar.isHidden = usesVerticalBar
            let showsBottomToolBar = !usesVerticalBar || showsMediaTypeFilterBar
            lgView.toolBar.isHidden = !showsBottomToolBar
            lgView.toolBar.snp.updateConstraints { make in
                make.height.equalTo(showsBottomToolBar ? 48 : 0)
            }
            updateLGCollectionBottomInset(showsBottomToolBar: showsBottomToolBar)
            if didCollapseLimitedButton {
                lgView.limitedButton.isHidden = usesVerticalBar
            }
            lgView.previewToolBar.snp.updateConstraints { make in
                make.width.equalTo(usesVerticalBar ? 0 : 72)
            }
        }
        if let navigationController,
           navigationController.topViewController === self,
           navigationController.isToolbarHidden == usesVerticalBar {
            navigationController.setToolbarHidden(!usesVerticalBar, animated: false)
        }
        #endif
    }
    
    func updateLimitedButton() {
        guard #available(iOS 26.0, *), !manager.options.designRequiresCompatibility else { return }
        let button = lgView.limitedButton
        guard !didCollapseLimitedButton, !button.isHidden, button.frame.width > 48, didAppear else { return }
        didCollapseLimitedButton = true
        if lgView.previewToolBar.isHidden {
            setToolbarItems(lgVerticalToolBarItems(), animated: true)
            UIView.animate(withDuration: 0.25, animations: {
                button.alpha = 0
            }, completion: { _ in
                button.isHidden = self.lgView.previewToolBar.isHidden
                self.collapseLGLimitedButton()
                button.alpha = self.manager.options.scrollIndicator == .verticalBar && self.indicatorView.inPan ? 0.01 : 1
            })
            return
        }

        UIView.animate(withDuration: 0.25) {
            self.collapseLGLimitedButton()
            self.view.layoutIfNeeded()
        }
    }

    @available(iOS 26.0, *)
    private func collapseLGLimitedButton() {
        lgView.collapseLimitedButtonTitle()
        lgView.limitedButton.snp.remakeConstraints { make in
            make.left.equalTo(view.safeAreaLayoutGuide).offset(15)
            make.bottom.equalTo(lgView.toolBar.snp.top).offset(-16)
            make.width.height.equalTo(48)
        }
    }

    @available(iOS 26.0, *)
    private func lgVerticalToolBarItems() -> [UIBarButtonItem] {
        var items: [UIBarButtonItem] = [.flexibleSpace()]
        if didCollapseLimitedButton {
            items += [lgView.limitedBarButton, .fixedSpace()]
        }
        items += [lgView.previewButton, .fixedSpace(), lgView.moreButton]
        return items
    }
    
    func lgUpdateBarButtonAppearance(options: PickerOptionsInfo) {
        guard #available(iOS 26.0, *), !options.designRequiresCompatibility else { return }

        lgView.limitedBarButton.image = lgView.limitedButton.configuration?.image
        lgView.limitedBarButton.accessibilityLabel = options.theme[string: .pickerLimitedPhotosPermissionButtonTitle]

        lgView.closeButton.image = options.theme[icon: .closeButton]
        lgView.closeButton.accessibilityLabel = options.theme[string: .cancel]
        options.theme.applyBarButtonConfiguration(.close, to: lgView.closeButton)

        lgView.doneButton.image = options.theme[icon: .doneButton]
        lgView.doneButton.tintColor = options.theme[color: .primary]
        lgView.doneButton.accessibilityLabel = options.theme[string: .done]
        options.theme.applyBarButtonConfiguration(.done, to: lgView.doneButton)

        lgView.previewButton.image = options.theme[icon: .previewButton]
        lgView.previewButton.accessibilityLabel = options.theme[string: .preview]
        options.theme.applyBarButtonConfiguration(.preview, to: lgView.previewButton)

        lgView.moreButton.image = options.theme[icon: .moreButton]
        lgView.moreButton.accessibilityLabel = options.theme[string: .pickerMoreOptions]
        options.theme.applyBarButtonConfiguration(.more, to: lgView.moreButton)
    }

    private func makeLGToolBarMenu() -> UIMenu {
        let columnLevels = lgColumnNumberLevels
        let currentLevelIndex = lgCurrentColumnLevelIndex(in: columnLevels)
        let canZoomIn = currentLevelIndex > 0
        let canZoomOut = currentLevelIndex < columnLevels.count - 1
        
        var children: [UIMenuElement] = []
        
        if manager.options.allowUseOriginalImage {
            let action = UIAction(title: manager.options.theme[string: .pickerOriginalImage],
                                  image: UIImage(systemName: manager.useOriginalImage ? "checkmark.circle" : "circle"),
                                  identifier: nil,
                                  discoverabilityTitle: nil,
                                  attributes: lgMenuActionAttributes(enabled: true),
                                  state: .off) { [weak self] _ in
                self?.toggleLGOriginalImage()
            }
            children.append(action)
        }
        
        let zoomIn = UIAction(title: manager.options.theme[string: .pickerZoomIn],
                              image: UIImage(systemName: "plus.magnifyingglass"),
                              identifier: nil,
                              discoverabilityTitle: nil,
                              attributes: lgMenuActionAttributes(enabled: canZoomIn),
                              state: .off) { [weak self] _ in
            self?.changeLGColumnNumber(by: -1)
        }
        let zoomOut = UIAction(title: manager.options.theme[string: .pickerZoomOut],
                               image: UIImage(systemName: "minus.magnifyingglass"),
                               identifier: nil,
                               discoverabilityTitle: nil,
                               attributes: lgMenuActionAttributes(enabled: canZoomOut),
                               state: .off) { [weak self] _ in
            self?.changeLGColumnNumber(by: 1)
        }
        children.append(
            UIMenu(title: manager.options.theme[string: .pickerDisplayOptions], options: .displayInline, children: [
                zoomIn,
                zoomOut
            ])
        )

        let sortByDateCaptured = UIAction(title: manager.options.theme[string: .pickerSortByDateCaptured],
                                          state: lgAssetSortOption == .capturedDate ? .on : .off) { [weak self] _ in
            self?.changeLGAssetSortOption(.capturedDate)
        }
        let sortByRecentlyAdded = UIAction(title: manager.options.theme[string: .pickerSortByRecentlyAdded],
                                           state: lgAssetSortOption == .recentlyAdded ? .on : .off) { [weak self] _ in
            self?.changeLGAssetSortOption(.recentlyAdded)
        }
        children.append(
            UIMenu(title: "", options: .displayInline, children: [
                sortByDateCaptured,
                sortByRecentlyAdded
            ])
        )
        
        return UIMenu(title: "", children: children)
    }
    
    var lgColumnNumberLevels: [Int] {
        if manager.options.autoCalculateColumnNumber, let widthBasedColumnCount {
            let maxLevel = max(widthBasedColumnCount, ScreenHelper.isFoldable ? 6 : 8)
            return Array(3...maxLevel)
        }
        return Array(min(3, manager.options.columnNumber)...max(5, manager.options.columnNumber))
    }
    
    private func lgCurrentColumnLevelIndex(in levels: [Int]) -> Int {
        let currentColumnCount = section.columnCount
        guard let index = levels.firstIndex(of: currentColumnCount) else {
            return levels.enumerated().min(by: { abs($0.element - currentColumnCount) < abs($1.element - currentColumnCount) })?.offset ?? 0
        }
        return index
    }
    
    private func toggleLGOriginalImage() {
        manager.useOriginalImage.toggle()
        trackObserver?.track(event: .pickerOriginalImage,
                             userInfo: [.isOn: manager.useOriginalImage, .page: AnyImagePage.pickerAsset])
        refreshLGMoreMenu()
    }
    
    func changeLGColumnNumber(by delta: Int) {
        let columnLevels = lgColumnNumberLevels
        let currentLevelIndex = lgCurrentColumnLevelIndex(in: columnLevels)
        let newIndex = min(max(currentLevelIndex + delta, 0), columnLevels.count - 1)
        let newValue = columnLevels[newIndex]
        guard newValue != section.columnCount else { return }
        
        let scrollAnchor = captureLGScrollAnchor()
        
        lgColumnNumberDelta = newValue - baseColumnCount
        UIView.performWithoutAnimation {
            invalidateCollectionItemSizes()
        }
        restoreLGScrollAnchor(scrollAnchor)
    }
    
    private func changeLGAssetSortOption(_ option: LGAssetSortOption) {
        guard option != lgAssetSortOption else { return }
        lgAssetSortOption = option
        reloadAlbumForCurrentDisplay()
        refreshLGMoreMenu()
    }
    
    func captureLGScrollAnchor() -> LGScrollAnchor? {
        let minOffsetY = -collectionView.adjustedContentInset.top
        let maxOffsetY = max(minOffsetY, collectionView.contentSize.height - collectionView.bounds.height + collectionView.adjustedContentInset.bottom)
        let epsilon: CGFloat = 2
        
        let viewportAnchorY: CGFloat
        if collectionView.contentOffset.y <= minOffsetY + epsilon {
            viewportAnchorY = collectionView.adjustedContentInset.top + 1
        } else if collectionView.contentOffset.y >= maxOffsetY - epsilon {
            viewportAnchorY = collectionView.bounds.height - collectionView.adjustedContentInset.bottom - 1
        } else {
            viewportAnchorY = collectionView.adjustedContentInset.top + (collectionView.bounds.height - collectionView.adjustedContentInset.top - collectionView.adjustedContentInset.bottom) / 2
        }
        
        let contentAnchorY = collectionView.contentOffset.y + viewportAnchorY
        let visibleIndexPaths = collectionView.indexPathsForVisibleItems
        guard !visibleIndexPaths.isEmpty else { return nil }
        
        let anchorIndexPath = visibleIndexPaths.min { lhs, rhs in
            guard let lhsFrame = collectionView.layoutAttributesForItem(at: lhs)?.frame,
                  let rhsFrame = collectionView.layoutAttributesForItem(at: rhs)?.frame else {
                return false
            }
            return abs(lhsFrame.midY - contentAnchorY) < abs(rhsFrame.midY - contentAnchorY)
        } ?? visibleIndexPaths[0]
        
        guard let frame = collectionView.layoutAttributesForItem(at: anchorIndexPath)?.frame,
              frame.height > 0 else {
            return nil
        }
        
        let relativePosition = min(max((contentAnchorY - frame.minY) / frame.height, 0), 1)
        return LGScrollAnchor(indexPath: anchorIndexPath,
                              relativePositionInCell: relativePosition,
                              viewportAnchorY: viewportAnchorY)
    }
    
    func restoreLGScrollAnchor(_ anchor: LGScrollAnchor?) {
        guard let anchor else { return }
        
        collectionView.layoutIfNeeded()
        
        guard anchor.indexPath.section < collectionView.numberOfSections,
              anchor.indexPath.item < collectionView.numberOfItems(inSection: anchor.indexPath.section),
              let frame = collectionView.layoutAttributesForItem(at: anchor.indexPath)?.frame else {
            return
        }
        
        let targetOffsetY = frame.minY + frame.height * anchor.relativePositionInCell - anchor.viewportAnchorY
        let minOffsetY = -collectionView.adjustedContentInset.top
        let maxOffsetY = max(minOffsetY, collectionView.contentSize.height - collectionView.bounds.height + collectionView.adjustedContentInset.bottom)
        let clampedOffsetY = min(max(targetOffsetY, minOffsetY), maxOffsetY)
        
        collectionView.setContentOffset(CGPoint(x: collectionView.contentOffset.x, y: clampedOffsetY), animated: false)
    }
    
    func refreshLGMoreMenu() {
        guard #available(iOS 26.0, *), !manager.options.designRequiresCompatibility else { return }
        lgView.moreButton.menu = makeLGToolBarMenu()
    }
    
    private func lgMenuActionAttributes(enabled: Bool) -> UIMenuElement.Attributes {
        if #available(iOS 16.0, *) {
            return enabled ? [.keepsMenuPresented] : [.disabled]
        }
        return enabled ? [] : [.disabled]
    }
}
