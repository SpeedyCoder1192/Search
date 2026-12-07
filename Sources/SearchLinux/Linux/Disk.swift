import Foundation

// Backups and Disk, as they are on the Mac: lifted from Sources/Search/Store.swift
// without a line changed, because how this browser writes a file — one write
// at a time, newest last, the old one kept before it goes — is not something
// a port gets to have an opinion about. They use nothing but Foundation.
//
// Change them in both or not at all (LINUX.md).

enum Backups {
    /// The files kept: by their name in the store's folder.
    static func keeps(_ name: String) -> Bool {
        ["spaces.json", "pins.json", "pin-folders.json", "windows.json", "profiles.json", "session.json"].contains(name)
            || (name.hasPrefix("session-") && name.hasSuffix(".json"))
    }

    static let days = 14
    static let most = 30
    /// How long a space you deleted yourself keeps its tabs here.
    static let deletedFor: TimeInterval = 7 * 24 * 3600

    /// Why a space's session file is going (Session.erase).
    enum Going {
        /// Sync deleted the space: kept in removed/.
        case bySync
        /// You deleted it: kept in deleted/ for 7 days.
        case byYou
        /// Gone with its profile, or anything else: not kept.
        case forGood
    }

    static var folder: URL { Store.folder.appendingPathComponent("Backups", isDirectory: true) }

    private static let lock = NSLock()

    /// `file` is about to be replaced by `data`: the copies it calls for,
    /// made. Only for a file of the store's folder that Backups keeps.
    static func before(replacing file: URL, with size: Int) {
        let name = file.lastPathComponent
        guard keeps(name), file.deletingLastPathComponent().standardizedFileURL == Store.folder.standardizedFileURL,
              let old = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.size] as? Int
        else { return }
        lock.lock()
        defer { lock.unlock() }
        let files = FileManager.default
        let day = folder.appendingPathComponent(today(), isDirectory: true)
        let copy = day.appendingPathComponent(name)
        if !files.fileExists(atPath: copy.path) {
            let fresh = !files.fileExists(atPath: day.path)
            try? files.createDirectory(at: day, withIntermediateDirectories: true)
            keep(file, as: copy)
            if fresh { prune() }
        }
        if old > 1024, size * 4 < old {
            let shrunk = folder.appendingPathComponent("shrunk", isDirectory: true)
            try? files.createDirectory(at: shrunk, withIntermediateDirectories: true)
            keep(file, as: shrunk.appendingPathComponent("\(stem(name)).\(stamp()).json"))
            trim(shrunk)
        }
    }

    /// `file` was just written with `data`: the same bytes kept in
    /// Backups/latest, what a file that stops reading goes back to first.
    /// A file written once (pins.json, as a rule, the day the pins came)
    /// otherwise has no copy of what it holds anywhere but itself.
    static func wrote(_ file: URL, _ data: Data) {
        let name = file.lastPathComponent
        guard keeps(name), file.deletingLastPathComponent().standardizedFileURL == Store.folder.standardizedFileURL else { return }
        let latest = folder.appendingPathComponent("latest", isDirectory: true)
        lock.lock()
        defer { lock.unlock() }
        try? FileManager.default.createDirectory(at: latest, withIntermediateDirectories: true)
        try? data.write(to: latest.appendingPathComponent(name), options: .atomic)
    }

    /// A space's session file, its space deleted: moved here, or for good.
    static func setAside(_ file: URL, _ going: Going) {
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        lock.lock()
        defer { lock.unlock() }
        let files = FileManager.default
        let into: URL
        switch going {
        case .bySync: into = folder.appendingPathComponent("removed", isDirectory: true)
        case .byYou: into = folder.appendingPathComponent("deleted", isDirectory: true)
        case .forGood:
            try? files.removeItem(at: file)
            return
        }
        try? files.createDirectory(at: into, withIntermediateDirectories: true)
        let to = into.appendingPathComponent("\(stem(file.lastPathComponent)).\(stamp()).json")
        if (try? files.moveItem(at: file, to: to)) == nil { try? files.removeItem(at: file) }
        trim(into)
        expire()
    }

    /// Everything kept, gone: history cleared, or signed out of everything.
    /// What is being written as this runs lands in the folder made again.
    static func wipe() {
        lock.lock()
        defer { lock.unlock() }
        try? FileManager.default.removeItem(at: folder)
        // And the files set aside for not reading (Store.quarantine): they
        // hold the same rows.
        for name in (try? FileManager.default.contentsOfDirectory(atPath: Store.folder.path)) ?? []
        where unreadable(name) != nil {
            try? FileManager.default.removeItem(at: Store.file(name))
        }
    }

    /// The kept file's name a file set aside for not reading was, or nil.
    private static func unreadable(_ name: String) -> String? {
        guard let range = name.range(of: ".unreadable-") else { return nil }
        let was = String(name[..<range.lowerBound]) + ".json"
        return keeps(was) ? was : nil
    }

    /// A profile deleted: every copy of its spaces' session files, and of
    /// the files every profile shares (they list its spaces, pins and
    /// windows), wherever they are kept.
    static func forget(spaces: [UUID]) {
        lock.lock()
        defer { lock.unlock() }
        let ids = spaces.map(\.uuidString)
        let shared = ["spaces", "pins", "pin-folders", "windows", "profiles"]
        let files = FileManager.default
        guard let walk = files.enumerator(at: folder, includingPropertiesForKeys: [.isDirectoryKey]) else { return }
        for case let url as URL in walk {
            guard (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory != true else { continue }
            let name = url.lastPathComponent
            let base = name.split(separator: ".").first.map(String.init) ?? name
            if ids.contains(where: name.contains) || shared.contains(base) { try? files.removeItem(at: url) }
        }
        for name in (try? files.contentsOfDirectory(atPath: Store.folder.path)) ?? [] {
            guard let was = unreadable(name), ids.contains(where: was.contains) || shared.contains(stem(was)) else { continue }
            try? files.removeItem(at: Store.file(name))
        }
    }

    /// What you deleted yourself, gone once it is a week old.
    static func expire(now: Date = Date()) {
        let deleted = folder.appendingPathComponent("deleted", isDirectory: true)
        for url in (try? FileManager.default.contentsOfDirectory(at: deleted, includingPropertiesForKeys: nil)) ?? []
        where now.timeIntervalSince(modified(url)) > deletedFor {
            try? FileManager.default.removeItem(at: url)
        }
    }

    /// Every kept copy of a file, newest first: the ones kept before it
    /// shrank, then by day.
    static func copies(of name: String) -> [URL] {
        let files = FileManager.default
        let shrunk = (try? files.contentsOfDirectory(at: folder.appendingPathComponent("shrunk"), includingPropertiesForKeys: nil)) ?? []
        let prefix = stem(name) + "."
        let before = shrunk.filter { $0.lastPathComponent.hasPrefix(prefix) && Int(stampOf($0, after: prefix)) != nil }
            .sorted { stampOf($0, after: prefix) > stampOf($1, after: prefix) }
        let byDay = dayFolders().reversed().map { $0.appendingPathComponent(name) }
            .filter { files.fileExists(atPath: $0.path) }
        // The latest first, then newest first across the rest: a shrunk
        // copy is stamped, a day's copy is that day's.
        let latest = [folder.appendingPathComponent("latest").appendingPathComponent(name)]
            .filter { files.fileExists(atPath: $0.path) }
        return latest + (before + byDay).sorted { modified($0) > modified($1) }
    }

    // MARK: -

    private static func keep(_ file: URL, as copy: URL) {
        try? FileManager.default.removeItem(at: copy)
        try? FileManager.default.copyItem(at: file, to: copy)
    }

    private static func dayFolders() -> [URL] {
        let all = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return all.filter { $0.lastPathComponent.count == 10 && $0.lastPathComponent.first?.isNumber == true }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private static func prune() {
        let all = dayFolders()
        for old in all.dropLast(days) { try? FileManager.default.removeItem(at: old) }
        expire()
    }

    private static func trim(_ folder: URL) {
        let all = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .sorted { modified($0) > modified($1) }
        for old in all.dropFirst(most) { try? FileManager.default.removeItem(at: old) }
    }

    private static func modified(_ url: URL) -> Date {
        // A copy keeps its file's dates: a stamped copy is ordered by its
        // stamp, and a day's by the start of its day, as it holds what the
        // file was before that day's first write.
        let name = url.lastPathComponent
        if let dot = name.dropLast(5).lastIndex(of: "."), let stamp = Double(name[name.index(after: dot)...].dropLast(5)) {
            return Date(timeIntervalSince1970: stamp / 1000)
        }
        let day = url.deletingLastPathComponent().lastPathComponent
        let parts = day.split(separator: "-").compactMap { Int($0) }
        if parts.count == 3, let date = Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) {
            return date
        }
        return (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date ?? .distantPast
    }

    private static func stem(_ name: String) -> String {
        name.hasSuffix(".json") ? String(name.dropLast(5)) : name
    }

    private static func stampOf(_ url: URL, after prefix: String) -> String {
        String(url.lastPathComponent.dropFirst(prefix.count).dropLast(5))
    }

    /// Milliseconds: two copies of one file in a second each keep a name.
    private static func stamp() -> String { String(Int(Date().timeIntervalSince1970 * 1000)) }

    private static func today() -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}


enum Disk {
    private static let queue = DispatchQueue(label: "search.disk", qos: .utility)
    private static let lock = NSLock()
    /// The newest write asked for, by file.
    nonisolated(unsafe) private static var newest: [URL: Int] = [:]
    nonisolated(unsafe) private static var count = 0

    /// `encode` runs where the write does. `now` writes on the calling
    /// thread: quitting doesn't wait for a queue.
    static func write(_ file: URL, now: Bool = false, _ encode: @escaping @Sendable () -> Data?) {
        lock.lock()
        count += 1
        let turn = count
        newest[file] = turn
        lock.unlock()
        // Overtaken: something newer of this file was asked for since.
        let current: @Sendable () -> Bool = {
            lock.lock()
            defer { lock.unlock() }
            return newest[file] == turn
        }
        let put: @Sendable () -> Void = {
            guard current(), let data = encode() else { return }
            // Written beside it with no lock held, and only put in its place
            // under the lock: held for the whole write, a write at once on the
            // main thread waited for whatever was being written in the
            // background — the whole history, say.
            let folder = file.deletingLastPathComponent()
            let aside = folder.appendingPathComponent(".\(file.lastPathComponent).\(turn).writing")
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            guard (try? data.write(to: aside)) != nil else { return }
            // What it replaces, kept first (idea 1458).
            Backups.before(replacing: file, with: data.count)
            lock.lock()
            defer { lock.unlock() }
            if newest[file] == turn, rename(aside.path, file.path) == 0 {
                // Under the lock, so the latest copy is the newest write's;
                // only the few small files Backups keeps.
                Backups.wrote(file, data)
                return
            }
            try? FileManager.default.removeItem(at: aside)
        }
        if now { put() } else { queue.async(execute: put) }
    }

    /// The file gone, after any write of it already asked for — and none
    /// asked for before this lands it again.
    static func remove(_ file: URL) {
        lock.lock()
        count += 1
        let turn = count
        newest[file] = turn
        lock.unlock()
        queue.async {
            lock.lock()
            defer { lock.unlock() }
            guard newest[file] == turn else { return }
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// Everything asked for so far, written — for the way out.
    static func drain() {
        queue.sync {}
    }
}
