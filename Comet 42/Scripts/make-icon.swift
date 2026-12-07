// Renders the Comet app icon to a 1024px PNG. Usage: swift Scripts/make-icon.swift out.png
//
// The comet is the same shape as the in-app mark (Sources/Comet/UI/CometGlyph.swift): a round
// head flying to the upper right, one bold tapered tail and two streaks. Keeping them identical
// means the Dock icon, the menu-bar icon and the panel header all read as one brand, and the
// bold shapes survive at 16 and 32 px, where thin gradients disappear.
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
context.setFillColor(color(0x0B1033))
context.fillPath()
context.restoreGState()

context.saveGState()
context.addPath(tilePath)
context.clip()

// Night sky: deep navy at the bottom-left, rising to violet where the comet flies.
context.drawLinearGradient(
    gradient([(0x080A2A, 1, 0), (0x1E1B6B, 1, 0.55), (0x5A33D6, 1, 1)]),
    start: CGPoint(x: tile.minX, y: tile.minY), end: CGPoint(x: tile.maxX, y: tile.maxY),
    options: [])

// The comet, in the glyph's unit coordinates (y down), placed on the tile with a margin.
let art = tile.insetBy(dx: 118, dy: 118)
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

// A bloom behind the head: enough to light the sky, not enough to swallow the shapes.
context.drawRadialGradient(
    gradient([(0x9BE8FF, 0.45, 0), (0x8B6CFF, 0.22, 0.4), (0x8B6CFF, 0, 1)]),
    startCenter: head, startRadius: 0, endCenter: head, endRadius: 400, options: [])

// Stars: few and fixed, kept away from the comet so they never read as noise.
let stars: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
    (230, 760, 5, 0.85), (330, 860, 3, 0.55), (180, 560, 3, 0.5), (860, 300, 4, 0.7),
    (760, 210, 3, 0.5), (620, 170, 2.5, 0.4), (880, 520, 2.5, 0.45)
]
for (x, y, r, a) in stars {
    context.setFillColor(color(0xFFFFFF, a))
    context.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
}

// Tail: as wide as the head where it leaves it, so head and tail read as one shape; white at the
// head, through ice blue to violet at the tip.
fill(
    wedge(from: head, width: radius, to: tip), from: head, to: tip,
    [(0xFFFFFF, 1, 0), (0xA6EEFF, 0.95, 0.3), (0x7FA2FF, 0.75, 0.65), (0x9B6BFF, 0.35, 1)])

// The two streaks, as in the glyph, a little fainter than the tail.
let gap = radius * 1.45
for (sign, reach) in [(CGFloat(1), 0.62), (-1, 0.5)] {
    let start = offset(head, across: sign * gap, along: radius * 0.1)
    let end = offset(head, across: sign * gap, along: length * reach)
    fill(
        needle(from: start, to: end, width: side * 0.045), from: start, to: end,
        [(0xE6F9FF, 0.95, 0), (0x8FB4FF, 0.6, 0.6), (0x9B6BFF, 0.15, 1)])
}

// The head: a crisp disc with a soft halo, shaded so it reads as a sphere, not a hole.
context.saveGState()
context.setShadow(offset: .zero, blur: 70, color: color(0xBFF3FF, 0.95))
context.setFillColor(color(0xFFFFFF))
let headRect = CGRect(x: head.x - radius, y: head.y - radius, width: radius * 2, height: radius * 2)
context.fillEllipse(in: headRect)
context.restoreGState()
context.saveGState()
context.addEllipse(in: headRect)
context.clip()
let highlight = CGPoint(x: head.x + radius * 0.3, y: head.y + radius * 0.35)
context.drawRadialGradient(
    gradient([(0xFFFFFF, 1, 0), (0xF2FCFF, 1, 0.55), (0xC9EEFF, 1, 1)]),
    startCenter: highlight, startRadius: 0, endCenter: head, endRadius: radius, options: [])
context.restoreGState()

/// A four-point sparkle: the "AI" in the icon, small enough to stay out of the comet's way.
func sparkle(at center: CGPoint, radius r: CGFloat, alpha: CGFloat) {
    let path = CGMutablePath()
    for index in 0..<4 {
        let angle = CGFloat(index) * .pi / 2 + .pi / 2
        let next = angle + .pi / 2
        let tip = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
        let nextTip = CGPoint(x: center.x + cos(next) * r, y: center.y + sin(next) * r)
        if index == 0 { path.move(to: tip) }
        let pinch: CGFloat = 0.12
        path.addQuadCurve(
            to: nextTip,
            control: CGPoint(
                x: center.x + (tip.x + nextTip.x - 2 * center.x) * pinch,
                y: center.y + (tip.y + nextTip.y - 2 * center.y) * pinch))
    }
    path.closeSubpath()
    context.saveGState()
    context.setShadow(offset: .zero, blur: r * 0.5, color: color(0xCFF6FF, 0.9))
    context.addPath(path)
    context.setFillColor(color(0xFFFFFF, alpha))
    context.fillPath()
    context.restoreGState()
}
sparkle(at: CGPoint(x: 812, y: 812), radius: 54, alpha: 1)
sparkle(at: CGPoint(x: 868, y: 712), radius: 22, alpha: 0.85)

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
