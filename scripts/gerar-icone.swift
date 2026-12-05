// Draws the Bilhetes app icon at every size the asset catalog needs.
// Usage: swift scripts/gerar-icone.swift Bilhetes/Assets.xcassets/AppIcon.appiconset
import AppKit

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

/// Draws on a 1024 × 1024 canvas (y up).
func drawIcon() {
    // Background: rounded square on the macOS icon grid (824 pt with 100 pt margins).
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)
    NSGraphicsContext.saveGraphicsState()
    let tileShadow = NSShadow()
    tileShadow.shadowColor = color(0x000000, 0.25)
    tileShadow.shadowOffset = NSSize(width: 0, height: -10)
    tileShadow.shadowBlurRadius = 24
    tileShadow.set()
    color(0x4A7BE8).setFill()
    tilePath.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: color(0x7AB0FF), ending: color(0x3A64D8))?.draw(in: tilePath, angle: -90)

    // Note, slightly tilted, with a folded bottom-right corner.
    NSGraphicsContext.saveGraphicsState()
    let transform = NSAffineTransform()
    transform.translateX(by: 500, yBy: 500)
    transform.rotate(byDegrees: 6)
    transform.translateX(by: -500, yBy: -500)
    transform.concat()

    let note = CGRect(x: 235, y: 225, width: 530, height: 530)
    let fold: CGFloat = 110
    let notePath = NSBezierPath()
    notePath.move(to: CGPoint(x: note.minX, y: note.maxY))
    notePath.line(to: CGPoint(x: note.maxX, y: note.maxY))
    notePath.line(to: CGPoint(x: note.maxX, y: note.minY + fold))
    notePath.line(to: CGPoint(x: note.maxX - fold, y: note.minY))
    notePath.line(to: CGPoint(x: note.minX, y: note.minY))
    notePath.close()

    NSGraphicsContext.saveGraphicsState()
    let noteShadow = NSShadow()
    noteShadow.shadowColor = color(0x000000, 0.3)
    noteShadow.shadowOffset = NSSize(width: 0, height: -14)
    noteShadow.shadowBlurRadius = 30
    noteShadow.set()
    color(0xFFE066).setFill()
    notePath.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: color(0xFFEE8A), ending: color(0xFFD43B))?.draw(in: notePath, angle: -90)

    let foldPath = NSBezierPath()
    foldPath.move(to: CGPoint(x: note.maxX, y: note.minY + fold))
    foldPath.line(to: CGPoint(x: note.maxX - fold, y: note.minY + fold))
    foldPath.line(to: CGPoint(x: note.maxX - fold, y: note.minY))
    foldPath.close()
    color(0xE5B51E).setFill()
    foldPath.fill()

    // Checklist: a checked box with a line, then two lines.
    let ink = color(0x6B5A12, 0.55)
    let box = CGRect(x: note.minX + 62, y: note.maxY - 150, width: 64, height: 64)
    let boxPath = NSBezierPath(roundedRect: box, xRadius: 14, yRadius: 14)
    color(0x3A64D8).setFill()
    boxPath.fill()
    let check = NSBezierPath()
    check.move(to: CGPoint(x: box.minX + 15, y: box.midY))
    check.line(to: CGPoint(x: box.minX + 28, y: box.minY + 17))
    check.line(to: CGPoint(x: box.maxX - 13, y: box.maxY - 16))
    check.lineWidth = 10
    check.lineCapStyle = .round
    check.lineJoinStyle = .round
    NSColor.white.setStroke()
    check.stroke()

    ink.setFill()
    NSBezierPath(roundedRect: CGRect(x: box.maxX + 30, y: box.midY - 12, width: 260, height: 24), xRadius: 12, yRadius: 12).fill()
    NSBezierPath(roundedRect: CGRect(x: note.minX + 62, y: note.maxY - 250, width: 380, height: 24), xRadius: 12, yRadius: 12).fill()
    NSBezierPath(roundedRect: CGRect(x: note.minX + 62, y: note.maxY - 330, width: 300, height: 24), xRadius: 12, yRadius: 12).fill()
    NSGraphicsContext.restoreGraphicsState()

    // A collapsed note: pink bubble at the top-right corner.
    let bubble = CGRect(x: 650, y: 640, width: 170, height: 170)
    let bubblePath = NSBezierPath(ovalIn: bubble)
    NSGraphicsContext.saveGraphicsState()
    let bubbleShadow = NSShadow()
    bubbleShadow.shadowColor = color(0x000000, 0.3)
    bubbleShadow.shadowOffset = NSSize(width: 0, height: -10)
    bubbleShadow.shadowBlurRadius = 22
    bubbleShadow.set()
    color(0xFF8FB8).setFill()
    bubblePath.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: color(0xFFB3CF), ending: color(0xF0679B))?.draw(in: bubblePath, angle: -90)
    color(0xFFFFFF, 0.9).setStroke()
    bubblePath.lineWidth = 8
    bubblePath.stroke()
}

func png(pixels: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    let scale = CGFloat(pixels) / 1024
    let transform = NSAffineTransform()
    transform.scale(by: scale)
    transform.concat()
    drawIcon()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let output = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? ".")
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
        try png(pixels: points * scale).write(to: output.appendingPathComponent(name))
        images.append(["filename": name, "idiom": "mac", "scale": "\(scale)x", "size": "\(points)x\(points)"])
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
let json = try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
try json.write(to: output.appendingPathComponent("Contents.json"))
print("Ícone gerado em \(output.path)")
