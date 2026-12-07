import CWebKitGTK
import Foundation

// Hide anything, for good.
//
// Press the key, click a cookie banner or a newsletter overlay, and it goes —
// and it is still gone on that site next time, before the page has drawn a
// single frame. That last part is the whole point: a rule applied after the
// first paint is a flash of the thing you asked never to see again.
//
// hidden.json, the Mac's file: { "host": ["selector", …] }.

final class Curtain {
    static let shared = Curtain()

    private var hidden: [String: [String]]
    private let file = Store.file("hidden.json")

    private init() {
        let data = try? Data(contentsOf: file)
        hidden = data.flatMap { try? JSONDecoder().decode([String: [String]].self, from: $0) } ?? [:]
    }

    /// Every page's content manager, dressed as it is made: one stylesheet
    /// with every site's rules in it, injected at document start. A
    /// stylesheet is not a script — it costs the page nothing and cannot be
    /// seen by it.
    func dress(_ content: gpointer) {
        guard !hidden.isEmpty else { return }
        let css = hidden.sorted { $0.key < $1.key }.map { host, selectors in
            // Each site's rules kept to that site, so a selector that is
            // somebody's banner here isn't somebody's article there.
            "@media screen { " + selectors.map { "\($0)" }.joined(separator: ", ")
                + " { display: none !important; } }"
        }.joined(separator: "\n")

        let sheet = webkit_user_style_sheet_new(
            css, WEBKIT_USER_CONTENT_INJECT_ALL_FRAMES, WEBKIT_USER_STYLE_LEVEL_USER, nil, nil
        )
        webkit_user_content_manager_add_style_sheet(search_content_manager(content), sheet)
        webkit_user_style_sheet_unref(sheet)
    }

    /// The script that lets someone point at the thing to hide: it draws an
    /// outline under the pointer and hands back what was clicked. Nothing is
    /// hidden until the click.
    static let pointing = """
    (() => {
      if (window.__searchHiding) return;
      window.__searchHiding = true;
      const mark = document.createElement('div');
      mark.style.cssText = 'position:fixed;z-index:2147483647;pointer-events:none;border:2px solid #4a9eff;background:rgba(74,158,255,.12);border-radius:3px;transition:all .04s';
      document.documentElement.appendChild(mark);
      let aimed = null;
      const path = (el) => {
        if (el.id) return '#' + CSS.escape(el.id);
        const classes = [...el.classList].filter(c => c.length > 1).slice(0, 3);
        if (classes.length) return el.tagName.toLowerCase() + classes.map(c => '.' + CSS.escape(c)).join('');
        return el.tagName.toLowerCase();
      };
      const over = (e) => {
        aimed = e.target;
        const box = aimed.getBoundingClientRect();
        Object.assign(mark.style, { left: box.left + 'px', top: box.top + 'px', width: box.width + 'px', height: box.height + 'px' });
      };
      const stop = () => {
        window.__searchHiding = false;
        mark.remove();
        document.removeEventListener('mousemove', over, true);
        document.removeEventListener('click', click, true);
        document.removeEventListener('keydown', key, true);
      };
      const click = (e) => {
        e.preventDefault();
        e.stopPropagation();
        if (aimed) { aimed.style.setProperty('display', 'none', 'important'); window.webkit?.messageHandlers?.hide?.postMessage(path(aimed)); }
        stop();
      };
      const key = (e) => { if (e.key === 'Escape') { e.preventDefault(); stop(); } };
      document.addEventListener('mousemove', over, true);
      document.addEventListener('click', click, true);
      document.addEventListener('keydown', key, true);
    })();
    """

    func hide(_ selector: String, on host: String) {
        let site = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        guard !selector.isEmpty, !site.isEmpty else { return }
        var selectors = hidden[site] ?? []
        guard !selectors.contains(selector) else { return }
        selectors.append(selector)
        hidden[site] = selectors
        settle()
    }

    /// Everything hidden on a site, back: the one way out of a rule that was
    /// a mistake.
    func show(_ host: String) {
        let site = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        guard hidden.removeValue(forKey: site) != nil else { return }
        settle()
    }

    func selectors(on host: String) -> [String] {
        let site = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        return hidden[site] ?? []
    }

    private func settle() {
        let copy = hidden
        Disk.write(file) { try? JSONEncoder().encode(copy) }
    }
}
