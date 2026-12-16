import Foundation
import JustClipDomain

// Records never leave this module. Everything above it works with Domain value types.

extension PageRecord {
    convenience init(_ page: Page) {
        self.init(id: page.id, body: page.body, sortKey: page.sortKey, createdAt: page.createdAt, modifiedAt: page.modifiedAt)
        colorName = page.color?.rawValue
        isPinned = page.isPinned
    }

    func update(from page: Page) {
        if body != page.body { body = page.body }
        if sortKey != page.sortKey { sortKey = page.sortKey }
        if colorName != page.color?.rawValue { colorName = page.color?.rawValue }
        if isPinned != page.isPinned { isPinned = page.isPinned }
        if modifiedAt != page.modifiedAt { modifiedAt = page.modifiedAt }
    }

    var domain: Page {
        Page(
            id: id,
            body: body,
            sortKey: sortKey,
            color: colorName.flatMap(PageColor.init(rawValue:)),
            isPinned: isPinned,
            createdAt: createdAt,
            modifiedAt: modifiedAt
        )
    }
}

extension DrawingRecord {
    convenience init(_ drawing: Drawing) {
        self.init(id: drawing.id, strokeData: drawing.strokeData, height: drawing.height, modifiedAt: drawing.modifiedAt)
    }

    func update(from drawing: Drawing) {
        strokeData = drawing.strokeData
        height = drawing.height
        modifiedAt = drawing.modifiedAt
    }

    /// Nil while CloudKit has delivered the drawing but not yet its page.
    var domain: Drawing? {
        guard let pageID = page?.id else { return nil }
        return Drawing(id: id, pageID: pageID, strokeData: strokeData, height: height, modifiedAt: modifiedAt)
    }
}

extension ImageRecord {
    convenience init(_ image: PageImage) {
        self.init(id: image.id, data: image.data, pixelWidth: image.pixelWidth, pixelHeight: image.pixelHeight, modifiedAt: image.modifiedAt)
    }

    func update(from image: PageImage) {
        data = image.data
        pixelWidth = image.pixelWidth
        pixelHeight = image.pixelHeight
        modifiedAt = image.modifiedAt
    }

    /// Nil while CloudKit has delivered the image but not yet its page.
    var domain: PageImage? {
        guard let pageID = page?.id else { return nil }
        return PageImage(id: id, pageID: pageID, data: data, pixelWidth: pixelWidth, pixelHeight: pixelHeight, modifiedAt: modifiedAt)
    }
}
