import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments[1])

let square = NSRect(x: 0, y: 0, width: 1024, height: 1024)
let background = NSColor(srgbRed: 0.075, green: 0.16, blue: 0.14, alpha: 1)
let mint = NSColor(srgbRed: 0.76, green: 0.90, blue: 0.74, alpha: 1)
let light = NSColor(srgbRed: 0.49, green: 0.73, blue: 0.58, alpha: 1)

func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, radius: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: radius, yRadius: radius)
}

func line(_ points: [NSPoint], color: NSColor, width: CGFloat) {
    let path = NSBezierPath()
    path.move(to: points[0])
    for point in points.dropFirst() { path.line(to: point) }
    path.lineWidth = width
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    color.setStroke()
    path.stroke()
}

func draw(size: Int) throws -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                                  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let context = NSGraphicsContext.current!.cgContext
    context.scaleBy(x: CGFloat(size) / square.width, y: CGFloat(size) / square.height)
    let tile = rounded(112, 112, 800, 800, radius: 182)
    NSColor(srgbRed: 0.0, green: 0.08, blue: 0.05, alpha: 0.28).setFill()
    rounded(112, 91, 800, 800, radius: 182).fill()
    background.setFill()
    tile.fill()
    NSGradient(starting: NSColor(srgbRed: 0.14, green: 0.32, blue: 0.25, alpha: 1),
               ending: background)?.draw(in: tile, angle: -53)

    let calendar = rounded(270, 314, 440, 390, radius: 74)
    mint.setFill()
    calendar.fill()
    background.setFill()
    rounded(313, 356, 354, 246, radius: 34).fill()
    for x in [382.0, 600.0] {
        line([NSPoint(x: x, y: 668), NSPoint(x: x, y: 741)], color: light, width: 36)
    }
    light.setFill()
    for y in [428.0, 515.0] {
        for x in [382.0, 467.0] {
            rounded(x - 18, y - 18, 36, 36, radius: 11).fill()
        }
    }

    background.setFill()
    NSBezierPath(ovalIn: NSRect(x: 506, y: 241, width: 271, height: 271)).fill()
    mint.setFill()
    NSBezierPath(ovalIn: NSRect(x: 537, y: 272, width: 209, height: 209)).fill()
    line([NSPoint(x: 642, y: 432), NSPoint(x: 642, y: 375), NSPoint(x: 680, y: 352)],
         color: background, width: 22)
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}

func lengthBytes(_ length: Int) -> Data {
    withUnsafeBytes(of: UInt32(length).bigEndian) { Data($0) }
}

// ICNS records contain a type code, their byte length, and PNG image data.
let representations = [
    ("icp4", 16), ("icp5", 32), ("icp6", 64), ("ic07", 128), ("ic08", 256), ("ic09", 512), ("ic10", 1024),
    ("ic11", 32), ("ic12", 64), ("ic13", 256), ("ic14", 512),
]
var records = Data()
for (type, size) in representations {
    let png = try draw(size: size)
    records.append(contentsOf: type.utf8)
    records.append(lengthBytes(8 + png.count))
    records.append(png)
}
var icon = Data("icns".utf8)
icon.append(lengthBytes(8 + records.count))
icon.append(records)
try icon.write(to: output)
