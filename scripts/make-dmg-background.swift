//
//  make-dmg-background.swift
//  Build tools module: Draws the installer disk image background.
//

import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Generates the DMG Finder-window background artwork (docs/ui.md "DMG"):
// brand-tinted canvas, dashed drop target under Applications, a curved
// arrow whose arrowhead is tangent to the curve, and the drag caption.
// Drawn in Finder coordinates (top-left origin, y down) so the geometry
// matches the icon positions in release.sh (600×400 window, app at
// (150,190), Applications at (450,190), icon size 96).
// Usage: swift scripts/make-dmg-background.swift

let outDir = "resources/dmg"
let canvasW: CGFloat = 600
let canvasH: CGFloat = 400

let brand = CGColor(red: 0x4F / 255, green: 0x46 / 255, blue: 0xE5 / 255, alpha: 1)
let background = CGColor(red: 0xF2 / 255, green: 0xF1 / 255, blue: 0xFD / 255, alpha: 1)
let ink = CGColor(red: 0.22, green: 0.21, blue: 0.32, alpha: 1)

func makeBackground(scale: CGFloat) -> CGImage {
    let w = Int(canvasW * scale)
    let h = Int(canvasH * scale)
    guard let ctx = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { fatalError("no context") }
    ctx.scaleBy(x: scale, y: scale)
    // Top-left origin, y down — matches Finder positions.
    ctx.translateBy(x: 0, y: canvasH)
    ctx.scaleBy(x: 1, y: -1)

    ctx.setFillColor(background)
    ctx.fill(CGRect(x: 0, y: 0, width: canvasW, height: canvasH))

    // Dashed drop target under the Applications icon (centered 450,190).
    let drop = CGRect(x: 390, y: 130, width: 120, height: 120)
    ctx.setStrokeColor(brand.copy(alpha: 0.55)!)
    ctx.setLineWidth(2)
    ctx.setLineDash(phase: 0, lengths: [6, 4])
    ctx.addPath(CGPath(
        roundedRect: drop, cornerWidth: 12, cornerHeight: 12, transform: nil
    ))
    ctx.strokePath()

    // Curved arrow from the app icon to the drop target, bowed upward.
    let start = CGPoint(x: 215, y: 190)
    let cp1 = CGPoint(x: 265, y: 128)
    let cp2 = CGPoint(x: 325, y: 128)
    let end = CGPoint(x: 375, y: 182)
    ctx.setLineDash(phase: 0, lengths: [])
    ctx.setStrokeColor(brand)
    ctx.setLineWidth(3)
    ctx.setLineCap(.round)
    ctx.move(to: start)
    ctx.addCurve(to: end, control1: cp1, control2: cp2)
    ctx.strokePath()

    // Arrowhead tangent to the curve at `end`: the cubic's end tangent
    // is (end - cp2).
    let tangent = CGPoint(x: end.x - cp2.x, y: end.y - cp2.y)
    let length = (tangent.x * tangent.x + tangent.y * tangent.y).squareRoot()
    let ux = tangent.x / length
    let uy = tangent.y / length
    let back = CGPoint(x: end.x - ux * 14, y: end.y - uy * 14)
    let nx = -uy * 5
    let ny = ux * 5
    ctx.setFillColor(brand)
    ctx.move(to: end)
    ctx.addLine(to: CGPoint(x: back.x + nx, y: back.y + ny))
    ctx.addLine(to: CGPoint(x: back.x - nx, y: back.y - ny))
    ctx.closePath()
    ctx.fillPath()

    // Caption under the icons.
    let caption = "Drag Super Yap to Applications"
    let font = CTFontCreateUIFontForLanguage(.system, 17, nil)
    let line = CTLineCreateWithAttributedString(NSAttributedString(
        string: caption,
        attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font as Any,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): ink,
        ]
    ))
    let bounds = CTLineGetBoundsWithOptions(line, .useOpticalBounds)
    // Re-applying the top-left flip restores CG's y-up space for the text;
    // y=322-from-top is 78 from the bottom.
    ctx.translateBy(x: 0, y: canvasH)
    ctx.scaleBy(x: 1, y: -1)
    ctx.textPosition = CGPoint(x: (canvasW - bounds.width) / 2, y: canvasH - 322)
    CTLineDraw(line, ctx)

    guard let image = ctx.makeImage() else { fatalError("no image") }
    return image
}

func savePNG(_ image: CGImage, named name: String) {
    let url = URL(fileURLWithPath: "\(outDir)/\(name)")
    guard let dest = CGImageDestinationCreateWithURL(
        url as CFURL, UTType.png.identifier as CFString, 1, nil
    ) else { fatalError("no destination \(name)") }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { fatalError("write failed \(name)") }
    print("wrote \(outDir)/\(name)")
}

try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
savePNG(makeBackground(scale: 1), named: "background.png")
savePNG(makeBackground(scale: 2), named: "background@2x.png")
