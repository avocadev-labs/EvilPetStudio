// Draws the app icon from the approved artwork's geometry (measured on its 1254 px canvas):
// flat pastel pink rounded square, custom black block E with a rounded upper-left corner.
//   swiftc Tools/make_app_icon.swift -o /tmp/make_app_icon && /tmp/make_app_icon out.png
import Cocoa

let side: CGFloat = 1024, body: CGFloat = 824, margin: CGFloat = 100   // macOS icon grid
let reference: CGFloat = 1254                                          // artwork canvas
// Raw sRGB values sampled from the artwork (#F9A2AF, #111110); written untouched, then tagged sRGB.
let pink = NSColor(deviceRed: 0xF9 / 255.0, green: 0xA2 / 255.0, blue: 0xAF / 255.0, alpha: 1)
let ink = NSColor(deviceRed: 0x11 / 255.0, green: 0x11 / 255.0, blue: 0x10 / 255.0, alpha: 1)

/// Artwork coordinates (top-left origin, 1254 px) → icon coordinates (bottom-left origin).
func rect(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) -> NSRect {
    let k = body / reference
    return NSRect(x: margin + x0 * k, y: margin + (reference - y1) * k, width: (x1 - x0) * k, height: (y1 - y0) * k)
}

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(side), pixelsHigh: Int(side), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let square = NSRect(x: margin, y: margin, width: body, height: body)
pink.setFill()
NSBezierPath(roundedRect: square, xRadius: body * 0.2, yRadius: body * 0.2).fill()   // artwork: radius 251 / 1254

ink.setFill()
let k = body / reference
// Stem with the rounded upper-left corner (radius 157 in the artwork), then the three bars.
let stem = rect(373, 231, 575, 995)
let corner = 157 * k
let stemPath = NSBezierPath()
stemPath.move(to: NSPoint(x: stem.minX, y: stem.minY))
stemPath.line(to: NSPoint(x: stem.minX, y: stem.maxY - corner))
stemPath.appendArc(withCenter: NSPoint(x: stem.minX + corner, y: stem.maxY - corner), radius: corner, startAngle: 180, endAngle: 90, clockwise: true)
stemPath.line(to: NSPoint(x: stem.maxX, y: stem.maxY))
stemPath.line(to: NSPoint(x: stem.maxX, y: stem.minY))
stemPath.close()
stemPath.fill()
// Bars start inside the stem so no anti-aliased seam shows where they join.
rect(560, 231, 880, 394).fill()   // top bar
rect(560, 535, 778, 689).fill()   // middle bar (shorter)
rect(560, 837, 880, 995).fill()   // bottom bar
NSGraphicsContext.current = nil
let tagged = rep.retagging(with: .sRGB)!
try! tagged.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
