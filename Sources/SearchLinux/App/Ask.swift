import CWebKitGTK
import Foundation

// The questions a page is allowed to ask, and the answers it gets.
//
// WebKit does nothing with alert(), confirm(), prompt(), a file input or a
// password-protected site unless somebody answers for them — and "nothing"
// means confirm() is always false, so "leave without saving?" leaves, and a
// file picker that never opens. The Mac's answer to each is the system's own
// sheet on the window the page is in (Dialogs.swift); here it is the
// desktop's own dialog, for the same reason: it is what every other browser
// on this desktop shows.

enum Ask {
    /// The window a question hangs off. One window for now, as the Mac's
    /// sheet hangs off the window the page is in.
    static var over: gpointer?

    // MARK: alert, confirm, prompt

    /// WebKitScriptDialogType: 0 alert, 1 confirm, 2 prompt, 3 the one a page
    /// asks before you leave it.
    static func script(_ dialog: gpointer) -> Bool {
        let kind = webkit_script_dialog_get_dialog_type(search_script_dialog(dialog)).rawValue
        let said = borrowing(webkit_script_dialog_get_message(search_script_dialog(dialog))) ?? ""
        // Held until it is answered: the signal returns at once, and a dialog
        // freed with the question still up would answer into nothing.
        webkit_script_dialog_ref(search_script_dialog(dialog))

        switch kind {
        case 2:
            let was = borrowing(webkit_script_dialog_prompt_get_default_text(search_script_dialog(dialog))) ?? ""
            Sheet(said: said, fields: [("", was, false)], ok: "OK") { answers in
                if let answers { webkit_script_dialog_prompt_set_text(search_script_dialog(dialog), answers[0]) }
                else { webkit_script_dialog_prompt_set_text(search_script_dialog(dialog), nil) }
                close(dialog)
            }.show()
        case 1, 3:
            // Leaving a page it asked about is the second button, as it is
            // everywhere: the page stays unless you say to go.
            let buttons = kind == 3 ? ["Stay", "Leave"] : ["Cancel", "OK"]
            choose(said, buttons: buttons) { picked in
                webkit_script_dialog_confirm_set_confirmed(search_script_dialog(dialog), picked == 1 ? 1 : 0)
                close(dialog)
            }
        default:
            choose(said, buttons: ["OK"]) { _ in close(dialog) }
        }
        return true
    }

    private static func close(_ dialog: gpointer) {
        webkit_script_dialog_close(search_script_dialog(dialog))
        webkit_script_dialog_unref(search_script_dialog(dialog))
    }

    // MARK: A file input

    static func files(_ request: gpointer) -> Bool {
        let many = webkit_file_chooser_request_get_select_multiple(search_file_request(request)) != 0
        let picker = p(gtk_file_dialog_new())!
        gtk_file_dialog_set_title(search_file_dialog(picker), many ? "Choose Files" : "Choose File")

        let held = Held<Answered>.box(Answered { result in
            guard let result else {
                webkit_file_chooser_request_cancel(search_file_request(request))
                return
            }
            var paths: [String] = []
            if many {
                let list = p(gtk_file_dialog_open_multiple_finish(search_file_dialog(picker), search_async(result), nil))
                if let list {
                    for index in 0..<g_list_model_get_n_items(search_list_model(list)) {
                        // One reference each, given to us: let go once the
                        // path is read off it.
                        guard let file = g_list_model_get_item(search_list_model(list), index) else { continue }
                        if let path = taking(g_file_get_path(search_gfile(file))) { paths.append(path) }
                        g_object_unref(search_object(file))
                    }
                }
            } else if let file = p(gtk_file_dialog_open_finish(search_file_dialog(picker), search_async(result), nil)),
                      let path = taking(g_file_get_path(search_gfile(file))) {
                paths.append(path)
            }
            guard !paths.isEmpty else {
                webkit_file_chooser_request_cancel(search_file_request(request))
                return
            }
            // A null-terminated list, as C wants it.
            var list: [UnsafePointer<CChar>?] = paths.map { UnsafePointer(strdup($0)) }
            list.append(nil)
            webkit_file_chooser_request_select_files(search_file_request(request), list)
            for text in list where text != nil { free(UnsafeMutableRawPointer(mutating: text)) }
        })

        let answered: WithArgument = { _, result, data in
            Held<Answered>.unbox(data)?.run(result)
            if let data { Unmanaged<Answered>.fromOpaque(data).release() }
        }
        let callback = unsafeBitCast(answered, to: GAsyncReadyCallback.self)
        if many {
            gtk_file_dialog_open_multiple(search_file_dialog(picker), search_window(over), nil, callback, held)
        } else {
            gtk_file_dialog_open(search_file_dialog(picker), search_window(over), nil, callback, held)
        }
        return true
    }

    // MARK: A site asking who you are

    static func signIn(_ request: gpointer) -> Bool {
        let host = borrowing(webkit_authentication_request_get_host(search_auth_request(request))) ?? ""
        let realm = borrowing(webkit_authentication_request_get_realm(search_auth_request(request))) ?? ""
        let said = realm.isEmpty ? "\(host) asks who you are." : "\(host) asks who you are — \(realm)."

        Sheet(said: said,
              fields: [("Name", "", false), ("Password", "", true)],
              ok: "Sign In") { answers in
            guard let answers else {
                webkit_authentication_request_cancel(search_auth_request(request))
                return
            }
            // For this run only: a password kept past a quit is the keyring's
            // to hold, and nothing here has asked it to.
            let credential = webkit_credential_new(answers[0], answers[1], WEBKIT_CREDENTIAL_PERSISTENCE_FOR_SESSION)
            webkit_authentication_request_authenticate(search_auth_request(request), credential)
            webkit_credential_free(credential)
        }.show()
        return true
    }

    // MARK: A page asking for something of yours

    static func permission(_ request: gpointer) -> Bool {
        let kind = search_permission_kind(request)
        // The ones a page may have without asking: it cannot read the
        // clipboard with them, only write, and a pointer lock is undone by
        // the Escape key the desktop holds anyway.
        let wanted: String
        switch kind {
        case 1: wanted = "know where you are"
        case 2: wanted = "send you notifications"
        case 3: wanted = "use your microphone"
        case 4: wanted = "use your camera"
        case 5: wanted = "use your camera and microphone"
        case 6: wanted = "read the clipboard"
        case 7: wanted = "take the pointer"
        case 8: wanted = "see what it stored on another site"
        case 9: wanted = "play protected video"
        default: wanted = "do something this browser does not know about"
        }

        g_object_ref(search_object(request))
        choose("This page wants to \(wanted).", buttons: ["Don't Allow", "Allow"]) { picked in
            if picked == 1 { webkit_permission_request_allow(search_permission(request)) }
            else { webkit_permission_request_deny(search_permission(request)) }
            g_object_unref(search_object(request))
        }
        return true
    }

    // MARK: The desktop's own dialog

    /// A message and its buttons, answered by the place the button was in:
    /// 1 for the button that goes on, 0 for the one that doesn't.
    ///
    /// Drawn as the browser draws everything else rather than with the
    /// desktop's stock dialog, which lands here as an empty white box — and
    /// a question nobody can read is worse than no question.
    private static func choose(_ said: String, buttons: [String], answer: @escaping (Int) -> Void) {
        let go = buttons.count > 1 ? buttons[1] : buttons[0]
        let stop = buttons.count > 1 ? buttons[0] : nil
        Sheet(said: said, ok: go, cancel: stop) { answered in
            answer(answered == nil ? 0 : 1)
        }.show()
    }
}

/// What to do when an answer comes back, held across the wait.
final class Answered {
    private let then: (gpointer?) -> Void
    init(_ then: @escaping (gpointer?) -> Void) { self.then = then }
    func run(_ result: gpointer?) { then(result) }
}

/// A question with something to type in it, which no stock dialog has: the
/// page's prompt(), and the name and password a site asks for. Drawn as the
/// rest of this browser is — the ground, one hairline, the field.
final class Sheet {
    private let window: gpointer
    private var fields: [gpointer] = []
    /// The button that goes on, which Return is.
    private var going: gpointer?
    private var answer: (([String]?) -> Void)?
    /// Held until it is answered, since nothing else owns it.
    private static var open: Set<ObjectIdentifier> = []
    private var keep: Sheet?

    init(said: String, fields wanted: [(String, String, Bool)] = [],
         ok: String = "OK", cancel: String? = "Cancel",
         answer: @escaping ([String]?) -> Void) {
        self.answer = answer
        lone = cancel == nil
        window = p(gtk_window_new())!
        gtk_window_set_modal(search_window(window), 1)
        gtk_window_set_resizable(search_window(window), 0)
        gtk_window_set_title(search_window(window), "")
        if let over = Ask.over { gtk_window_set_transient_for(search_window(window), search_window(over)) }

        let box = p(gtk_box_new(GTK_ORIENTATION_VERTICAL, 12))!
        gtk_widget_add_css_class(search_widget(box), "sheet")
        gtk_widget_set_size_request(search_widget(box), 360, -1)

        let message = p(gtk_label_new(said))!
        gtk_label_set_wrap(search_label(message), 1)
        gtk_label_set_xalign(search_label(message), 0)
        gtk_widget_add_css_class(search_widget(message), "sheet-said")
        gtk_box_append(search_box(box), search_widget(message))

        for (name, was, secret) in wanted {
            let entry = p(gtk_entry_new())!
            gtk_widget_add_css_class(search_widget(entry), "field")
            if !name.isEmpty { gtk_entry_set_placeholder_text(search_entry(entry), name) }
            if !was.isEmpty { gtk_editable_set_text(search_editable(entry), was) }
            if secret { gtk_entry_set_visibility(search_entry(entry), 0) }
            // Return takes the sheet, from whichever line the hand is on.
            on(entry, "activate", { _, data in
                Held<Sheet>.unbox(data)?.take()
            } as Plain, Held<Sheet>.box(self))
            fields.append(entry)
            gtk_box_append(search_box(box), search_widget(entry))
        }

        let buttons = p(gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8))!
        gtk_widget_set_halign(search_widget(buttons), GTK_ALIGN_END)
        // A message with one way out has one button: alert() has nothing to
        // cancel.
        if let said = cancel {
            let stop = p(gtk_button_new_with_label(said))!
            gtk_widget_add_css_class(search_widget(stop), "sheet-button")
            on(stop, "clicked", { _, data in
                Held<Sheet>.unbox(data)?.drop()
            } as Plain, Held<Sheet>.box(self))
            gtk_box_append(search_box(buttons), search_widget(stop))
        }
        let take = p(gtk_button_new_with_label(ok))!
        gtk_widget_add_css_class(search_widget(take), "sheet-button")
        gtk_widget_add_css_class(search_widget(take), "sheet-take")
        on(take, "clicked", { _, data in
            Held<Sheet>.unbox(data)?.take()
        } as Plain, Held<Sheet>.box(self))
        gtk_box_append(search_box(buttons), search_widget(take))
        gtk_box_append(search_box(box), search_widget(buttons))

        gtk_window_set_child(search_window(window), search_widget(box))
        // Return takes the sheet wherever the hand is, as it does on every
        // sheet: without this the key lands on whatever has the focus, which
        // is Cancel, and a page's confirm() came back false on Return.
        gtk_window_set_default_widget(search_window(window), search_widget(take))
        gtk_widget_set_receives_default(search_widget(take), 1)
        going = take

        // Escape drops it, as it drops every sheet on this desktop.
        let keys = gtk_event_controller_key_new()
        on(p(keys), "key-pressed", { _, keyval, _, _, data in
            guard keyval == UInt32(GDK_KEY_Escape) else { return 0 }
            guard let sheet = Held<Sheet>.unbox(data) else { return 0 }
            if sheet.lone { sheet.take() } else { sheet.drop() }
            return 1
        } as Keyed, Held<Sheet>.box(self))
        gtk_widget_add_controller(search_widget(window), search_controller(p(keys)))

        // Closed from the desktop rather than answered: the same as Cancel.
        on(window, "close-request", { _, data in
            Held<Sheet>.unbox(data)?.drop()
            return 0
        } as Answering, Held<Sheet>.box(self))
    }

    /// Whether Escape answers as the one button rather than as Cancel: a
    /// message with nothing to cancel.
    private var lone = false

    func show() {
        keep = self
        Sheet.open.insert(ObjectIdentifier(self))
        // Set before it is up, not after: on Wayland a window is mapped a
        // moment later, and grabbing the focus before that left the sheet
        // with none at all — Return then did nothing, and a page waiting on
        // confirm() waited for ever.
        if let first = fields.first ?? going {
            gtk_window_set_focus(search_window(window), search_widget(first))
        }
        gtk_window_present(search_window(window))
    }

    fileprivate func take() {
        settle(fields.map { borrowing(gtk_editable_get_text(search_editable($0))) ?? "" })
    }

    fileprivate func drop() { settle(nil) }

    /// Answered exactly once, whatever happens to it: WebKit wants every
    /// question answered, and answering twice would take the page down.
    private func settle(_ answers: [String]?) {
        guard let answer else { return }
        self.answer = nil
        answer(answers)
        gtk_window_destroy(search_window(window))
        Sheet.open.remove(ObjectIdentifier(self))
        keep = nil
    }
}
