//
//  BrowserLayout.swift
//  AnyImageKit
//

import UIKit

struct BrowserLayout {
    static let videoControlMaxWidth: CGFloat = 600

    let topArea: CGRect
    let closeButtonSize: CGFloat

    init(
        bounds: CGRect,
        safeArea: UIEdgeInsets,
        isLiquidGlass: Bool,
        occlusions: [CGRect] = []
    ) {
        let width = bounds.width
        closeButtonSize = isLiquidGlass ? 44 : 35
        let top = max(12, safeArea.top) + 8
        let side: CGFloat = isLiquidGlass ? 16 : 8
        var topLeft = safeArea.left + side
        var topRight = safeArea.right + side
        let topBand = CGRect(x: bounds.minX, y: top, width: width, height: closeButtonSize)
        for rect in occlusions where rect.intersects(topBand) {
            if rect.maxX <= bounds.midX {
                topLeft = max(topLeft, rect.maxX - bounds.minX + 8)
            } else if rect.minX >= bounds.midX {
                topRight = max(topRight, bounds.maxX - rect.minX + 8)
            }
        }
        topArea = CGRect(
            x: bounds.minX + topLeft,
            y: top,
            width: max(0, width - topLeft - topRight),
            height: closeButtonSize
        )
    }

    func closeButtonFrame(isRTL: Bool) -> CGRect {
        let x = isRTL ? topArea.maxX - closeButtonSize : topArea.minX
        return CGRect(x: x, y: topArea.minY, width: closeButtonSize, height: closeButtonSize)
    }

    func pageCenterX(in bounds: CGRect, width: CGFloat, isRTL: Bool) -> CGFloat {
        let closeFrame = closeButtonFrame(isRTL: isRTL)
        let minCenter = isRTL
            ? topArea.minX + width / 2
            : closeFrame.maxX + 12 + width / 2
        let maxCenter = isRTL
            ? closeFrame.minX - 12 - width / 2
            : topArea.maxX - width / 2
        guard minCenter <= maxCenter else {
            return topArea.midX
        }
        return min(max(bounds.midX, minCenter), maxCenter)
    }
}

struct BrowserGlassAppearance {
    let isDarkBackground: Bool
    let interfaceStyle: UIUserInterfaceStyle
    let foregroundColor: UIColor

    init(options: BrowserOptionsInfo, traitCollection: UITraitCollection) {
        let isDark = options.theme[color: .background].browserIsDark(in: traitCollection)
        self.isDarkBackground = isDark
        self.interfaceStyle = isDark ? .dark : .light
        self.foregroundColor = isDark ? options.theme[color: .primary] : .label
    }

    static func makeCapsuleGlassView(isInteractive: Bool = false, isHidden: Bool = true) -> UIVisualEffectView? {
        guard #available(iOS 26.0, *) else { return nil }
        let effect = UIGlassEffect(style: .regular)
        effect.isInteractive = isInteractive
        let view = UIVisualEffectView(effect: effect)
        view.cornerConfiguration = .capsule()
        view.isUserInteractionEnabled = false
        view.isHidden = isHidden
        return view
    }
}

extension UIColor {
    func browserIsDark(in traitCollection: UITraitCollection) -> Bool {
        let resolved = resolvedColor(with: traitCollection)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        if resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha) {
            return (0.299 * red + 0.587 * green + 0.114 * blue) < 0.5
        }
        var white: CGFloat = 0
        if resolved.getWhite(&white, alpha: &alpha) {
            return white < 0.5
        }
        return true
    }
}
