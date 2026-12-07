import Foundation

// Reading mode: the page, stripped down to the article.
//
// The Mac asks WebKit for the article and draws it itself. Here the same thing
// happens inside the page: the article is found, everything else is taken
// away, and the type is set to be read. Pressing the key again puts the page
// back, because it was never navigated away from.

enum Reader {
    /// What the page is told to do. One script, run twice: the second time it
    /// finds its own mark and undoes itself.
    static let script = """
    (() => {
      const mark = 'searchReading';
      if (document.documentElement.dataset[mark]) {
        delete document.documentElement.dataset[mark];
        document.getElementById('search-reader-style')?.remove();
        document.getElementById('search-reader')?.remove();
        for (const el of document.querySelectorAll('[data-search-reader-hidden]')) {
          el.style.removeProperty('display');
          el.removeAttribute('data-search-reader-hidden');
        }
        return;
      }

      // The article: whatever the page says it is, or the densest block of
      // paragraphs on it. Nothing clever — a page that doesn't have an
      // article is left alone rather than guessed at.
      const named = document.querySelector('article, [role="article"], main article, main');
      const score = (el) => {
        const text = el.innerText || '';
        const paragraphs = el.querySelectorAll('p').length;
        return paragraphs < 2 ? 0 : text.length + paragraphs * 60;
      };
      let best = named;
      if (!best || score(best) < 400) {
        for (const el of document.querySelectorAll('div, section, main')) {
          if (score(el) > score(best || document.body)) best = el;
        }
      }
      if (!best || score(best) < 200) return;

      document.documentElement.dataset[mark] = '1';
      for (const el of document.body.children) {
        if (el.contains(best) || el === best) continue;
        el.setAttribute('data-search-reader-hidden', '1');
        el.style.setProperty('display', 'none', 'important');
      }
      const style = document.createElement('style');
      style.id = 'search-reader-style';
      style.textContent = `
        html[data-${mark}] body { background: Canvas !important; color: CanvasText !important; }
        html[data-${mark}] [data-search-reader-article] {
          max-width: 40em !important; margin: 3rem auto !important; padding: 0 1.5rem !important;
          font-size: 1.15rem !important; line-height: 1.65 !important;
          font-family: Charter, Georgia, serif !important;
        }
        html[data-${mark}] [data-search-reader-article] img,
        html[data-${mark}] [data-search-reader-article] figure { max-width: 100% !important; height: auto !important; }
        html[data-${mark}] [data-search-reader-article] aside,
        html[data-${mark}] [data-search-reader-article] nav,
        html[data-${mark}] [data-search-reader-article] iframe { display: none !important; }
      `;
      document.head.appendChild(style);
      best.setAttribute('data-search-reader-article', '1');
      window.scrollTo(0, 0);
    })();
    """
}
