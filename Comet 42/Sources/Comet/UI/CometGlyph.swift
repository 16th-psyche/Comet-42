import AppKit
import SwiftUI

/// The comet mark: a round head flying to the upper right, a tapered tail and two streaks.
nonisolated struct CometGlyph: Shape {
    /// Cuts the poster sun's stripes across the lower half of the head; too fine for the menu bar.
    var striped = false

    func path(in rect: CGRect) -> Path {
        let (head, rest) = parts(in: rect)
        guard striped else {
            var path = head
            path.addPath(rest)
            return path
        }
        let side = min(rect.width, rect.height)
        let origin = CGPoint(x: rect.midX - side / 2, y: rect.midY - side / 2)
        // The head spans 0.08–0.48 of the height; slices widen toward its base, like the sun's.
        // Only the head is sliced; the tail is laid back over it whole.
        var slices = Path()
        var y = 0.29
        var gap = 0.024
        while y < 0.47 {
            slices.addRect(
                CGRect(x: origin.x + 0.5 * side, y: origin.y + y * side, width: 0.45 * side, height: gap * side))
            y += gap + 0.042
            gap *= 1.35
        }
        return head.subtracting(slices).union(rest)
    }

    /// The head disc, and everything else (tail and streaks).
    private func parts(in rect: CGRect) -> (head: Path, rest: Path) {
        let side = min(rect.width, rect.height)
        let origin = CGPoint(x: rect.midX - side / 2, y: rect.midY - side / 2)
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: origin.x + x * side, y: origin.y + y * side)
        }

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
        func wedge(_ path: inout Path, from start: CGPoint, width: CGFloat, to end: CGPoint) {
            let mid = CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
            path.move(to: offset(start, across: width, along: 0))
            path.addQuadCurve(to: end, control: offset(mid, across: width * 0.45, along: 0))
            path.addQuadCurve(
                to: offset(start, across: -width, along: 0),
                control: offset(mid, across: -width * 0.45, along: 0))
            path.closeSubpath()
        }

        var disc = Path()
        disc.addEllipse(
            in: CGRect(x: head.x - radius, y: head.y - radius, width: radius * 2, height: radius * 2))
        var path = Path()
        wedge(&path, from: head, width: radius * 0.86, to: tip)
        let gap = radius * 1.45
        wedge(
            &path, from: offset(head, across: gap, along: radius * 0.35), width: side * 0.045,
            to: offset(head, across: gap, along: length * 0.62))
        wedge(
            &path, from: offset(head, across: -gap, along: radius * 0.35), width: side * 0.045,
            to: offset(head, across: -gap, along: length * 0.5))
        return (disc, path)
    }

    /// The menu-bar icon: a template image, so macOS tints it for light and dark menu bars.
    @MainActor
    static func menuBarImage(size: CGFloat = 18) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { rect in
            let path = CometGlyph().path(in: rect.insetBy(dx: 1, dy: 1)).cgPath
            NSColor.black.setFill()
            NSBezierPath(cgPath: path).fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Comet 42"
        return image
    }
}

/// The panel's comet, printed in the three stripe inks (mustard head, orange, rust tail); sized
/// with the panel's text scale.
struct CometMark: View {
    let size: CGFloat
    @Environment(\.uiScale) private var scale
    @Environment(\.theme) private var theme

    var body: some View {
        let colours = theme.stripeColours
        let stops = colours.enumerated().flatMap { index, colour in
            [
                Gradient.Stop(color: colour, location: CGFloat(index) / CGFloat(colours.count)),
                Gradient.Stop(color: colour, location: CGFloat(index + 1) / CGFloat(colours.count))
            ]
        }
        CometGlyph(striped: size * scale >= 14)
            .fill(LinearGradient(stops: stops, startPoint: .topTrailing, endPoint: .bottomLeading))
            .frame(width: (size * scale).rounded(), height: (size * scale).rounded())
            .accessibilityHidden(true)
    }
}

// MARK: - Prompt star

/// A four-point starburst: concave sides pinched toward the centre, like a 70s poster sparkle.
nonisolated struct Sparkle: Shape {
    /// How far the sides pull in, as a fraction of the radius.
    var pinch: CGFloat = 0.2

    func path(in rect: CGRect) -> Path {
        let centre = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        func point(_ angle: Double, _ length: CGFloat) -> CGPoint {
            CGPoint(x: centre.x + length * cos(angle), y: centre.y + length * sin(angle))
        }
        var path = Path()
        path.move(to: point(-.pi / 2, radius))
        for index in 0..<4 {
            let angle = -.pi / 2 + Double(index) * .pi / 2
            path.addQuadCurve(to: point(angle + .pi / 2, radius),
                              control: point(angle + .pi / 4, radius * pinch))
        }
        path.closeSubpath()
        return path
    }
}

/// The composer's mark: a sunset-striped starburst that breathes, with a small teal spark
/// twinkling beside it. While an answer is being written it spins up, then drifts again.
/// Still under Reduce Motion.
struct PromptStar: View {
    var size: CGFloat = 19
    var busy = false
    @Environment(\.uiScale) private var scale
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spin = SpinClock()

    var body: some View {
        let side = (size * scale).rounded()
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            let still = reduceMotion
            let breathe = still ? 1 : 0.9 + 0.1 * (0.5 + 0.5 * sin(time * 2 * .pi / 2.6))
            let glint = still ? 1 : max(0, sin(time * 2 * .pi / 1.9 + 1.3))
            let angle = still ? 0 : spin.angle(at: context.date)

            ZStack(alignment: .topTrailing) {
                Sparkle(pinch: 0.22)
                    .fill(gradient)
                    .frame(width: side * 0.8, height: side * 0.8)
                    .scaleEffect(breathe)
                    .rotationEffect(.degrees(angle))
                    .frame(width: side, height: side, alignment: .bottomLeading)
                Sparkle(pinch: 0.28)
                    .fill(theme.teal)
                    .frame(width: side * 0.36, height: side * 0.36)
                    .scaleEffect(0.5 + 0.5 * glint)
                    .opacity(0.35 + 0.65 * glint)
            }
            .frame(width: side, height: side)
        }
        .onChange(of: busy, initial: true) { spin.set(speed: busy ? 270 : 8, at: .now) }
        .accessibilityHidden(true)
    }

    /// The comet mark's sunset inks, mustard at the top fading through rust.
    private var gradient: LinearGradient {
        let colours = theme.stripeColours
        let stops = colours.enumerated().flatMap { index, colour in
            [
                Gradient.Stop(color: colour, location: CGFloat(index) / CGFloat(colours.count)),
                Gradient.Stop(color: colour, location: CGFloat(index + 1) / CGFloat(colours.count))
            ]
        }
        return LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
    }
}

/// An angle that keeps turning at a speed that can change without jumping.
private struct SpinClock {
    private var base: Double = 0
    private var since = Date()
    private var speed: Double = 0   // degrees per second

    func angle(at date: Date) -> Double {
        (base + speed * date.timeIntervalSince(since)).truncatingRemainder(dividingBy: 360)
    }

    mutating func set(speed newSpeed: Double, at date: Date) {
        base = angle(at: date)
        since = date
        speed = newSpeed
    }
}
