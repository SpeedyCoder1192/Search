import Foundation

// Everything there is to set, in one place.
//
// On the Mac these are lines in a settings plist read through UserDefaults.
// Here they are lines in settings.json beside the rest of the folder, under
// the Mac's own key names ("look", "side", "glyph", "shield", "engine"), so
// a folder carried between the two keeps its settings and not just its tabs.
//
// Defaults are chosen so that a browser nobody has configured behaves the way
// it always did: nothing new is on until someone turns it on.

/// What a tab wears beside its title, and what a pinned one is reduced to: a
/// letter, or the site's own icon.
enum Glyph: String, CaseIterable {
    case letters, icons

    /// What a tab wears until it is chosen: the site's icon (letters until
    /// 1.0.21). A site without an icon still shows its letter.
    static let standard: Glyph = .icons

    var title: String {
        switch self {
        case .letters: return "Letters"
        case .icons: return "Site icons"
        }
    }
}

/// Light, dark, or the desktop's own.
enum Look: String, CaseIterable {
    case system, light, dark

    static let standard: Look = .system

    var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
}

/// Where the tabs are: down the left, or across the top.
enum Side: String, CaseIterable {
    case left, top

    static let standard: Side = .left

    var title: String {
        switch self {
        case .left: return "Left"
        case .top: return "Top"
        }
    }
}

final class Prefs {
    static let shared = Prefs()

    private var values: [String: Any]
    private let file = Store.file("settings.json")

    private init() {
        let data = try? Data(contentsOf: file)
        let read = data.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
        // A settings file that won't read is not a reason to lose the tabs
        // next door: it starts empty, and the first change writes a good one.
        values = read ?? [:]
    }

    // MARK: Reading and writing

    private func string(_ key: String) -> String? { values[key] as? String }

    private func set(_ key: String, _ value: Any?) {
        if let value { values[key] = value } else { values.removeValue(forKey: key) }
        let copy = values
        Disk.write(file) { try? JSONSerialization.data(withJSONObject: copy, options: [.sortedKeys]) }
        for watcher in watchers { watcher(key) }
    }

    /// Called with the key each time one changes, so the frame can redraw
    /// without every part of it reading the file again.
    private var watchers: [(String) -> Void] = []
    func watch(_ run: @escaping (String) -> Void) { watchers.append(run) }

    /// Written on the way out, where a change was made in the last moment.
    func settle() { Disk.drain() }

    // MARK: What there is to set

    var look: Look {
        get { string("look").flatMap(Look.init) ?? .standard }
        set { set("look", newValue.rawValue) }
    }

    var side: Side {
        get { string("side").flatMap(Side.init) ?? .standard }
        set { set("side", newValue.rawValue) }
    }

    var glyph: Glyph {
        get { string("glyph").flatMap(Glyph.init) ?? .standard }
        set { set("glyph", newValue.rawValue) }
    }

    /// Settings › Shield: the ad and tracker blocker, on by default, off per
    /// site where something breaks.
    var shield: Bool {
        get { values["shield"] as? Bool ?? true }
        set { set("shield", newValue) }
    }

    var engine: Engine {
        get { string("engine").flatMap(Engine.init) ?? Engine.standard }
        set { set("engine", newValue.rawValue) }
    }

    /// The custom engine's address, with %s or {searchTerms} where the words go.
    var customEngine: String {
        get { string("custom") ?? "" }
        set { set("custom", newValue) }
    }

    /// Settings › General › Suggestions from your search engine. Off until
    /// someone turns it on: it is the one thing in the field that would send
    /// what you type anywhere.
    var suggests: Bool {
        get { values["suggest"] as? Bool ?? false }
        set { set("suggest", newValue) }
    }

    /// How wide the column of tabs is, in points, as the person last left it.
    var columnWidth: Double {
        get { values["columnWidth"] as? Double ?? 232 }
        set { set("columnWidth", newValue) }
    }

    /// The sites where the blocker is off, by registrable domain.
    var shieldOff: Set<String> {
        get { Set(values["shieldOff"] as? [String] ?? []) }
        set { set("shieldOff", newValue.sorted()) }
    }

    /// Settings › Appearance › Show the bookmarks bar: the row of kept
    /// pages above the page itself. Off until it is asked for, as on the Mac.
    var bookmarksBar: Bool {
        get { values["bookmarksBar"] as? Bool ?? false }
        set { set("bookmarksBar", newValue) }
    }

    /// Whether the welcome screen has been shown. Nothing is ever shown twice.
    var welcomed: Bool {
        get { values["welcomed"] as? Bool ?? false }
        set { set("welcomed", newValue) }
    }
}
