# Search on Linux

The same browser, on the same engine, for a desktop that isn't a Mac.

WebKit is already on Linux — it is WebKitGTK, built from the same WebKit the
Mac side gets from the system. So this is a port, not a rewrite onto some
other engine: the pages are rendered by WebKit, the ad blocker is WebKit's own
content blocker fed the same rules, and the files the browser keeps are the
Mac's files, byte for byte.

## Building it

```
sudo pacman -S webkitgtk-6.0 gtk4        # or your distribution's names
swift build -c release --product search  # Swift 6
./.build/release/search
```

`./linux.sh` does both, and `./linux.sh run` builds and starts it.

What it needs: GTK 4, WebKitGTK 6.0, and a Swift 6 toolchain. No Swift
packages — the whole point of this app is staying small, and that rule did
not stay behind on the Mac.

## What is here

| | |
|---|---|
| Tabs down the left | one column, one field, and the page |
| One field, summoned | there is no field standing in the column: `Ctrl-L` raises it over the page, centred, as the Mac does. An address goes there, words go to your engine; completions come from your own history, and nothing is sent anywhere until you press Return |
| Tabs that cost nothing until you click them | a restored tab has no page until it is chosen |
| The ad blocker, before the page | WebKit's content blocker, the Mac's rules |
| Hide anything, for good | `Ctrl-Shift-H`, click the thing; gone on that site before the next page draws |
| Reading mode | `Ctrl-Shift-R` |
| Light, dark, or the desktop's own | the frame and the pages follow |
| The Mac's own look | the greys and the measures are `Palette` and `Metrics` from `Sources/Search/Design.swift`, number for number, rather than the desktop's theme colours — so it is the same browser on every distribution |
| A site's own icon | the favicon in a row's mark, as WebKit fetches it; the first letter on a tile until there is one |
| Pins | the squares across the top of the column, from `pins.json` — the Mac's file, buckets and all: a pin added here joins `shared`, and the buckets this browser has no spaces for are written back untouched |
| A tab's own menu | right-click a row, or the Menu key: Pin Tab, Duplicate, Copy Address, Close Tab |
| Bookmarks | `Ctrl-D` keeps the page or puts it back, `Ctrl-Shift-B` shows the bar; `bookmarks.json`, the Mac's file and its shape, folders and all |
| What a page asks | alert, confirm and prompt, a file input, a site asking for a name and password, and a page asking for the camera, the microphone or where you are — each drawn in the browser's own hand |
| Full screen | a video taking the screen takes the column with it |
| Find on Page | `Ctrl-F`, a pill in the page's corner with the count, match case and whole words |
| Downloads | to the desktop's download folder, with a panel in the page's other corner; a click hands a finished file to the desktop |
| Links where you ask | middle-click or `Ctrl`-click opens one in a tab beside this one |
| Last session, back | `session.json`, the Mac's file |

What is not here yet is most of the rest: spaces, split view, tab groups,
the settings and history pages, sleeping tabs, the site card, passwords,
sync, picture-in-picture. Extensions are not a matter of
porting: WebKitGTK has no WebExtensions API at all, so Chrome extensions would
mean writing the runtime the Mac gets from WebKit. The
[roadmap](ROADMAP.md) is the Mac's; this page is the Linux one.

## The shape of it

```
Sources/CWebKitGTK/     GTK 4 and WebKitGTK as they are — a module map and a
                        header of the casts Swift can't see through macros
Sources/SearchLinux/
  Core/                 the Mac's own files, shared rather than copied:
                        Engine, Fuzzy, Registrable are symlinks into
                        Sources/Search, so a change there is a change here
  Linux/                what the Mac gets from the system — where files are
                        kept, how they are written, the settings, the glue
  App/                  the frame: the window, the column, the field, a page
```

`Package.swift` declares the Linux product on its own (`#if os(Linux)`), so
`swift build` on Linux builds the browser rather than failing at a SwiftUI
target, and a Mac build does not know this branch exists.

## Two files that are copies, not links

A symlink shares a whole file, and two things worth sharing live inside bigger
macOS files:

- **`Linux/Disk.swift`** — `Disk` and `Backups`, lifted from
  `Sources/Search/Store.swift` unchanged. How this browser writes a file —
  one write at a time, newest last, the old one kept first — is not something
  a port gets an opinion about.
- **`App/Shield.swift`** — the blocked domains, the ad slots, the per-site
  selectors, lifted from `Sources/Search/Shield.swift` unchanged.
- **`App/Look.swift`** — the palette and the measures, read off
  `Sources/Search/Design.swift`: the white levels of each grey, the 28-point
  row and its 9-point pill, the 232-point column, the 560-point field and its
  14-point corner. A number that changes there changes here.

Change either in both or not at all.

## The folder

`~/.local/share/Search` — what Foundation calls the application support
directory here. The names inside it are the Mac's exactly: `session.json`,
`history.json`, `hidden.json`, `settings.json`. A folder copied from a Mac
opens here, and a folder from here opens on a Mac. A run with `SEARCH_PROBE` set gets a
folder of its own and never touches the one somebody is using — which is what
the tests here do. Unlike the Mac, a run from `.build` is *not* a test run:
`./linux.sh run` is how this browser is used until there is a package of it,
and a real session kept in a throwaway folder is a session lost.

## Keys

The Mac's, with Control where it has Command — which is what the other
browsers on this desktop do.

| | |
|---|---|
| `Ctrl-L` | the field |
| `Ctrl-T` / `Ctrl-W` | new tab / close tab |
| `Ctrl-Tab` / `Ctrl-Shift-Tab` | the next tab, the one before |
| `Ctrl-1`…`Ctrl-9` | that tab; the ninth is the last |
| `Ctrl-R` | reload |
| `Alt-←` / `Alt-→` | back, forward |
| `Ctrl-F` | find on page; `Ctrl-G` and `Ctrl-Shift-G` step through |
| `Menu` or `Shift-F10` | the tab's menu, without the mouse |
| `Ctrl-Shift-R` | reading mode |
| `Ctrl-Shift-H` | hide something, for good |
| `Ctrl-D` | keep this page, or put it back |
| `Ctrl-Shift-B` | show the pages kept, and hide them again |
| `Ctrl-Shift-E` | the blocker, off on this site and on again |
| `Ctrl-+` / `Ctrl--` / `Ctrl-0` | zoom |
