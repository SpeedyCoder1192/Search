import CWebKitGTK
import Foundation

// What the browser is drawn with: the Mac's palette and the Mac's measures,
// to the number.
//
// Not the desktop's theme colours. Search draws itself the same on any Mac,
// light or dark, whatever the system accent is, and a port that borrows GTK's
// @theme_bg_color is a different-looking browser on every distribution — which
// is what it was until this was written. The greys below are Palette in
// Sources/Search/Design.swift, pair by pair, and the sizes are Metrics; change
// either in both or not at all (LINUX.md).

enum Theme {
    private static var provider: gpointer?

    /// Palette.NS, as the Mac states it: a white level for a light window and
    /// one for a dark. Written here the way Design.swift writes it so the two
    /// can be read side by side.
    private struct Palette {
        let ground, ink, muted, faint, hairline, wash, hover, frame: String

        static let light = Palette(
            ground: grey(1.0), ink: grey(0.09), muted: grey(0.55), faint: grey(0.83),
            hairline: grey(0.91), wash: grey(0.937), hover: grey(0.965), frame: grey(0.955)
        )
        static let dark = Palette(
            ground: grey(0.11), ink: grey(0.93), muted: grey(0.58), faint: grey(0.32),
            hairline: grey(0.20), wash: grey(0.175), hover: grey(0.15), frame: grey(0.075)
        )

        private static func grey(_ white: Double) -> String {
            let level = Int((white * 255).rounded())
            return String(format: "#%02x%02x%02x", level, level, level)
        }
    }

    /// Metrics, from the same file: the column's width and its rows, the
    /// field's width and its corner.
    private enum Measure {
        static let row = 28          // Prefs.sideRow
        static let rowCorner = 9     // the pill under a row
        static let mark = 16         // Mark's own size in a row
        static let title = 12.5      // Prefs.sideTitle
        static let pin = 34          // the square a pin is drawn at
        static let pinCorner = 9     // scale * 9 / 34, at that scale
        static let field = 560       // Metrics.fieldWidth
        static let fieldCorner = 14
        static let side = 232        // Metrics.side
    }

    /// One sheet, for the appearance the window has. The tile a mark sits on
    /// and the greys of a row are ink over the ground rather than opaque
    /// greys of their own, as Greys in Design.swift has them, so a row reads
    /// the same on either ground.
    private static func sheet(dark: Bool) -> String {
        let p = dark ? Palette.dark : Palette.light
        let ink = dark ? "255, 255, 255" : "0, 0, 0"
        // Greys.white, by the numbers in Design.swift: the pill under the
        // live row, the one under the pointer, the grey a pinned square
        // rests at, and the darker grey it takes when its page is in front.
        let wash = dark ? 0.073 : 0.063
        let hover = dark ? 0.045 : 0.035
        let tile = (dark ? 0.073 : 0.063) * 0.55     // Greys.tile
        let pinLive = dark ? 0.112 : 0.10
        let markTile = 0.06                          // Mark's own, in Icons.swift
        let shadow = dark ? 0.35 : 0.06

        return """
        window, .frame { background: \(p.ground); }

        /* The column: the page's own white, with one hairline between them —
           the tabs down the side with the page edge to edge, as the Mac draws
           it without a card. */
        .column {
            background: \(p.ground);
            border-right: 1px solid \(p.hairline);
            padding: 10px 10px 6px 10px;
        }

        /* A row is a pill the height of a line of tabs, and nothing at all
           until it is live or under the pointer. */
        .tab {
            min-height: \(Measure.row)px;
            padding: 0 6px;
            margin: 1px 0;
            border: none;
            border-radius: \(Measure.rowCorner)px;
            background: transparent;
            box-shadow: none;
            color: \(p.ink);
        }
        .tab:hover { background: rgba(\(ink), \(hover)); }
        .tab.chosen { background: rgba(\(ink), \(wash)); }

        /* A title is the quiet grey until its page is the one in front, and
           a step short of full ink under the pointer — the rule the Mac's
           row keeps (Side.swift: live ? Palette.ink : greys.muted). */
        .tab label { font-size: \(Measure.title)px; font-weight: 400; color: \(p.muted); }
        .tab:hover label { color: rgba(\(ink), 0.7); }
        .tab.chosen label { color: \(p.ink); }

        /* The mark: the site's own icon once there is one, and until then
           its first letter on a tile a shade of the ground. The letter
           stays grey on the live row, as Mark has it. */
        .mark, .mark-icon {
            min-width: \(Measure.mark)px;
            min-height: \(Measure.mark)px;
        }
        .mark {
            border-radius: 4px;
            background: rgba(\(ink), \(markTile));
            font-size: 9px;
            font-weight: 500;
        }
        .tab .mark, .tab:hover .mark, .tab.chosen .mark { color: \(p.muted); }
        .tab.loading label { color: \(p.muted); }

        /* The pins: squares the height of a row and a bit, one letter each,
           across the top of the column. */
        .pins { padding: 0 0 10px 0; }
        .pins > flowboxchild { padding: 0; min-width: 0; min-height: 0; }
        .pin {
            min-width: \(Measure.pin)px;
            min-height: \(Measure.pin)px;
            padding: 0;
            border: none;
            border-radius: \(Measure.pinCorner)px;
            background: rgba(\(ink), \(tile));
            color: \(p.muted);
            font-size: 12px;
            font-weight: 500;
            box-shadow: none;
        }
        /* A square under the pointer takes the live row's grey, which is a
           step up from the one it rests at; the pin whose page is in front
           is darker again, or it was lost among the others. */
        .pin:hover { background: rgba(\(ink), \(wash)); color: rgba(\(ink), 0.7); }
        .pin.chosen { background: rgba(\(ink), \(pinLive)); color: \(p.ink); }

        /* A row's own menu. */
        .menu > contents {
            background: \(p.ground);
            border: 1px solid \(p.hairline);
            border-radius: 10px;
            padding: 4px;
            box-shadow: 0 8px 24px rgba(0, 0, 0, \(shadow));
        }
        .menu-list { background: transparent; }
        .menu-list > row {
            border-radius: 6px;
            padding: 5px 10px;
            min-height: 0;
            color: \(p.ink);
        }
        .menu-item { font-size: \(Measure.title)px; font-weight: 400; }
        .menu-list > row:hover, .menu-list > row:selected {
            background: rgba(\(ink), \(dark ? 0.073 : 0.063));
            color: \(p.ink);
        }

        /* The last row of the column, and the quietest thing in the window. */
        .new-tab label { color: \(p.faint); font-size: \(Measure.title)px; }
        .new-tab:hover label { color: rgba(\(ink), 0.7); }

        /* The field: centred over the page, 560 wide, with the page dimmed
           behind it. Nothing of it is on screen until it is asked for. */
        .scrim { background: alpha(\(p.ground), 0.74); }

        .field {
            background: \(p.ground);
            border: 1px solid \(p.hairline);
            border-radius: \(Measure.fieldCorner)px;
            padding: 14px 22px;
            font-size: 15px;
            color: \(p.ink);
            caret-color: \(p.ink);
            box-shadow: 0 8px 24px rgba(0, 0, 0, \(shadow));
        }
        .field:focus-within { outline: none; }
        .field > text > placeholder { color: \(p.muted); opacity: 1; }

        /* Find on Page: a pill in the page's top corner, the same ground and
           hairline as everything else that floats here. */
        .findbar {
            background: \(p.ground);
            border: 1px solid \(p.hairline);
            border-radius: 12px;
            padding: 6px 8px;
            box-shadow: 0 8px 24px rgba(0, 0, 0, \(shadow));
        }
        .find-field {
            background: transparent;
            border: none;
            padding: 2px 6px;
            font-size: \(Measure.title)px;
            color: \(p.ink);
            caret-color: \(p.ink);
        }
        .find-field.missed { color: #d2504a; }
        .find-count { color: \(p.muted); font-size: 11px; }
        .find-switch, .find-door {
            background: transparent;
            border: none;
            box-shadow: none;
            min-width: 24px;
            min-height: 24px;
            padding: 0;
            border-radius: 7px;
            color: \(p.muted);
            font-size: 11px;
        }
        .find-switch:hover, .find-door:hover { background: rgba(\(ink), \(dark ? 0.073 : 0.063)); }
        .find-switch:checked { background: rgba(\(ink), \(dark ? 0.12 : 0.1)); color: \(p.ink); }

        /* Files coming down: a panel in the page's other bottom corner. */
        .downloads {
            background: \(p.ground);
            border: 1px solid \(p.hairline);
            border-radius: 12px;
            padding: 10px 12px;
            box-shadow: 0 8px 24px rgba(0, 0, 0, \(shadow));
        }
        .downloads-title { color: \(p.muted); font-size: 11px; }
        .download {
            background: transparent;
            border: none;
            box-shadow: none;
            border-radius: \(Measure.rowCorner)px;
            padding: 6px 8px;
            color: \(p.ink);
        }
        .download:hover { background: rgba(\(ink), \(dark ? 0.073 : 0.063)); }
        .download label { font-size: \(Measure.title)px; font-weight: 400; }
        .download .address { color: \(p.muted); font-size: 11px; }

        /* The pages kept, in a row above the page: 30 tall with one
           hairline under it, each item a 22-tall pill that is nothing until
           the pointer is on it (BookmarksBar.swift). */
        .bar {
            background: \(p.ground);
            border-bottom: 1px solid \(p.hairline);
            padding: 4px 10px;
            min-height: 30px;
        }
        .bar-item {
            background: transparent;
            border: none;
            box-shadow: none;
            border-radius: 6px;
            padding: 0 8px;
            min-height: 22px;
            color: \(p.ink);
        }
        .bar-item:hover { background: rgba(\(ink), \(hover)); }
        .bar-item label { font-size: 12px; font-weight: 400; }
        .bar-mark {
            min-width: 13px;
            min-height: 13px;
            border-radius: 3px;
            background: rgba(\(ink), \(markTile));
            color: \(p.muted);
            font-size: 8px;
            font-weight: 500;
        }

        /* A question with something to type in it: the page's prompt, and
           the name and password a site asks for. The stock dialog has no
           line to type in, so this one is drawn as the rest of the browser
           is rather than as a window of buttons. */
        .sheet { background: \(p.ground); padding: 18px; }
        .sheet-said { color: \(p.ink); font-size: \(Measure.title)px; }
        .sheet .field { padding: 8px 12px; font-size: \(Measure.title)px; box-shadow: none; }
        .sheet-button {
            background: rgba(\(ink), \(wash));
            border: none;
            box-shadow: none;
            border-radius: 8px;
            padding: 6px 14px;
            color: \(p.ink);
            font-size: \(Measure.title)px;
        }
        .sheet-button:hover { background: rgba(\(ink), \(pinLive)); }
        .sheet-take { background: \(p.ink); color: \(p.ground); }
        .sheet-take:hover { background: rgba(\(ink), 0.8); }

        /* What it thinks you mean, hanging below the field rather than
           stacked with it, so a list that grows never moves the field. */
        .suggestions {
            background: \(p.ground);
            border: 1px solid \(p.hairline);
            border-radius: \(Measure.fieldCorner)px;
            padding: 6px;
            box-shadow: 0 8px 24px rgba(0, 0, 0, \(shadow));
        }
        .suggestions > row {
            border-radius: \(Measure.rowCorner)px;
            padding: 9px 12px;
            color: \(p.ink);
        }
        .suggestions > row:hover, .suggestions > row:selected {
            background: rgba(\(ink), \(dark ? 0.073 : 0.063));
            color: \(p.ink);
        }
        .suggestion label { font-size: \(Measure.title)px; font-weight: 400; }
        .suggestion .address { color: \(p.muted); font-size: 11px; }
        """
    }

    /// The column's width, as the Mac has it, for a window with nothing
    /// saved yet.
    static var columnWidth: Int { Measure.side }

    /// The field's width, so the frame can size it to the number Metrics gives.
    static var fieldWidth: Int { Measure.field }

    /// Loaded once for the whole display, as a stylesheet is on the Mac, and
    /// loaded again when light becomes dark.
    static func dress() {
        if provider == nil {
            let css = gtk_css_provider_new()
            provider = p(css)
            gtk_style_context_add_provider_for_display(
                gdk_display_get_default(), search_style_provider(p(css)),
                guint(GTK_STYLE_PROVIDER_PRIORITY_APPLICATION)
            )
        }
        follow()
    }

    /// Settings › Appearance, applied: the desktop's own, or the one chosen.
    static func follow() {
        let wanted: Bool
        switch Prefs.shared.look {
        case .system: wanted = dark()
        case .light: wanted = false
        case .dark: wanted = true
        }
        wear(wanted, on: p(gtk_settings_get_default()))
        if let provider {
            gtk_css_provider_load_from_string(search_css(provider), sheet(dark: wanted))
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
