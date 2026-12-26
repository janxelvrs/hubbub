// Zeichnet das App-Icon und schreibt Resources/AppIcon.icns.
// Aufruf im Projektordner: swift bin/make-icon.swift
import AppKit

/// Balken des „M“ als (Oberkante, Unterkante), 0 = oben, 1 = unten.
let bars: [(top: CGFloat, bottom: CGFloat)] = [(0, 1), (0.10, 0.56), (0.36, 0.82), (0.10, 0.56), (0, 1)]

func color(_ hex: Int) -> CGColor {
    CGColor(
        srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

func draw(pixels: Int) -> CGImage {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)

    // Apples Raster: 824er Kachel auf 1024er Fläche.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: tile, cornerWidth: 186, cornerHeight: 186, transform: nil)
    context.saveGState()
    // Schatten rechnet in Pixeln und ignoriert die Skalierung oben.
    let unit = CGFloat(pixels) / 1024
    context.setShadow(offset: CGSize(width: 0, height: -10 * unit), blur: 24 * unit, color: CGColor(gray: 0, alpha: 0.3))
    context.addPath(shape)
    context.setFillColor(color(0xF0442E))
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(shape)
    context.clip()
    let gradient = CGGradient(colorsSpace: space, colors: [color(0xFF7A45), color(0xE5302F)] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    context.restoreGState()

    // Kleine Größen brauchen kräftigere Balken, sonst verschwimmt das M.
    let small = pixels <= 32
    let width: CGFloat = small ? 88 : 80
    let gap: CGFloat = small ? 50 : 44
    let height: CGFloat = 470
    let left = 512 - (5 * width + 4 * gap) / 2
    context.setFillColor(color(0xFFF6EC))
    for (index, bar) in bars.enumerated() {
        let rect = CGRect(
            x: left + CGFloat(index) * (width + gap), y: 512 + height / 2 - bar.bottom * height,
            width: width, height: (bar.bottom - bar.top) * height)
        context.addPath(CGPath(roundedRect: rect, cornerWidth: width / 2, cornerHeight: width / 2, transform: nil))
    }
    context.fillPath()
    return context.makeImage()!
}

let iconset = FileManager.default.temporaryDirectory.appending(path: "mumbl-\(UUID()).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: iconset) }
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        let png = NSBitmapImageRep(cgImage: draw(pixels: points * scale)).representation(using: .png, properties: [:])!
        try png.write(to: iconset.appending(path: name))
    }
}
let tool = try Process.run(
    URL(fileURLWithPath: "/usr/bin/iconutil"),
    arguments: ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"])
tool.waitUntilExit()
exit(tool.terminationStatus)
