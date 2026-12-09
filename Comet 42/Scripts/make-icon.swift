// Renders the Comet app icon to a 1024px PNG. Usage: swift Scripts/make-icon.swift out.png
//
// A synthwave night: a striped sun on a neon grid, with the comet crossing in front of it. The
// comet is the same shape as the in-app mark (Sources/Comet/UI/CometGlyph.swift): a round head
// flying to the upper right, one bold tapered tail and two streaks. Keeping them identical
// means the Dock icon, the menu-bar icon and the panel header all read as one brand, and the
// bold, dark-haloed shapes survive at 16 and 32 px, where the scene behind them blurs away.
import AppKit
import CoreGraphics
import SwiftUI

let size: CGFloat = 1024
let output = CommandLine.arguments.dropFirst().first ?? "AppIcon.png"
let space = CGColorSpace(name: CGColorSpace.displayP3)!
let context = CGContext(
    data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        colorSpace: space,
        components: [
            CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255,
            CGFloat(hex & 0xFF) / 255, alpha
        ])!
}

func gradient(_ stops: [(UInt32, CGFloat, CGFloat)]) -> CGGradient {
    CGGradient(
        colorsSpace: space, colors: stops.map { color($0.0, $0.1) } as CFArray,
        locations: stops.map(\.2))!
}

/// The macOS icon grid: an 824pt tile centred on a 1024 canvas, with continuous (squircle)
/// corners like Apple's own icons, so macOS 26 shows it as is rather than on a grey tile.
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
func squircle(_ rect: CGRect, radius: CGFloat) -> CGPath {
    RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect).cgPath
}
let tilePath = squircle(tile, radius: 185)

// Soft drop shadow under the tile.
context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: color(0x000000, 0.35))
context.addPath(tilePath)
context.setFillColor(color(0x0C0428))
context.fillPath()
context.restoreGState()

context.saveGState()
context.addPath(tilePath)
context.clip()

// The scene's horizon, a little below the middle, so the sky gets room for the comet.
let horizon: CGFloat = 372

// Night sky: deep indigo at the top, warming through violet to a magenta glow at the horizon.
context.drawLinearGradient(
    gradient([(0x0C0428, 1, 0), (0x24094F, 1, 0.45), (0x6A1470, 1, 0.8), (0xD62C8C, 1, 1)]),
    start: CGPoint(x: 512, y: tile.maxY), end: CGPoint(x: 512, y: horizon), options: [])

// Stars: few and fixed, kept away from the comet so they never read as noise.
let stars: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
    (215, 840, 5, 0.9), (330, 880, 3, 0.6), (180, 700, 3, 0.55), (420, 800, 2.5, 0.45),
    (860, 860, 3, 0.55), (895, 560, 2.5, 0.45), (300, 560, 2.5, 0.4)
]
for (x, y, r, a) in stars {
    context.setFillColor(color(0xFFFFFF, a))
    context.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
}

// The sun: a big disc sitting on the horizon, yellow to magenta, sliced by bands that widen
// toward the ground, the oldest synthwave sign there is.
let sunCentre = CGPoint(x: 470, y: horizon + 10)
let sunRadius: CGFloat = 235
context.drawRadialGradient(
    gradient([(0xFF3EA5, 0.55, 0), (0xFF3EA5, 0.18, 0.55), (0xFF3EA5, 0, 1)]),
    startCenter: sunCentre, startRadius: sunRadius * 0.6, endCenter: sunCentre, endRadius: sunRadius * 1.7,
    options: [])
context.saveGState()
context.addEllipse(in: CGRect(
    x: sunCentre.x - sunRadius, y: sunCentre.y - sunRadius, width: sunRadius * 2, height: sunRadius * 2))
context.clip()
let bands = CGMutablePath()
bands.addRect(tile.insetBy(dx: -50, dy: -50))
var bandY = sunCentre.y + sunRadius * 0.42
var bandHeight: CGFloat = 9
while bandY > horizon {
    bands.addRect(CGRect(x: tile.minX - 10, y: bandY - bandHeight, width: tile.width + 20, height: bandHeight))
    bandY -= bandHeight + 30
    bandHeight *= 1.32
}
context.addPath(bands)
context.clip(using: .evenOdd)
context.clip(to: CGRect(x: tile.minX, y: horizon, width: tile.width, height: tile.maxY - horizon))
context.drawLinearGradient(
    gradient([(0xFFE45C, 1, 0), (0xFFB13D, 1, 0.45), (0xFF5A8A, 1, 0.8), (0xFF3EA5, 1, 1)]),
    start: CGPoint(x: 512, y: sunCentre.y + sunRadius), end: CGPoint(x: 512, y: horizon), options: [])
context.restoreGState()

// The floor: a dark plain with a neon grid running to a vanishing point on the horizon.
let floorRect = CGRect(x: tile.minX, y: tile.minY, width: tile.width, height: horizon - tile.minY)
context.saveGState()
context.clip(to: floorRect)
context.drawLinearGradient(
    gradient([(0x2A0A4A, 1, 0), (0x0E0429, 1, 1)]),
    start: CGPoint(x: 512, y: horizon), end: CGPoint(x: 512, y: tile.minY), options: [])
context.setShadow(offset: .zero, blur: 14, color: color(0xFF3EA5, 0.9))
context.setStrokeColor(color(0xFF4FB0, 0.9))
context.setLineWidth(5)
for index in -7...7 {
    let x = CGFloat(index)
    context.move(to: CGPoint(x: 512 + x * 46, y: horizon))
    context.addLine(to: CGPoint(x: 512 + x * 250, y: tile.minY - 40))
}
for step in 1...6 {
    let t = CGFloat(step) / 6
    let y = horizon - (horizon - tile.minY + 30) * t * t
    context.move(to: CGPoint(x: tile.minX, y: y))
    context.addLine(to: CGPoint(x: tile.maxX, y: y))
}
context.strokePath()
context.restoreGState()

// The horizon line itself, hot pink with a glow.
context.saveGState()
context.setShadow(offset: .zero, blur: 22, color: color(0xFF3EA5, 1))
context.setFillColor(color(0xFFB3DD))
context.fill(CGRect(x: tile.minX, y: horizon - 3, width: tile.width, height: 6))
context.restoreGState()

// The comet, in the glyph's unit coordinates (y down), crossing the sky in front of the sun.
// Its tail ends on the horizon; its head flies clear of the sun, against the dark sky.
let art = CGRect(x: tile.minX + 190, y: tile.minY + 250, width: 540, height: 540)
func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
    CGPoint(x: art.minX + x * art.width, y: art.maxY - y * art.height)
}
let side = art.width
let head = point(0.72, 0.28)
let radius = 0.2 * side
let tip = point(0.05, 0.95)
let dx = tip.x - head.x
let dy = tip.y - head.y
let length = (dx * dx + dy * dy).squareRoot()
let along = CGPoint(x: dx / length, y: dy / length)
let across = CGPoint(x: -along.y, y: along.x)

func offset(_ base: CGPoint, across a: CGFloat, along b: CGFloat) -> CGPoint {
    CGPoint(x: base.x + across.x * a + along.x * b, y: base.y + across.y * a + along.y * b)
}

/// A wedge from a base of half-width `width` to a point, bowed slightly outward.
func wedge(from start: CGPoint, width: CGFloat, to end: CGPoint) -> CGPath {
    let mid = CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
    let path = CGMutablePath()
    path.move(to: offset(start, across: width, along: 0))
    path.addQuadCurve(to: end, control: offset(mid, across: width * 0.45, along: 0))
    path.addQuadCurve(
        to: offset(start, across: -width, along: 0), control: offset(mid, across: -width * 0.45, along: 0))
    path.closeSubpath()
    return path
}

/// A needle for the streaks: pointed at both ends, widest a fifth of the way along.
func needle(from start: CGPoint, to end: CGPoint, width: CGFloat) -> CGPath {
    let ex = end.x - start.x
    let ey = end.y - start.y
    let path = CGMutablePath()
    let near = CGPoint(x: start.x + ex * 0.2, y: start.y + ey * 0.2)
    path.move(to: start)
    path.addQuadCurve(to: end, control: offset(near, across: width * 2, along: 0))
    path.addQuadCurve(to: start, control: offset(near, across: -width * 2, along: 0))
    path.closeSubpath()
    return path
}

func fill(_ path: CGPath, from start: CGPoint, to end: CGPoint, _ stops: [(UInt32, CGFloat, CGFloat)]) {
    context.saveGState()
    context.addPath(path)
    context.clip()
    context.drawLinearGradient(gradient(stops), start: start, end: end, options: [.drawsBeforeStartLocation])
    context.restoreGState()
}

// A dark halo first, so the comet separates from the bright sun behind it at small sizes.
let tailPath = wedge(from: head, width: radius, to: tip)
context.saveGState()
context.setShadow(offset: .zero, blur: 36, color: color(0x0C0428, 0.95))
context.addPath(tailPath)
context.addEllipse(in: CGRect(x: head.x - radius, y: head.y - radius, width: radius * 2, height: radius * 2))
context.setFillColor(color(0x0C0428, 0.9))
context.fillPath()
context.restoreGState()

// Tail: as wide as the head where it leaves it, white at the head, through neon cyan to violet.
fill(
    tailPath, from: head, to: tip,
    [(0xFFFFFF, 1, 0), (0x9FFBFF, 1, 0.25), (0x2DE2E6, 1, 0.6), (0x8B5CF6, 0.9, 1)])

// The two streaks, as in the glyph, a little fainter than the tail.
let gap = radius * 1.45
for (sign, reach) in [(CGFloat(1), 0.62), (-1, 0.5)] {
    let start = offset(head, across: sign * gap, along: radius * 0.1)
    let end = offset(head, across: sign * gap, along: length * reach)
    context.saveGState()
    context.setShadow(offset: .zero, blur: 18, color: color(0x2DE2E6, 0.8))
    fill(
        needle(from: start, to: end, width: side * 0.045), from: start, to: end,
        [(0xE6FFFF, 1, 0), (0x2DE2E6, 0.85, 0.6), (0x8B5CF6, 0.3, 1)])
    context.restoreGState()
}

// The head: a crisp disc with a cyan halo, shaded so it reads as a sphere, not a hole.
context.saveGState()
context.setShadow(offset: .zero, blur: 60, color: color(0x2DE2E6, 1))
context.setFillColor(color(0xFFFFFF))
let headRect = CGRect(x: head.x - radius, y: head.y - radius, width: radius * 2, height: radius * 2)
context.fillEllipse(in: headRect)
context.restoreGState()
context.saveGState()
context.addEllipse(in: headRect)
context.clip()
let highlight = CGPoint(x: head.x + radius * 0.3, y: head.y + radius * 0.35)
context.drawRadialGradient(
    gradient([(0xFFFFFF, 1, 0), (0xEFFFFF, 1, 0.55), (0xA8F4FF, 1, 1)]),
    startCenter: highlight, startRadius: 0, endCenter: head, endRadius: radius, options: [])
context.restoreGState()

// Glassy top sheen.
context.drawLinearGradient(
    gradient([(0xFFFFFF, 0.14, 0), (0xFFFFFF, 0, 1)]),
    start: CGPoint(x: 512, y: tile.maxY), end: CGPoint(x: 512, y: tile.midY + 60), options: [])
context.restoreGState()

// Rim: brighter along the top edge, fading toward the bottom, like light catching glass.
context.saveGState()
context.addPath(squircle(tile.insetBy(dx: 2, dy: 2), radius: 183))
context.setLineWidth(4)
context.replacePathWithStrokedPath()
context.clip()
context.drawLinearGradient(
    gradient([(0xFFFFFF, 0.38, 0), (0xFFFFFF, 0.1, 0.5), (0xFFFFFF, 0.06, 1)]),
    start: CGPoint(x: 512, y: tile.maxY), end: CGPoint(x: 512, y: tile.minY), options: [])
context.restoreGState()

let image = context.makeImage()!
let rep = NSBitmapImageRep(cgImage: image)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
print("Wrote \(output)")
