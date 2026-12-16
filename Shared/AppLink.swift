import Foundation

/// The links widgets use to open the app: `justclip://page/<id>` and `justclip://new`.
/// Registered as a URL scheme in the app's Info.plist. Shared by the app and the widgets.
enum AppLink: Equatable {
    case page(UUID)
    case newPage

    static let scheme = "justclip"

    var url: URL {
        switch self {
        case .page(let id): URL(string: "\(Self.scheme)://page/\(id.uuidString)")!
        case .newPage: URL(string: "\(Self.scheme)://new")!
        }
    }

    init?(url: URL) {
        guard url.scheme == Self.scheme else { return nil }
        switch url.host() {
        case "page":
            guard let id = UUID(uuidString: url.lastPathComponent) else { return nil }
            self = .page(id)
        case "new":
            self = .newPage
        default:
            return nil
        }
    }
}
