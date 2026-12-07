import CWebKitGTK
import Foundation

// A tab: a page, and the row in the column that stands for it.
//
// The row is a letter or the site's own icon, and the page's name. A tab that
// hasn't been looked at since the browser started has no page yet — its row
// is there, and the page is made the moment it is chosen, which is why a
// window with four hundred tabs opens as fast as one with four.

final class Tab {
    let id = UUID()

    /// Where it is, whether or not it has a page yet.
    var url: URL?
    /// The pin this tab stands for, when it stands for one: its row is not in
    /// the column, its square is (Pins.swift).
    var pinID: UUID?
    var pin: String?
    var home: String?
    var title: String
    /// Made on the first look (see Window.choose). Nil until then.
    private(set) var page: Page?

    /// The row in the column.
    let row: gpointer
    /// What stands for the page: the site's icon once there is one, and a
    /// letter on a faint tile until then, as Mark does it on the Mac.
    private let mark: gpointer
    private let letter: gpointer
    private let icon: gpointer
    private let name: gpointer

    /// Clicked.
    var picked: () -> Void = {}
    /// Right-clicked, at that point in the row: the frame opens the menu.
    var menu: ((Double, Double)) -> Void = { _ in }
    /// Anything about the page changed that the row or the field shows.
    var changed: () -> Void = {}

    init(url: URL?, title: String = "") {
        self.url = url
        self.title = title.isEmpty ? (url?.host ?? "New Tab") : title

        row = p(gtk_button_new())!
        // Held by this Tab as well as by the column: a GTK box takes the only
        // reference a fresh widget has, so a row removed from the column — to
        // keep New tab last, or because the tab was closed — was freed while
        // this still pointed at it, and the next row built landed on the same
        // memory.
        g_object_ref_sink(search_object(row))
        gtk_widget_add_css_class(search_widget(row), "tab")

        let line = p(gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8))!
        mark = p(gtk_stack_new())!
        letter = p(gtk_label_new(Tab.letter(for: url)))!
        gtk_widget_add_css_class(search_widget(letter), "mark")
        icon = p(gtk_image_new())!
        gtk_image_set_pixel_size(search_image(icon), 16)
        gtk_widget_add_css_class(search_widget(icon), "mark-icon")
        gtk_stack_add_named(search_stack(mark), search_widget(letter), "letter")
        gtk_stack_add_named(search_stack(mark), search_widget(icon), "icon")
        name = p(gtk_label_new(self.title))!
        gtk_label_set_ellipsize(search_label(name), PANGO_ELLIPSIZE_END)
        gtk_label_set_xalign(search_label(name), 0)
        gtk_widget_set_hexpand(search_widget(name), 1)
        gtk_box_append(search_box(line), search_widget(mark))
        gtk_box_append(search_box(line), search_widget(name))
        gtk_button_set_child(search_button(row), search_widget(line))

        on(row, "clicked", { _, data in
            Held<Tab>.unbox(data)?.picked()
        } as Plain, Held<Tab>.box(self))

        // The right button, which the row's own menu hangs off.
        let right = gtk_gesture_click_new()
        gtk_gesture_single_set_button(search_gesture_single(p(right)), 3)
        on(p(right), "pressed", { _, _, x, y, data in
            Held<Tab>.unbox(data)?.menu((x, y))
        } as Released, Held<Tab>.box(self))
        gtk_widget_add_controller(search_widget(row), search_controller(p(right)))
    }

    deinit { g_object_unref(search_object(row)) }

    /// The page, made now if this is the first look at it.
    func wake(in world: World) -> Page {
        if let page { return page }
        let page = world.page()
        page.changed = { [weak self] in self?.settle() }
        self.page = page
        if let url { page.go(to: url) }
        return page
    }

    /// Whether the page is there to be shown, without making one.
    var isAwake: Bool { page != nil }

    /// The row, caught up with the page.
    private func settle() {
        guard let page else { return }
        if let there = page.url { url = there }
        if !page.title.isEmpty { title = page.title }
        gtk_label_set_text(search_label(name), title)
        if let there = page.icon {
            gtk_image_set_from_paintable(search_image(icon), search_paintable(there))
            gtk_stack_set_visible_child_name(search_stack(mark), "icon")
        } else {
            gtk_label_set_text(search_label(letter), Tab.letter(for: url))
            gtk_stack_set_visible_child_name(search_stack(mark), "letter")
        }
        if page.loading { gtk_widget_add_css_class(search_widget(row), "loading") }
        else { gtk_widget_remove_css_class(search_widget(row), "loading") }
        changed()
    }

    func choose(_ chosen: Bool) {
        if chosen { gtk_widget_add_css_class(search_widget(row), "chosen") }
        else { gtk_widget_remove_css_class(search_widget(row), "chosen") }
    }

    /// What a tab wears when it has no icon: the first letter of the site's
    /// own name, not of "www" and not of the scheme.
    static func letter(for url: URL?) -> String {
        guard let host = url?.host?.lowercased() else { return "•" }
        let bare = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        return bare.first.map { String($0).uppercased() } ?? "•"
    }

    /// Whether the column shows it as a square at the top rather than a row.
    var isPinned: Bool { pinID != nil }

    /// What goes in the session file for this tab. A pinned tab carries what
    /// makes it one, as the Mac's does, so pins.json and session.json agree.
    var entry: Session.Entry {
        var entry = Session.Entry(url: url?.absoluteString ?? "", title: title)
        entry.touched = Date()
        entry.pinID = pinID
        entry.pin = pin
        entry.home = home
        return entry
    }
}
