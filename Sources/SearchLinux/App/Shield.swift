import CWebKitGTK
import Foundation

// The ad blocker, before the page.
//
// Third-party trackers and ad networks are stopped at the network level, so
// there is nothing to render and nothing to slow down. On by default, off per
// site if something breaks.
//
// This is the Mac's Shield on WebKitGTK. The rules are the same rules — the
// lists below are lifted from Sources/Search/Shield.swift without a change,
// and they are handed to the same engine in the same format: WebKit's content
// blocker JSON, compiled once into a filter store and then applied to every
// page before it loads. Change a list in both or not at all (LINUX.md).

final class Shield {
    static let shared = Shield()

    /// The compiled filter, once the store has it. Nil until then: a page
    /// that loads in the first moments loads unfiltered rather than waiting,
    /// as on the Mac.
    private var filter: gpointer?
    private var store: gpointer?
    private var waiting: [() -> Void] = []

    private init() {}

    private static let unwanted = [
        "doubleclick.net", "googlesyndication.com", "googleadservices.com",
        "googletagservices.com", "google-analytics.com", "googletagmanager.com",
        "adservice.google.com", "amazon-adsystem.com", "adnxs.com", "adsrvr.org",
        "criteo.com", "criteo.net", "taboola.com", "outbrain.com",
        "rubiconproject.com", "pubmatic.com", "openx.net", "casalemedia.com",
        "smartadserver.com", "sharethrough.com", "indexww.com", "bidswitch.net",
        "33across.com", "teads.tv", "moatads.com", "adroll.com",
        "scorecardresearch.com", "quantserve.com", "chartbeat.com",
        "hotjar.com", "mouseflow.com", "fullstory.com", "clarity.ms",
        "mixpanel.com", "amplitude.com", "segment.com", "segment.io",
        "branch.io", "appsflyer.com", "adjust.com", "analytics.tiktok.com",
        "connect.facebook.net", "ads-twitter.com", "analytics.twitter.com",
        // Playwire's ad stack and the scripts that come with it to bring ads
        // back past a blocker, or to see one (albumoftheyear.org): each a
        // whole-domain block in EasyList, as the beacon is in EasyPrivacy.
        "intergient.com", "btloader.com", "ad-delivery.net", "mentorsticks.com",
        "dns-finder.com", "confiant-integrations.net", "cloudflareinsights.com",
        // RaiPlay's display and video ads (ad.sxp.smartclip.net, drawn in
        // its s7p_ frames) and Nielsen's audience measurement: a
        // whole-domain block in EasyList and EasyPrivacy respectively.
        "smartclip.net", "imrworldwide.com",
    ]

    /// The few slots that are reliably an advertisement and nothing else. Kept
    /// deliberately short — a generous cosmetic list is how a blocker starts
    /// eating the page it was meant to clean.
    ///
    /// The second half are the boxes a site keeps open for the ad while it
    /// loads: with the ad blocked they stay, empty, a banner's height of
    /// nothing (#159). Each is a whole class name from EasyList's generic
    /// hiding list, matched as a whole word: an element whose class is
    /// `ad-slot` goes, one whose class merely contains "ad" stays.
    private static let slots = [
        ".adsbygoogle", "ins.adsbygoogle", "[id^=\"google_ads_\"]",
        "[id^=\"div-gpt-ad\"]", "[id^=\"taboola-\"]", "#taboola-below-article",
        "iframe[src*=\"doubleclick.net\"]", "iframe[src*=\"googlesyndication\"]",
        "iframe[src*=\"amazon-adsystem\"]",
        ".ad-slot", ".ad-slot-container", ".top-banner-ad-container",
        ".ad-leaderboard", ".ad-billboard", ".ad-giga", ".ad-mpu", ".ad-mrec",
        ".ad-unit", ".adunit", ".adslot", ".dfp-ad", ".gpt-ad", ".w_ad",
    ]

    /// Slots with names too plain, or too much a site's own, to hide
    /// everywhere — AS and El País call theirs just `.ad` — hidden only on
    /// the sites EasyList's own site rules hide them on.
    private static let slotsBySite: [(sites: [String], selector: String)] = [
        (["*as.com", "*elpais.com"], ".ad"),
        (["*theguardian.com"], ".top-fronts-banner-ad-container"),
        (["*independent.co.uk", "*the-independent.com"], "#billboard-wrapper"),
        (["*cnn.com"], ".ad-slot-header__wrapper"),
        (["*albumoftheyear.org"], ".headerAd, .homePageAdSquare"),
    ]

    /// Reddit's own promoted posts: custom elements the page puts straight
    /// in its light DOM (the feed, a post's comments, the sidebar), so a
    /// plain hiding rule reaches them. Only reddit.com; a normal post is a
    /// `shreddit-post`, never one of these. Test runs can add a local
    /// stand-in for Reddit (`test.redditHosts`).
    private static let reddit = [
        "shreddit-ad-post", "shreddit-comments-page-ad", "shreddit-sidebar-ad",
        "shreddit-dynamic-ad-link", "comment-tree-ad", ".promotedlink",
    ]

    static var redditSites: [String] {
        let extra = Store.testing ? (ProcessInfo.processInfo.environment["SEARCH_REDDIT_HOSTS"]?.split(separator: ",").map(String.init) ?? []) : []
        return ["*reddit.com"] + extra.map { "*" + $0 }
    }

    static func networkFilter(for domain: String) -> String {
        let escaped = domain.replacingOccurrences(of: ".", with: "\\.")
        // WebKit's canonical HTTP URLs end the host with a port or a slash.
        return "^https?://([^/]+\\.)?\(escaped)[:/]"
    }


    // MARK: Building the rules

    /// Every rule the blocker starts with, as WebKit's content blocker JSON.
    /// One array, compiled once; a custom list someone adds is a filter of
    /// its own beside it (CustomFilters on the Mac).
    private func rules() -> [[String: Any]] {
        var rules: [[String: Any]] = []

        // The networks themselves: nothing from them is loaded at all.
        for domain in Shield.unwanted {
            rules.append([
                "trigger": [
                    "url-filter": Shield.networkFilter(for: domain),
                    "load-type": ["third-party"],
                ],
                "action": ["type": "block"],
            ])
        }

        // The slots they would have been drawn in, so a blocked ad doesn't
        // leave a banner's height of nothing behind it (#159).
        rules.append([
            "trigger": ["url-filter": ".*"],
            "action": ["type": "css-display-none", "selector": Shield.slots.joined(separator: ", ")],
        ])

        for (sites, selector) in Shield.slotsBySite {
            rules.append([
                "trigger": ["url-filter": ".*", "if-domain": sites],
                "action": ["type": "css-display-none", "selector": selector],
            ])
        }

        rules.append([
            "trigger": ["url-filter": ".*", "if-domain": Shield.redditSites],
            "action": ["type": "css-display-none", "selector": Shield.reddit.joined(separator: ", ")],
        ])

        return rules
    }

    // MARK: Compiling, once

    /// Compiled into a store of its own under the browser's folder, so the
    /// work happens on the first launch after a change and never again. The
    /// identifier carries the rules' own fingerprint: new rules are a new
    /// identifier, and the old one is simply never asked for again.
    func compile(then ready: @escaping () -> Void = {}) {
        guard filter == nil else { return ready() }
        waiting.append(ready)
        guard waiting.count == 1 else { return }

        let folder = Store.file("Shield").path
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        store = p(webkit_user_content_filter_store_new(folder))

        guard let json = try? JSONSerialization.data(withJSONObject: rules(), options: []),
              let store else { return release() }

        let identifier = "shield-\(Shield.fingerprint(json))"
        let bytes = json.withUnsafeBytes { raw in
            g_bytes_new(raw.baseAddress, gsize(raw.count))
        }

        // Saved and compiled in one call: WebKitGTK keeps the compiled form,
        // so this is the only time the JSON is looked at.
        webkit_user_content_filter_store_save(
            search_filter_store(store), identifier, bytes, nil,
            { _, result, _ in
                var error: UnsafeMutablePointer<GError>?
                let saved = webkit_user_content_filter_store_save_finish(
                    search_filter_store(Shield.shared.store), result, &error
                )
                if let error {
                    // A blocker that won't compile is not a reason to refuse
                    // to browse: the pages load, unfiltered, and the next
                    // launch tries again.
                    Log.say("shield: \(borrowing(error.pointee.message) ?? "not compiled")")
                    g_error_free(error)
                }
                Shield.shared.filter = p(saved)
                Shield.shared.release()
            }, nil
        )
        g_bytes_unref(bytes)
    }

    private func release() {
        let waited = waiting
        waiting = []
        for run in waited { run() }
    }

    /// The rules' fingerprint, so a changed list compiles under a new name.
    /// Not a cryptographic question — only "are these the same rules".
    private static func fingerprint(_ data: Data) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in data {
            hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3
        }
        return String(hash, radix: 36)
    }

    // MARK: Applying it to a page

    /// Every page's content manager passes through here as it is made. A site
    /// the blocker is off on simply never has the filter added.
    func protect(_ content: gpointer, host: String?) {
        guard Prefs.shared.shield, !isPaused(on: host), let filter else { return }
        webkit_user_content_manager_add_filter(search_content_manager(content), search_filter(filter))
    }

    // MARK: Off, per site

    static func normalizedHost(_ text: String) -> String? {
        let host = text.lowercased().trimmingCharacters(in: .whitespaces)
        guard !host.isEmpty, host.contains(".") || host == "localhost" else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    func isPaused(on host: String?) -> Bool {
        guard let host = host.flatMap(Shield.normalizedHost) else { return false }
        return Prefs.shared.shieldOff.contains { Shield.matches($0, host: host) }
    }

    /// A site and its subdomains, the way the Mac matches them.
    private static func matches(_ site: String, host: String) -> Bool {
        host == site || host.hasSuffix("." + site)
    }

    func pause(_ host: String, _ off: Bool) {
        guard let site = Shield.normalizedHost(host) else { return }
        var sites = Prefs.shared.shieldOff
        if off { sites.insert(site) } else { sites.remove(site) }
        Prefs.shared.shieldOff = sites
    }
}
