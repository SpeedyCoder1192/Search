import CWebKitGTK
import Foundation

// The site icons WebKit already keeps.
//
// A page's own view hands over its icon as it loads (Page.icon). Everything
// that draws a site without having its page open — the bookmarks bar, and
// the lists to come — asks here instead, and WebKit answers from the icon
// database under the browser's folder. Nothing is fetched over the network
// that the browser has not already been to.

enum Favicons {
    /// The icon kept for a page, if there is one. The answer comes back on
    /// the main loop, as everything WebKit answers does.
    static func icon(for url: URL, then: @escaping (gpointer?) -> Void) {
        guard let database = World.current?.icons else { return then(nil) }
        let held = Held<Answered>.box(Answered { result in
            guard let result else { return then(nil) }
            // No icon for this page is an error, not an empty answer, so the
            // error is read and dropped rather than reported.
            then(p(webkit_favicon_database_get_favicon_finish(
                search_favicon_database(database), search_async(result), nil)))
        })
        let answered: WithArgument = { _, result, data in
            Held<Answered>.unbox(data)?.run(result)
            if let data { Unmanaged<Answered>.fromOpaque(data).release() }
        }
        webkit_favicon_database_get_favicon(
            search_favicon_database(database), url.absoluteString, nil,
            unsafeBitCast(answered, to: GAsyncReadyCallback.self), held
        )
    }
}
