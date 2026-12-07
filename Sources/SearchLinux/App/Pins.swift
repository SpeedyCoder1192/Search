import Foundation

// Pins: the squares across the top of the column.
//
// A pin is a page kept where you can always reach it — its letter, the page it
// was pinned at, and a name of its own. pins.json holds them, the Mac's file:
// a dictionary of lists, keyed by the space the pins belong to, with "shared"
// for the ones every space shows first.
//
// There are no spaces here yet, so every bucket's pins are shown, in the
// Mac's order, and a new pin joins "shared". The buckets this browser doesn't
// understand are written back exactly as they were read, so a folder shared
// with a Mac keeps its spaces' pins.

struct PinDef: Codable, Equatable {
    var id: UUID
    var letter: String
    /// The page it was pinned at.
    var home: String
    var title: String
    var name: String?
    /// A row among the tabs rather than a square. Nil rather than false, so a
    /// file with no rows in it is written as it always was.
    var listed: Bool?
    var folder: UUID?
    var pair: UUID?
    var titled: Bool?

    init(home: String, title: String, letter: String) {
        id = UUID()
        self.home = home
        self.title = title
        self.letter = letter
    }

    /// Leniently, as everything else here is read: a pin that doesn't make
    /// sense is dropped, never a file that won't decode.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        letter = (try? c.decode(String.self, forKey: .letter)) ?? "•"
        home = try c.decode(String.self, forKey: .home)
        title = (try? c.decode(String.self, forKey: .title)) ?? ""
        name = try? c.decodeIfPresent(String.self, forKey: .name)
        listed = try? c.decodeIfPresent(Bool.self, forKey: .listed)
        folder = try? c.decodeIfPresent(UUID.self, forKey: .folder)
        pair = try? c.decodeIfPresent(UUID.self, forKey: .pair)
        titled = try? c.decodeIfPresent(Bool.self, forKey: .titled)
    }

    /// What the square shows under it, and what a pin is called in a menu.
    var said: String { name ?? title }
}

final class Pins {
    static let shared = Pins()

    /// Where pins.json keeps the ones every space shows.
    private static let sharedKey = "shared"

    /// As the file has them, bucket by bucket, so the ones this browser has
    /// no spaces for are kept and written back.
    private var buckets: [String: [PinDef]]
    private let file = Store.file("pins.json")

    /// Something changed: the squares are drawn again.
    var changed: () -> Void = {}

    private init() {
        let data = try? Data(contentsOf: file)
        buckets = data.flatMap { try? JSONDecoder().decode([String: [PinDef]].self, from: $0) } ?? [:]
    }

    /// Every pin there is, the shared ones first, then the spaces' in a
    /// settled order — the Mac shows a space's own after the shared ones, and
    /// with no spaces here that is simply all of them.
    var all: [PinDef] {
        let shared = buckets[Pins.sharedKey] ?? []
        let rest = buckets.filter { $0.key != Pins.sharedKey }
            .sorted { $0.key < $1.key }
            .flatMap(\.value)
        return shared + rest
    }

    func pin(home: URL, title: String) -> PinDef {
        let def = PinDef(home: home.absoluteString, title: title, letter: Pins.letter(for: home))
        buckets[Pins.sharedKey, default: []].append(def)
        settle()
        return def
    }

    func unpin(_ id: UUID) {
        for key in buckets.keys {
            buckets[key]?.removeAll { $0.id == id }
        }
        settle()
    }

    func holds(_ id: UUID) -> Bool { all.contains { $0.id == id } }

    func def(_ id: UUID) -> PinDef? { all.first { $0.id == id } }

    /// A pin's letter: the first letter of the site's own name, as a tab's
    /// mark is, unless the person gives it one.
    static func letter(for url: URL) -> String {
        guard let host = url.host?.lowercased() else { return "•" }
        let bare = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        return bare.first.map { String($0).uppercased() } ?? "•"
    }

    private func settle() {
        let copy = buckets
        Disk.write(file) { try? JSONEncoder().encode(copy) }
        changed()
    }
}
