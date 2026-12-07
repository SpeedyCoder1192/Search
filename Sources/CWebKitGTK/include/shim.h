// The Linux side of the browser talks to GTK and WebKit through this one
// header, the way the Mac side talks to AppKit and WebKit through an import.
// Nothing is wrapped or renamed here: Swift sees the C as it is, so a call
// in Column.swift reads the same as the GTK documentation for it.
#ifndef SEARCH_SHIM_H
#define SEARCH_SHIM_H

#include <gtk/gtk.h>
#include <webkit/webkit.h>

// g_signal_connect is a macro, and a macro is not a symbol Swift can call.
// This is the function it expands to, under a name Swift can see.
static inline gulong search_signal_connect(gpointer instance,
                                           const char *detailed_signal,
                                           GCallback handler,
                                           gpointer data) {
    return g_signal_connect_data(instance, detailed_signal, handler, data, NULL, (GConnectFlags)0);
}

// Same reason: the cast macros used to walk GTK's type hierarchy.
static inline GtkWidget *search_widget(gpointer p) { return GTK_WIDGET(p); }
static inline GObject *search_object(gpointer p) { return G_OBJECT(p); }
static inline GtkWindow *search_window(gpointer p) { return GTK_WINDOW(p); }
static inline GtkBox *search_box(gpointer p) { return GTK_BOX(p); }
static inline GtkEntry *search_entry(gpointer p) { return GTK_ENTRY(p); }
static inline GtkEditable *search_editable(gpointer p) { return GTK_EDITABLE(p); }
static inline GtkLabel *search_label(gpointer p) { return GTK_LABEL(p); }
static inline GtkButton *search_button(gpointer p) { return GTK_BUTTON(p); }
static inline GtkApplication *search_application(gpointer p) { return GTK_APPLICATION(p); }
static inline GApplication *search_gapplication(gpointer p) { return G_APPLICATION(p); }
static inline GtkPaned *search_paned(gpointer p) { return GTK_PANED(p); }
static inline GtkScrolledWindow *search_scrolled(gpointer p) { return GTK_SCROLLED_WINDOW(p); }
static inline GtkStack *search_stack(gpointer p) { return GTK_STACK(p); }
static inline GtkRevealer *search_revealer(gpointer p) { return GTK_REVEALER(p); }
static inline WebKitWebView *search_web_view(gpointer p) { return WEBKIT_WEB_VIEW(p); }
static inline WebKitUserContentManager *search_content_manager(gpointer p) { return WEBKIT_USER_CONTENT_MANAGER(p); }
static inline WebKitUserContentFilterStore *search_filter_store(gpointer p) { return WEBKIT_USER_CONTENT_FILTER_STORE(p); }
static inline WebKitUserContentFilter *search_filter(gpointer p) { return (WebKitUserContentFilter *)p; }
static inline WebKitSettings *search_settings(gpointer p) { return WEBKIT_SETTINGS(p); }
static inline WebKitNetworkSession *search_session(gpointer p) { return WEBKIT_NETWORK_SESSION(p); }
static inline WebKitWebsiteDataManager *search_data_manager(gpointer p) { return WEBKIT_WEBSITE_DATA_MANAGER(p); }
static inline GtkEventController *search_controller(gpointer p) { return GTK_EVENT_CONTROLLER(p); }
static inline GtkCssProvider *search_css(gpointer p) { return GTK_CSS_PROVIDER(p); }
static inline GtkStyleProvider *search_style_provider(gpointer p) { return GTK_STYLE_PROVIDER(p); }
static inline GtkImage *search_image(gpointer p) { return GTK_IMAGE(p); }
static inline GtkListBox *search_list_box(gpointer p) { return GTK_LIST_BOX(p); }
static inline GtkOverlay *search_overlay(gpointer p) { return GTK_OVERLAY(p); }
static inline GtkPopover *search_popover(gpointer p) { return GTK_POPOVER(p); }
static inline GtkToggleButton *search_toggle(gpointer p) { return GTK_TOGGLE_BUTTON(p); }
static inline GtkFlowBox *search_flow_box(gpointer p) { return GTK_FLOW_BOX(p); }
static inline GtkGestureSingle *search_gesture_single(gpointer p) { return GTK_GESTURE_SINGLE(p); }
static inline GtkListBoxRow *search_list_box_row(gpointer p) { return GTK_LIST_BOX_ROW(p); }
static inline GdkPaintable *search_paintable(gpointer p) { return GDK_PAINTABLE(p); }
static inline WebKitFaviconDatabase *search_favicon_database(gpointer p) { return WEBKIT_FAVICON_DATABASE(p); }
static inline WebKitFindController *search_finder(gpointer p) { return WEBKIT_FIND_CONTROLLER(p); }
static inline WebKitDownload *search_download(gpointer p) { return WEBKIT_DOWNLOAD(p); }

// What a navigation decision is about, in one piece: which mouse button asked
// for it, what was held down, and where it wants to go. Reaching through
// three casts and two getters for each of those is C the Swift side has no
// reason to carry.
typedef struct {
    unsigned int button;
    unsigned int modifiers;
    const char *uri;
} SearchNavigation;

static inline SearchNavigation search_navigation(gpointer decision) {
    SearchNavigation about = { 0, 0, NULL };
    if (!WEBKIT_IS_NAVIGATION_POLICY_DECISION(decision)) return about;
    WebKitNavigationAction *action =
        webkit_navigation_policy_decision_get_navigation_action(WEBKIT_NAVIGATION_POLICY_DECISION(decision));
    if (!action) return about;
    about.button = webkit_navigation_action_get_mouse_button(action);
    about.modifiers = webkit_navigation_action_get_modifiers(action);
    WebKitURIRequest *request = webkit_navigation_action_get_request(action);
    if (request) about.uri = webkit_uri_request_get_uri(request);
    return about;
}

static inline void search_decision_ignore(gpointer decision) {
    webkit_policy_decision_ignore(WEBKIT_POLICY_DECISION(decision));
}

// A page. g_object_new is variadic too, and these three properties can only
// be given at construction: a view's network session, its content manager (so
// the blocker is in front of the first load, not the second) and its settings
// are not things WebKit lets you change afterwards.
static inline GtkWidget *search_web_view_new(gpointer session, gpointer content, gpointer settings) {
    return GTK_WIDGET(g_object_new(WEBKIT_TYPE_WEB_VIEW,
                                   "network-session", WEBKIT_NETWORK_SESSION(session),
                                   "user-content-manager", WEBKIT_USER_CONTENT_MANAGER(content),
                                   "settings", WEBKIT_SETTINGS(settings),
                                   NULL));
}

// G_APPLICATION_DEFAULT_FLAGS and the deprecated G_APPLICATION_FLAGS_NONE are
// both 0, and Swift imports only one name per enum value — the deprecated one.
// This is the name GTK 4 asks for.
static inline GApplicationFlags search_default_app_flags(void) { return G_APPLICATION_DEFAULT_FLAGS; }

// g_object_set takes a nil-terminated list of pairs, and Swift cannot call a C
// function that is variadic. One property at a time, from here.
static inline void search_set_bool(gpointer object, const char *name, gboolean value) {
    g_object_set(G_OBJECT(object), name, value, NULL);
}

static inline void search_set_string(gpointer object, const char *name, const char *value) {
    g_object_set(G_OBJECT(object), name, value, NULL);
}

static inline void search_set_int(gpointer object, const char *name, int value) {
    g_object_set(G_OBJECT(object), name, value, NULL);
}

// Whether this GTK knows a property, so a newer name can be used where it
// exists and the older one where it doesn't.
static inline gboolean search_has_property(gpointer object, const char *name) {
    return g_object_class_find_property(G_OBJECT_GET_CLASS(G_OBJECT(object)), name) != NULL;
}


// What a page asks for, and the desktop's own way of asking it back.
static inline WebKitScriptDialog *search_script_dialog(gpointer p) { return (WebKitScriptDialog *)p; }
static inline WebKitFileChooserRequest *search_file_request(gpointer p) { return WEBKIT_FILE_CHOOSER_REQUEST(p); }
static inline WebKitAuthenticationRequest *search_auth_request(gpointer p) { return WEBKIT_AUTHENTICATION_REQUEST(p); }
static inline WebKitPermissionRequest *search_permission(gpointer p) { return WEBKIT_PERMISSION_REQUEST(p); }
static inline GtkAlertDialog *search_alert(gpointer p) { return GTK_ALERT_DIALOG(p); }
static inline GtkFileDialog *search_file_dialog(gpointer p) { return GTK_FILE_DIALOG(p); }
static inline GAsyncResult *search_async(gpointer p) { return G_ASYNC_RESULT(p); }
static inline GFile *search_gfile(gpointer p) { return G_FILE(p); }
static inline GListModel *search_list_model(gpointer p) { return G_LIST_MODEL(p); }

// gtk_alert_dialog_new takes a format string and its arguments: variadic C,
// which Swift cannot call. The message is never a format here.
static inline GtkAlertDialog *search_alert_new(const char *message) {
    return gtk_alert_dialog_new("%s", message);
}

// Which permission a page is asking for. Each kind is its own type, and the
// test for it is a macro.
static inline int search_permission_kind(gpointer p) {
    if (WEBKIT_IS_GEOLOCATION_PERMISSION_REQUEST(p)) return 1;
    if (WEBKIT_IS_NOTIFICATION_PERMISSION_REQUEST(p)) return 2;
    if (WEBKIT_IS_USER_MEDIA_PERMISSION_REQUEST(p)) {
        WebKitUserMediaPermissionRequest *media = WEBKIT_USER_MEDIA_PERMISSION_REQUEST(p);
        gboolean audio = webkit_user_media_permission_is_for_audio_device(media);
        gboolean video = webkit_user_media_permission_is_for_video_device(media);
        if (audio && video) return 5;
        return video ? 4 : 3;
    }
    if (WEBKIT_IS_CLIPBOARD_PERMISSION_REQUEST(p)) return 6;
    if (WEBKIT_IS_POINTER_LOCK_PERMISSION_REQUEST(p)) return 7;
    if (WEBKIT_IS_WEBSITE_DATA_ACCESS_PERMISSION_REQUEST(p)) return 8;
    if (WEBKIT_IS_MEDIA_KEY_SYSTEM_PERMISSION_REQUEST(p)) return 9;
    return 0;
}

#endif
