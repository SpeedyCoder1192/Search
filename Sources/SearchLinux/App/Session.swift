import Foundation

// What was open last time. A list of addresses and their names, and which one
// you were looking at — nothing else, because everything else is either on the
// page or in the history file next door.
//
// session.json, the Mac's file and the Mac's shape (Sources/Search/Session.swift).
// The keys this browser doesn't have yet — a pin's letter, a tab's group, a
// split's sizes — are read and written straight back out untouched, so a
// folder shared with a Mac doesn't lose its pins when Linux saves over it.
// A missing key means unchanged, never cleared.

enum Session {
    struct Entry: Codable {
        var url: String
        var title: String
        /// A pin's letter, when the tab is one.
        var pin: String?
        /// The name you gave the tab, when you gave it one.
        var name: String?
        /// A pin's own page, the one it was pinned at.
        var home: String?
        var pinID: UUID?
        /// When you last left the tab, so tabs that close themselves can
        /// count the night the browser was quit.
        var touched: Date?
        var letGo: Date?
        var listed: Bool?
        var muted: Bool = false
        var unseen: Bool?

        enum CodingKeys: String, CodingKey {
            case url, title, pin, name, home, pinID, touched, letGo, listed, muted, unseen
        }

        init(url: String, title: String) {
            self.url = url
            self.title = title
        }

        /// Leniently, the way the Mac reads it: a value that doesn't make
        /// sense is that one key missing, never a file that won't decode.
        /// Quarantining a whole session brings back not a single tab.
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            url = try c.decode(String.self, forKey: .url)
            title = try c.decode(String.self, forKey: .title)
            pin = try? c.decodeIfPresent(String.self, forKey: .pin)
            name = try? c.decodeIfPresent(String.self, forKey: .name)
            home = try? c.decodeIfPresent(String.self, forKey: .home)
            pinID = try? c.decodeIfPresent(UUID.self, forKey: .pinID)
            touched = try? c.decodeIfPresent(Date.self, forKey: .touched)
            letGo = try? c.decodeIfPresent(Date.self, forKey: .letGo)
            listed = try? c.decodeIfPresent(Bool.self, forKey: .listed)
            muted = (try? c.decodeIfPresent(Bool.self, forKey: .muted)) ?? false
            unseen = try? c.decodeIfPresent(Bool.self, forKey: .unseen)
        }
    }

    struct Shape: Codable {
        var tabs: [Entry]
        var active: Int

        init(tabs: [Entry], active: Int) {
            self.tabs = tabs
            self.active = active
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            tabs = try c.decode([Entry].self, forKey: .tabs)
            active = (try? c.decode(Int.self, forKey: .active)) ?? 0
        }
    }

    private static var file: URL { Store.file("session.json") }

    static func read() -> Shape {
        guard let data = try? Data(contentsOf: file) else { return Shape(tabs: [], active: 0) }
        if let shape = try? JSONDecoder().decode(Shape.self, from: data) { return shape }
        // A file that's there but won't decode is not the same as no file:
        // something wrote it, and overwriting it on the next save without a
        // trace is how yesterday's tabs actually disappear.
        let kept = Store.recover(file) { (try? JSONDecoder().decode(Shape.self, from: $0)) != nil }
        return kept.flatMap { try? JSONDecoder().decode(Shape.self, from: $0) } ?? Shape(tabs: [], active: 0)
    }

    /// `now` writes on the calling thread. Quitting doesn't wait for a
    /// background queue, and a session handed to one on the way out is a
    /// session that may never reach the disk.
    static func write(now: Bool = false, _ shape: Shape) {
        Disk.write(file, now: now) { try? JSONEncoder().encode(shape) }
    }
}
