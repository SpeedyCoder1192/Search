import Foundation

// Where you have been, so the field can finish the address for you. Kept in
// one small file next to the app's own settings, written a moment after a
// visit rather than on every keystroke.
//
// history.json, the same file the Mac writes, down to how a page's identity
// is spelled (identity, kept, isWeb are its own, unchanged): a folder brought
// across keeps the completions it had.

private struct Visit: Codable {
    var url: String
    var key: String
    var title: String
    var count: Int
    var last: Date
}

/// What you could type to get somewhere, and what the row says.
struct Suggestion: Equatable {
    let key: String
    let title: String
    let url: URL
    let kind: Kind

    enum Kind: Equatable {
        /// A page that is open right now.
        case open
        /// Somewhere you have actually been.
        case visited
        /// One of your bookmarks.
        case bookmark
        /// Not a place at all — words, and an engine to ask.
        case search
    }
}

final class History {
    static let shared = History()

    private var visits: [String: Visit] = [:]
    private let file = Store.file("history.json")
    private let queue = DispatchQueue(label: "search.history", qos: .utility)

    /// How many rows the field offers at once, and how much is kept.
    static let shown = 8
    static let kept = 20_000

    private init() {
        guard let data = try? Data(contentsOf: file) else { return }
        guard let list = try? JSONDecoder().decode([Visit].self, from: data) else {
            // A file that's there but won't decode is not the same as no
            // file: overwriting it on the next visit with no trace of what
            // was there is how a year of history actually disappears.
            let recovered = Store.recover(file) { (try? JSONDecoder().decode([Visit].self, from: $0)) != nil }
            let list = recovered.flatMap { try? JSONDecoder().decode([Visit].self, from: $0) } ?? []
            visits = Dictionary(list.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
            return
        }
        visits = Dictionary(list.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
    }

    // MARK: Taking a visit

    func take(_ url: URL, title: String) {
        guard History.isWeb(url), let url = History.kept(url) else { return }
        let key = History.identity(for: url)
        guard !key.isEmpty else { return }
        if var seen = visits[key] {
            seen.count += 1
            seen.last = Date()
            if !title.isEmpty { seen.title = title }
            visits[key] = seen
        } else {
            visits[key] = Visit(url: url.absoluteString, key: key, title: title, count: 1, last: Date())
        }
        settle()
    }

    /// A page named itself after it was taken, which is the usual way round.
    func rename(_ url: URL, to title: String) {
        guard !title.isEmpty, let url = History.kept(url) else { return }
        let key = History.identity(for: url)
        guard var seen = visits[key], seen.title != title else { return }
        seen.title = title
        visits[key] = seen
        settle()
    }

    func forget(_ key: String) {
        guard visits.removeValue(forKey: key) != nil else { return }
        settle()
    }

    func forgetEverything() {
        visits = [:]
        settle()
    }

    /// Newest first, for the panel.
    func recent(_ most: Int = 500) -> [Suggestion] {
        visits.values.sorted { $0.last > $1.last }.prefix(most).compactMap(Self.offer)
    }

    // MARK: Finishing what was typed

    /// The rows the field shows for what has been typed so far. A place you
    /// have been beats words to search for, and what you go to often beats
    /// what you saw once — the order the Mac's field puts them in.
    func suggestions(for typed: String) -> [Suggestion] {
        let text = typed.trimmingCharacters(in: .whitespaces).lowercased()
        guard !text.isEmpty else { return [] }
        let scored = visits.values.compactMap { visit -> (Visit, Double)? in
            guard let weight = Self.weight(of: visit, for: text) else { return nil }
            return (visit, weight)
        }
        return scored
            .sorted { left, right in
                left.1 == right.1 ? left.0.last > right.0.last : left.1 > right.1
            }
            .prefix(History.shown)
            .compactMap { Self.offer($0.0) }
    }

    /// The one address the field finishes inline, as you type: the most
    /// visited page whose own address starts with what was typed. Nothing is
    /// finished from the middle of a host — typing "goo" must not land on a
    /// page of some other site that happens to mention it.
    func completion(for typed: String) -> Suggestion? {
        let text = typed.trimmingCharacters(in: .whitespaces).lowercased()
        guard text.count >= 2, !text.contains(" ") else { return nil }
        let matches = visits.values.filter { Self.bare($0.key).hasPrefix(text) }
        let best = matches.max {
            $0.count == $1.count ? $0.last < $1.last : $0.count < $1.count
        }
        return best.flatMap(Self.offer)
    }

    private static func weight(of visit: Visit, for text: String) -> Double? {
        let address = bare(visit.key)
        let title = visit.title.lowercased()
        var weight: Double
        if address.hasPrefix(text) { weight = 100 }
        else if address.contains(text) { weight = 50 }
        else if title.contains(text) { weight = 25 }
        else { return nil }
        // Often, and lately. A page seen a hundred times beats one seen once,
        // but not one seen ten times this morning.
        weight += min(Double(visit.count), 50)
        let age = Date().timeIntervalSince(visit.last) / (24 * 3600)
        weight += max(0, 20 - age)
        return weight
    }

    /// An address as a person would type it: no scheme, no leading www.
    private static func bare(_ key: String) -> String {
        var text = key.lowercased()
        for scheme in ["https://", "http://"] where text.hasPrefix(scheme) {
            text = String(text.dropFirst(scheme.count))
        }
        if text.hasPrefix("www.") { text = String(text.dropFirst(4)) }
        return text
    }

    private static func offer(_ visit: Visit) -> Suggestion? {
        guard let url = URL(string: visit.url) else { return nil }
        return Suggestion(key: bare(visit.key), title: visit.title, url: url, kind: .visited)
    }

    // MARK: The file

    /// Written a moment after a visit, not on every keystroke, and only the
    /// newest write of it lands (Disk).
    private func settle() {
        let list = visits.values.sorted { $0.last > $1.last }.prefix(History.kept).map { $0 }
        Disk.write(file) { try? JSONEncoder().encode(list) }
    }

    /// Everything written, for the way out.
    func drain() { Disk.drain() }

    // MARK: What a page's identity is — the Mac's own, unchanged

    nonisolated static func identity(for url: URL) -> String {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return url.absoluteString
        }
        parts.scheme = parts.scheme?.lowercased()
        parts.host = parts.host?.lowercased()
        parts.user = nil
        parts.password = nil
        parts.fragment = nil
        // An absent path and a lone slash have always meant the same home page.
        if parts.percentEncodedPath.isEmpty { parts.percentEncodedPath = "/" }
        return parts.string ?? url.absoluteString
    }

    nonisolated static func kept(_ url: URL) -> URL? {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        guard parts.user != nil || parts.password != nil else { return url }
        parts.user = nil
        parts.password = nil
        return parts.url
    }

    private static func isWeb(_ url: URL) -> Bool {
        ["http", "https"].contains(url.scheme?.lowercased() ?? "")
    }
}
