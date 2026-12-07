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

        // window.open and target=_blank: the engine asks for a view, and
        // whatever the frame hands back is where the page goes. Handing back
        // nothing is how a popup is refused.
        on(view, "create", { _, _, data in
            guard let page = Held<Page>.unbox(data), let opened = page.opens(nil) else { return nil }
            return opened.view
        } as Creating, box)
    }
}
