import CWebKitGTK
import Foundation

// Files coming down.
//
// They go where the desktop puts downloads — XDG's download folder, ~/Downloads
// when it has none — under the name the site suggested, with a number added
// rather than anything overwritten. No question is asked first: the Mac asks
// only when Settings says to, and a browser that stops to ask where to put
// every file is a browser nobody finishes a download in.
//
// What shows is a small panel in the page's bottom corner, the same ground and
// hairline as everything else that floats here: one line a file, what it is
// called and how far along. Click a finished one and the desktop opens it.

final class Downloads {
    static let shared = Downloads()

    final class Item {
        let download: gpointer
        var name: String
        var destination: URL?
        var progress: Double = 0
        var done = false
        var failed = false
        /// The row in the panel.
        let row: gpointer
        let title: gpointer
        let note: gpointer

        init(download: gpointer, name: String) {
            self.download = download
            self.name = name
            row = p(gtk_button_new())!
            gtk_widget_add_css_class(search_widget(row), "download")
            let line = p(gtk_box_new(GTK_ORIENTATION_VERTICAL, 1))!
            title = p(gtk_label_new(name))!
            gtk_label_set_xalign(search_label(title), 0)
            gtk_label_set_ellipsize(search_label(title), PANGO_ELLIPSIZE_MIDDLE)
            note = p(gtk_label_new("Starting…"))!
            gtk_widget_add_css_class(search_widget(note), "address")
            gtk_label_set_xalign(search_label(note), 0)
            gtk_box_append(search_box(line), search_widget(title))
            gtk_box_append(search_box(line), search_widget(note))
            gtk_button_set_child(search_button(row), search_widget(line))
            g_object_ref_sink(search_object(row))
        }

        deinit { g_object_unref(search_object(row)) }

        func settle() {
            gtk_label_set_text(search_label(title), name)
            let said: String
            if failed { said = "Stopped" }
            else if done { said = destination.map { $0.deletingLastPathComponent().lastPathComponent } ?? "Done" }
            else { said = "\(Int(progress * 100))%" }
            gtk_label_set_text(search_label(note), said)
        }
    }

    /// The panel, hung over the page by the frame.
    private(set) var panel: gpointer
    private var list: gpointer
    private var items: [Item] = []

    private init() {
        list = p(gtk_box_new(GTK_ORIENTATION_VERTICAL, 2))!
        let head = p(gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8))!
        let name = p(gtk_label_new("Downloads"))!
        gtk_widget_add_css_class(search_widget(name), "downloads-title")
        gtk_label_set_xalign(search_label(name), 0)
        gtk_widget_set_hexpand(search_widget(name), 1)
        let shut = p(gtk_button_new_with_label("✕"))!
        gtk_widget_add_css_class(search_widget(shut), "find-door")
        gtk_box_append(search_box(head), search_widget(name))
        gtk_box_append(search_box(head), search_widget(shut))

        panel = p(gtk_box_new(GTK_ORIENTATION_VERTICAL, 6))!
        gtk_widget_add_css_class(search_widget(panel), "downloads")
        gtk_widget_set_halign(search_widget(panel), GTK_ALIGN_END)
        gtk_widget_set_valign(search_widget(panel), GTK_ALIGN_END)
        gtk_widget_set_margin_bottom(search_widget(panel), 16)
        gtk_widget_set_margin_end(search_widget(panel), 16)
        gtk_widget_set_size_request(search_widget(panel), 280, -1)
        gtk_widget_set_visible(search_widget(panel), 0)
        gtk_box_append(search_box(panel), search_widget(head))
        gtk_box_append(search_box(panel), search_widget(list))

        on(shut, "clicked", { _, _ in
            Downloads.shared.hide()
        } as Plain, nil)
    }

    func show() { gtk_widget_set_visible(search_widget(panel), 1) }
    func hide() { gtk_widget_set_visible(search_widget(panel), 0) }

    /// Where the desktop keeps downloads.
    static var folder: URL {
        if let said = borrowing(g_get_user_special_dir(G_USER_DIRECTORY_DOWNLOAD)) {
            return URL(fileURLWithPath: said, isDirectory: true)
        }
        return URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Downloads", isDirectory: true)
    }

    /// A name nothing else has: "report.pdf", then "report 2.pdf".
    static func free(_ suggested: String, in folder: URL) -> URL {
        let safe = suggested.isEmpty ? "download" : suggested.replacingOccurrences(of: "/", with: "-")
        var tried = folder.appendingPathComponent(safe)
        guard FileManager.default.fileExists(atPath: tried.path) else { return tried }
        let stem = (safe as NSString).deletingPathExtension
        let tail = (safe as NSString).pathExtension
        var number = 2
        repeat {
            let name = tail.isEmpty ? "\(stem) \(number)" : "\(stem) \(number).\(tail)"
            tried = folder.appendingPathComponent(name)
            number += 1
        } while FileManager.default.fileExists(atPath: tried.path) && number < 1000
        return tried
    }

    /// The engine says a file is coming. Everything from here is this
    /// browser's: where it goes, what the panel says, and what a click does.
    func started(_ download: gpointer) {
        let suggested = borrowing(webkit_uri_response_get_suggested_filename(
            webkit_download_get_response(search_download(download))
        )) ?? "download"

        let item = Item(download: download, name: suggested)
        items.append(item)
        gtk_box_append(search_box(list), search_widget(item.row))
        show()

        // A click on a finished one hands it to the desktop.
        on(item.row, "clicked", { row, _ in
            guard let item = Downloads.shared.items.first(where: { $0.row == row }),
                  item.done, let file = item.destination else { return }
            Hands.open(file)
        } as Plain, nil)

        on(download, "decide-destination", { download, suggested, _ in
            let name = borrowing(suggested) ?? "download"
            let folder = Downloads.folder
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = Downloads.free(name, in: folder)
            if let item = Downloads.shared.items.first(where: { $0.download == download }) {
                item.destination = file
                item.name = file.lastPathComponent
                item.settle()
            }
            webkit_download_set_destination(search_download(download), file.path)
            return 1
        } as Deciding2, nil)

        on(download, "notify::estimated-progress", { download, _, _ in
            guard let item = Downloads.shared.items.first(where: { $0.download == download }) else { return }
            item.progress = webkit_download_get_estimated_progress(search_download(download))
            item.settle()
        } as WithArgument, nil)

        on(download, "finished", { download, _ in
            guard let item = Downloads.shared.items.first(where: { $0.download == download }) else { return }
            item.done = true
            item.progress = 1
            item.settle()
        } as Plain, nil)

        on(download, "failed", { download, _, _ in
            guard let item = Downloads.shared.items.first(where: { $0.download == download }) else { return }
            item.failed = true
            item.settle()
        } as WithArgument, nil)
    }
}
