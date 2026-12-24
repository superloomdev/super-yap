//
//  make-icon.swift
//  Build tools module: Draws the macOS app icon.
//

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Generates the menu-bar glyph imagesets. The app icon is the Liquid
// Glass `resources/AppIcon.icon` (Icon Composer format, decision 0002).
// Menu bar: 18 pt template glyphs (idle/transcribing/attention) plus
// four green recording frames (docs/ui.md "Menu bar item").
// Usage: swift scripts/make-icon.swift

let menubarDir = "resources/Assets.xcassets"

func context(size: Int) -> CGContext {
    guard let ctx = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        fatalError("no context")
    }
    return ctx
}

/// Draws the five rounded waveform bars centered in the canvas.
/// `heights` are 0…1 fractions of `maxHeight`.
func drawBars(
    _ ctx: CGContext,
    canvas: CGFloat,
    heights: [CGFloat],
    maxHeight: CGFloat,
    barWidth: CGFloat,
    gap: CGFloat,
    xOffset: CGFloat = 0,
    color: CGColor
) {
    let totalWidth = CGFloat(heights.count) * barWidth + CGFloat(heights.count - 1) * gap
    var x = (canvas - totalWidth) / 2 + xOffset
    ctx.setFillColor(color)
    for height in heights {
        let barHeight = maxHeight * height
        let rect = CGRect(x: x, y: (canvas - barHeight) / 2, width: barWidth, height: barHeight)
        ctx.addPath(CGPath(
            roundedRect: rect, cornerWidth: barWidth / 2, cornerHeight: barWidth / 2,
            transform: nil
        ))
        ctx.fillPath()
        x += barWidth + gap
    }
}

// MARK: - Menu bar glyphs (18 pt logical, drawn at `scale`)

let menubarCanvas: CGFloat = 18
let black = CGColor(gray: 0, alpha: 1)
let recordingGreen = CGColor(red: 0.16, green: 0.75, blue: 0.33, alpha: 1)

/// Renders a glyph at `scale` × the 18 pt canvas.
func makeGlyph(scale: CGFloat, draw: (CGContext) -> Void) -> CGImage {
    let pixels = Int(menubarCanvas * scale)
    let ctx = context(size: pixels)
    ctx.scaleBy(x: scale, y: scale)
    draw(ctx)
    guard let image = ctx.makeImage() else { fatalError("no image") }
    return image
}

/// Idle waveform — five bars, corrected spacing.
func drawIdle(_ ctx: CGContext) {
    drawBars(ctx, canvas: menubarCanvas,
             heights: [0.35, 0.7, 1.0, 0.7, 0.35],
             maxHeight: 14, barWidth: 2.2, gap: 1.4, color: black)
}

/// Transcribing — three clearly spaced dots.
func drawTranscribing(_ ctx: CGContext) {
    ctx.setFillColor(black)
    let dot: CGFloat = 2.8
    let gap: CGFloat = 3.0
    let total = 3 * dot + 2 * gap
    var x = (menubarCanvas - total) / 2
    for _ in 0 ..< 3 {
        ctx.fillEllipse(in: CGRect(x: x, y: (menubarCanvas - dot) / 2, width: dot, height: dot))
        x += dot + gap
    }
}

/// Attention — bars shifted left plus the exclamation badge.
func drawAttention(_ ctx: CGContext) {
    drawBars(ctx, canvas: menubarCanvas,
             heights: [0.35, 0.7, 1.0, 0.7, 0.35],
             maxHeight: 14, barWidth: 2.2, gap: 1.4,
             xOffset: -2.5, color: black)
    ctx.setFillColor(black)
    ctx.fill(CGRect(x: menubarCanvas - 2.4, y: 10.5, width: 1.8, height: 5.5))
    ctx.fillEllipse(in: CGRect(x: menubarCanvas - 2.4, y: 7.2, width: 1.8, height: 1.8))
}

/// Recording frames — the four-phase animated waveform, drawn green
/// (non-template so the green survives).
func drawRecording(frame: Int) -> (CGContext) -> Void {
    let profiles: [[CGFloat]] = [
        [0.45, 0.8, 1.0, 0.8, 0.45],
        [0.7, 1.0, 0.55, 0.9, 0.6],
        [0.95, 0.6, 0.9, 0.5, 1.0],
        [0.6, 0.9, 0.5, 1.0, 0.55],
    ]
    return { ctx in
        drawBars(ctx, canvas: menubarCanvas,
                 heights: profiles[frame],
                 maxHeight: 14, barWidth: 2.2, gap: 1.4, color: recordingGreen)
    }
}

// MARK: - Writers

func savePNG(_ image: CGImage, at path: String) {
    let url = URL(fileURLWithPath: path)
    guard let dest = CGImageDestinationCreateWithURL(
        url as CFURL, UTType.png.identifier as CFString, 1, nil
    ) else { fatalError("no destination \(path)") }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { fatalError("write failed \(path)") }
    print("wrote \(path)")
}

/// A macOS imageset's Contents.json — 1x/2x entries.
func imagesetContents(name: String) -> String {
    """
    {
      "images" : [
        { "idiom" : "mac", "scale" : "1x", "filename" : "\(name).png" },
        { "idiom" : "mac", "scale" : "2x", "filename" : "\(name)@2x.png" }
      ],
      "info" : { "author" : "xcode", "version" : 1 }
    }
    """
}

/// Writes one menubar imageset — 18 px @1x, 36 px @2x.
func writeMenubar(name: String, draw: (CGContext) -> Void) {
    let dir = "\(menubarDir)/\(name).imageset"
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    savePNG(makeGlyph(scale: 1, draw: draw), at: "\(dir)/\(name).png")
    savePNG(makeGlyph(scale: 2, draw: draw), at: "\(dir)/\(name)@2x.png")
    try? imagesetContents(name: name)
        .write(toFile: "\(dir)/Contents.json", atomically: true, encoding: .utf8)
}

// MARK: - Generate

writeMenubar(name: "menubar-idle", draw: drawIdle)
writeMenubar(name: "menubar-transcribing", draw: drawTranscribing)
writeMenubar(name: "menubar-attention", draw: drawAttention)
for frame in 0 ..< 4 {
    writeMenubar(name: "menubar-recording-\(frame)", draw: drawRecording(frame: frame))
}
