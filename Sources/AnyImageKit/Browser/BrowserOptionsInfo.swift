//
//  BrowserOptionsInfo.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2025/10/10.
//  Copyright © 2025 AnyImageKit.org. All rights reserved.
//

import UIKit

public struct BrowserOptionsInfo {
    
    /// Theme
    /// - Default: Auto
    public var theme: BrowserTheme = .init(style: .auto)
    
    public var index: Int = 0
    
    /// All resources displayed in the list.
    public var resources: [BrowserResource] = []

    var lazyResourceCount: Int?
    var lazyResourceProvider: ((Int) -> BrowserResource)?
    var fitsImageToViewport = true

    /// Indicates whether to use the legacy UI design.
    /// Reads `UIDesignRequiresCompatibility` from the host app's Info.plist.
    /// When the value is `true`, the library will switch to the old-style UI instead of using the new Liquid Glass design (iOS 26+).
    /// On iOS 27 or later, builds made with Xcode 27 or later always return `false`.
    public var designRequiresCompatibility: Bool {
        ScreenHelper.designRequiresCompatibility
    }

    var resourceCount: Int {
        lazyResourceCount ?? resources.count
    }

    func resource(at index: Int) -> BrowserResource {
        if let lazyResourceProvider {
            return lazyResourceProvider(index)
        }
        return resources[index]
    }
    
    public var placeholdImage: UIImage?
    
    public var previewClass: BrowserPreviewController.Type = BrowserPreviewController.self

    public var showStatusBar: Bool = true

    public var singleTapAction: BrowserSingleTapAction = .none
    
    // PHAsset supported types
    public var phAssetSupportedTypes: MediaTypeOption = [.photo, .video, .photoGIF, .photoLive]
    
    public init() {
        
    }
}

public enum BrowserSingleTapAction {
    case none
    case dismiss
}
