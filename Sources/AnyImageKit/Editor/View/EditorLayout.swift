//
//  EditorLayout.swift
//  AnyImageKit
//

import UIKit

struct EditorLayout {
    enum Mode { case compact, regular }

    let mode: Mode
    let area: CGRect
    let topArea: CGRect
    let cropFrame: CGRect

    init(bounds: CGRect, safeArea: UIEdgeInsets, options: EditorPhotoOptionsInfo? = nil,
         occlusions: [CGRect] = []) {
        let width = bounds.width
        // Wide phones in landscape can also accommodate the side tools.
        mode = width >= 600 ? .regular : .compact
        let bottom = bounds.maxY - max(24, safeArea.bottom)
        let side: CGFloat = width < 350 ? 12 : 24
        let top: CGFloat = mode == .compact && width >= 390 ? 24 : max(24, safeArea.top)
        area = CGRect(x: bounds.minX + side, y: top,
                      width: max(0, width - side * 2), height: max(0, bottom - top))
        var topLeft = side
        var topRight = side
        let topBand = CGRect(x: bounds.minX, y: top, width: width, height: 48)
        for rect in occlusions where rect.intersects(topBand) {
            if rect.maxX <= bounds.midX {
                topLeft = max(topLeft, rect.maxX - bounds.minX)
            } else if rect.minX >= bounds.midX {
                topRight = max(topRight, bounds.maxX - rect.minX)
            }
        }
        topArea = CGRect(x: bounds.minX + topLeft, y: top,
                         width: max(0, width - topLeft - topRight), height: area.height)
        let hasOptions = options.map { $0.cropOptions.count > 1 || $0.rotationDirection != .turnOff } ?? false
        let height: CGFloat = mode == .compact && hasOptions ? 108 : 48
        let cropTop = mode == .regular ? area.minY : bottom - height
        cropFrame = CGRect(x: area.minX, y: cropTop, width: area.width, height: height)
    }

    func doneFrame(intrinsicWidth: CGFloat, glass: Bool) -> CGRect {
        let width = max(glass ? 68 : 48, intrinsicWidth + (glass ? 32 : 0))
        return CGRect(x: area.maxX - width, y: mode == .regular ? area.minY : area.maxY - 48,
                      width: width, height: 48)
    }

    func optionsFrame(count: Int, doneWidth: CGFloat) -> CGRect {
        let available = mode == .regular ? area.height - 64 : area.width - doneWidth - 12
        let length = max(0, min(CGFloat(count * 56 - 8), available))
        return toolFrame(length: length, palette: false)
    }

    func toolFrame(length: CGFloat, palette: Bool) -> CGRect {
        if mode == .regular {
            return CGRect(x: palette ? area.maxX - 48 : area.minX,
                          y: max(area.minY + 64, area.midY - length / 2), width: 48, height: length)
        }
        return CGRect(x: area.minX, y: area.maxY - (palette ? 108 : 48), width: length, height: 48)
    }
}

extension UIView {
    var editorOcclusionFrames: [CGRect] {
        #if canImport(UIKit, _version: 9127.0.85)
        if #available(iOS 27.1, *) {
            return reservedRegions(kind: .occlusion).filter(\.isActive).map(\.frame)
        }
        #endif
        return []
    }
}
