// Draws assets/logo.svg on a macOS icon tile. Usage: swift assets/make-icon.swift logo.svg out.iconset
import AppKit
let args = CommandLine.arguments
guard args.count == 3, let logo = NSImage(contentsOfFile: args[1]) else { fatalError("usage: logo.svg out.iconset") }
try FileManager.default.createDirectory(atPath: args[2], withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = points * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current!.imageInterpolation = .high
        let k = CGFloat(px) / 1024
        // Apple's grid: an 824 pt tile centred on a 1024 pt canvas.
        let tile = NSBezierPath(roundedRect: NSRect(x: 100 * k, y: 100 * k, width: 824 * k, height: 824 * k), xRadius: 186 * k, yRadius: 186 * k)
        NSGradient(starting: NSColor(srgbRed: 0.20, green: 0.22, blue: 0.27, alpha: 1),
                   ending: NSColor(srgbRed: 0.06, green: 0.07, blue: 0.09, alpha: 1))!.draw(in: tile, angle: -90)
        let w = (px <= 32 ? 580 : 500) * k   // a little larger where pixels are few
        let h = w * logo.size.height / logo.size.width
        logo.draw(in: NSRect(x: (CGFloat(px) - w) / 2, y: (CGFloat(px) - h) / 2, width: w, height: h))
        try rep.representation(using: .png, properties: [:])!
            .write(to: URL(fileURLWithPath: "\(args[2])/icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"))
    }
}
