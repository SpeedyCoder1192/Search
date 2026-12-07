import Foundation

// Where everything this browser keeps is kept, on Linux.
//
// The Mac's rule holds here: a run started for testing never touches the
// folder of the browser somebody is actually using. Sharing them once cost a
// person their pinned tabs, which is not a mistake worth being able to make
// twice.
//
// The folder is ~/.local/share/Search — what Foundation calls the
// application support directory on this platform, and what XDG calls the
// data home. The file names inside it are the Mac's, exactly: session.json,
// history.json, bookmarks.json, pins.json, hidden.json. A folder copied from
// a Mac opens here, and a folder from here opens on a Mac.

enum Store {
    /// A run is a test run when it says so, and only then.
    ///
    /// The Mac also counts a run straight out of the build folder, because
    /// there the browser people use is an installed app and anything in
    /// .build is a development build. Here it is the other way round for now:
    /// `./linux.sh run` is how this browser is used, so counting .build as a
    /// test run quietly kept a real session in a throwaway folder. Automated
    /// runs set SEARCH_PROBE, which is what the switch is for.
    ///
    /// Read with getenv, not ProcessInfo's environment, which builds a fresh
    /// dictionary of every variable at each call; this is asked in a launch's
    /// first seconds once per file.
    static var testing: Bool { getenv("SEARCH_PROBE") != nil }

    /// Which test world a test run lives in, named as on the Mac:
    /// SEARCH_PROBE=1 is "Search (test)", SEARCH_PROBE=<name> a world of its
    /// own, so two sessions testing at once never borrow each other's.
    static let world: String? = {
        guard testing else { return nil }
        let asked = (ProcessInfo.processInfo.environment["SEARCH_PROBE"] ?? "").lowercased()
            .filter { ($0.isASCII && ($0.isLetter || $0.isNumber)) || $0 == "-" }
        return asked.isEmpty || asked == "1" || asked == "test" ? "test" : asked
    }()

    static let folder: URL = {
        let support = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".local/share", isDirectory: true)
        let home = support.appendingPathComponent(world.map { "Search (\($0))" } ?? "Search", isDirectory: true)
        try? FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        return home
    }()

    static func file(_ name: String) -> URL {
        folder.appendingPathComponent(name)
    }

    /// WebKitGTK's own stores — cookies, local storage, caches — beside the
    /// rest rather than in the default place, for the same reason the Mac
    /// gives a test run a store of its own: "sign out of everything" in a
    /// test run must not sign the real browser out.
    static var websiteData: URL { file("WebKit") }
    static var websiteCache: URL { file("WebKit Cache") }

    /// A file that didn't decode is set aside rather than overwritten the next
    /// time something is saved over it — bookmarks, history and a session are
    /// the kind of thing nobody wants to lose to a bad read with no trace of
    /// what was there. Failing to move it is fine: the read already came back
    /// empty either way.
    static func quarantine(_ file: URL) {
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        let stamp = Int(Date().timeIntervalSince1970)
        let aside = file.deletingLastPathComponent()
            .appendingPathComponent("\(file.deletingPathExtension().lastPathComponent).unreadable-\(stamp).json")
        try? FileManager.default.moveItem(at: file, to: aside)
    }

    /// What a file that holds the shape of somebody's browser held, when it
    /// didn't read: set aside, then the newest copy Backups kept that does
    /// read, put back in its place. Nil when there is none — the caller
    /// starts from nothing, as it always did.
    static func recover(_ file: URL, reads: (Data) -> Bool) -> Data? {
        quarantine(file)
        for copy in Backups.copies(of: file.lastPathComponent) {
            guard let data = try? Data(contentsOf: copy), reads(data) else { continue }
            try? data.write(to: file, options: .atomic)
            return data
        }
        return nil
    }
}
