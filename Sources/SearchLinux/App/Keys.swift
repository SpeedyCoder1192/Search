import CWebKitGTK
import Foundation

// What the keys do.
//
// The Mac's shortcuts, with Control where it has Command — which is what every
// other browser on this desktop does, so a hand that knows Firefox knows this.
// Nothing here is configurable yet; the list is short enough to read.

enum Keys {
    /// True when the key was ours and the page should never see it.
    static func act(_ keyval: UInt32, _ state: UInt32, in window: Window) -> Bool {
        let control = state & GDK_CONTROL_MASK.rawValue != 0
        let shift = state & GDK_SHIFT_MASK.rawValue != 0
        let alt = state & GDK_ALT_MASK.rawValue != 0

        if alt, !control {
            switch keyval {
            case UInt32(GDK_KEY_Left): window.back(); return true
            case UInt32(GDK_KEY_Right): window.forward(); return true
            default: break
            }
        }

        // The tab's own menu, without the mouse: the Menu key beside the
        // right Control, or Shift-F10, as every list on this desktop does it.
        if keyval == UInt32(GDK_KEY_Menu) || (keyval == UInt32(GDK_KEY_F10) && shift) {
            window.openMenuOnChosen()
            return true
        }

        guard control else {
            if keyval == UInt32(GDK_KEY_Escape) { window.stop(); return false }
            return false
        }

        switch (keyval, shift) {
        // The field: one keystroke from anywhere, selected, ready to type over.
        case (UInt32(GDK_KEY_l), false), (UInt32(GDK_KEY_L), false):
            window.focusField(); return true

        case (UInt32(GDK_KEY_t), false), (UInt32(GDK_KEY_T), false):
            window.newTab(); return true

        case (UInt32(GDK_KEY_w), false), (UInt32(GDK_KEY_W), false):
            window.closeTab(); return true

        case (UInt32(GDK_KEY_f), false), (UInt32(GDK_KEY_F), false):
            window.find(); return true
        // The next one, without going back to the pill, as ⌘G does.
        case (UInt32(GDK_KEY_g), false), (UInt32(GDK_KEY_G), false):
            window.findAgain(true); return true
        case (UInt32(GDK_KEY_G), true), (UInt32(GDK_KEY_g), true):
            window.findAgain(false); return true

        case (UInt32(GDK_KEY_r), false), (UInt32(GDK_KEY_R), false):
            window.reload(); return true
        // Reading mode, as on the Mac: ⇧⌘R there, Ctrl-Shift-R here.
        case (UInt32(GDK_KEY_R), true), (UInt32(GDK_KEY_r), true):
            window.read(); return true

        // Hide anything, for good.
        case (UInt32(GDK_KEY_H), true), (UInt32(GDK_KEY_h), true):
            window.hideSomething(); return true

        case (UInt32(GDK_KEY_Tab), false):
            window.nextTab(1); return true
        case (UInt32(GDK_KEY_Tab), true), (UInt32(GDK_KEY_ISO_Left_Tab), true):
            window.nextTab(-1); return true

        case (UInt32(GDK_KEY_plus), _), (UInt32(GDK_KEY_equal), _):
            window.zoom(0.1); return true
        case (UInt32(GDK_KEY_minus), _):
            window.zoom(-0.1); return true
        case (UInt32(GDK_KEY_0), _):
            window.zoom(0); return true

        // Keep this page, and show the pages kept: ⌘D and ⇧⌘B there.
        case (UInt32(GDK_KEY_d), false), (UInt32(GDK_KEY_D), false):
            window.keepPage(); return true
        case (UInt32(GDK_KEY_B), true), (UInt32(GDK_KEY_b), true):
            window.toggleKept(); return true

        // The blocker, off on this site and on again, for when something breaks.
        case (UInt32(GDK_KEY_E), true), (UInt32(GDK_KEY_e), true):
            window.toggleShield(); return true

        default: break
        }

        // Ctrl-1 to Ctrl-9: the tab in that place, the ninth being the last.
        let numbers = [GDK_KEY_1, GDK_KEY_2, GDK_KEY_3, GDK_KEY_4, GDK_KEY_5,
                       GDK_KEY_6, GDK_KEY_7, GDK_KEY_8, GDK_KEY_9]
        if let place = numbers.firstIndex(where: { UInt32($0) == keyval }) {
            window.chooseNumber(place + 1)
            return true
        }

        return false
    }
}
