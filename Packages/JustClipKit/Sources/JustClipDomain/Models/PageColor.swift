import Foundation

/// A page's colour: its identity in the list and the tint inside the page.
///
/// Stored by name, so the palette can be reordered without changing existing pages.
/// A page without a stored colour gets one derived from its ID (``automatic(for:)``),
/// so it's stable on every device without a sync round-trip.
public enum PageColor: String, CaseIterable, Codable, Sendable {
    // Neighbours in this order are easy to tell apart.
    case orange, blue, purple, green, yellow, pink, red, teal

    /// The colour a page uses when none was picked: stable for its ID.
    public static func automatic(for id: UUID) -> PageColor {
        let bytes = withUnsafeBytes(of: id.uuid) { Array($0) }
        let sum = bytes.reduce(0) { $0 &+ Int($1) }
        return allCases[sum % allCases.count]
    }

    /// Colours for pages that don't have one yet, in list order: each page gets the colour
    /// after the page above it, so neighbours never match. Deterministic, so two devices
    /// filling in the same pages agree. Returns only the pages that changed.
    public static func filled(_ pages: [Page]) -> [Page] {
        var previous: PageColor?
        var changed: [Page] = []
        for page in pages {
            if let color = page.color {
                previous = color
                continue
            }
            var page = page
            let color = previous?.next() ?? .orange
            page.color = color
            changed.append(page)
            previous = color
        }
        return changed
    }

    /// The next colour in the palette, for a new page after `previous`.
    public func next() -> PageColor {
        let all = Self.allCases
        let index = all.firstIndex(of: self) ?? 0
        return all[(index + 1) % all.count]
    }
}

public extension Page {
    /// The colour to show: the one picked, or the automatic one.
    var displayColor: PageColor {
        color ?? .automatic(for: id)
    }
}
