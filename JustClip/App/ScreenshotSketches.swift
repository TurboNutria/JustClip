#if DEBUG
import CoreText
import Foundation
import PencilKit
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Hand-drawn-looking sketches for the screenshot demo (see `ScreenshotDemo`),
/// built from code so they look the same on every run.
enum ScreenshotSketches {
    // MARK: - Sketches

    private static let ink = PlatformColor(red: 0.16, green: 0.15, blue: 0.14, alpha: 1)
    private static let orange = PlatformColor(red: 0.95, green: 0.52, blue: 0.16, alpha: 1)
    private static let sea = PlatformColor(red: 0.18, green: 0.50, blue: 0.86, alpha: 1)
    private static let sun = PlatformColor(red: 0.98, green: 0.74, blue: 0.18, alpha: 1)
    private static let red = PlatformColor(red: 0.90, green: 0.25, blue: 0.24, alpha: 1)
    private static let green = PlatformColor(red: 0.30, green: 0.62, blue: 0.34, alpha: 1)

    /// Lyon to Marseille: the road, the stops, the sun and the sea.
    static func route() -> PKDrawing {
        var strokes: [PKStroke] = []
        // The road, wobbling south.
        let road = sampled(count: 90) { t in
            CGPoint(x: 40 + 230 * t + 18 * sin(t * .pi * 3),
                    y: 34 + 150 * t + 10 * sin(t * .pi * 5 + 1))
        }
        strokes.append(stroke(road, color: orange, width: 5.5))
        // Stops.
        let lyon = road.first!, avignon = road[48], marseille = road.last!
        for city in [lyon, avignon] {
            strokes.append(stroke(circle(center: city, radius: 6), color: ink, width: 3.6))
        }
        strokes.append(contentsOf: star(center: marseille, radius: 13, color: red))
        // Labels.
        strokes += text("Lyon", at: CGPoint(x: lyon.x + 12, y: lyon.y - 9), size: 17, color: ink)
        strokes += text("Avignon", at: CGPoint(x: avignon.x + 12, y: avignon.y - 10), size: 17, color: ink)
        strokes += text("Marseille!", at: CGPoint(x: marseille.x - 112, y: marseille.y + 7), size: 19, color: red)
        // Sun.
        let sunCenter = CGPoint(x: 290, y: 40)
        strokes.append(stroke(circle(center: sunCenter, radius: 15), color: sun, width: 4.5))
        for index in 0..<8 {
            let angle = Double(index) / 8 * 2 * .pi
            strokes.append(stroke([point(sunCenter, angle, 22), point(sunCenter, angle, 31)], color: sun, width: 4))
        }
        // Sea.
        for (row, y) in [204.0, 218].enumerated() {
            let start = 150 + Double(row) * 18
            strokes.append(stroke(sampled(count: 40) { t in
                CGPoint(x: start + 160 * t, y: y + 4 * sin(t * .pi * 6))
            }, color: sea, width: 3.8))
        }
        return PKDrawing(strokes: strokes)
    }

    /// Cliffs, the sea, a boat and the trail to the cove.
    static func calanques() -> PKDrawing {
        var strokes: [PKStroke] = []
        // Cliffs.
        let cliffs: [CGPoint] = [
            .init(x: 14, y: 196), .init(x: 44, y: 120), .init(x: 70, y: 138), .init(x: 104, y: 62),
            .init(x: 132, y: 96), .init(x: 150, y: 84), .init(x: 180, y: 150), .init(x: 200, y: 196),
        ]
        strokes.append(stroke(smoothed(cliffs), color: ink, width: 4))
        let farCliff: [CGPoint] = [.init(x: 236, y: 196), .init(x: 262, y: 128), .init(x: 292, y: 106), .init(x: 318, y: 150), .init(x: 334, y: 196)]
        strokes.append(stroke(smoothed(farCliff), color: ink, width: 4))
        // Gulls.
        for (center, span) in [(CGPoint(x: 52, y: 44), 12.0), (CGPoint(x: 78, y: 30), 9.0), (CGPoint(x: 300, y: 58), 10.0)] {
            strokes.append(stroke(smoothed([
                .init(x: center.x - span, y: center.y - span * 0.3), .init(x: center.x - span * 0.45, y: center.y - span * 0.55),
                .init(x: center.x, y: center.y), .init(x: center.x + span * 0.45, y: center.y - span * 0.55),
                .init(x: center.x + span, y: center.y - span * 0.3),
            ]), color: ink, width: 3.2))
        }
        // The trail, dashed, from the car park to the cove.
        let trail = sampled(count: 120) { t in
            CGPoint(x: 30 + 140 * t + 12 * sin(t * .pi * 4), y: 176 - 96 * sin(t * .pi) + 4 * t)
        }
        for start in stride(from: 0, to: trail.count - 6, by: 10) {
            strokes.append(stroke(Array(trail[start..<(start + 6)]), color: red, width: 4))
        }
        strokes += text("X", at: CGPoint(x: trail.last!.x + 4, y: trail.last!.y + 8), size: 20, color: red)
        // Water.
        for (row, y) in [206.0, 222, 238].enumerated() {
            let inset = Double(row) * 20
            strokes.append(stroke(sampled(count: 50) { t in
                CGPoint(x: 10 + inset + (320 - 2 * inset) * t, y: y + 4 * sin(t * .pi * 9 + Double(row)))
            }, color: sea, width: 3.6))
        }
        // A little boat between the cliffs.
        strokes.append(stroke(smoothed([.init(x: 204, y: 190), .init(x: 216, y: 200), .init(x: 240, y: 200), .init(x: 250, y: 190)]), color: ink, width: 3.6))
        strokes.append(stroke([.init(x: 204, y: 190), .init(x: 250, y: 190)], color: ink, width: 3.6))
        strokes.append(stroke([.init(x: 226, y: 190), .init(x: 226, y: 158)], color: ink, width: 3.2))
        strokes.append(stroke([.init(x: 228, y: 160), .init(x: 244, y: 184), .init(x: 228, y: 184)], color: orange, width: 3.6))
        // Sun.
        let sunCenter = CGPoint(x: 200, y: 38)
        strokes.append(stroke(circle(center: sunCenter, radius: 14), color: sun, width: 4.5))
        for index in 0..<8 {
            let angle = Double(index) / 8 * 2 * .pi + 0.2
            strokes.append(stroke([point(sunCenter, angle, 20), point(sunCenter, angle, 28)], color: sun, width: 4))
        }
        strokes += text("the cove", at: CGPoint(x: 180, y: 142), size: 18, color: ink)
        return PKDrawing(strokes: strokes)
    }

    // MARK: - Stroke helpers

    private static func sampled(count: Int, _ curve: (Double) -> CGPoint) -> [CGPoint] {
        (0...count).map { curve(Double($0) / Double(count)) }
    }

    private static func point(_ center: CGPoint, _ angle: Double, _ radius: Double) -> CGPoint {
        CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
    }

    /// A slightly open, hand-drawn circle.
    private static func circle(center: CGPoint, radius: Double) -> [CGPoint] {
        sampled(count: 40) { t in
            let angle = -0.6 + t * 2.1 * .pi
            let wobble = 1 + 0.05 * sin(t * .pi * 3)
            return point(center, angle, radius * wobble)
        }
    }

    private static func star(center: CGPoint, radius: Double, color: PlatformColor) -> [PKStroke] {
        let corners = (0...5).map { index -> CGPoint in
            point(center, -.pi / 2 + Double(index * 2 % 5) * 2 * .pi / 5 + (index == 5 ? 0.06 : 0), radius)
        }
        return [stroke(corners, color: color, width: 4.2)]
    }

    /// Catmull-Rom through the points, so polylines look drawn.
    private static func smoothed(_ points: [CGPoint]) -> [CGPoint] {
        guard points.count > 2 else { return points }
        var result: [CGPoint] = []
        for index in 0..<(points.count - 1) {
            let p0 = points[max(index - 1, 0)], p1 = points[index]
            let p2 = points[index + 1], p3 = points[min(index + 2, points.count - 1)]
            for step in 0..<12 {
                let t = Double(step) / 12, t2 = t * t, t3 = t2 * t
                func blend(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double {
                    0.5 * (2 * b + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t2 + (-a + 3 * b - 3 * c + d) * t3)
                }
                result.append(CGPoint(x: blend(p0.x, p1.x, p2.x, p3.x), y: blend(p0.y, p1.y, p2.y, p3.y)))
            }
        }
        result.append(points.last!)
        return result
    }

    /// PencilKit treats points as B-spline control points, which rounds off corners and
    /// shrinks short strokes. Points every ~1.5 pt keep the stroke on the intended line.
    private static func densified(_ points: [CGPoint]) -> [CGPoint] {
        guard var previous = points.first else { return [] }
        var result = [previous]
        for next in points.dropFirst() {
            // Repeated points (common at glyph seams) stop PencilKit from drawing the stroke.
            guard hypot(next.x - previous.x, next.y - previous.y) > 0.05 else { continue }
            let steps = max(Int((hypot(next.x - previous.x, next.y - previous.y) / 1.5).rounded(.up)), 1)
            for step in 1...steps {
                let t = Double(step) / Double(steps)
                result.append(CGPoint(x: previous.x + (next.x - previous.x) * t, y: previous.y + (next.y - previous.y) * t))
            }
            previous = next
        }
        return result
    }

    /// `width` is the pen size; the pen draws about 2 pt narrower than that, and nothing
    /// below about 2.5.
    private static func stroke(_ rawPoints: [CGPoint], color: PlatformColor, width: Double, tapered: Bool = true) -> PKStroke {
        let points = densified(rawPoints)
        let count = Double(max(points.count - 1, 1))
        let strokePoints = points.enumerated().map { index, location in
            // Thinner at the ends, like a pen lifting off.
            let t = Double(index) / count
            let taper = tapered ? 0.85 + 0.15 * sin(t * .pi) : 1
            return PKStrokePoint(location: location, timeOffset: t * 0.6,
                                 size: CGSize(width: width * taper, height: width * taper),
                                 opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
        }
        return PKStroke(ink: PKInk(.pen, color: color), path: PKStrokePath(controlPoints: strokePoints, creationDate: .now))
    }

    /// Handwriting: the outlines of a hand-lettered font, traced with a thin pen.
    private static func text(_ string: String, at origin: CGPoint, size: Double, color: PlatformColor) -> [PKStroke] {
        let font = CTFontCreateWithName("Noteworthy-Light" as CFString, size, nil)
        let attributed = NSAttributedString(string: string, attributes: [.init(kCTFontAttributeName as String): font])
        let line = CTLineCreateWithAttributedString(attributed)
        var strokes: [PKStroke] = []
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(), &glyphs)
            CTRunGetPositions(run, CFRange(), &positions)
            for (glyph, position) in zip(glyphs, positions) {
                guard let path = CTFontCreatePathForGlyph(font, glyph, nil) else { continue }
                // Glyphs are y-up; the canvas is y-down.
                func place(_ point: CGPoint) -> CGPoint {
                    CGPoint(x: origin.x + position.x + point.x, y: origin.y - point.y)
                }
                for contour in contours(of: path) {
                    strokes.append(stroke(contour.map(place), color: color, width: 3, tapered: false))
                }
                // Fill the letter with close zig-zag lines, so it reads as ink rather than
                // an outline. Rows are chained into a few long strokes: PencilKit struggles
                // to render hundreds of tiny ones.
                let box = path.boundingBoxOfPath
                var rows: [[(CGFloat, CGFloat, CGFloat)]] = []
                for y in stride(from: box.minY + 0.4, to: box.maxY, by: 0.8) {
                    var row: [(CGFloat, CGFloat, CGFloat)] = []
                    var runStart: CGFloat?
                    for x in stride(from: box.minX, through: box.maxX + 0.5, by: 0.4) {
                        let inside = path.contains(CGPoint(x: x, y: y), using: .winding)
                        if inside, runStart == nil { runStart = x }
                        if !inside, let start = runStart {
                            if x - start > 0.4 { row.append((start, x, y)) }
                            runStart = nil
                        }
                    }
                    rows.append(row)
                }
                var used = rows.map { Array(repeating: false, count: $0.count) }
                for (rowIndex, row) in rows.enumerated() {
                    for segmentIndex in row.indices where !used[rowIndex][segmentIndex] {
                        used[rowIndex][segmentIndex] = true
                        var (start, end, y) = row[segmentIndex]
                        var points = [CGPoint(x: start, y: y), CGPoint(x: end, y: y)]
                        var forward = true
                        var next = rowIndex + 1
                        // Keep going into the row above while a segment overlaps this one.
                        while next < rows.count,
                              let match = rows[next].indices.first(where: { !used[next][$0] && rows[next][$0].0 < end && rows[next][$0].1 > start }) {
                            used[next][match] = true
                            (start, end, y) = rows[next][match]
                            forward.toggle()
                            points += forward ? [CGPoint(x: start, y: y), CGPoint(x: end, y: y)]
                                              : [CGPoint(x: end, y: y), CGPoint(x: start, y: y)]
                            next += 1
                        }
                        strokes.append(stroke(points.map(place), color: color, width: 3, tapered: false))
                    }
                }
            }
        }
        return strokes
    }

    /// Flattens a path into its closed contours.
    private static func contours(of path: CGPath) -> [[CGPoint]] {
        var result: [[CGPoint]] = []
        var current: [CGPoint] = []
        func flush() {
            if current.count > 1 { result.append(current) }
            current = []
        }
        path.applyWithBlock { element in
            let e = element.pointee
            let last = current.last ?? .zero
            switch e.type {
            case .moveToPoint:
                flush()
                current = [e.points[0]]
            case .addLineToPoint:
                current.append(e.points[0])
            case .addQuadCurveToPoint:
                let c = e.points[0], end = e.points[1]
                for step in 1...6 {
                    let t = Double(step) / 6, u = 1 - t
                    current.append(CGPoint(x: u * u * last.x + 2 * u * t * c.x + t * t * end.x,
                                           y: u * u * last.y + 2 * u * t * c.y + t * t * end.y))
                }
            case .addCurveToPoint:
                let c1 = e.points[0], c2 = e.points[1], end = e.points[2]
                for step in 1...8 {
                    let t = Double(step) / 8, u = 1 - t
                    let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
                    current.append(CGPoint(x: a * last.x + b * c1.x + c * c2.x + d * end.x,
                                           y: a * last.y + b * c1.y + c * c2.y + d * end.y))
                }
            case .closeSubpath:
                if let first = current.first { current.append(first) }
                flush()
            @unknown default:
                break
            }
        }
        flush()
        return result
    }
}
#endif
