// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Shane Hartley
//
// The panel's scrollbar: a slot cut in the well and a lever that runs in it.
//
// `QtQuick.Templates` rather than Controls' `ScrollBar`, so that nothing here
// comes from a style: the template is the behaviour — dragging, paging on a
// click in the slot, following the Flickable, `active` while in use — and
// every pixel is drawn below. The same rule as `PanelMenu` on `Popup` and the
// save-preset dialog on `Dialog` (IMP-017), taken one step further because
// Templates exists for exactly this. IMP-020.
//
// It still comes and goes as the stock one did. A bar that stayed lit would
// sit over the right-hand column of the programme, which is the durations, so
// it shows while the list is being moved and fades a moment after. The handle
// is the slide switch's lever turned on end: the same moulding, lit from above.

import QtQuick
import QtQuick.Templates as T

T.ScrollBar {
    id: bar

    implicitWidth: Math.max(implicitBackgroundWidth + leftInset + rightInset,
                            implicitContentWidth + leftPadding + rightPadding)
    implicitHeight: Math.max(implicitBackgroundHeight + topInset + bottomInset,
                             implicitContentHeight + topPadding + bottomPadding)

    padding: Tokens.hairline * 2
    visible: policy !== T.ScrollBar.AlwaysOff

    // Never shorter than it is wide, or a twenty-thousand-entry programme would
    // leave a lever too small to find, let alone take hold of.
    minimumSize: orientation === Qt.Horizontal ? height / Math.max(1, width)
                                               : width / Math.max(1, height)

    // Whether the bar is showing: the stock rule, in use and with somewhere to
    // go. Both layers follow it, so the slot is never seen without its lever.
    readonly property bool shown: policy === T.ScrollBar.AlwaysOn
                                  || (active && size < 1.0)

    contentItem: Rectangle {
        implicitWidth: Tokens.gapControl * 1.5
        implicitHeight: Tokens.gapControl * 1.5
        radius: Tokens.radiusSlot
        border.width: Tokens.hairline
        border.color: Tokens.shellEdge
        opacity: bar.shown ? 1 : 0

        // Darker while held, as a pressed face is. A lever does not sink, so
        // this is the only report the hand gets that it has hold of it.
        gradient: Gradient {
            GradientStop {
                position: 0.0
                color: bar.pressed ? Tokens.shellRecess
                                   : Qt.lighter(Tokens.shellRecess, Tokens.bevelLight)
            }
            GradientStop {
                position: 1.0
                color: Qt.darker(Tokens.shellRecess, Tokens.bevelShadow)
            }
        }

        // Out a moment after use stops, not at once: a bar that vanished
        // between two turns of the wheel would flicker. The stock timing.
        Behavior on opacity {
            SequentialAnimation {
                PauseAnimation { duration: bar.shown ? 0 : 450 }
                NumberAnimation { duration: 200 }
            }
        }
    }

    // The slot. Darker than the well it is cut into, the way the recess of a
    // section is darker at its wall, so it reads as a groove rather than as a
    // second, narrower well.
    background: Rectangle {
        radius: Tokens.radiusSlot
        color: Qt.darker(Tokens.displayBg, Tokens.bevelShadow)
        opacity: bar.contentItem.opacity
    }
}
