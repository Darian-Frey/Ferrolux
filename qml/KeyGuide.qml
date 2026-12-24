// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Shane Hartley
//
// The keyboard, printed. F-043's second clause.
//
// Every line comes from `Shortcuts.qml`'s own table — the one the bindings are
// made from — so this cannot describe a key that does nothing or miss one that
// does something. That is the whole reason the table exists in that shape: a
// reference maintained separately from the thing it describes is one edit away
// from lying, and it is believed for months afterwards.
//
// Printed rather than lit, mostly. A key name is a legend by SPEC.md's rule —
// it names a control and never changes — so it is silkscreened in `ink`. The
// sequences themselves are the exception and are lit, because they are what the
// reader is looking for and a page of uniform grey is a page nobody scans.

// Delegates here read ids from outside themselves, so they are bound to the
// context they are created in, and their roles come only from required
// properties. That lets the compiler resolve those lookups. IMP-015.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Window {
    id: guide

    // Supplied by the panel, so there is one table and not a copy of it.
    property var groups: []

    title: qsTr("Ferrolux — keys")
    color: Tokens.shell
    width: 460
    height: 620
    minimumWidth: 380
    minimumHeight: 320

    // No `onClosing` handler, deliberately — closing a QML Window already hides
    // it and keeps its state, and refusing the close is what stopped the whole
    // application quitting once. See BUG-021.

    ScrollView {
        id: scroller
        anchors.fill: parent
        anchors.margins: Tokens.gapPanel
        contentWidth: availableWidth
        clip: true

        // The panel's own scrollbar, not the style's (IMP-020). A ScrollView
        // does not place one it is given, so this says where it goes, as the
        // style's own ScrollView does. Nothing scrolls sideways — the content
        // is the view's width — so the horizontal one is switched off.
        ScrollBar.vertical: PanelScrollBar {
            parent: scroller
            x: scroller.mirrored ? 0 : scroller.width - width
            y: scroller.topPadding
            height: scroller.availableHeight
        }
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

        ColumnLayout {
            width: parent.width
            spacing: Tokens.gapSection

            Repeater {
                model: guide.groups

                delegate: PanelSection {
                    id: section
                    required property var modelData
                    required property int index

                    recessed: false
                    title: modelData.title
                    Layout.fillWidth: true

                    // A section prints its name above itself, and the first in a
                    // column has nothing above it to print into.
                    Layout.topMargin: index === 0
                                      ? Tokens.sizeLegendSmall + Tokens.hairline * 4 : 0
                    Layout.preferredHeight: rows.implicitHeight + Tokens.padSection * 2

                    ColumnLayout {
                        id: rows
                        anchors.fill: parent
                        anchors.margins: Tokens.padSection
                        spacing: Tokens.gapControl

                        Repeater {
                            model: section.modelData.keys

                            delegate: RowLayout {
                                id: key
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: Tokens.gapControl

                                // The sequence is lit and in the readout face:
                                // it is the thing being looked up, and a page of
                                // uniform printing is a page nobody scans.
                                Readout {
                                    Layout.preferredWidth: Tokens.controlHeight * 4.4
                                    Layout.preferredHeight: Tokens.controlHeight
                                    face: Tokens.readoutText
                                    size: Tokens.sizeReadout
                                    ground: Tokens.displayBg
                                    inset: Tokens.hairline * 4
                                    alignment: Text.AlignHCenter
                                    text: key.modelData.seq
                                }

                                Legend {
                                    text: key.modelData.legend
                                    Layout.fillWidth: true
                                }
                            }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.gapControl
                Item { Layout.fillWidth: true }
                PanelButton {
                    Layout.preferredHeight: Tokens.controlHeight
                    text: qsTr("close")
                    onClicked: guide.visible = false
                }
            }
        }
    }
}
