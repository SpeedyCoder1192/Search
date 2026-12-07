import CWebKitGTK
import Foundation

// Search, on Linux.
//
// One GTK application, one window, and the WebKit world they share. The
// browser is what the files beside this one do; this only starts it.

let application = gtk_application_new("app.searchbrowser.Search", search_default_app_flags())

/// Made on activation rather than here: a GTK application may be started a
/// second time to open a window, and the world should be made once.
final class Running {
    var world: World?
    var windows: [Window] = []
}

let running = Running()

on(p(application), "activate", { app, data in
    guard let app, let running = Held<Running>.unbox(data) else { return }
    Theme.dress()
    if running.world == nil { running.world = World() }
    guard let world = running.world else { return }
    // The blocker is compiled before the first window asks for a page, so the
    // first page of the session is filtered like every other one.
    //
    // Held while that happens: an application with no window yet is an
    // application GTK is entitled to quit, and compiling takes a moment.
    g_application_hold(search_gapplication(app))
    Shield.shared.compile {
        running.windows.append(Window(app: app, world: world))
        g_application_release(search_gapplication(app))
    }
} as Plain, Held<Running>.box(running))

let status = g_application_run(search_gapplication(p(application)), CInt(CommandLine.argc), CommandLine.unsafeArgv)
g_object_unref(search_object(p(application)))
exit(status)
