//
//  EditorVideoOptionsInfo.swift
//  AnyImageKit
//
//  Created by 蒋惠 on 2019/12/27.
//  Copyright © 2019-2022 AnyImageKit.org. All rights reserved.
//

import UIKit

public struct EditorVideoOptionsInfo {
    
    /// Theme
    public var theme: EditorTheme = .init()
    
    /// Tools appear along the bottom in compact windows and the leading edge in regular windows.
    /// Option sorting is arranged in a given array.
    ///
    /// - Default: [clip]
    public var toolOptions: [EditorVideoToolOption] = [.clip]
    
    /// Range of clip tool options.
    ///
    /// - Note: The value exceeding the range of 0 to 1 is not allowed.
    ///
    /// - Default: 0...1
    public var clipRange: ClosedRange<CGFloat> = 0...1
    
    /// Enable debug log
    /// - Default: false
    public var enableDebugLog: Bool = false

    public init() { }
}

extension EditorVideoOptionsInfo {
    var appearance: EditorAppearance { .current }
}

// MARK: - Deprecated
extension EditorVideoOptionsInfo {
    
    @available(*, deprecated, message: "Will be removed in version 1.0, Please set `theme[color: .primary]` instead.")
    public var tintColor: UIColor {
        get { theme[color: .primary] }
        set { theme[color: .primary] = newValue }
    }
}
