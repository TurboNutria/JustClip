import Foundation

public enum PageExport: String, Sendable {
    case plain = "txt"
    case markdown = "md"
    case html

    public func filename(title: String) -> String {
        let invalid = CharacterSet.controlCharacters.union(CharacterSet(charactersIn: "/:\\"))
        let name = title.components(separatedBy: invalid).joined(separator: "-")
            .trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ".")))
        var stem = ""
        for character in name {
            guard stem.utf8.count + character.utf8.count <= 200 else { break }
            stem.append(character)
        }
        return (stem.isEmpty ? "ScratchClip" : stem) + "." + rawValue
    }

    public func contents(text: String, title: String, drawingPNGs: [UUID: Data] = [:], images: [UUID: PageImage] = [:]) -> String {
        if self == .markdown { return text }
        let ns = text as NSString
        var lines: [String] = []
        var offset = 0
        func appendProse(until end: Int) {
            let prose = ns.substring(with: NSRange(offset..<end))
            lines += prose.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
                .map { render(String($0), drawingPNGs: drawingPNGs, images: images) }
        }
        for block in CodeBlock.blocks(in: text) {
            let start = block.range.location
            if start > offset {
                let separator = ns.rangeOfComposedCharacterSequence(at: start - 1)
                appendProse(until: separator.location)
            }
            let source = ns.substring(with: block.body)
            let attribute = block.language.isEmpty ? "" : " class=\"language-\(escape(block.language))\""
            lines.append(self == .html ? "<pre><code\(attribute)>\(escape(source))</code></pre>" : source)
            offset = NSMaxRange(ns.lineRange(for: block.range))
        }
        if offset < ns.length || text.isEmpty || text.last?.isNewline == true {
            appendProse(until: ns.length)
        }
        if self == .plain { return lines.joined(separator: "\n") }
        return """
        <!doctype html>
        <html><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>\(escape(title))</title>
        <style>body{font:1rem/1.5 system-ui;max-width:44rem;margin:2rem auto;padding:0 1rem;overflow-wrap:anywhere}
        pre{overflow:auto}
        img{display:block;max-width:100%;height:auto}
        div,blockquote,h1,h2,h3,h4,h5,h6{white-space:pre-wrap}blockquote{border-left:3px solid #aaa;padding-left:1em}</style>
        </head><body>
        \(lines.joined(separator: "\n"))
        </body></html>
        """
    }

    private func render(_ line: String, drawingPNGs: [UUID: Data], images: [UUID: PageImage]) -> String {
        var tag = "div"
        var edits: [(Range<Int>, String)] = []
        for token in MarkdownParser.parse(line) {
            var opening = ""
            var closing = ""
            switch token.kind {
            case .codeBlock: break
            case .heading(let level): tag = "h\(level)"
            case .quote:
                tag = "blockquote"
                if self == .plain { opening = "> " }
            case .bullet: opening = "• "
            case .checkbox(let checked): opening = checked ? "☑ " : "☐ "
            case .drawing(let id):
                let label = String(localized: "Drawing", bundle: .module, comment: "Stands in for a drawing in exported text.")
                if self == .html, let png = drawingPNGs[id], !png.isEmpty {
                    opening = #"<img alt="\#(escape(label))" src="data:image/png;base64,\#(png.base64EncodedString())">"#
                } else {
                    opening = "[\(label)]"
                }
            case .image(let id):
                let label = String(localized: "Image", bundle: .module, comment: "Stands in for a picture in exported text.")
                if self == .html, let image = images[id], !image.data.isEmpty {
                    opening = #"<img alt="\#(escape(label))" src="data:\#(image.mimeType);base64,\#(image.data.base64EncodedString())">"#
                } else {
                    opening = "[\(label)]"
                }
            case .bold: if self == .html { opening = "<strong>"; closing = "</strong>" }
            case .italic: if self == .html { opening = "<em>"; closing = "</em>" }
            case .code: if self == .html { opening = "<code>"; closing = "</code>" }
            case .link(let destination):
                if self == .plain {
                    closing = " (\(destination))"
                } else if let scheme = URL(string: destination)?.scheme?.lowercased(),
                          ["https", "http", "mailto"].contains(scheme) {
                    opening = "<a href=\"\(escape(destination))\">"
                    closing = "</a>"
                }
            }
            for (index, range) in token.syntax.enumerated() {
                edits.append((range, index == 0 ? opening : closing))
            }
        }
        let source = line as NSString
        var offset = 0
        var result = ""
        for (range, replacement) in edits.sorted(by: { $0.0.lowerBound < $1.0.lowerBound }) {
            guard range.lowerBound >= offset else { continue }
            result += escape(source.substring(with: NSRange(offset..<range.lowerBound))) + replacement
            offset = range.upperBound
        }
        result += escape(source.substring(from: offset))
        if self == .plain { return result }
        return "<\(tag)>\(result.isEmpty ? "<br>" : result)</\(tag)>"
    }

    private func escape(_ value: String) -> String {
        guard self == .html else { return value }
        return value.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
