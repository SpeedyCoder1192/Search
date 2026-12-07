import CWebKitGTK
import Foundation

// A page: one WebKit view, and the few things the frame needs to know about
// what it is showing.
//
// WebKit here is WebKitGTK, the same engine the Mac side gets from the system,
// built for this platform. Nothing about a page is reimplemented — the browser
// asks the engine to go somewhere and listens for what it says back, exactly
// as it does there.

final class Page {
    /// The WebKitWebView itself.
    let view: gpointer

    /// Where it is, as the engine last said. The field reads this.
    private(set) var url: URL?
    /// What the page calls itself, or its host until it says.
    private(set) var title: String = ""
    private(set) var loading = false
    private(set) var progress: Double = 0

    /// Called when any of the above changes, so the tab's row and the field
    /// redraw without polling the view.
    var changed: () -> Void = {}
    /// Full screen, taken or given back: the frame hides the column while a
    /// page has the screen to itself.
    var filling: (Bool) -> Void = { _ in }

    /// A page asking for a window of its own: a target=_blank link, or
    /// window.open. The frame decides whether that is a tab or a small window.
    var opens: (URL?) -> Page? = { _ in nil }

    init(session: gpointer, content: gpointer, settings: gpointer) {
        // Through the shim: all three are construct-only properties, and the
        // call that takes them is variadic C.
        view = p(search_web_view_new(session, content, settings))!
        gtk_widget_set_hexpand(search_widget(view), 1)
        gtk_widget_set_vexpand(search_widget(view), 1)
        listen()
    }

    // MARK: Going places

    func go(to url: URL) {
        self.url = url
        webkit_web_view_load_uri(search_web_view(view), url.absoluteString)
    }

    func reload(ignoringCache: Bool = false) {
        if ignoringCache { webkit_web_view_reload_bypass_cache(search_web_view(view)) }
        else { webkit_web_view_reload(search_web_view(view)) }
    }

    func stop() { webkit_web_view_stop_loading(search_web_view(view)) }

    var canGoBack: Bool { webkit_web_view_can_go_back(search_web_view(view)) != 0 }
    var canGoForward: Bool { webkit_web_view_can_go_forward(search_web_view(view)) != 0 }
    func back() { webkit_web_view_go_back(search_web_view(view)) }
    func forward() { webkit_web_view_go_forward(search_web_view(view)) }

    /// Run a script in the page and do nothing with the answer. Reading mode
    /// and hiding an element are both this and nothing more.
    func run(_ script: String) {
        webkit_web_view_evaluate_javascript(
            search_web_view(view), script, -1, nil, nil, nil, nil, nil
        )
    }

    var zoom: Double {
        get { webkit_web_view_get_zoom_level(search_web_view(view)) }
        set { webkit_web_view_set_zoom_level(search_web_view(view), newValue) }
    }

    /// The site's own icon, as the engine fetched it, or nil until there is
    /// one. WebKit owns the texture; the row draws it and does not keep it.
    var icon: gpointer? { p(webkit_web_view_get_favicon(search_web_view(view))) }

    // MARK: Looking for a word on it

    /// How many of the word the page holds, as the engine answers. The find
    /// bar listens; nothing else does.
    var counted: (Int) -> Void = { _ in }

    private var finder: gpointer { p(webkit_web_view_get_find_controller(search_web_view(view)))! }

    /// Asked for afresh — a word changed, or a switch. Wrapping is on, as it
    /// is in every browser's find bar; the two switches are the Mac's.
    func find(_ text: String, forward: Bool, matchCase: Bool, wholeWords: Bool, fresh: Bool) {
        var options = WEBKIT_FIND_OPTIONS_WRAP_AROUND.rawValue
        if !matchCase { options |= WEBKIT_FIND_OPTIONS_CASE_INSENSITIVE.rawValue }
        if wholeWords { options |= WEBKIT_FIND_OPTIONS_AT_WORD_STARTS.rawValue }
        if !forward { options |= WEBKIT_FIND_OPTIONS_BACKWARDS.rawValue }

        // The count comes back on its own signal, and only when asked for.
        webkit_find_controller_count_matches(search_finder(finder), text, options, 1000)
        webkit_find_controller_search(search_finder(finder), text, options, 1000)
    }

    func findNext() { webkit_find_controller_search_next(search_finder(finder)) }
    func findPrevious() { webkit_find_controller_search_previous(search_finder(finder)) }

    /// Done looking: the highlights go, and the page is as it was.
    func findDone() { webkit_find_controller_search_finish(search_finder(finder)) }

    // MARK: What the engine says back

    private func listen() {
        let box = Held<Page>.box(self)

        // Where it is and what it is called, as they settle. The title
        // arrives after the first paint on most pages, so the tab is named
        // by its host until then (see Mark).
        on(view, "notify::title", { object, _, data in
            guard let page = Held<Page>.unbox(data) else { return }
            page.title = borrowing(webkit_web_view_get_title(search_web_view(object))) ?? page.title
            page.changed()
        } as WithArgument, box)

        on(view, "notify::uri", { object, _, data in
            guard let page = Held<Page>.unbox(data) else { return }
            page.url = borrowing(webkit_web_view_get_uri(search_web_view(object))).flatMap(URL.init(string:))
            page.changed()
        } as WithArgument, box)

        // The site's icon, which arrives after the page and changes again
        // when a site swaps it. The row redraws on the same signal as the
        // rest, since it is the same row.
        on(view, "notify::favicon", { _, _, data in
            Held<Page>.unbox(data)?.changed()
        } as WithArgument, box)

        on(view, "notify::estimated-load-progress", { object, _, data in
            guard let page = Held<Page>.unbox(data) else { return }
            page.progress = webkit_web_view_get_estimated_load_progress(search_web_view(object))
            page.changed()
        } as WithArgument, box)

        on(view, "load-changed", { object, event, data in
            guard let page = Held<Page>.unbox(data) else { return }
            // WEBKIT_LOAD_STARTED 0, REDIRECTED 1, COMMITTED 2, FINISHED 3.
            page.loading = event != 3
            if event == 2 || event == 3 {
                page.url = borrowing(webkit_web_view_get_uri(search_web_view(object))).flatMap(URL.init(string:))
                if let url = page.url, page.title.isEmpty { page.title = url.host ?? url.absoluteString }
            }
            if event == 3, let url = page.url { History.shared.take(url, title: page.title) }
            page.changed()
        } as WithNumber, box)

        // How many of the word there are, and when there are none. Counted
        // on its own signal because the search itself only moves.
        on(finder, "counted-matches", { _, matches, data in
            Held<Page>.unbox(data)?.counted(Int(matches))
        } as WithNumber, box)

        on(finder, "failed-to-find-text", { _, data in
            Held<Page>.unbox(data)?.counted(0)
        } as Plain, box)
        // A link asked for somewhere other than here: the middle button, or
        // Control held, as every browser on this desktop does it. The engine
        // is told to leave this page alone and the frame opens a tab beside
        // it — in the background, which is the point of asking that way.
        on(view, "decide-policy", { _, decision, kind, data in
            // WEBKIT_POLICY_DECISION_TYPE_NAVIGATION_ACTION is 0.
            guard kind == 0, let decision, let page = Held<Page>.unbox(data) else { return 0 }
            let about = search_navigation(decision)
            let control = about.modifiers & GDK_CONTROL_MASK.rawValue != 0
            guard about.button == 2 || (about.button == 1 && control),
                  let address = borrowing(about.uri), let url = URL(string: address)
            else { return 0 }
            search_decision_ignore(decision)
            _ = page.opens(url)
            return 1
        } as Deciding, box)

        // What the page asks of the browser: alert, confirm and prompt, a
        // file input, a site wanting a name and password, and a page asking
        // for the camera or where you are (Ask.swift). Answering true says
        // the browser has taken the question on; false lets WebKit answer it
        // as though nobody were there, which is how confirm() comes out
        // false and a file picker never opens.
        on(view, "script-dialog", { _, dialog, _ in
            guard let dialog else { return 0 }
            return Ask.script(dialog) ? 1 : 0
        } as Asking, box)

        on(view, "run-file-chooser", { _, request, _ in
            guard let request else { return 0 }
            return Ask.files(request) ? 1 : 0
        } as Asking, box)

        on(view, "permission-request", { _, request, _ in
            guard let request else { return 0 }
            return Ask.permission(request) ? 1 : 0
        } as Asking, box)

        on(view, "authenticate", { _, request, _ in
            guard let request else { return 0 }
            return Ask.signIn(request) ? 1 : 0
        } as Asking, box)

        // A video asking for the whole screen. WebKit does the window; the
        // column goes with it, since full screen means the page alone.
        on(view, "enter-fullscreen", { _, data in
            Held<Page>.unbox(data)?.filling(true)
            return 0
        } as Answering, box)

        on(view, "leave-fullscreen", { _, data in
            Held<Page>.unbox(data)?.filling(false)
            return 0
        } as Answering, box)

        // window.open and target=_blank: the engine asks for a view, and
        // whatever the frame hands back is where the page goes. Handing back
        // nothing is how a popup is refused.
        on(view, "create", { _, _, data in
            guard let page = Held<Page>.unbox(data), let opened = page.opens(nil) else { return nil }
            return opened.view
        } as Creating, box)
    }
}
