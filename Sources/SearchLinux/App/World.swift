import CWebKitGTK
import Foundation

// The one WebKit world every page in this browser lives in: the network
// session that holds the cookies and the caches, and the settings each view
// is made with.
//
// Kept under the browser's own folder rather than WebKitGTK's default place,
// for the reason the Mac gives: a run started for testing must not be signed
// into every site the real browser is, and "sign out of everything" in a test
// run must not sign the real browser out.

final class World {
    /// The one world. What draws a site without having its page open — the
    /// bookmarks bar — reads the icons kept in it (Favicons.swift).
    private(set) static var current: World?

    private let session: gpointer
    private let settings: gpointer

    init() {
        try? FileManager.default.createDirectory(at: Store.websiteData, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: Store.websiteCache, withIntermediateDirectories: true)

        session = p(webkit_network_session_new(Store.websiteData.path, Store.websiteCache.path))!

        // Cookies, kept where the rest of the folder is, so a sign-in
        // survives a quit. Nothing else about them is ours to decide.
        let cookies = webkit_network_session_get_cookie_manager(search_session(session))
        webkit_cookie_manager_set_persistent_storage(
            cookies, Store.file("cookies.sqlite").path, WEBKIT_COOKIE_PERSISTENT_STORAGE_SQLITE
        )

        // Site icons, for the letters in the column to become icons once a
        // site has one (Settings › Tabs › what a tab wears).
        let data = webkit_network_session_get_website_data_manager(search_session(session))
        webkit_website_data_manager_set_favicons_enabled(data, 1)

        // Files coming down go to the desktop's download folder, and the
        // panel says so (Downloads.swift).
        on(session, "download-started", { _, download, _ in
            guard let download else { return }
            Downloads.shared.started(download)
        } as WithArgument, nil)

        icons = p(webkit_website_data_manager_get_favicon_database(data))!

        settings = p(webkit_settings_new())!
        webkit_settings_set_enable_developer_extras(search_settings(settings), 1)
        webkit_settings_set_enable_back_forward_navigation_gestures(search_settings(settings), 1)
        webkit_settings_set_media_playback_requires_user_gesture(search_settings(settings), 1)
        webkit_settings_set_enable_smooth_scrolling(search_settings(settings), 1)
        Theme.pages(settings)
        World.current = self
    }

    /// The site icons WebKit has kept, by page address.
    let icons: gpointer

    /// A page, with the blocker already in front of it: WebKitGTK wants the
    /// content manager at the moment the view is made, so a filter added
    /// afterwards would miss the first load — the one that matters.
    func page() -> Page {
        let content = p(webkit_user_content_manager_new())!
        Shield.shared.protect(content, host: nil)
        Curtain.shared.dress(content)
        return Page(session: session, content: content, settings: settings)
    }

    /// Everything a page kept, gone: Settings › Privacy › Clear everything.
    func clearEverything() {
        let data = webkit_network_session_get_website_data_manager(search_session(session))
        webkit_website_data_manager_clear(
            data, WEBKIT_WEBSITE_DATA_ALL, 0, nil, nil, nil
        )
    }
}
