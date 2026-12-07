import CWebKitGTK
import Foundation

// The pages kept.
//
// bookmarks.json, the Mac's own file and its own shape: a list of nodes, each
// a page or a folder of them. A folder carried between the two keeps its
// bookmarks along with its tabs, and a tree saved here opens there.

struct Bookmark: Codable {
    var id = UUID()
    var title: String
    /// Nil for a folder.
    var url: String?
    var children: [Bookmark]?

    var isFolder: Bool { url == nil }
    var address: URL? { url.flatMap(URL.init(string:)) }
    var host: String? { address?.host?.lowercased() }

    /// What a list reads it as: its name, or for one renamed to nothing its
    /// address, as the Mac's label does, so the bar is still readable.
    var label: String {
        let named = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !named.isEmpty { return named }
        return address.map(Address.pretty) ?? url ?? ""
    }

    /// A page kept straight off a tab.
    static func site(_ title: String, _ url: URL) -> Bookmark {
        Bookmark(title: title.isEmpty ? Address.pretty(url) : title, url: url.absoluteString, children: nil)
    }

    // Read loosely: a file written by a newer version of the Mac may carry
    // keys this does not know, and a missing id is not a reason to lose the
    // list.
    init(id: UUID = UUID(), title: String, url: String?, children: [Bookmark]?) {
        self.id = id
        self.title = title
        self.url = url
        self.children = children
    }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? box.decode(UUID.self, forKey: .id)) ?? UUID()
        title = (try? box.decode(String.self, forKey: .title)) ?? ""
        url = try? box.decodeIfPresent(String.self, forKey: .url)
        children = try? box.decodeIfPresent([Bookmark].self, forKey: .children)
    }
}

final class Bookmarks {
    static let shared = Bookmarks()

    private(set) var roots: [Bookmark] = []
    /// Every address kept, for the one question asked on every page: is this
    /// one of them.
    private var kept: Set<String> = []
    private let file = Store.file("bookmarks.json")

    /// Called when the list changes, so the bar redraws and nothing else has
    /// to watch the file.
    var changed: () -> Void = {}

    private init() {
        guard let data = try? Data(contentsOf: file),
              let list = try? JSONDecoder().decode([Bookmark].self, from: data)
        else { return }
        roots = list
        settle()
    }

    var isEmpty: Bool { roots.isEmpty }

    /// Every page on the bar: the top level, folders and all.
    var bar: [Bookmark] { roots }

    func has(_ url: URL?) -> Bool {
        guard let url else { return false }
        return kept.contains(url.absoluteString)
    }

    /// Kept, or put back — the one key does both, as ⌘D does on the Mac.
    /// Returns whether the page is now kept.
    @discardableResult
    func keep(_ url: URL, title: String) -> Bool {
        if has(url) {
            drop(url)
            return false
        }
        roots.append(.site(title, url))
        save()
        return true
    }

    func drop(_ url: URL) {
        roots = Bookmarks.without(url.absoluteString, in: roots)
        save()
    }

    private static func without(_ address: String, in nodes: [Bookmark]) -> [Bookmark] {
        nodes.compactMap { node in
            if node.url == address { return nil }
            guard let children = node.children else { return node }
            var folder = node
            folder.children = without(address, in: children)
            return folder
        }
    }

    private func save() {
        settle()
        let snapshot = roots
        Disk.write(file) { try? JSONEncoder().encode(snapshot) }
        changed()
    }

    private func settle() {
        kept = Set(Bookmarks.addresses(roots))
    }

    private static func addresses(_ nodes: [Bookmark]) -> [String] {
        nodes.flatMap { node -> [String] in
            if let children = node.children { return addresses(children) }
            return node.url.map { [$0] } ?? []
        }
    }
}
