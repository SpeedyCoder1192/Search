import CWebKitGTK
import Foundation

// The few lines of glue between Swift and GLib's C.
//
// GTK is a C library with two things Swift can't see: macros (g_signal_connect,
// GTK_WIDGET) and function pointers that carry a void* along. The macros are in
// the shim header; this is the other half — one `on` for each shape of callback
// the browser uses, and one way of handing an object to C and getting it back.
//
// Widgets are held as `gpointer` throughout and cast where GTK wants a type,
// so a call here reads the same as the GTK documentation for it.

typealias Ref = gpointer

/// An object handed to C, which keeps it alive until the widget goes.
/// GTK owns the widget; the widget owns this.
final class Held<T: AnyObject> {
    static func box(_ value: T) -> gpointer {
        Unmanaged.passRetained(value).toOpaque()
    }

    static func unbox(_ pointer: gpointer?) -> T? {
        guard let pointer else { return nil }
        return Unmanaged<T>.fromOpaque(pointer).takeUnretainedValue()
    }
}

// MARK: Signals

typealias Plain = @convention(c) (gpointer?, gpointer?) -> Void
typealias WithArgument = @convention(c) (gpointer?, gpointer?, gpointer?) -> Void
typealias WithNumber = @convention(c) (gpointer?, UInt32, gpointer?) -> Void
typealias Deciding = @convention(c) (gpointer?, gpointer?, UInt32, gpointer?) -> gboolean
typealias Creating = @convention(c) (gpointer?, gpointer?, gpointer?) -> gpointer?
typealias Keyed = @convention(c) (gpointer?, UInt32, UInt32, UInt32, gpointer?) -> gboolean
/// A signal that hands over one thing and wants a yes or no — a download
/// asked where to go.
typealias Deciding2 = @convention(c) (gpointer?, UnsafePointer<CChar>?, gpointer?) -> gboolean

/// A page asking something of the browser: the view, what it is asking with,
/// and yes or no — yes meaning the browser has taken it on.
typealias Asking = @convention(c) (gpointer?, gpointer?, gpointer?) -> gboolean

/// A page asking for nothing but an answer: full screen, and leaving it.
typealias Answering = @convention(c) (gpointer?, gpointer?) -> gboolean

/// A click: the gesture, how many presses, and where, in the widget.
typealias Released = @convention(c) (gpointer?, CInt, Double, Double, gpointer?) -> Void

func on(_ instance: gpointer?, _ signal: String, _ handler: Plain, _ data: gpointer? = nil) {
    search_signal_connect(instance, signal, unsafeBitCast(handler, to: GCallback.self), data)
}

func on(_ instance: gpointer?, _ signal: String, _ handler: WithArgument, _ data: gpointer? = nil) {
    search_signal_connect(instance, signal, unsafeBitCast(handler, to: GCallback.self), data)
}

func on(_ instance: gpointer?, _ signal: String, _ handler: WithNumber, _ data: gpointer? = nil) {
    search_signal_connect(instance, signal, unsafeBitCast(handler, to: GCallback.self), data)
}

func on(_ instance: gpointer?, _ signal: String, _ handler: Deciding, _ data: gpointer? = nil) {
    search_signal_connect(instance, signal, unsafeBitCast(handler, to: GCallback.self), data)
}

func on(_ instance: gpointer?, _ signal: String, _ handler: Creating, _ data: gpointer? = nil) {
    search_signal_connect(instance, signal, unsafeBitCast(handler, to: GCallback.self), data)
}

func on(_ instance: gpointer?, _ signal: String, _ handler: Keyed, _ data: gpointer? = nil) {
    search_signal_connect(instance, signal, unsafeBitCast(handler, to: GCallback.self), data)
}

func on(_ instance: gpointer?, _ signal: String, _ handler: Released, _ data: gpointer? = nil) {
    search_signal_connect(instance, signal, unsafeBitCast(handler, to: GCallback.self), data)
}

func on(_ instance: gpointer?, _ signal: String, _ handler: Asking, _ data: gpointer? = nil) {
    search_signal_connect(instance, signal, unsafeBitCast(handler, to: GCallback.self), data)
}

func on(_ instance: gpointer?, _ signal: String, _ handler: Answering, _ data: gpointer? = nil) {
    search_signal_connect(instance, signal, unsafeBitCast(handler, to: GCallback.self), data)
}

func on(_ instance: gpointer?, _ signal: String, _ handler: Deciding2, _ data: gpointer? = nil) {
    search_signal_connect(instance, signal, unsafeBitCast(handler, to: GCallback.self), data)
}

// MARK: Strings

/// A C string GLib allocated, as a Swift string, freed on the way out.
func taking(_ text: UnsafeMutablePointer<CChar>?) -> String? {
    guard let text else { return nil }
    defer { g_free(text) }
    return String(cString: text)
}

/// A C string the library still owns.
func borrowing(_ text: UnsafePointer<CChar>?) -> String? {
    text.map { String(cString: $0) }
}

// MARK: Property setting

// Through the shim rather than g_object_set itself, which is variadic: Swift
// has no way to call a C function that takes a nil-terminated list.

func setProperty(_ object: gpointer?, _ name: String, _ value: Bool) {
    search_set_bool(object, name, value ? 1 : 0)
}

func setProperty(_ object: gpointer?, _ name: String, _ value: String) {
    search_set_string(object, name, value)
}

func setProperty(_ object: gpointer?, _ name: String, _ value: Int) {
    search_set_int(object, name, CInt(value))
}

// MARK: The main thread, later

/// Run on the main loop's next turn. Anything that touches a widget from a
/// background queue goes through here: GTK is as single-threaded as AppKit.
func onMain(_ run: @escaping () -> Void) {
    final class Work { let run: () -> Void; init(_ run: @escaping () -> Void) { self.run = run } }
    let work: GSourceFunc = { data in
        guard let work = Held<Work>.unbox(data) else { return 0 }
        work.run()
        Unmanaged<Work>.fromOpaque(data!).release()
        return 0  // G_SOURCE_REMOVE
    }
    g_idle_add_full(G_PRIORITY_DEFAULT_IDLE, work, Held<Work>.box(Work(run)), nil)
}

// MARK: Pointers

/// A typed GTK pointer as the plain one everything here is held as.
@inline(__always) func p<T>(_ pointer: UnsafeMutablePointer<T>?) -> gpointer? {
    pointer.map { UnsafeMutableRawPointer($0) }
}

/// The same, for the GTK types whose struct the headers only declare —
/// GtkApplication, WebKitWebView and the rest of what G_DECLARE_FINAL_TYPE
/// hides. Swift sees those as opaque, so they need their own door.
@inline(__always) func p(_ pointer: OpaquePointer?) -> gpointer? {
    pointer.map { UnsafeMutableRawPointer($0) }
}
