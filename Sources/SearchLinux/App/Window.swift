import CWebKitGTK
import Foundation

// The frame: a column of tabs, and the page.
//
// There is no toolbar, no start page and no sidebar of suggestions. The column
// holds one field and the tabs; everything else the browser can do is a
// keystroke, and what it does is listed in Keys.swift.

final class Window {
    private let world: World
    private let window: gpointer
    private let paned: gpointer
    private let stack: gpointer
    private let field: gpointer
    private let rows: gpointer
    private let suggestions: gpointer
    private let offers: gpointer

    private var tabs: [Tab] = []
    private var chosen = -1
    /// What the field holds while it is being typed in, so a page that
    /// finishes loading doesn't overwrite it mid-word.
    private var typing = false
    private var shown: [Suggestion] = []

    init(app: gpointer, world: World) {
        self.world = world

        window = p(gtk_application_window_new(search_application(app)))!
        gtk_window_set_default_size(search_window(window), 1280, 820)
        gtk_window_set_title(search_window(window), "Search")

        // The column: the field at the top, the tabs under it.
        let column = p(gtk_box_new(GTK_ORIENTATION_VERTICAL, 0))!
        gtk_widget_add_css_class(search_widget(column), "column")

        field = p(gtk_entry_new())!
        gtk_widget_add_css_class(search_widget(field), "field")
        gtk_entry_set_placeholder_text(search_entry(field), "Search or enter address")
        gtk_entry_set_has_frame(search_entry(field), 0)
        gtk_box_append(search_box(column), search_widget(field))

        rows = p(gtk_box_new(GTK_ORIENTATION_VERTICAL, 0))!
        let scroller = p(gtk_scrolled_window_new())!
        gtk_scrolled_window_set_policy(search_scrolled(scroller), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC)
        gtk_scrolled_window_set_child(search_scrolled(scroller), search_widget(rows))
        gtk_widget_set_vexpand(search_widget(scroller), 1)
        gtk_box_append(search_box(column), search_widget(scroller))

        // The pages. One at a time, and a page that has never been chosen
        // isn't in here at all.
        stack = p(gtk_stack_new())!
        gtk_widget_set_hexpand(search_widget(stack), 1)
        gtk_widget_set_vexpand(search_widget(stack), 1)

        paned = p(gtk_paned_new(GTK_ORIENTATION_HORIZONTAL))!
        gtk_paned_set_start_child(search_paned(paned), search_widget(column))
        gtk_paned_set_end_child(search_paned(paned), search_widget(stack))
        gtk_paned_set_resize_start_child(search_paned(paned), 0)
        gtk_paned_set_shrink_start_child(search_paned(paned), 0)
        gtk_paned_set_position(search_paned(paned), CInt(Prefs.shared.columnWidth))
        gtk_window_set_child(search_window(window), search_widget(paned))

        // What the field offers while you type, under the field itself.
        offers = p(gtk_list_box_new())!
        gtk_widget_add_css_class(search_widget(offers), "suggestions")
        suggestions = p(gtk_popover_new())!
        gtk_popover_set_child(search_popover(suggestions), search_widget(offers))
        gtk_popover_set_autohide(search_popover(suggestions), 0)
        gtk_popover_set_has_arrow(search_popover(suggestions), 0)
        gtk_widget_set_parent(search_widget(suggestions), search_widget(field))

        listen()
        restore()
        gtk_window_present(search_window(window))
    }

    // MARK: Tabs

    @discardableResult
    func open(_ url: URL?, title: String = "", choosing: Bool = true) -> Tab {
        let tab = Tab(url: url, title: title)
        tab.picked = { [weak self, weak tab] in
            guard let self, let tab, let index = tabs.firstIndex(where: { $0 === tab }) else { return }
            choose(index)
        }
        tab.changed = { [weak self, weak tab] in
            guard let self, let tab else { return }
            if tabs.firstIndex(where: { $0 === tab }) == chosen { settleField() }
            save()
        }
        tabs.append(tab)
        gtk_box_append(search_box(rows), search_widget(tab.row))
        if choosing { choose(tabs.count - 1) }
        save()
        return tab
    }

    /// Chosen: its page made if this is the first look at it, and shown.
    func choose(_ index: Int) {
        guard tabs.indices.contains(index) else { return }
        if tabs.indices.contains(chosen) { tabs[chosen].choose(false) }
        chosen = index
        let tab = tabs[index]
        tab.choose(true)

        let name = tab.id.uuidString
        if gtk_stack_get_child_by_name(search_stack(stack), name) == nil {
            let page = tab.wake(in: world)
            page.opens = { [weak self] url in
                // A page asking for a window of its own becomes a tab beside
                // this one, the way a link opened in the background does.
                guard let self else { return nil }
                return open(url, choosing: false).wake(in: world)
            }
            gtk_stack_add_named(search_stack(stack), search_widget(page.view), name)
        }
        gtk_stack_set_visible_child_name(search_stack(stack), name)
        settleField()
        hideOffers()
    }

    func close(_ index: Int) {
        guard tabs.indices.contains(index) else { return }
        let tab = tabs[index]
        if let child = gtk_stack_get_child_by_name(search_stack(stack), tab.id.uuidString) {
            gtk_stack_remove(search_stack(stack), child)
        }
        gtk_box_remove(search_box(rows), search_widget(tab.row))
        tabs.remove(at: index)
        if tabs.isEmpty {
            // The last tab closed leaves an empty one rather than an empty
            // window: there is nowhere else to type.
            open(nil)
            return
        }
        chosen = -1
        choose(min(index, tabs.count - 1))
        save()
    }

    var page: Page? {
        tabs.indices.contains(chosen) ? tabs[chosen].page : nil
    }

    private var host: String? { page?.url?.host }

    // MARK: The one field

    /// Return in the field. An address goes there; anything else is a search.
    private func commit() {
        guard let typed = borrowing(gtk_editable_get_text(search_editable(field))), !typed.isEmpty else { return }
        typing = false
        hideOffers()

        // Picked from the rows below, if one is picked; otherwise what was
        // typed, read as an address and then as words.
        if let picked = shown.first, picked.key == typed.lowercased(), picked.kind != .search {
            go(to: picked.url)
            return
        }
        if let url = Address.url(from: typed) {
            go(to: url)
            return
        }
        if let elsewhere = Address.otherApp(from: typed) {
            Hands.open(elsewhere)
            return
        }
        let engine = Prefs.shared.engine
        guard let url = Engine.url(for: typed, template: engine.template(custom: Prefs.shared.customEngine)) else { return }
        go(to: url)
    }

    func go(to url: URL) {
        if tabs.isEmpty { open(url); return }
        guard tabs.indices.contains(chosen) else { return }
        let tab = tabs[chosen]
        tab.url = url
        tab.wake(in: world).go(to: url)
        save()
    }

    /// The field, caught up with the page it belongs to — unless it is being
    /// typed in, in which case it is left alone.
    private func settleField() {
        guard !typing else { return }
        let text = page?.url.map(Address.editable) ?? ""
        gtk_editable_set_text(search_editable(field), text)
    }

    private func offer(_ typed: String) {
        shown = History.shared.suggestions(for: typed)
        if !typed.isEmpty, Address.url(from: typed) == nil {
            let engine = Prefs.shared.engine
            if let url = Engine.url(for: typed, template: engine.template(custom: Prefs.shared.customEngine)) {
                shown.append(Suggestion(key: typed, title: "Search \(engine.name(custom: Prefs.shared.customEngine))", url: url, kind: .search))
            }
        }

        // The rows, redrawn. A handful at a time, so this costs nothing.
        gtk_list_box_remove_all(search_list_box(offers))
        for suggestion in shown {
            let line = p(gtk_box_new(GTK_ORIENTATION_VERTICAL, 0))!
            gtk_widget_add_css_class(search_widget(line), "suggestion")
            let title = p(gtk_label_new(suggestion.title.isEmpty ? suggestion.key : suggestion.title))!
            gtk_label_set_xalign(search_label(title), 0)
            gtk_label_set_ellipsize(search_label(title), PANGO_ELLIPSIZE_END)
            gtk_box_append(search_box(line), search_widget(title))
            if suggestion.kind != .search {
                let address = p(gtk_label_new(suggestion.key))!
                gtk_widget_add_css_class(search_widget(address), "address")
                gtk_label_set_xalign(search_label(address), 0)
                gtk_label_set_ellipsize(search_label(address), PANGO_ELLIPSIZE_END)
                gtk_box_append(search_box(line), search_widget(address))
            }
            gtk_list_box_append(search_list_box(offers), search_widget(line))
        }
        if shown.isEmpty { hideOffers() } else { gtk_popover_popup(search_popover(suggestions)) }
    }

    private func hideOffers() {
        gtk_popover_popdown(search_popover(suggestions))
    }

    // MARK: What the frame listens to

    private func listen() {
        let box = Held<Window>.box(self)

        on(field, "activate", { _, data in
            Held<Window>.unbox(data)?.commit()
        } as Plain, box)

        on(field, "changed", { entry, data in
            guard let window = Held<Window>.unbox(data) else { return }
            guard window.typing else { return }
            window.offer(borrowing(gtk_editable_get_text(search_editable(entry))) ?? "")
        } as Plain, box)

        // Typing starts when the field takes the keyboard and ends when it
        // gives it back, so a page that loads meanwhile doesn't take over
        // what is half-typed.
        let focus = gtk_event_controller_focus_new()
        on(p(focus), "enter", { _, data in
            guard let window = Held<Window>.unbox(data) else { return }
            window.typing = true
            gtk_editable_select_region(search_editable(window.field), 0, -1)
        } as Plain, box)
        on(p(focus), "leave", { _, data in
            guard let window = Held<Window>.unbox(data) else { return }
            window.typing = false
            window.hideOffers()
            window.settleField()
        } as Plain, box)
        gtk_widget_add_controller(search_widget(field), search_controller(p(focus)))

        let keys = gtk_event_controller_key_new()
        on(p(keys), "key-pressed", { _, keyval, _, state, data in
            guard let window = Held<Window>.unbox(data) else { return 0 }
            return window.pressed(keyval, state) ? 1 : 0
        } as Keyed, box)
        gtk_event_controller_set_propagation_phase(search_controller(p(keys)), GTK_PHASE_CAPTURE)
        gtk_widget_add_controller(search_widget(window), search_controller(p(keys)))

        // The column's width, as the person last left it.
        on(paned, "notify::position", { paned, _, _ in
            Prefs.shared.columnWidth = Double(gtk_paned_get_position(search_paned(paned)))
        } as WithArgument, nil)

        on(window, "close-request", { _, data in
            Held<Window>.unbox(data)?.leaving()
        } as Plain, box)
    }

    private func pressed(_ keyval: UInt32, _ state: UInt32) -> Bool {
        Keys.act(keyval, state, in: self)
    }

    // MARK: Keys act on these

    func focusField() {
        gtk_widget_grab_focus(search_widget(field))
    }

    func newTab() {
        open(nil)
        focusField()
    }

    func closeTab() { close(chosen) }

    func nextTab(_ step: Int) {
        guard !tabs.isEmpty else { return }
        let next = (chosen + step + tabs.count) % tabs.count
        choose(next)
    }

    func chooseNumber(_ number: Int) {
        // ⌘1–⌘9 on the Mac, Ctrl-1–Ctrl-9 here: the last one is the last tab,
        // however many there are, as every browser does it.
        choose(number == 9 ? tabs.count - 1 : number - 1)
    }

    func reload(ignoringCache: Bool = false) { page?.reload(ignoringCache: ignoringCache) }
    func back() { page?.back() }
    func forward() { page?.forward() }
    func stop() { page?.stop() }

    func read() { page?.run(Reader.script) }

    func hideSomething() { page?.run(Curtain.pointing) }

    func zoom(_ step: Double) {
        guard let page else { return }
        page.zoom = step == 0 ? 1 : min(3, max(0.3, page.zoom + step))
    }

    func toggleShield() {
        guard let host else { return }
        Shield.shared.pause(host, !Shield.shared.isPaused(on: host))
        // The filter is handed to a page as it is made, so the page it was
        // turned off for is loaded again from here.
        reload()
    }

    // MARK: The session

    private func restore() {
        let shape = Session.read()
        for entry in shape.tabs {
            let url = URL(string: entry.url)
            open(url, title: entry.title, choosing: false)
        }
        if tabs.isEmpty { open(nil); focusField(); return }
        choose(shape.tabs.indices.contains(shape.active) ? shape.active : 0)
    }

    private func save() {
        Session.write(Session.Shape(tabs: tabs.map(\.entry), active: max(0, chosen)))
    }

    /// The window going: everything written where it is written now, not on a
    /// queue that may never get its turn.
    private func leaving() {
        Session.write(now: true, Session.Shape(tabs: tabs.map(\.entry), active: max(0, chosen)))
        Prefs.shared.settle()
        History.shared.drain()
    }
}
