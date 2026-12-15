//
//  PickerOptionsInfo.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2019/12/27.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit
import Photos

// MARK: - PickerOptionsInfo
public struct PickerOptionsInfo {
    
    /// Theme
    /// - Default: Auto
    public var theme: PickerTheme = .init(style: .auto)
    
    /// Select Limit
    /// - Default: 9
    public var selectLimit: Int = 9
    
    /// Column Number
    /// - Default: 4
    public var columnNumber: Int = 4
    
    /// Auto Calculate Column Number
    /// On iPhone Duo and iPad, the picker calculates the column count from the available grid width.
    /// Other devices use `columnNumber`.
    /// - Default: true
    public var autoCalculateColumnNumber: Bool = true
    
    /// - Default: 1200
    public var photoMaxWidth: CGFloat = 1200
    
    /// Max Width for export Large Photo(When User pick original image)
    /// - Default: 1800
    public var largePhotoMaxWidth: CGFloat = 1800
    
    /// Allow Use Original Image
    /// - Default: false
    public var allowUseOriginalImage: Bool = false
    
    /// Album Options
    /// - Default: smart album + user create album
    public var albumOptions: PickerAlbumOption = [.smart, .userCreated]
    
    /// Select Options
    /// - Default: Photo
    /// - .photoLive and .photoGIF are subtype of .photo and will be treated as a photo when not explicitly indicated, otherwise special handling will be possible (playable & proprietary)
    public var selectOptions: MediaTypeOption = [.photo]
    
    /// Selection Tap Action
    /// - Default: Preview
    public var selectionTapAction: PickerSelectionTapAction = .preview
    
    /// Scroll Indicator
    /// - Default: None
    public var scrollIndicator: PickerScrollIndicator = .none
    
    /// Order by date
    /// - Default: ASC
    public var orderByDate: Sort = .asc
    
    /// Media type filter for the picker UI.
    /// Only effective when `selectOptions` contains both `.photo` and `.video`.
    /// - Default: `[.all, .photo, .video]`
    public var mediaTypeFilter: [PickerMediaTypeFilter] = [.all, .photo, .video]
    
    /// Preselect assets
    /// - Default: []
    public var preselectAssets: [String] = []
    
    /// Disable Rules
    /// - Default: []
    public var disableRules: [AssetDisableCheckRule] = []
    
    /// Clear all selected assets after switching album.
    /// - Default: false
    public var clearSelectionAfterSwitchingAlbum: Bool = false
    
    /// Indicates whether to use the legacy UI design.
    /// Reads `UIDesignRequiresCompatibility` from the host app's Info.plist.
    /// When the value is `true`, the library will switch to the old-style UI instead of using the new Liquid Glass design (iOS 26+).
    /// On iOS 27 or later, builds made with Xcode 27 or later always return `false`.
    public var designRequiresCompatibility: Bool {
#if compiler(>=6.4) // Xcode 27+
        if #available(iOS 27.0, *) {
            return false
        }
#endif
        return Bundle.main.object(forInfoDictionaryKey: "UIDesignRequiresCompatibility") as? Bool ?? false
    }
    
    /// Enable Debug Log
    /// - Default: false
    public var enableDebugLog: Bool = false
    
    #if ANYIMAGEKIT_ENABLE_EDITOR
    /// Save edited asset when picker dismiss with success
    /// - Default: true
    public var saveEditedAsset: Bool = true
    
    /// Editor Options
    /// - Default: []
    public var editorOptions: PickerEditorOption = []
    
    /// Editor photo option info items
    public var editorPhotoOptions: EditorPhotoOptionsInfo = .init()
    
    /// Editor video option info items
    /*public*/ var editorVideoOptions: EditorVideoOptionsInfo = .init()
    #endif
    
    #if ANYIMAGEKIT_ENABLE_CAPTURE
    /// Capture option info items
    public var captureOptions: CaptureOptionsInfo = .init()
    #endif
    
    #if ANYIMAGEKIT_ENABLE_EDITOR && ANYIMAGEKIT_ENABLE_CAPTURE
    /// Use Same Editor Options In Capture
    /// - Default: true
    public var useSameEditorOptionsInCapture: Bool = true
    #endif
    
    public init() {
        #if ANYIMAGEKIT_ENABLE_CAPTURE
        captureOptions.mediaOptions = []
        #endif
    }
}

// MARK: - Album Options
public struct PickerAlbumOption: OptionSet {
    
    /// Smart Album, managed by system
    public static let smart = PickerAlbumOption(rawValue: 1 << 0)
    
    /// User Created Album
    public static let userCreated = PickerAlbumOption(rawValue: 1 << 1)
    
    /// Shared Album
    public static let shared = PickerAlbumOption(rawValue: 1 << 2)
    
    public let rawValue: Int
    
    public init(rawValue: Int) {
        self.rawValue = rawValue
    }
}

// MARK: - Editor Options
public struct PickerEditorOption: OptionSet {
    
    /// Photo
    public static let photo = PickerEditorOption(rawValue: 1 << 0)
    
    /// Video: - TODO
    /*public*/ static let video = PickerEditorOption(rawValue: 1 << 1)

    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }
}

// MARK: - Picker Selection Tap Action
public enum PickerSelectionTapAction: Equatable {
    
    /// Preview
    /// - Default value
    case preview
    
    /// Quick pick
    /// - It will select photo instead of show preview controller when you click photo on asset picker controller
    case quickPick
    
    /// Open editor
    /// - It will open Editor instead of show preview controller when you click photo on asset picker controller
    case openEditor
}

extension PickerSelectionTapAction {
    
    var hideToolBar: Bool {
        switch self {
        case .quickPick, .openEditor:
            return true
        default:
            return false
        }
    }
}

// MARK: - PickerScrollIndicator
public enum PickerScrollIndicator {
    
    /// Do not show custom scroll indicator
    case none
    
    /// Horizontal bar
    /// - Show the date of the first visible photo on the bar
    case horizontalBar
    
    /// Vertical bar
    /// - Show the date of the first visible photo at the top while scrolling
    case verticalBar
}

// MARK: - PickerMediaTypeFilter
public struct PickerMediaTypeFilter: OptionSet {
    
    /// All
    public static let all = PickerMediaTypeFilter(rawValue: 1 << 0)
    
    /// Photo
    public static let photo = PickerMediaTypeFilter(rawValue: 1 << 1)
    
    /// Video
    public static let video = PickerMediaTypeFilter(rawValue: 1 << 2)

    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }
}

extension PickerMediaTypeFilter {
    
    public var title: String {
        switch self {
        case .all: return BundleHelper.localizedString(key: "ALL", module: .core)
        case .photo: return BundleHelper.localizedString(key: "PHOTO", module: .core)
        case .video: return BundleHelper.localizedString(key: "VIDEO", module: .core)
        default: return ""
        }
    }
}

@available(*, deprecated, message: "Will be removed in feature, Please use `MediaTypeOption` instead.")
public typealias PickerSelectOption = MediaTypeOption
