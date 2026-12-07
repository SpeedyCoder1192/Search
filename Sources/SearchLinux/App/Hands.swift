import Foundation

// Handing something to the rest of the desktop: a link in another app's
// scheme, a downloaded file, the folder it landed in.
//
// On the Mac this is NSWorkspace. Here it is xdg-open, which is what every
// other application on this desktop uses, so a link opens in whatever the
// person has already chosen.

enum Hands {
    /// Whether anything on this desktop claims the scheme. Asked before a
    /// typed address is handed over, so a typo like "htp://x" is searched
    /// for rather than thrown at a handler that doesn't exist.
    static func opens(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        let found = run("/usr/bin/gio", ["mime", "x-scheme-handler/\(scheme)"])
        guard let found else { return false }
        return !found.lowercased().contains("no default applications")
    }

    /// Opened by whatever the desktop uses for it. Nothing is waited for.
    @discardableResult
    static func open(_ url: URL) -> Bool {
        start("/usr/bin/xdg-open", [url.absoluteString])
    }

    static func reveal(_ file: URL) {
        start("/usr/bin/xdg-open", [file.deletingLastPathComponent().path])
    }

    private static func run(_ tool: String, _ arguments: [String]) -> String? {
        guard FileManager.default.isExecutableFile(atPath: tool) else { return nil }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: tool)
        task.arguments = arguments
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        guard (try? task.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    private static func start(_ tool: String, _ arguments: [String]) -> Bool {
        guard FileManager.default.isExecutableFile(atPath: tool) else { return false }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: tool)
        task.arguments = arguments
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        return (try? task.run()) != nil
    }
}
