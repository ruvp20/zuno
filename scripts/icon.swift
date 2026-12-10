import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for scale in [1, 2] {
    for points in [16, 32, 128, 256, 512] {
        let size = points * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.current = context
        let factor = CGFloat(size) / 1024
        context.cgContext.scaleBy(x: factor, y: factor)
        let tile = NSBezierPath(roundedRect: NSRect(x: 90, y: 90, width: 844, height: 844), xRadius: 194, yRadius: 194)
        NSGradient(starting: NSColor(calibratedWhite: 0.19, alpha: 1), ending: .black)!.draw(in: tile, angle: -70)
        for ring in 0..<19 {
            let angle = Double(ring) * .pi / 19
            for step in 0..<58 {
                let t = Double(step) * .pi / 29
                let x = 310 * cos(t)
                let y = 218 * sin(t)
                let depth = (sin(t + 2 * angle) + 1) / 2
                let radius = 4 + 6 * depth
                NSColor(calibratedRed: 0.52 + depth * 0.45, green: 0.77 + depth * 0.22, blue: 1, alpha: 0.4 + depth * 0.6).setFill()
                NSBezierPath(ovalIn: NSRect(x: 512 + x*cos(angle) - y*sin(angle) - radius,
                    y: 512 + x*sin(angle) + y*cos(angle) - radius, width: radius*2, height: radius*2)).fill()
            }
        }
        let suffix = scale == 2 ? "@2x" : ""
        let url = folder.appendingPathComponent("icon_\(points)x\(points)\(suffix).png")
        try bitmap.representation(using: .png, properties: [:])!.write(to: url)
    }
}
