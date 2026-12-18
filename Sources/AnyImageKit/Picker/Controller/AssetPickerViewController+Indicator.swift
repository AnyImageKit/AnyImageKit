//
//  AssetPickerViewController+Indicator.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2025/9/4.
//  Copyright © 2025 AnyImageKit.org. All rights reserved.
//

import UIKit
import Combine

extension AssetPickerViewController {
        
    /// Handle the pan gesture of the indicator.
    @objc func panIndicator(gr: UIPanGestureRecognizer) {
        if gr.state == .began {
            indicatorFollowsContentOffset = true
            indicatorView.inPan = true
            manager.isDraggingScrollIndicator = true
            showIndicator(true)
        }
        
        let point = gr.translation(in: view)
        gr.setTranslation(CGPoint(x: 0, y: 0), in: view)
        
        let newIndicatorY = indicatorView.frame.origin.y + point.y
        let newContentOffsetY = getContentOffsetY(from: newIndicatorY)
        let finalIndicatorY = getIndicatorY(from: newContentOffsetY)
        
        collectionView.contentOffset.y = newContentOffsetY
        indicatorView.snp.updateConstraints({ (make) in
            make.top.equalTo(collectionView).offset(finalIndicatorY)
        })
        
        if gr.state == .ended || gr.state == .cancelled || gr.state == .failed {
            indicatorView.inPan = false
            manager.isDraggingScrollIndicator = false
            showIndicator(false)
            DispatchQueue.main.async { [weak self] in
                self?.updateVisibleCellState()
            }
        }
    }
    
    /// Update the position of the indicator.
    func updateIndicator() {
        guard manager.options.scrollIndicator != .none, section.itemCount > 50 else {
            indicatorView.isHidden = true
            return
        }
        guard !indicatorView.inPan, indicatorView.bounds.height > 0 else { return }
        let startsAtBottom = manager.options.scrollIndicator == .verticalBar
            && manager.options.orderByDate == .asc
            && !indicatorFollowsContentOffset
        let offset: CGFloat
        if startsAtBottom {
            offset = getBottomIndicatorY()
            guard offset > getTopSafeMargin() else { return }
        } else {
            offset = getIndicatorY(from: collectionView.contentOffset.y)
        }
        guard offset.isFinite else { return }
        indicatorView.snp.updateConstraints { make in
            make.top.equalTo(collectionView).offset(offset)
        }
        indicatorView.isHidden = false
    }
    
    /// Show or hide the indicator and tool bar.
    func showIndicator(_ show: Bool) {
        if section.itemCount <= 50 {
            indicatorView.isHidden = true
            return
        }
        if show {
            indicatorView.isHidden = false
        }
        switch manager.options.scrollIndicator {
        case .none:
            break
        case .horizontalBar:
            if show {
                indicatorView.hideIndicatorCancellable?.cancel()
                UIView.performWithoutAnimation {
                    updateIndicator()
                    view.layoutIfNeeded()
                }
                UIView.animate(withDuration: 0.25) {
                    self.indicatorView.alpha = 1
                }
            } else {
                indicatorView.hideIndicatorCancellable?.cancel()
                indicatorView.hideIndicatorCancellable = Just(())
                    .delay(for: .seconds(1.5), scheduler: RunLoop.main)
                    .sink { [weak self] in
                        UIView.animate(withDuration: 0.25) {
                            self?.indicatorView.alpha = 0
                        }
                    }
            }
        case .verticalBar:
            let hiddenToolBar = show && indicatorView.inPan
            setStatusBar(hidden: hiddenToolBar)
            UIView.animate(withDuration: 0.25) {
                self.indicatorView.indicatorImageView.alpha = show ? 1 : 0.4
                self.navigationController?.navigationBar.alpha = hiddenToolBar ? 0.01 : 1
                self.filterBar.alpha = hiddenToolBar ? 0.01 : 1
                self.toolBar.alpha = hiddenToolBar ? 0.01 : 1
                self.lgView.toolBar.alpha = hiddenToolBar ? 0.01 : 1
                if ScreenHelper.isFoldable, #available(iOS 26.0, *), !self.manager.options.designRequiresCompatibility {
                    self.navigationController?.toolbar.alpha = hiddenToolBar ? 0.01 : 1
                }
                self.lgView.limitedButton.alpha = hiddenToolBar ? 0.01 : 1
                self.permissionView.alpha = hiddenToolBar ? 0.01 : 1
                self.topDateIndicatorView.alpha = hiddenToolBar ? 1 : 0.0
            }
        }
    }
    
    func handleIndicatorWhenScrollViewDidScroll(_ scrollView: UIScrollView) {
        switch manager.options.scrollIndicator {
        case .none:
            break
        case .horizontalBar:
            indicatorView.update(getFirstVisibleAsset(), options: manager.options)
            if !indicatorView.inPan {
                updateIndicator()
            }
        case .verticalBar:
            if indicatorView.inPan {
                topDateIndicatorView.update(getFirstVisibleAsset(), options: manager.options)
            } else {
                updateIndicator()
            }
        }
    }
    
    private func getFirstVisibleAsset() -> Asset? {
        let indexPaths = collectionView.indexPathsForVisibleItems
        if let first = indexPaths.min() {
            return section.asset(at: first.item)
        }
        return nil
    }
}

// MARK: - Calculation
extension AssetPickerViewController {
    
    private func getTopSafeMargin() -> CGFloat {
        if #available(iOS 26.0, *), !manager.options.designRequiresCompatibility {
            let navigationBarMaxY = navigationController?.navigationBar.frame.maxY ?? view.safeAreaInsets.top
            return max(view.safeAreaInsets.top, navigationBarMaxY - collectionView.frame.minY)
        }
        return view.safeAreaInsets.top + (filterBar.isHidden ? 0 : 44)
    }
    
    private func getBottomSafeMargin() -> CGFloat {
        if #available(iOS 26.0, *), !manager.options.designRequiresCompatibility {
            let limitedHeight = lgView.limitedButton.isHidden ? 0 : (view.bounds.height - lgView.limitedButton.frame.minY)
            let toolBarHeight = lgView.toolBar.isHidden ? view.safeAreaInsets.bottom : (view.bounds.height - lgView.toolBar.frame.minY)
            return max(toolBarHeight, limitedHeight)
        }
        return permissionView.isHidden ? toolBar.frame.height : toolBar.frame.height + permissionView.frame.height
    }

    private func getBottomIndicatorY() -> CGFloat {
        collectionView.bounds.height - getBottomSafeMargin() - indicatorView.bounds.height
    }
    
    private func getIndicatorY(from contentOffsetY: CGFloat) -> CGFloat {
        let topSafeMargin: CGFloat = getTopSafeMargin()
        let maxIndicatorY = getBottomIndicatorY()
        
        let adjustedInset = collectionView.adjustedContentInset
        let totalScrollableHeight = collectionView.contentSize.height - collectionView.bounds.height + adjustedInset.top + adjustedInset.bottom
        guard totalScrollableHeight > 0 else { return topSafeMargin }
        
        let scrollProgress = (contentOffsetY + adjustedInset.top) / totalScrollableHeight
        
        let indicatorTrackHeight = maxIndicatorY - topSafeMargin
        guard indicatorTrackHeight > 0 else { return topSafeMargin }
        
        var indicatorY = topSafeMargin + scrollProgress * indicatorTrackHeight
        
        indicatorY = max(topSafeMargin, min(indicatorY, maxIndicatorY))
        
        return indicatorY
    }

    private func getContentOffsetY(from indicatorY: CGFloat) -> CGFloat {
        let topSafeMargin: CGFloat = getTopSafeMargin()
        
        let maxIndicatorY = getBottomIndicatorY()
        let clampedIndicatorY = max(topSafeMargin, min(indicatorY, maxIndicatorY))

        let indicatorTrackHeight = maxIndicatorY - topSafeMargin
        let adjustedInset = collectionView.adjustedContentInset
        guard indicatorTrackHeight > 0 else { return -adjustedInset.top }

        let indicatorProgress = (clampedIndicatorY - topSafeMargin) / indicatorTrackHeight
        
        let totalScrollableHeight = max(0, collectionView.contentSize.height - collectionView.bounds.height + adjustedInset.top + adjustedInset.bottom)
        
        let contentOffsetY = indicatorProgress * totalScrollableHeight - adjustedInset.top
        
        return contentOffsetY
    }
}
