#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

// Draw in a 1024-point coordinate system, independently at every icon size.
func image(size: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                               isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    ctx.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
    ctx.interpolationQuality = .high
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let box = CGRect(x: 96, y: 96, width: 832, height: 832)
    let shape = CGPath(roundedRect: box, cornerWidth: 200, cornerHeight: 200, transform: nil)
    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()
    let colors = [NSColor(calibratedRed: 0.12, green: 0.09, blue: 0.35, alpha: 1).cgColor,
                  NSColor(calibratedRed: 0.12, green: 0.28, blue: 0.72, alpha: 1).cgColor,
                  NSColor(calibratedRed: 0.08, green: 0.67, blue: 0.83, alpha: 1).cgColor] as CFArray
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors,
                              locations: [0, 0.53, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 170, y: 860),
                           end: CGPoint(x: 870, y: 140), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    // Subtle light along the top adds depth without reducing contrast.
    let glowColors = [NSColor.white.withAlphaComponent(0.17).cgColor,
                      NSColor.white.withAlphaComponent(0).cgColor] as CFArray
    let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: glowColors, locations: [0, 1])!
    ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 750, y: 840), startRadius: 0,
                           endCenter: CGPoint(x: 750, y: 840), endRadius: 650, options: [])
    ctx.restoreGState()

    // Two lyric lines on the right, staggered around a single eighth note.
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.94).cgColor)
    ctx.setLineCap(.round)
    ctx.setLineWidth(52)
    ctx.move(to: CGPoint(x: 568, y: 575)); ctx.addLine(to: CGPoint(x: 746, y: 575))
    ctx.move(to: CGPoint(x: 568, y: 443)); ctx.addLine(to: CGPoint(x: 697, y: 443))
    ctx.strokePath()
    ctx.setFillColor(NSColor.white.cgColor)
    // Note head and stem overlap to make one solid silhouette at small sizes.
    ctx.saveGState()
    ctx.translateBy(x: 376, y: 372)
    ctx.rotate(by: 0.22)
    ctx.fillEllipse(in: CGRect(x: -91, y: -61, width: 182, height: 122))
    ctx.restoreGState()
    let note = CGMutablePath()
    note.move(to: CGPoint(x: 420, y: 372))
    note.addLine(to: CGPoint(x: 420, y: 666))
    note.addQuadCurve(to: CGPoint(x: 447, y: 702), control: CGPoint(x: 420, y: 693))
    note.addLine(to: CGPoint(x: 550, y: 731))
    note.addQuadCurve(to: CGPoint(x: 577, y: 711), control: CGPoint(x: 577, y: 738))
    note.addLine(to: CGPoint(x: 577, y: 684))
    note.addQuadCurve(to: CGPoint(x: 558, y: 659), control: CGPoint(x: 577, y: 665))
    note.addLine(to: CGPoint(x: 475, y: 635))
    note.addLine(to: CGPoint(x: 475, y: 372))
    note.closeSubpath()
    ctx.addPath(note); ctx.fillPath()
    return rep
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let assets = root.appendingPathComponent("Assets", isDirectory: true)
let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".iconset", isDirectory: true)
try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: temp) }
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        let png = image(size: points * scale).representation(using: .png, properties: [:])!
        try png.write(to: temp.appendingPathComponent(name))
    }
}
try image(size: 1024).representation(using: .png, properties: [:])!.write(to: assets.appendingPathComponent("IconPreview.png"))
let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", temp.path, "-o", assets.appendingPathComponent("LyricsBar.icns").path]
try process.run()
process.waitUntilExit()
if process.terminationStatus != 0 { exit(process.terminationStatus) }
