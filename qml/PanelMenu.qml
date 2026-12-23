// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Shane Hartley
//
// A list of choices, shown as a lit well over the chassis.
//
// The one place this phase uses a Qt Quick Controls type without replacing it
// outright, and the reason is worth stating rather than glossing. What a popup
// has to get right is not appearance but behaviour: closing when something else
// is clicked, closing on Escape, staying inside the window, and taking focus
// away from what is beneath it. Reimplementing that on a MouseArea produces a
// menu that mostly works, and the ways it fails are exactly the ways nobody
// tests. `Popup` is a container primitive rather than a styled widget, and both
// of the parts a style would supply — the background and the contents — are
// replaced below, so nothing of the desktop's appearance reaches the panel.
//
// The rows are lit, at the two brightnesses the playlist uses: the current
// choice bright, the rest dim. That is consistent rather than decorative — a
// menu of presets reports which one is in effect, and a lit list is how this
// panel reports anything.

// Delegates here read ids from outside themselves, so they are bound to the
// context they are created in, and their roles come only from required
// properties. That lets the compiler resolve those lookups. IMP-015.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls

Popup {
    id: menu

    property var options: []

    // The option currently in effect, or -1 where the menu is a list of
    // commands rather than of states. A command list has nothing to report, so
    // nothing in it is lit brighter than the rest.
    property int current: -1

    signal chosen(int index)

    // Which side of its control the list unrolls from. Below where there is
    // room, above where there is not — the equaliser and play-order controls
    // sit at the bottom of the window, and a menu that always opened downward
    // would put half its options past the edge of it. Popup does not do this on
    // its own; only Menu does, and Menu brings the style with it.
    //
    // Decided when the menu opens rather than in a binding, because
    // `mapToItem` is a function call and not a tracked expression: as a
    // binding it evaluates once, while the control is still at the origin and
    // before any layout has run, and then never again. It reported room below
    // in every case, which is the same answer as not having the check at all
    // and is why this looked as though it worked.
    onAboutToShow: {
        if (!parent)
            return
        const top = parent.mapToItem(null, 0, 0).y
        const roomBelow = parent.Window.height - (top + parent.height)
        y = implicitHeight > roomBelow ? -implicitHeight : parent.height
    }

    padding: Tokens.hairline * 2
    modal: false
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent

    background: PanelSection {
        recessed: true
    }

    // The width is measured from the options rather than derived from the
    // layout, and this is the third attempt at it.
    //
    // Sizing a row from the column and the column from its rows is circular:
    // that version resolved to something narrow and elided every entry to
    // `loud…`, and the one after it resolved to nothing at all and drew no
    // menu. Measuring the strings removed that cycle, but measuring them with
    // `TextMetrics` introduced a quieter one — assigning `metrics.text` writes
    // to the very object the binding reads `metrics.width` from, so each pass
    // invalidated the next. Qt cut the cycle off after a bounded number of
    // passes, which is why the width came out right and the only symptom was a
    // log full of binding-loop warnings on every opening (BUG-022).
    //
    // `FontMetrics` measures through a function instead, and a function call
    // writes nothing, so there is no cycle left to break. It stays a binding
    // deliberately, and that is not merely tidiness: `onAboutToShow` reads
    // `implicitHeight` to decide which way to unroll, and the content is not
    // laid out — `implicitContentHeight` is flatly zero — until something has
    // asked for this width. Computing it in a function called from the opening
    // is too late by exactly one frame, and the menu opens downward off the
    // bottom of the window every time.
    FontMetrics {
        id: metrics
        font.family: Tokens.readoutText
        font.pixelSize: Tokens.sizeReadout
    }

    contentWidth: {
        // Read so the binding depends on them. `advanceWidth` is a function
        // call and therefore not a tracked read, so nothing here would
        // otherwise notice a change of finish or of scale — which is the
        // `Theme.colour(x)` versus `Theme.palette[x]` trap in another costume.
        const face = Tokens.readoutText
        const scale = Tokens.sizeReadout

        let widest = 0
        for (let i = 0; i < options.length; ++i)
            widest = Math.max(widest, metrics.advanceWidth(options[i]))

        // A unit of slack past the measurement. The metrics and the
        // distance-field renderer that actually draws the row do not agree to
        // the last fraction of a pixel, and a field sized to exactly its
        // content elides on the rounding — which is how the longest option
        // ends up as the only one with an ellipsis.
        return Math.ceil(widest) + Tokens.gapControl * 3
    }

    contentItem: Column {
        spacing: 0

        Repeater {
            model: menu.options

            delegate: Rectangle {
                id: option
                required property int index
                required property string modelData

                width: menu.contentWidth
                height: Tokens.sizeReadout * 1.8
                // The option in effect is *inverted* — the lamp fills the
                // cell and the word is cut out of it — and a hovered one is
                // merely backlit, so the two states cannot be confused with
                // each other. Brightness alone gave the current option 1.7
                // times the contrast of the rest, which is not enough to pick
                // out at a glance and left every other option below the
                // contrast normal text needs. See BUG-020.
                color: index === menu.current ? Tokens.readout
                       : hover.hovered ? Tokens.readoutFloor : "transparent"
                radius: Tokens.radiusSlot

                Readout {
                    id: entry
                    anchors.fill: parent
                    anchors.leftMargin: Tokens.gapControl
                    anchors.rightMargin: Tokens.gapControl
                    face: Tokens.readoutText
                    size: Tokens.sizeReadout
                    colour: option.index === menu.current ? Tokens.displayBg : Tokens.readout
                    text: option.modelData
                }

                HoverHandler { id: hover }

                TapHandler {
                    onTapped: {
                        menu.chosen(option.index)
                        menu.close()
                    }
                }
            }
        }
    }
}
