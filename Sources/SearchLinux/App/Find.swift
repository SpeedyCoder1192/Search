import CWebKitGTK
import Foundation

// Looking for a word on the page.
//
// A pill in the page's top corner, the same ground and hairline as everything
// else that floats here, and gone the moment it isn't wanted — the Mac's
// FindBar, with WebKit's find controller under it instead of its own hunt
// through the DOM.
//
// What WebKitGTK doesn't hand back is which match you are standing on: it
// says how many there are and moves between them, so the count is kept here,
// wound forward and back with the arrows and wrapped at the ends, which is
// what the pill shows.

final class Find {
    /// The pill, to be hung over the page.
    let bar: gpointer
    private let entry: gpointer
    private let count: gpointer
    private let caseSwitch: gpointer
    private let wordSwitch: gpointer

    /// The page being looked through, set as tabs change.
    var page: Page? {
        didSet {
            guard page !== oldValue else { return }
            oldValue?.findDone()
            if showing, let needle, !needle.isEmpty { seek(needle, forward: true, fresh: true) }
        }
    }

    private var needle: String?
    private var found = 0
    private var at = 0
    private var showing = false
    /// Set while the entry is being filled in from here, so the change it
    /// makes doesn't start a search of its own.
    private var settling = false

    init() {
        bar = p(gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6))!
        gtk_widget_add_css_class(search_widget(bar), "findbar")
        gtk_widget_set_halign(search_widget(bar), GTK_ALIGN_END)
        gtk_widget_set_valign(search_widget(bar), GTK_ALIGN_START)
        gtk_widget_set_margin_top(search_widget(bar), 12)
        gtk_widget_set_margin_end(search_widget(bar), 16)
        gtk_widget_set_visible(search_widget(bar), 0)

        entry = p(gtk_entry_new())!
        gtk_widget_add_css_class(search_widget(entry), "find-field")
        gtk_entry_set_placeholder_text(search_entry(entry), "Find on page")
        gtk_entry_set_has_frame(search_entry(entry), 0)
        gtk_widget_set_size_request(search_widget(entry), 200, -1)
        gtk_box_append(search_box(bar), search_widget(entry))

        count = p(gtk_label_new(""))!
        gtk_widget_add_css_class(search_widget(count), "find-count")
        gtk_widget_set_size_request(search_widget(count), 56, -1)
        gtk_box_append(search_box(bar), search_widget(count))

        // The Mac's two switches: letters as typed, and whole words only.
        caseSwitch = Find.toggle("Aa", "Match case")
        wordSwitch = Find.toggle("ab|", "Whole words")
        gtk_box_append(search_box(bar), search_widget(caseSwitch))
        gtk_box_append(search_box(bar), search_widget(wordSwitch))

        for (mark, hint) in [("‹", "Previous"), ("›", "Next"), ("✕", "Done")] {
            let door = p(gtk_button_new_with_label(mark))!
            gtk_widget_add_css_class(search_widget(door), "find-door")
            gtk_widget_set_tooltip_text(search_widget(door), hint)
            gtk_box_append(search_box(bar), search_widget(door))
            doors.append(door)
        }

        listen()
    }

    private var doors: [gpointer] = []

    private static func toggle(_ mark: String, _ hint: String) -> gpointer {
        let button = p(gtk_toggle_button_new_with_label(mark))!
        gtk_widget_add_css_class(search_widget(button), "find-switch")
        gtk_widget_set_tooltip_text(search_widget(button), hint)
        return button
    }

    // MARK: Shown and put away

    /// Ctrl-F. Already up, it takes the keys again with what is there
    /// selected, as every browser does.
    func show() {
        showing = true
        gtk_widget_set_visible(search_widget(bar), 1)
        gtk_widget_grab_focus(search_widget(entry))
        gtk_editable_select_region(search_editable(entry), 0, -1)
    }

    func hide() {
        guard showing else { return }
        showing = false
        gtk_widget_set_visible(search_widget(bar), 0)
        page?.findDone()
        if let page { gtk_widget_grab_focus(search_widget(page.view)) }
    }

    var isShowing: Bool { showing }

    // MARK: Looking

    private func seek(_ text: String, forward: Bool, fresh: Bool) {
        needle = text
        guard let page, !text.isEmpty else {
            found = 0
            at = 0
            say()
            page?.findDone()
            return
        }
        if fresh { at = 0 }
        page.find(text, forward: forward,
                  matchCase: gtk_toggle_button_get_active(search_toggle(caseSwitch)) != 0,
                  wholeWords: gtk_toggle_button_get_active(search_toggle(wordSwitch)) != 0,
                  fresh: fresh)
    }

    func next(_ forward: Bool) {
        guard let needle, !needle.isEmpty, found > 0 else { return }
        at = (at + (forward ? 1 : -1) + found) % found
        say()
        forward ? page?.findNext() : page?.findPrevious()
    }

    /// What the page answered: how many there are, or none at all.
    private func answered(_ matches: Int) {
        found = matches
        at = matches > 0 ? 0 : 0
        if matches == 0 { gtk_widget_add_css_class(search_widget(entry), "missed") }
        else { gtk_widget_remove_css_class(search_widget(entry), "missed") }
        say()
    }

    private func say() {
        let text: String
        if needle?.isEmpty != false { text = "" }
        else if found == 0 { text = "None" }
        else { text = "\(at + 1) of \(found)" }
        gtk_label_set_text(search_label(count), text)
    }

    private func listen() {
        let box = Held<Find>.box(self)

        on(entry, "changed", { entry, data in
            guard let find = Held<Find>.unbox(data), !find.settling else { return }
            find.seek(borrowing(gtk_editable_get_text(search_editable(entry))) ?? "",
                      forward: true, fresh: true)
        } as Plain, box)

        // Return steps through them, as it does in Safari.
        on(entry, "activate", { _, data in
            Held<Find>.unbox(data)?.next(true)
        } as Plain, box)

        let keys = gtk_event_controller_key_new()
        on(p(keys), "key-pressed", { _, keyval, _, state, data in
            guard let find = Held<Find>.unbox(data) else { return 0 }
            if keyval == UInt32(GDK_KEY_Escape) { find.hide(); return 1 }
            if keyval == UInt32(GDK_KEY_Return) || keyval == UInt32(GDK_KEY_KP_Enter) {
                find.next(state & GDK_SHIFT_MASK.rawValue == 0)
                return 1
            }
            return 0
        } as Keyed, box)
        gtk_widget_add_controller(search_widget(entry), search_controller(p(keys)))

        for door in doors {
            on(door, "clicked", { door, data in
                guard let find = Held<Find>.unbox(data),
                      let which = find.doors.firstIndex(where: { $0 == door }) else { return }
                switch which {
                case 0: find.next(false)
                case 1: find.next(true)
                default: find.hide()
                }
            } as Plain, box)
        }

        // A switch changed is the same words asked again.
        for toggle in [caseSwitch, wordSwitch] {
            on(toggle, "toggled", { _, data in
                guard let find = Held<Find>.unbox(data), let needle = find.needle else { return }
                find.seek(needle, forward: true, fresh: true)
            } as Plain, box)
        }
    }

    /// The page says how many it found. Pages answer from their own
    /// controller, so the frame hands the number here.
    func heard(matches: Int) { answered(matches) }
}
