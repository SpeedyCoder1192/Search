import Foundation

// A line on standard error, and that is all.
//
// The Mac has OSLog; here anything worth saying goes to the terminal that
// started the browser, where someone running it from source will see it, and
// nowhere else. Nothing is written to a file and nothing leaves the machine.

enum Log {
    static func say(_ message: String) {
        FileHandle.standardError.write(Data(("search: " + message + "\n").utf8))
    }
}
