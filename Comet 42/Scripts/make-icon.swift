// Renders the Comet app icon to a 1024px PNG. Usage: swift Scripts/make-icon.swift out.png
//
// A 1970s print poster: a banded sun setting on the three-colour stripe, over halftone, on
// grained charcoal paper, with the comet crossing in front in cream, its teal plate a little out
// of register. The comet is the same shape as the in-app mark (Sources/Comet/UI/CometGlyph.swift):
// a round head flying to the upper right, one bold tapered tail and two streaks. Keeping them
// identical means the Dock icon, the menu-bar icon and the panel header all read as one brand,
// and the bold, outlined shapes survive at 16 and 32 px, where the poster behind them blurs away.
import AppKit
import CoreGraphics
import CoreImage
import SwiftUI

let size: CGFloat = 1024
let output = CommandLine.arguments.dropFirst().first ?? "AppIcon.png"
let space = CGColorSpace(name: CGColorSpace.sRGB)!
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

// The inks: the app's Dark-mode paper and stripe colours.
let paper: UInt32 = 0x1E1B17
let mustard: UInt32 = 0xD9AE4A
let orange: UInt32 = 0xE0893F
let rust: UInt32 = 0xE4744A
let deepRust: UInt32 = 0xB84A24
let cream: UInt32 = 0xF2E6CC
let teal: UInt32 = 0x6AA9A1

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
context.setFillColor(color(paper))
context.fillPath()
context.restoreGState()

context.saveGState()
context.addPath(tilePath)
context.clip()

// Charcoal paper, a touch lighter toward the top, as if lit from above.
context.drawLinearGradient(
    CGGradient(colorsSpace: space, colors: [color(0x2A2620), color(paper)] as CFArray, locations: [0, 1])!,
    start: CGPoint(x: 512, y: tile.maxY), end: CGPoint(x: 512, y: tile.minY), options: [])

// The horizon, a little below the middle, so the sky gets room for the comet.
let horizon: CGFloat = 400

// The sun: flat bands of mustard, orange and rust, sliced by stripes that widen toward the
// horizon. A print has only the colours it was inked with, so no gradients.
let sunCentre = CGPoint(x: 440, y: horizon)
let sunRadius: CGFloat = 300
context.saveGState()
context.addEllipse(in: CGRect(
    x: sunCentre.x - sunRadius, y: sunCentre.y - sunRadius, width: sunRadius * 2, height: sunRadius * 2))
context.clip()
let slices = CGMutablePath()
slices.addRect(tile.insetBy(dx: -50, dy: -50))
var sliceY = horizon + sunRadius * 0.52
var sliceHeight: CGFloat = 12
while sliceY > horizon {
    slices.addRect(CGRect(x: tile.minX - 10, y: sliceY - sliceHeight, width: tile.width + 20, height: sliceHeight))
    sliceY -= sliceHeight + 34
    sliceHeight *= 1.3
}
context.addPath(slices)
context.clip(using: .evenOdd)
context.clip(to: CGRect(x: tile.minX, y: horizon, width: tile.width, height: tile.maxY - horizon))
let sunTop = horizon + sunRadius
for (ink, from, to) in [(mustard, sunTop, horizon + sunRadius * 0.55), (orange, horizon + sunRadius * 0.55, horizon + sunRadius * 0.3), (rust, horizon + sunRadius * 0.3, horizon)] {
    context.setFillColor(color(ink))
    context.fill(CGRect(x: tile.minX, y: to, width: tile.width, height: from - to + 1))
}
context.restoreGState()

// The 70s stripe across the horizon: three bands with paper between them.
let band: CGFloat = 30
let gap: CGFloat = 9
for (index, ink) in [mustard, orange, rust].enumerated() {
    let top = horizon - CGFloat(index) * (band + gap)
    context.setFillColor(color(ink))
    context.fill(CGRect(x: tile.minX, y: top - band, width: tile.width, height: band))
}

// Halftone below the stripe: rust dots shrinking toward the bottom edge.
let dotsTop = horizon - 3 * (band + gap) - 6
let spacing: CGFloat = 26
var row = 0
var dotY = dotsTop - spacing / 2
while dotY > tile.minY {
    let t = (dotsTop - dotY) / (dotsTop - tile.minY)
    let radius = spacing * 0.42 * (1 - t)
    if radius > 1.5 {
        var dotX = tile.minX + (row.isMultiple(of: 2) ? 0 : spacing / 2)
        context.setFillColor(color(deepRust, 0.85))
        while dotX < tile.maxX + spacing {
            context.fillEllipse(in: CGRect(x: dotX - radius, y: dotY - radius, width: radius * 2, height: radius * 2))
            dotX += spacing
        }
    }
    dotY -= spacing
    row += 1
}

// The comet, in the glyph's unit coordinates (y down), crossing the sky in front of the sun.
// Its tail ends on the horizon; its head flies clear of the sun, against the dark sky.
let art = CGRect(x: tile.minX + 200, y: tile.minY + 250, width: 540, height: 540)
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

// The whole comet as one path: head, tail and the two streaks.
// A true union, so where the tail meets the head no winding leaves a hole.
var comet: CGPath = CGPath(
    ellipseIn: CGRect(x: head.x - radius, y: head.y - radius, width: radius * 2, height: radius * 2),
    transform: nil)
comet = comet.union(wedge(from: head, width: radius, to: tip))
let streakGap = radius * 1.45
for (sign, reach) in [(CGFloat(1), 0.62), (-1, 0.5)] {
    let start = offset(head, across: sign * streakGap, along: radius * 0.1)
    let end = offset(head, across: sign * streakGap, along: length * reach)
    comet = comet.union(needle(from: start, to: end, width: side * 0.045))
}

/// Draws the comet path translated by (x, y).
func drawComet(dx x: CGFloat, dy y: CGFloat, fill: CGColor? = nil, stroke: CGColor? = nil, lineWidth: CGFloat = 0) {
    var move = CGAffineTransform(translationX: x, y: y)
    guard let moved = comet.copy(using: &move) else { return }
    if let stroke {
        context.addPath(moved)
        context.setStrokeColor(stroke)
        context.setLineWidth(lineWidth)
        context.setLineJoin(.round)
        context.strokePath()
    }
    if let fill {
        context.addPath(moved)
        context.setFillColor(fill)
        context.fillPath(using: .winding)
    }
}

// A paper-coloured knockout around the comet, so it separates from the sun at small sizes,
// then the teal plate out of register, then the cream plate on top.
drawComet(dx: 0, dy: 0, stroke: color(paper), lineWidth: 22)
drawComet(dx: 0, dy: 0, fill: color(paper))
drawComet(dx: 12, dy: -12, fill: color(teal))
drawComet(dx: 0, dy: 0, fill: color(cream))

// The head is a small sun of its own: a mustard disc, outlined in paper so it stands apart from
// the tail, with stripes across its lower half, as in the in-app mark.
let headRect = CGRect(x: head.x - radius, y: head.y - radius, width: radius * 2, height: radius * 2)
context.setStrokeColor(color(paper))
context.setLineWidth(16)
context.strokeEllipse(in: headRect)
context.setFillColor(color(mustard))
context.fillEllipse(in: headRect)
context.saveGState()
context.addEllipse(in: headRect)
context.clip()
var stripeY = head.y - radius * 0.05
var stripeHeight: CGFloat = 10
while stripeY > head.y - radius {
    context.setFillColor(color(paper))
    context.fill(CGRect(x: headRect.minX, y: stripeY - stripeHeight, width: headRect.width, height: stripeHeight))
    stripeY -= stripeHeight + 22
    stripeHeight *= 1.35
}
context.restoreGState()

// Paper grain over everything: fine speckle from Core Image noise, kept quiet.
let extent = CGRect(x: 0, y: 0, width: size, height: size)
if let noise = CIFilter(name: "CIRandomGenerator")?.outputImage?.cropped(to: extent) {
    let grey = noise.applyingFilter(
        "CIColorMatrix",
        parameters: [
            "inputRVector": CIVector(x: 1, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 1, y: 0, z: 0, w: 0),
            "inputBVector": CIVector(x: 1, y: 0, z: 0, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1)
        ])
    if let image = CIContext().createCGImage(grey, from: extent) {
        context.saveGState()
        context.setBlendMode(.overlay)
        context.setAlpha(0.16)
        context.draw(image, in: extent)
        context.restoreGState()
    }
}
context.restoreGState()

// Rim: a thin cream edge, like the border of a printed card.
context.saveGState()
context.addPath(squircle(tile.insetBy(dx: 2, dy: 2), radius: 183))
context.setLineWidth(4)
context.setStrokeColor(color(cream, 0.14))
context.strokePath()
context.restoreGState()

let image = context.makeImage()!
let rep = NSBitmapImageRep(cgImage: image)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
print("Wrote \(output)")
