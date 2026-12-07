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
    /// The pins, across the top of the column.
    private let squares: gpointer
    /// The menu a right-click on a row opens, and the row it was opened on.
    private let menu: gpointer
    private var menuTab: Tab?
    /// The row under the tabs that opens another, and the quietest thing in
    /// the window.
    private let newRow: gpointer
    /// The field and its list, over the page rather than in the column: this
    /// is summoned and dismissed, and is not on screen the rest of the time.
    private let fieldBox: gpointer
    private let scrim: gpointer
    private let offers: gpointer
    /// Find on Page, a pill in the page's top corner.
    private let finding = Find()

    private var tabs: [Tab] = []
    private var chosen = -1
    /// What the field holds while it is being typed in, so a page that
    /// finishes loading doesn't overwrite it mid-word.
    private var typing = false
    private var shown: [Suggestion] = []
    /// Which pin each square stands for, and the menu's own rows.
    private var pinned: [gpointer: UUID] = [:]
    private var menuNames: [gpointer] = []
    private var menuList: gpointer?
    /// The row of kept pages above the page.
    private let kept: gpointer
    /// Which bookmark each button on the bar stands for.
    private var keptAt: [gpointer: Int] = [:]

    /// The column, which the menu hangs off.
    private let column: gpointer

    init(app: gpointer, world: World) {
        self.world = world

        window = p(gtk_application_window_new(search_application(app)))!
        gtk_window_set_default_size(search_window(window), 1280, 820)
        gtk_window_set_title(search_window(window), "Search")

        // The column: the pins, the tabs, and nothing else. The Mac has no
        // field here and no toolbar — what the column holds is what is open.
        column = p(gtk_box_new(GTK_ORIENTATION_VERTICAL, 0))!
        gtk_widget_add_css_class(search_widget(column), "column")

        // The pins: squares across the top, wrapping when there are many.
        squares = p(gtk_flow_box_new())!
        gtk_widget_add_css_class(search_widget(squares), "pins")
        gtk_flow_box_set_selection_mode(search_flow_box(squares), GTK_SELECTION_NONE)
        // Squares of a fixed size, left to right and wrapping — not shared
        // out across the column, which stretched four pins into four
        // rectangles.
        gtk_flow_box_set_homogeneous(search_flow_box(squares), 0)
        gtk_flow_box_set_column_spacing(search_flow_box(squares), 6)
        gtk_flow_box_set_row_spacing(search_flow_box(squares), 6)
        gtk_widget_set_halign(search_widget(squares), GTK_ALIGN_START)
        gtk_flow_box_set_min_children_per_line(search_flow_box(squares), 1)
        gtk_flow_box_set_max_children_per_line(search_flow_box(squares), 16)
        gtk_box_append(search_box(column), search_widget(squares))

        rows = p(gtk_box_new(GTK_ORIENTATION_VERTICAL, 0))!
        let scroller = p(gtk_scrolled_window_new())!
        gtk_scrolled_window_set_policy(search_scrolled(scroller), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC)
        gtk_scrolled_window_set_child(search_scrolled(scroller), search_widget(rows))
        gtk_widget_set_vexpand(search_widget(scroller), 1)
        gtk_box_append(search_box(column), search_widget(scroller))

        // The last row: New tab, kept under the tabs as they come and go.
        newRow = p(gtk_button_new())!
        gtk_widget_add_css_class(search_widget(newRow), "tab")
        gtk_widget_add_css_class(search_widget(newRow), "new-tab")
        let newLine = p(gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8))!
        let plus = p(gtk_label_new("+"))!
        gtk_widget_set_size_request(search_widget(plus), 16, -1)
        let newName = p(gtk_label_new("New tab"))!
        gtk_label_set_xalign(search_label(newName), 0)
        gtk_widget_set_hexpand(search_widget(newName), 1)
        gtk_box_append(search_box(newLine), search_widget(plus))
        gtk_box_append(search_box(newLine), search_widget(newName))
        gtk_button_set_child(search_button(newRow), search_widget(newLine))
        gtk_box_append(search_box(rows), search_widget(newRow))

        // The pages. One at a time, and a page that has never been chosen
        // isn't in here at all.
        stack = p(gtk_stack_new())!
        gtk_widget_set_hexpand(search_widget(stack), 1)
        gtk_widget_set_vexpand(search_widget(stack), 1)

        // The page, dimmed, under the field while the field is up.
        scrim = p(gtk_box_new(GTK_ORIENTATION_VERTICAL, 0))!
        gtk_widget_add_css_class(search_widget(scrim), "scrim")
        gtk_widget_set_visible(search_widget(scrim), 0)

        // The field, centred over the page and lifted a little above the
        // middle — dead centre reads as low (Omnibox.swift).
        field = p(gtk_entry_new())!
        gtk_widget_add_css_class(search_widget(field), "field")
        gtk_entry_set_placeholder_text(search_entry(field), "Search or enter address")
        gtk_entry_set_has_frame(search_entry(field), 0)
        gtk_widget_set_size_request(search_widget(field), CInt(Theme.fieldWidth), -1)

        offers = p(gtk_list_box_new())!
        gtk_widget_add_css_class(search_widget(offers), "suggestions")
        gtk_list_box_set_selection_mode(search_list_box(offers), GTK_SELECTION_NONE)
        gtk_widget_set_size_request(search_widget(offers), CInt(Theme.fieldWidth), -1)
        gtk_widget_set_visible(search_widget(offers), 0)

        fieldBox = p(gtk_box_new(GTK_ORIENTATION_VERTICAL, 8))!
        gtk_box_append(search_box(fieldBox), search_widget(field))
        gtk_box_append(search_box(fieldBox), search_widget(offers))
        gtk_widget_set_halign(search_widget(fieldBox), GTK_ALIGN_CENTER)
        gtk_widget_set_valign(search_widget(fieldBox), GTK_ALIGN_CENTER)
        gtk_widget_set_margin_bottom(search_widget(fieldBox), 60)
        gtk_widget_set_visible(search_widget(fieldBox), 0)

        // The pages kept, in a row above the page: the Mac's bar, 30 tall
        // with one hairline under it (BookmarksBar.swift).
        kept = p(gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 2))!
        gtk_widget_add_css_class(search_widget(kept), "bar")
        gtk_widget_set_visible(search_widget(kept), 0)

        let over = p(gtk_overlay_new())!
        gtk_overlay_set_child(search_overlay(over), search_widget(stack))
        gtk_overlay_add_overlay(search_overlay(over), search_widget(finding.bar))
        gtk_overlay_add_overlay(search_overlay(over), search_widget(Downloads.shared.panel))
        gtk_overlay_add_overlay(search_overlay(over), search_widget(scrim))
        gtk_overlay_add_overlay(search_overlay(over), search_widget(fieldBox))

        let side = p(gtk_box_new(GTK_ORIENTATION_VERTICAL, 0))!
        gtk_box_append(search_box(side), search_widget(kept))
        gtk_widget_set_vexpand(search_widget(over), 1)
        gtk_box_append(search_box(side), search_widget(over))

        paned = p(gtk_paned_new(GTK_ORIENTATION_HORIZONTAL))!
        gtk_paned_set_start_child(search_paned(paned), search_widget(column))
        gtk_paned_set_end_child(search_paned(paned), search_widget(side))
        gtk_paned_set_resize_start_child(search_paned(paned), 0)
        gtk_paned_set_shrink_start_child(search_paned(paned), 0)
        gtk_paned_set_position(search_paned(paned), CInt(Prefs.shared.columnWidth))
        // The window a page's questions hang off (Ask.swift).
        Ask.over = window
        gtk_window_set_child(search_window(window), search_widget(paned))

        menu = p(gtk_popover_new())!
        gtk_widget_add_css_class(search_widget(menu), "menu")
        gtk_popover_set_has_arrow(search_popover(menu), 0)
        gtk_popover_set_position(search_popover(menu), GTK_POS_RIGHT)
        let items = p(gtk_list_box_new())!
        gtk_popover_set_child(search_popover(menu), search_widget(items))
        gtk_widget_set_parent(search_widget(menu), search_widget(column))

        listen()
        buildMenu(into: items)
        settleKept()
        Bookmarks.shared.changed = { [weak self] in self?.settleKept() }
        settlePins()
        Pins.shared.changed = { [weak self] in self?.settlePins() }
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
        tab.menu = { [weak self, weak tab] point in
            guard let self, let tab else { return }
            openMenu(on: tab, at: point)
        }
        tab.changed = { [weak self, weak tab] in
            guard let self, let tab else { return }
            if tabs.firstIndex(where: { $0 === tab }) == chosen {
                settleField()
                settleTitle()
            }
            save()
        }
        // After the tab before it, which leaves New tab the last row without
        // taking New tab out of the column and putting it back.
        let after = tabs.last?.row
        tabs.append(tab)
        gtk_box_insert_child_after(
            search_box(rows), search_widget(tab.row), after.map { search_widget($0) }
        )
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
            page.counted = { [weak self] matches in self?.finding.heard(matches: matches) }
            page.filling = { [weak self] whole in
                guard let self else { return }
                gtk_widget_set_visible(search_widget(column), whole ? 0 : 1)
            }
            page.opens = { [weak self] url in
                // A page asking for a window of its own becomes a tab beside
                // this one, the way a link opened in the background does.
                guard let self else { return nil }
                return open(url, choosing: false).wake(in: world)
            }
            gtk_stack_add_named(search_stack(stack), search_widget(page.view), name)
        }
        gtk_stack_set_visible_child_name(search_stack(stack), name)
        finding.page = tab.page
        settleTitle()
        settlePins()
        // An empty tab is a field and nothing else: there is nowhere else to
        // type, and nothing behind it to dim.
        if tab.url == nil { showField() } else { hideField() }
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
        hideField()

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
    /// The window's name: the page's own, as the Mac titles its windows, so
    /// the desktop's switcher and its bar say which page rather than which
    /// browser.
    private func settleTitle() {
        let said = tabs.indices.contains(chosen) ? tabs[chosen].title : ""
        gtk_window_set_title(search_window(window), said.isEmpty ? "Search" : said)
    }

    private func settleField() {
        guard !typing, fieldShowing else { return }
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
        gtk_widget_set_visible(search_widget(offers), shown.isEmpty ? 0 : 1)
    }

    private func hideOffers() {
        gtk_widget_set_visible(search_widget(offers), 0)
    }

    // MARK: Pins

    /// The squares, drawn from pins.json. Cheap enough to do whole: there are
    /// a handful of pins, not a hundred.
    private func settlePins() {
        while let child = gtk_flow_box_get_child_at_index(search_flow_box(squares), 0) {
            gtk_flow_box_remove(search_flow_box(squares), search_widget(p(child)))
        }
        let pins = Pins.shared.all.filter { $0.listed != true }
        gtk_widget_set_visible(search_widget(squares), pins.isEmpty ? 0 : 1)
        for def in pins {
            let square = p(gtk_button_new_with_label(def.letter))!
            gtk_widget_add_css_class(search_widget(square), "pin")
            gtk_widget_set_tooltip_text(search_widget(square), def.said)
            if tabs.indices.contains(chosen), tabs[chosen].pinID == def.id {
                gtk_widget_add_css_class(search_widget(square), "chosen")
            }
            let id = def.id
            pinned[square] = id
            on(square, "clicked", { square, data in
                guard let window = Held<Window>.unbox(data), let square,
                      let id = window.pinned[square] else { return }
                window.openPin(id)
            } as Plain, Held<Window>.box(self))
            gtk_flow_box_append(search_flow_box(squares), search_widget(square))
        }
    }

    /// A pin clicked: this window's tab for it, or a new one at the page it
    /// was pinned at. Each window holds its own tab for each pin, as the Mac
    /// does — the pin is shared, the page you took it to is not.
    private func openPin(_ id: UUID) {
        if let index = tabs.firstIndex(where: { $0.pinID == id }) { return choose(index) }
        guard let def = Pins.shared.def(id), let home = URL(string: def.home) else { return }
        let tab = open(home, title: def.said)
        tab.pinID = id
        tab.pin = def.letter
        tab.home = def.home
        gtk_widget_set_visible(search_widget(tab.row), 0)
        settlePins()
        save()
    }

    /// Pin Tab, from a row's menu. The page it is on now is the page it is
    /// pinned at.
    private func pin(_ tab: Tab) {
        guard let url = tab.url, tab.pinID == nil else { return }
        let def = Pins.shared.pin(home: url, title: tab.title)
        tab.pinID = def.id
        tab.pin = def.letter
        tab.home = def.home
        gtk_widget_set_visible(search_widget(tab.row), 0)
        settlePins()
        save()
    }

    private func unpin(_ tab: Tab) {
        guard let id = tab.pinID else { return }
        Pins.shared.unpin(id)
        tab.pinID = nil
        tab.pin = nil
        tab.home = nil
        gtk_widget_set_visible(search_widget(tab.row), 1)
        settlePins()
        save()
    }

    // MARK: The pages kept

    /// The bar, drawn from bookmarks.json. A handful of items; drawn whole.
    private func settleKept() {
        while let child = gtk_widget_get_first_child(search_widget(kept)) {
            gtk_box_remove(search_box(kept), child)
        }
        keptAt.removeAll()
        let pages = Bookmarks.shared.bar
        gtk_widget_set_visible(search_widget(kept), Prefs.shared.bookmarksBar && !pages.isEmpty ? 1 : 0)
        for (place, node) in pages.enumerated() {
            let item = p(gtk_button_new())!
            gtk_widget_add_css_class(search_widget(item), "bar-item")
            let line = p(gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6))!

            // Its own icon where WebKit has been to the site, the first
            // letter until then — the mark a row wears, one size smaller.
            let mark = p(gtk_stack_new())!
            let letter = p(gtk_label_new(String((node.host ?? "•").prefix(1)).uppercased()))!
            gtk_widget_add_css_class(search_widget(letter), "bar-mark")
            let icon = p(gtk_image_new())!
            gtk_image_set_pixel_size(search_image(icon), 13)
            gtk_stack_add_named(search_stack(mark), search_widget(letter), "letter")
            gtk_stack_add_named(search_stack(mark), search_widget(icon), "icon")
            gtk_box_append(search_box(line), search_widget(mark))
            if let address = node.address {
                Favicons.icon(for: address) { texture in
                    guard let texture else { return }
                    gtk_image_set_from_paintable(search_image(icon), search_paintable(texture))
                    gtk_stack_set_visible_child_name(search_stack(mark), "icon")
                }
            }

            let name = p(gtk_label_new(node.label))!
            gtk_label_set_ellipsize(search_label(name), PANGO_ELLIPSIZE_END)
            gtk_label_set_max_width_chars(search_label(name), 22)
            gtk_box_append(search_box(line), search_widget(name))
            gtk_button_set_child(search_button(item), search_widget(line))
            gtk_widget_set_tooltip_text(search_widget(item), node.url ?? node.title)

            keptAt[item] = place
            on(item, "clicked", { item, data in
                guard let window = Held<Window>.unbox(data), let item,
                      let place = window.keptAt[item],
                      let url = Bookmarks.shared.bar[place].address else { return }
                window.go(to: url)
            } as Plain, Held<Window>.box(self))

            // The middle button opens it beside this page, as it does on a
            // link and on the Mac's bar.
            let middle = gtk_gesture_click_new()
            gtk_gesture_single_set_button(search_gesture_single(p(middle)), 2)
            on(p(middle), "pressed", { gesture, _, _, _, data in
                guard let window = Held<Window>.unbox(data), let gesture,
                      let item = p(gtk_event_controller_get_widget(search_controller(gesture))),
                      let place = window.keptAt[item],
                      let url = Bookmarks.shared.bar[place].address else { return }
                window.open(url, title: Bookmarks.shared.bar[place].label, choosing: false)
            } as Released, Held<Window>.box(self))
            gtk_widget_add_controller(search_widget(item), search_controller(p(middle)))

            gtk_box_append(search_box(kept), search_widget(item))
        }
    }

    /// Keep this page, or put it back: the one key does both, as ⌘D does.
    func keepPage() {
        guard tabs.indices.contains(chosen), let url = tabs[chosen].url else { return }
        Bookmarks.shared.keep(url, title: tabs[chosen].title)
        // Kept on a bar nobody has asked for would be kept out of sight: the
        // first one shows it, as every browser does.
        if !Prefs.shared.bookmarksBar && Bookmarks.shared.has(url) {
            Prefs.shared.bookmarksBar = true
        }
        settleKept()
    }

    /// The bar, shown or hidden.
    func toggleKept() {
        Prefs.shared.bookmarksBar.toggle()
        settleKept()
    }

    // MARK: The menu on a row

    /// Built once: a popover of plain rows, pointed at whichever tab was
    /// right-clicked. What each one says is settled as it opens, because Pin
    /// Tab and Unpin are the same line.
    private func buildMenu(into items: gpointer) {
        // A list, not a column of buttons: a list walks with the arrows and
        // takes a line with Return on its own, which is what a menu has to do
        // for a hand that isn't on the mouse.
        gtk_list_box_set_selection_mode(search_list_box(items), GTK_SELECTION_SINGLE)
        gtk_widget_add_css_class(search_widget(items), "menu-list")
        for name in ["Pin Tab", "Duplicate", "Copy Address", "Close Tab"] {
            let said = p(gtk_label_new(name))!
            gtk_label_set_xalign(search_label(said), 0)
            gtk_widget_add_css_class(search_widget(said), "menu-item")
            menuNames.append(said)
            gtk_list_box_append(search_list_box(items), search_widget(said))
        }
        on(items, "row-activated", { _, row, data in
            guard let window = Held<Window>.unbox(data), let row,
                  let tab = window.menuTab else { return }
            let which = Int(gtk_list_box_row_get_index(search_list_box_row(row)))
            gtk_popover_popdown(search_popover(window.menu))
            switch which {
            case 0: tab.isPinned ? window.unpin(tab) : window.pin(tab)
            case 1: window.open(tab.url, title: tab.title)
            case 2: window.copy(tab.url)
            default:
                if let at = window.tabs.firstIndex(where: { $0 === tab }) { window.close(at) }
            }
        } as WithArgument, Held<Window>.box(self))
        menuList = items
    }

    /// Right-clicked: the menu, where the pointer is, about that tab.
    private func openMenu(on tab: Tab, at point: (Double, Double)) {
        menuTab = tab
        gtk_label_set_text(search_label(menuNames[0]), tab.isPinned ? "Unpin" : "Pin Tab")
        var box = GdkRectangle(x: CInt(point.0), y: CInt(point.1), width: 1, height: 1)
        // The row's place in the column, which is what the popover points at.
        var found = graphene_point_t(x: Float(point.0), y: Float(point.1))
        var landed = graphene_point_t(x: 0, y: 0)
        if gtk_widget_compute_point(search_widget(tab.row), search_widget(column), &found, &landed) != 0 {
            box.x = CInt(landed.x)
            box.y = CInt(landed.y)
        }
        gtk_popover_set_pointing_to(search_popover(menu), &box)
        gtk_popover_popup(search_popover(menu))
        // The list takes the keys, so the menu walks with the arrows and is
        // taken with Return: a popover hands the focus to nothing by itself.
        if let menuList {
            gtk_list_box_select_row(search_list_box(menuList),
                                    gtk_list_box_get_row_at_index(search_list_box(menuList), 0))
            gtk_widget_grab_focus(search_widget(menuList))
        }
    }

    /// The menu on the tab in front, from the keyboard — the Menu key, or
    /// Shift-F10, which is how a list offers its menu to a hand that isn't
    /// on the mouse.
    func openMenuOnChosen() {
        guard tabs.indices.contains(chosen) else { return }
        openMenu(on: tabs[chosen], at: (12, 14))
    }

    /// An address on the clipboard, for Copy Address.
    private func copy(_ url: URL?) {
        guard let url else { return }
        gdk_clipboard_set_text(
            gdk_display_get_clipboard(gdk_display_get_default()), url.absoluteString
        )
    }

    // MARK: Summoning the field

    /// The field, over the page, with what is there already selected — ⌘L on
    /// the Mac. It is the only way to type an address: there is no field
    /// standing in the column waiting to be typed in.
    func showField() {
        gtk_widget_set_visible(search_widget(scrim), 1)
        gtk_widget_set_visible(search_widget(fieldBox), 1)
        typing = true
        gtk_editable_set_text(search_editable(field), page?.url.map(Address.editable) ?? "")
        gtk_widget_grab_focus(search_widget(field))
        gtk_editable_select_region(search_editable(field), 0, -1)
    }

    /// Dismissed, and the page has the keys again.
    func hideField() {
        guard gtk_widget_get_visible(search_widget(fieldBox)) != 0 else { return }
        typing = false
        hideOffers()
        gtk_widget_set_visible(search_widget(fieldBox), 0)
        gtk_widget_set_visible(search_widget(scrim), 0)
        if let page { gtk_widget_grab_focus(search_widget(page.view)) }
    }

    var fieldShowing: Bool { gtk_widget_get_visible(search_widget(fieldBox)) != 0 }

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

        // New tab, the last row of the column.
        on(newRow, "clicked", { _, data in
            Held<Window>.unbox(data)?.newTab()
        } as Plain, box)

        // The dimmed page: a click on it puts the field away, as clicking
        // past Spotlight does.
        let tap = gtk_gesture_click_new()
        on(p(tap), "released", { _, _, _, _, data in
            Held<Window>.unbox(data)?.hideField()
        } as Released, box)
        gtk_widget_add_controller(search_widget(scrim), search_controller(p(tap)))

        // Escape puts it away without going anywhere.
        let leaving = gtk_event_controller_key_new()
        on(p(leaving), "key-pressed", { _, keyval, _, _, data in
            guard keyval == UInt32(GDK_KEY_Escape), let window = Held<Window>.unbox(data) else { return 0 }
            window.hideField()
            return 1
        } as Keyed, box)
        gtk_widget_add_controller(search_widget(field), search_controller(p(leaving)))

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
        if fieldShowing { hideField() } else { showField() }
    }

    func newTab() {
        open(nil)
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
    func stop() {
        if finding.isShowing { finding.hide() } else { page?.stop() }
    }

    func read() { page?.run(Reader.script) }

    /// Ctrl-F, and Ctrl-G for the next one without going back to the pill.
    func find() {
        finding.page = page
        finding.show()
    }

    func findAgain(_ forward: Bool) {
        if finding.isShowing { finding.next(forward) } else { find() }
    }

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
            let tab = open(url, title: entry.title, choosing: false)
            tab.pinID = entry.pinID
            tab.pin = entry.pin
            tab.home = entry.home
            // A pin that is no longer in pins.json is a plain tab again.
            if let id = tab.pinID, !Pins.shared.holds(id) { tab.pinID = nil }
            if tab.isPinned { gtk_widget_set_visible(search_widget(tab.row), 0) }
        }
        settlePins()
        // An empty tab brings the field up by itself (choose), so nothing
        // else asks for it here: asking twice put it away again.
        if tabs.isEmpty { open(nil); return }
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
