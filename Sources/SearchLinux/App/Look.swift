import CWebKitGTK
import Foundation

// Light, dark, or the desktop's own — the frame and the pages follow.
//
// The Mac gets its colours from the system; here the frame is styled with one
// small sheet of CSS and the dark variant is asked for through GTK's own
// setting, so a desktop that switches at sunset switches the browser with it.

enum Theme {
    private static var provider: gpointer?

    /// What the frame is drawn with. Quiet on purpose: a tab column that
    /// looks like part of the window rather than a panel on top of it, and a
    /// field with no box round it until it is being typed in.
    private static let sheet = """
    window { background: @theme_bg_color; }

    .column {
        background: transparent;
        padding: 6px;
    }

    .field {
        background: alpha(@theme_fg_color, 0.06);
        border: none;
        border-radius: 7px;
        padding: 6px 8px;
        margin: 2px 2px 8px 2px;
        caret-color: @theme_fg_color;
    }
    .field:focus-within {
        background: alpha(@theme_fg_color, 0.10);
        outline: none;
        box-shadow: none;
    }

    .tab {
        border-radius: 7px;
        padding: 5px 8px;
        margin: 1px 2px;
        background: transparent;
        border: none;
        box-shadow: none;
        min-height: 0;
    }
    .tab:hover { background: alpha(@theme_fg_color, 0.07); }
    .tab.chosen { background: alpha(@theme_fg_color, 0.13); }
    .tab label { font-size: 0.95em; }
    .tab.loading label { opacity: 0.55; }

    .mark {
        font-size: 0.75em;
        font-weight: 600;
        opacity: 0.7;
        min-width: 16px;
    }

    .suggestions { background: @theme_base_color; border-radius: 9px; padding: 4px; }
    .suggestion { padding: 5px 8px; border-radius: 6px; }
    .suggestion .address { opacity: 0.6; font-size: 0.85em; }
    """

    /// Loaded once for the whole display, as a stylesheet is on the Mac.
    static func dress() {
        guard provider == nil else { return }
        let css = gtk_css_provider_new()
        gtk_css_provider_load_from_string(css, sheet)
        gtk_style_context_add_provider_for_display(
            gdk_display_get_default(), search_style_provider(p(css)),
            guint(GTK_STYLE_PROVIDER_PRIORITY_APPLICATION)
        )
        provider = p(css)
        follow()
    }

    /// Settings › Appearance, applied: the desktop's own, or the one chosen.
    static func follow() {
        let settings = p(gtk_settings_get_default())
        switch Prefs.shared.look {
        // The desktop says. GTK reads the portal's colour scheme itself, so
        // this only repeats what it already found.
        case .system: wear(dark(), on: settings)
        case .light: wear(false, on: settings)
        case .dark: wear(true, on: settings)
        }
    }

    /// Dark or light, by whichever name this GTK has for it.
    ///
    /// GTK 4.20 replaced gtk-application-prefer-dark-theme with
    /// gtk-interface-color-scheme, and warns on every launch if asked by the
    /// old name. The old name is still what a GTK before 4.20 answers to, and
    /// this browser builds against both.
    private static func wear(_ dark: Bool, on settings: gpointer?) {
        let scheme = "gtk-interface-color-scheme"
        if search_has_property(settings, scheme) != 0 {
            // GtkInterfaceColorScheme: 0 is the desktop's own, 1 light, 2 dark.
            setProperty(settings, scheme, dark ? 2 : 1)
        } else {
            setProperty(settings, "gtk-application-prefer-dark-theme", dark)
        }
    }

    /// Whether the desktop is in its dark colour scheme, as the portal
    /// reports it. Unknown counts as light, which is what GTK does.
    private static func dark() -> Bool {
        let settings = g_settings_new("org.gnome.desktop.interface")
        guard settings != nil else { return false }
        defer { g_object_unref(search_object(p(settings))) }
        guard let scheme = taking(g_settings_get_string(settings, "color-scheme")) else { return false }
        return scheme.contains("dark")
    }

    /// What a page is told to prefer, so a site with a dark mode uses it.
    static func pages(_ settings: gpointer) {
        // WebKit follows the GTK theme for prefers-color-scheme on its own;
        // this only stops a page being asked to paint its own scrollbars
        // over ours.
        webkit_settings_set_enable_smooth_scrolling(search_settings(settings), 1)
    }
}
