// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Shane Hartley
//
// Throwaway Phase 1/2 harness. Deliberately plain Qt Quick Controls with no
// styling at all: the cassette futurism panel is Phase 5 (F-040), and dressing
// this window up would only produce something that has to be thrown away twice.
//
// The ListView is bound to PlaylistView, the filter proxy, while every command
// is addressed to Playlist, the model. Selection and playback are therefore
// always expressed in source rows — the model owns play order and knows nothing
// about what happens to be visible.

// Delegates here read ids from outside themselves, so they are bound to the
// context they are created in, and their roles come only from required
// properties. That lets the compiler resolve those lookups. IMP-015.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import Ferrolux

ApplicationWindow {
    id: window
    width: 720
    height: 780
    visible: true
    // The badge on the panel, and what MPRIS reports as the application's
    // identity. One name for one application: the desktop was being told two.
    // The track is not in here — it is published to the shell through MPRIS
    // metadata, and a window that renames itself every three minutes is a
    // window nobody can find twice. See IMP-011.
    title: qsTr("Ferrolux RS-1")

    // The chassis. Warm off-white, and the surface every moulded control is
    // lit against — the bevel gradients are only legible as mouldings because
    // the face they sit on is lighter than the panel around them.
    color: Tokens.shell

    // ---- compact mode (F-042) ---------------------------------------------
    // Winamp's window shade: the panel folds away to the strip that reports
    // and controls what is playing, and everything that is browsed or adjusted
    // goes with it. Nothing here touches the engine or the playlist, so
    // playback state is preserved by construction rather than by being saved
    // and restored — the sections are hidden, not unloaded.
    property bool compact: false

    // Lit-on-dark or dark-on-lit for the display. Persisted under
    // `ui/display-inverted`; see SPEC.md §Settings.
    property bool displayInverted: false

    // The settings live in a window of their own rather than in a drawer. A
    // dozen controls pushed the playlist down every time they opened, and
    // adjusting a display meant covering the display being adjusted.
    SettingsWindow {
        id: settingsWindow
        inverted: window.displayInverted
        onInvertRequested: function (wanted) { window.displayInverted = wanted }

        // No `onClosing` handler, deliberately. Closing a QML Window already
        // hides it and leaves the object alive, so the state is kept without
        // anyone asking — and refusing the close to "keep" it is what stopped
        // the application quitting at all. See BUG-021.
    }

    // Messages the panel raises about itself — a preset that cannot be named, an
    // `.eqf` that will not import. Two call sites used this id for a component
    // that was never written, so both were a `ReferenceError` at the moment they
    // were needed and neither message was ever seen (BUG-026).
    //
    // It is not a banner, despite the name the call sites gave it. The display
    // already has a line for this: `DisplayPanel` puts an error where the album
    // would be, lit rather than dimmed, on the stated principle that "an error
    // takes this line rather than getting one of its own". A panel with one
    // place for a message should not grow a second one the first time something
    // else needs to say something — so this holds the text and the display shows
    // it, exactly as it shows the engine's.
    //
    // The engine's errors win where both have something to say: they are about
    // the thing the instrument is for.
    QtObject {
        id: errorBanner

        property string text: ""

        // Long enough to read one line. Matches the hold `Engine` applies to its
        // own errors (`kErrorHoldMs`), so a message from either source stays for
        // the same time and the panel does not appear to have two clocks.
        property Timer hold: Timer {
            interval: 6000
            onTriggered: errorBanner.text = ""
        }

        function show(message) {
            errorBanner.text = message
            hold.restart()
        }
    }

    // Every keyboard shortcut, and the reference that prints them. One table
    // serves both, so the printed list cannot describe a key that does nothing.
    // F-043.
    Shortcuts {
        id: keys
        playing: window.stateNames[Engine.state] === "Playing"

        onFoldRequested: window.compact = !window.compact
        onSettingsRequested: {
            settingsWindow.visible = !settingsWindow.visible
            if (settingsWindow.visible)
                settingsWindow.raise()
        }
        onGuideRequested: {
            keyGuide.visible = !keyGuide.visible
            if (keyGuide.visible)
                keyGuide.raise()
        }
        onAddFilesRequested: addFilesDialog.open()
        onSavePlaylistRequested: savePlaylistDialog.open()
    }

    KeyGuide {
        id: keyGuide
        groups: keys.groups
    }

    // Moves the selection by `delta` rows and brings it into view. The anchor
    // and modifier rules are `selectRow`'s, so a shift-arrow extends a range
    // exactly as a shift-click does rather than in a second dialect.
    function stepSelection(delta, modifiers) {
        if (Playlist.count === 0)
            return
        const from = window.cursorRow
        const next = from < 0 ? (delta > 0 ? 0 : Playlist.count - 1)
                              : Math.max(0, Math.min(Playlist.count - 1, from + delta))
        window.selectRow(next, modifiers)
        list.positionViewAtIndex(next, ListView.Contain)
    }

    // The height to come back to, kept up to date rather than snapshotted when
    // the panel folds. A window the user has resized should come back the size
    // they left it, and a snapshot taken at the toggle is only right if nothing
    // has happened since.
    property int expandedHeight: 780
    onHeightChanged: if (!compact) expandedHeight = height

    // What the strip comes to once the folded sections have stopped counting.
    readonly property int stripHeight: Math.ceil(panel.implicitHeight + Tokens.gapPanel * 2)

    // The strip is *constrained* to its content rather than assigned a height
    // once. Assigning was the first attempt and it produced a strip with a
    // third of a window of empty air beneath it: the height was read before the
    // layout had been polished with the new visibilities, so it was the height
    // of a panel that had already stopped existing. A constraint re-evaluates
    // as the layout settles, and it has the second effect of stopping the
    // window being dragged taller while folded — a shade that can be stretched
    // is a window with a lot of chassis in it.
    minimumHeight: compact ? stripHeight : 0
    maximumHeight: compact ? stripHeight : 16777215

    onCompactChanged: {
        // F-042 requires the position to survive the toggle. Changing only the
        // height ought to leave it alone and does not always: a manager is free
        // to move a window it is already resizing, and some recentre one that
        // shrinks. Putting it back costs nothing and does not depend on which
        // manager is running.
        const keptX = x
        const keptY = y

        Qt.callLater(function () {
            if (!window.compact)
                window.height = window.expandedHeight
            window.x = keptX
            window.y = keptY
        })
    }

    // The panel's scale, set once for everything drawn in the window. F-041
    // requires continuous resizing rather than snapping to fixed multiples, so
    // this is a plain ratio and not a step function; Tokens clamps the ends.
    onWidthChanged: Tokens.scale = Tokens.scaleFor(width)
    Component.onCompleted: Tokens.scale = Tokens.scaleFor(width)

    // Invariant 4: the single position poll for the whole application. It also
    // drives the meters, releasing queued analysis frames as the pipeline's
    // clock reaches them and advancing the ballistics by the frame's own
    // elapsed time.
    FrameAnimation {
        running: true
        onTriggered: {
            Engine.poll()
            Meters.releaseUpTo(Engine.runningTime())
            Meters.advance(frameTime * 1000)
        }
    }

    // Explicit rather than relying on quitOnLastWindowClosed. Not strictly
    // needed — that default was working — but it states the intent without
    // depending on how many windows happen to exist. The hang this was first
    // written for turned out to be a teardown deadlock in main(); see BUG-012.
    onClosing: Qt.quit()

    readonly property var stateNames: ["Stopped", "Loading", "Playing", "Paused", "Error"]
    readonly property var repeatNames: ["off", "all", "one"]

    // Selected *source* rows, not proxy rows.
    property var selection: []
    property int anchorRow: -1
    // The row the last selection gesture landed on: where the keyboard moves
    // from. Neither end of `selection` will do, because a Shift range is stored
    // in ascending order whichever way it was built (BUG-035).
    property int cursorRow: -1

    // Carries the selection and its anchor across a change to the model:
    // `map` takes an old source row and returns its new one, or -1 if the row
    // is gone. See the Connections on Playlist below.
    function remapSelection(map) {
        const next = []
        for (let i = 0; i < selection.length; ++i) {
            const r = map(selection[i])
            if (r >= 0)
                next.push(r)
        }
        selection = next
        anchorRow = anchorRow >= 0 ? map(anchorRow) : -1
        cursorRow = cursorRow >= 0 ? map(cursorRow) : -1
    }

    function formatTime(nanoseconds) {
        if (nanoseconds < 0)
            return "--:--"
        const total = Math.floor(nanoseconds / 1000000000)
        const minutes = Math.floor(total / 60)
        const seconds = total % 60
        return minutes + ":" + (seconds < 10 ? "0" : "") + seconds
    }

    function selectRow(sourceRow, modifiers) {
        // A row that does not exist cannot be selected. Home and End on an
        // empty playlist asked for 0 and -1, which enabled remove over rows
        // that were not there (BUG-037); refusing them here covers every
        // caller rather than each key.
        if (sourceRow < 0 || sourceRow >= Playlist.count)
            return
        cursorRow = sourceRow
        if (modifiers & Qt.ControlModifier) {
            const at = selection.indexOf(sourceRow)
            const next = selection.slice()
            if (at >= 0)
                next.splice(at, 1)
            else
                next.push(sourceRow)
            selection = next
        } else if ((modifiers & Qt.ShiftModifier) && anchorRow >= 0) {
            const lo = Math.min(anchorRow, sourceRow)
            const hi = Math.max(anchorRow, sourceRow)
            const range = []
            for (let r = lo; r <= hi; ++r)
                range.push(r)
            selection = range
            return
        } else {
            selection = [sourceRow]
        }
        anchorRow = sourceRow
    }

    ColumnLayout {
        id: panel
        anchors.fill: parent
        anchors.margins: Tokens.gapPanel
        spacing: Tokens.gapSection

        // ---- now playing -----------------------------------------------
        // Everything on it is a value the instrument reports, so all of it is
        // lit. This and the two rows below it are what compact mode keeps.
        DisplayPanel {
            Layout.fillWidth: true
            // The tags, not the file name. TagLib has already read them for the
            // playlist row directly beneath this, and the display showing
            // `01 - Carousel.mp3` under a list showing `Blink-182 — Carousel`
            // was the same fact in its least useful form.
            title: Playlist.currentRow < 0
                   ? qsTr("no disc")
                   : (Playlist.currentArtist !== ""
                      ? Playlist.currentArtist + " — " + Playlist.currentTitle
                      : Playlist.currentTitle)
            album: Playlist.currentAlbum
            format: Engine.streamFormat
            inverted: window.displayInverted
            position: Engine.position
            duration: Engine.duration
            status: window.stateNames[Engine.state].toLowerCase()
            counter: Playlist.count > 0
                     ? qsTr("%1 of %2").arg(Playlist.currentRow + 1).arg(Playlist.count)
                     : ""
            // One line, two sources. The engine's errors take precedence
            // because they are about playback; the panel's own messages fill
            // the line when playback has nothing to report.
            error: Engine.errorText !== "" ? Engine.errorText : errorBanner.text
        }

        // ---- transport ---------------------------------------------------
        // Position, volume and the transport keys on one raised plate, the
        // way a deck mounts its transport as a module rather than setting
        // each control into the chassis on its own. It is the same treatment
        // the equaliser drawer already had; giving it to the controls that
        // are used most is what stops the panel reading as a list of parts.
        //
        // Compact mode keeps this plate and folds everything else, so the
        // strip is a module rather than a few controls left behind.
        PanelSection {
            recessed: false
            title: qsTr("transport")
            Layout.fillWidth: true
            Layout.preferredHeight: transportPlate.implicitHeight + Tokens.padSection * 2

            ColumnLayout {
                id: transportPlate
                anchors.fill: parent
                anchors.margins: Tokens.padSection
                spacing: Tokens.gapControl

            // Position and volume share a row, and volume lives here rather than
            // down in the mixing section because it is the control reached for
            // most often while listening — and because compact mode keeps this row
            // and folds that section away. One control that is present in both
            // modes beats two instances bound to the same property, which is the
            // arrangement that drifts.
            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.gapControl

            Slot {
                id: positionBar
                Layout.fillWidth: true
                Layout.preferredHeight: Tokens.controlHeight * 0.6
                enabled: Engine.seekable
                from: 0
                to: Engine.duration > 0 ? Engine.duration : 1

                // The position binding is suspended while the lever is held.
                // Binding value directly to Engine.position means the per-frame
                // poll re-asserts it sixty times a second, so a drag is undone
                // as fast as it is made and the lever appears to snap back.
                // See BUG-009.
                Binding on value {
                    when: !positionBar.held
                    value: Engine.position
                    restoreMode: Binding.RestoreNone
                }

                // Dragging moves the lever; the seek happens on release. Seeking
                // continuously would ask the pipeline to flush and refill on every
                // frame of the drag, which stutters the audio for the whole of it.
                onMoved: function(to) { positionBar.value = to }
                onReleased: Engine.seek(positionBar.value)
            }

                // The value is lit because it is a value; the unit beside it is
                // printed because it names what the value is in. The seven-segment
                // face has no per-cent sign — digits and separators and nothing
                // else — so the sign is silkscreened, which is what a deck does.
                Legend { text: qsTr("vol") }
                Slot {
                    Layout.preferredWidth: Tokens.controlHeight * 3
                    Layout.preferredHeight: Tokens.controlHeight
                    from: 0; to: 1
                    ticks: 5
                    value: Engine.volume
                    onMoved: function(to) { Engine.volume = to }
                }
                Readout {
                    Layout.preferredWidth: Tokens.sizeLegend * 3
                    face: Tokens.readoutNumeric
                    size: Tokens.sizeLegend
                    ghost: "888"
                    alignment: Text.AlignRight
                    text: String(Math.round(Engine.volume * 100))
                    ground: Tokens.displayBg
                    inset: Tokens.hairline * 4
                }
                Legend { text: qsTr("%") }
            }

            // ---- transport ---------------------------------------------------
            // Moulded controls with drawn marks. Play latches while the pipeline is
            // playing, which is the lamp behind the button rather than the finger
            // on it: `activated` and `pressed` are different states and look it.
            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.gapControl

                PanelButton {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Tokens.controlHeight
                    onClicked: Engine.previous()
                    TransportGlyph { anchors.fill: parent; mark: TransportGlyph.Previous }
                }
                PanelButton {
                    id: playButton
                    Layout.fillWidth: true
                    Layout.preferredHeight: Tokens.controlHeight
                    activated: window.stateNames[Engine.state] === "Playing"
                    onClicked: Engine.play()
                    TransportGlyph {
                        anchors.fill: parent
                        mark: TransportGlyph.Play
                        // On an amber face the mark is printed in the darkest of the
                        // readout ambers rather than in `ink`: black on amber reads
                        // as a hole punched in the lamp, where the deeper amber
                        // reads as ink on a lit surface. By id, not `parent`: see
                        // `PanelButton.markInk`.
                        ink: playButton.markInk
                    }
                }
                PanelButton {
                    id: pauseButton
                    Layout.fillWidth: true
                    Layout.preferredHeight: Tokens.controlHeight
                    activated: window.stateNames[Engine.state] === "Paused"
                    onClicked: Engine.pause()
                    TransportGlyph {
                        anchors.fill: parent
                        mark: TransportGlyph.Pause
                        ink: pauseButton.markInk
                    }
                }
                PanelButton {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Tokens.controlHeight
                    onClicked: Engine.stop()
                    TransportGlyph { anchors.fill: parent; mark: TransportGlyph.Stop }
                }
                PanelButton {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Tokens.controlHeight
                    onClicked: Playlist.advance()
                    TransportGlyph { anchors.fill: parent; mark: TransportGlyph.Next }
                }

                    // The settings key and the shade. Both narrower than the
                // transport controls and not stretched with them: neither is
                // one of the transport, and a control that looked like one
                // would be reached for by mistake.
                PanelButton {
                    Layout.preferredWidth: Tokens.controlHeight
                    Layout.preferredHeight: Tokens.controlHeight
                    text: qsTr("set")
                    activated: settingsWindow.visible
                    visible: !window.compact
                    onClicked: {
                        settingsWindow.visible = !settingsWindow.visible
                        if (settingsWindow.visible)
                            settingsWindow.raise()
                    }
                }

                PanelButton {
                    Layout.preferredWidth: Tokens.controlHeight
                    Layout.preferredHeight: Tokens.controlHeight
                    onClicked: window.compact = !window.compact
                    TransportGlyph {
                        anchors.fill: parent
                        mark: window.compact ? TransportGlyph.RollDown : TransportGlyph.RollUp
                    }
                }
            }

            }
        }

        // ---- playlist ---------------------------------------------------
        RowLayout {
            visible: !window.compact
            Layout.fillWidth: true
            spacing: Tokens.gapControl

            // The filter field was here and has been taken out. `PlaylistView`
            // is still the filter proxy and still the model the list is bound
            // to, so nothing about play order or the drag-reorder guard below
            // changes — what is gone is the way to set `filterText`, not the
            // filtering. F-014 records that its live-filter clause currently
            // has no interface.
            PanelButton { text: qsTr("add files"); onClicked: addFilesDialog.open() }
            PanelButton { text: qsTr("add folder"); onClicked: addFolderDialog.open() }
            PanelButton {
                text: qsTr("remove")
                enabled: window.selection.length > 0
                onClicked: { Playlist.removeRows(window.selection); window.selection = [] }
            }
            PanelButton {
                text: qsTr("clear")
                enabled: Playlist.count > 0
                onClicked: { Playlist.clear(); window.selection = [] }
            }
            PanelButton {
                text: qsTr("undo")
                enabled: Playlist.canUndo
                onClicked: Playlist.undo()
            }
            PanelButton {
                text: qsTr("sort")
                enabled: Playlist.count > 1
                onClicked: sortMenu.open()

                // A list of commands rather than of states, so `current` is
                // left at -1 and nothing in it is lit brighter than the rest:
                // there is no "the sort order in effect" to report, only
                // orderings that can be applied. Indices match
                // PlaylistModel::SortKey, with the last entry reusing the first
                // key in the other direction.
                PanelMenu {
                    id: sortMenu
                    options: [qsTr("title"), qsTr("artist"), qsTr("album"),
                              qsTr("duration"), qsTr("path"), qsTr("file date"),
                              qsTr("title, reversed")]
                    onChosen: function(index) {
                        if (index === 6)
                            Playlist.sortBy(0, Qt.DescendingOrder)
                        else
                            Playlist.sortBy(index, Qt.AscendingOrder)
                    }
                }
            }
            PanelButton { text: qsTr("open"); onClicked: openPlaylistDialog.open() }
            PanelButton {
                text: qsTr("save")
                enabled: Playlist.count > 0
                onClicked: savePlaylistDialog.open()
            }
        }

        // The playlist is a lit surface, not a chassis one: every row on it is
        // a value the instrument reports. So it is a well, and its rows are in
        // the readout face at two brightnesses — one lamp colour, the current
        // entry brighter — rather than in two different hues. A single-colour
        // display is what the palette describes and what a deck actually has.
        PanelSection {
            visible: !window.compact
            title: qsTr("programme")
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                id: list
                anchors.fill: parent
                anchors.margins: Tokens.padRow
                clip: true
                model: PlaylistView

                // The list is what the keyboard talks to unless a fader has
                // been tabbed to, which is the arrangement people expect from
                // a player: the programme is the thing being worked on.
                focus: true
                activeFocusOnTab: true

                // Handled here rather than by `keyNavigationEnabled`, which
                // moves `currentIndex` and knows nothing about the selection —
                // and the selection is what every command in the toolbar acts
                // on. See `stepSelection`.
                Keys.onUpPressed: function (event) {
                    window.stepSelection(-1, event.modifiers); event.accepted = true
                }
                Keys.onDownPressed: function (event) {
                    window.stepSelection(1, event.modifiers); event.accepted = true
                }
                Keys.onPressed: function (event) {
                    switch (event.key) {
                    case Qt.Key_Home:
                        window.selectRow(0, event.modifiers)
                        list.positionViewAtBeginning()
                        break
                    case Qt.Key_End:
                        window.selectRow(Playlist.count - 1, event.modifiers)
                        list.positionViewAtEnd()
                        break
                    case Qt.Key_PageUp:
                        window.stepSelection(-10, event.modifiers)
                        break
                    case Qt.Key_PageDown:
                        window.stepSelection(10, event.modifiers)
                        break
                    case Qt.Key_Return:
                    case Qt.Key_Enter:
                        if (window.selection.length > 0)
                            Playlist.currentRow = window.selection[0]
                        break
                    case Qt.Key_Delete:
                        if (window.selection.length > 0) {
                            Playlist.removeRows(window.selection)
                            window.selection = []
                        }
                        break
                    default:
                        return
                    }
                    event.accepted = true
                }
                // Virtualised by default, which is what keeps a 20,000-entry
                // playlist scrolling at frame rate. See AV-008.
                cacheBuffer: 200
                // The panel's own, not the style's (IMP-020). Attached to a
                // Flickable, it is placed along the right-hand edge for us.
                ScrollBar.vertical: PanelScrollBar {}

                // How wide a row is: the list, less a lane for the bar once
                // there is anything to scroll. The bar is opaque, and over the
                // rows it covered the last digit of every duration while it
                // showed; a programme too short to scroll keeps the full width.
                readonly property real rowWidth: width - (ScrollBar.vertical.size < 1
                                                          ? ScrollBar.vertical.width : 0)

                // Row index the dragged selection would land before, or -1.
                property int dropIndicator: -1

                // The height of a row, and with no spacing or header the
                // distance from one row's top to the next. The delegate, the
                // drop maths and the drop line all use it, so the line is drawn
                // at the gap a drop will use at every scale; it was drawn at a
                // fixed 24 px a row, which rows are only at one (BUG-039).
                readonly property real rowPitch: Tokens.sizeReadout * 2

                // The drop line. `ink`, the legend colour, because it is the one
                // token that shows in every place the line can fall: between
                // unlit rows, at the edge of a selection, and inside one, where
                // a lamp colour would vanish into the lit rows (`readout`) or
                // all but vanish (`readoutPeak`, `readoutDim`). It was the
                // desktop's highlight, the last colour in the window a theme did
                // not reach, and a fixed 2 px that did not grow with the panel.
                // Four hairlines is the same 2 px at scale 1. IMP-021.
                Rectangle {
                    parent: list.contentItem
                    visible: list.dropIndicator >= 0
                    y: list.dropIndicator * list.rowPitch
                    width: list.rowWidth
                    height: Tokens.hairline * 4
                    color: Tokens.ink
                    z: 2
                }

                // A plain Rectangle rather than an ItemDelegate: selection needs
                // the keyboard modifiers from the click, and ItemDelegate's
                // onClicked does not carry them.
                delegate: Rectangle {
                    id: row
                    required property int index
                    required property string title
                    required property string artist
                    required property var duration
                    required property bool isCurrent
                    required property int metadataState

                    width: list.rowWidth
                    height: list.rowPitch

                    readonly property int sourceRow: PlaylistView.toSourceRow(index)
                    readonly property bool selected: window.selection.indexOf(sourceRow) >= 0

                    // A selected row is *inverted*: the lamp fills the cell and
                    // the text is cut out of it in the colour of the unlit
                    // display. This is what a panel does to say "this one" —
                    // the whole segment lights and the glyph becomes the hole
                    // in it — and it is unmistakable in a way that a change of
                    // brightness is not. A backlight in the dimmest amber was
                    // the previous answer and it was too quiet to find.
                    //
                    // Never a highlight colour from the system theme: that
                    // would be the one thing on the panel that changed with the
                    // desktop.
                    color: selected ? Tokens.readout : "transparent"
                    radius: Tokens.radiusSlot

                    // Drag reorder (F-011). Disabled while a filter is active:
                    // dropping between two visible rows is ambiguous when rows
                    // are hidden between them, and guessing would silently move
                    // the entry somewhere the user cannot see.
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        property int pressedY: 0
                        property bool dragging: false

                        onClicked: function(mouse) { window.selectRow(row.sourceRow, mouse.modifiers) }
                        onDoubleClicked: Playlist.setCurrentRow(row.sourceRow)

                        onPressed: function(mouse) {
                            pressedY = mouse.y
                            dragging = false
                            // Dragging a row that is not part of the current
                            // selection starts a fresh single-row drag, rather
                            // than silently carrying an unrelated selection.
                            // Not with Ctrl or Shift held: that press is the
                            // start of a click that extends the selection, and
                            // replacing the selection here left onClicked
                            // toggling the row straight back off, or building a
                            // range from the row to itself (BUG-034). If such a
                            // press turns into a drag instead, the reset happens
                            // when the drag starts.
                            if (!(mouse.modifiers & (Qt.ControlModifier | Qt.ShiftModifier))
                                    && window.selection.indexOf(row.sourceRow) < 0)
                                window.selectRow(row.sourceRow, 0)
                        }

                        onPositionChanged: function(mouse) {
                            if (PlaylistView.filterText !== "" || !pressed)
                                return
                            if (!dragging && Math.abs(mouse.y - pressedY) < row.height / 2)
                                return
                            if (!dragging && window.selection.indexOf(row.sourceRow) < 0)
                                window.selectRow(row.sourceRow, 0)
                            dragging = true

                            const inList = mapToItem(list.contentItem, mouse.x, mouse.y)
                            list.dropIndicator = Math.max(0, Math.min(Playlist.count,
                                                          Math.round(inList.y / list.rowPitch)))
                        }

                        onReleased: {
                            // Committed on release, not continuously: a
                            // multi-row move is an arbitrary permutation and so
                            // resets the model, which would fight a live drag.
                            if (dragging && list.dropIndicator >= 0) {
                                // Counted before the move: the move resets the
                                // model, and the reset clears the selection.
                                const moved = window.selection.length
                                const landed = Playlist.moveSelection(window.selection,
                                                                      list.dropIndicator)
                                if (landed >= 0) {
                                    const block = []
                                    for (let i = 0; i < moved; ++i)
                                        block.push(landed + i)
                                    window.selection = block
                                    window.anchorRow = landed
                                    window.cursorRow = landed
                                }
                            }
                            dragging = false
                            list.dropIndicator = -1
                        }

                        onCanceled: { dragging = false; list.dropIndicator = -1 }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Tokens.gapControl
                        anchors.rightMargin: Tokens.gapControl
                        spacing: Tokens.gapControl

                        // The playing entry is marked, not merely coloured: on
                        // a lit display, brightness alone is hard to pick out
                        // of a long list at a glance, and the mark survives
                        // being looked at from an angle.
                        TransportGlyph {
                            Layout.preferredWidth: Tokens.sizeReadout
                            Layout.preferredHeight: Tokens.sizeReadout
                            mark: TransportGlyph.Play
                            ink: row.selected ? Tokens.displayBg : Tokens.readout
                            visible: row.isCurrent
                        }
                        Item {
                            Layout.preferredWidth: Tokens.sizeReadout
                            visible: !row.isCurrent
                        }

                        Readout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            face: Tokens.readoutText
                            size: Tokens.sizeReadout
                            // Every row is lit at full brightness, and what is
                            // playing is said by the mark beside it rather than
                            // by the others being dimmed.
                            //
                            // Dimming them was the first design and it was
                            // wrong: `readout-dim` is 3.8:1 against the well,
                            // under the 4.5:1 that normal text needs, and this
                            // is a dot-matrix face, which is harder to read
                            // than a plain one at the same contrast. It made
                            // the bulk of the playlist the least legible thing
                            // on the panel to distinguish one row that already
                            // had a mark of its own. See BUG-020.
                            //
                            // A missing or unreadable file is still dimmed, and
                            // that one is deliberate: it is not a row to be
                            // read so much as one to be noticed as unavailable,
                            // and there is no red on this display to say so
                            // with. 3 == MetadataState::Missing, 2 == Failed.
                            colour: row.selected
                                        ? Tokens.displayBg
                                        : (row.metadataState === 3 || row.metadataState === 2)
                                              ? Tokens.readoutFloor
                                              : Tokens.readout
                            text: row.artist !== "" ? row.artist + " — " + row.title : row.title
                        }
                        Readout {
                            Layout.fillHeight: true
                            face: Tokens.readoutNumeric
                            size: Tokens.sizeReadout
                            colour: row.selected ? Tokens.displayBg : Tokens.readout
                            alignment: Text.AlignRight
                            width: implicitWidth
                            text: window.formatTime(row.duration)
                        }
                    }
                }
            }
        }
        // ---- meters --------------------------------------------------------
        // Defined in MeterDisplay.qml so that tests/frame_bench measures the
        // same shaders this window shows. See AV-002.
        MeterDisplay {
            visible: !window.compact
            title: qsTr("level")
            Layout.fillWidth: true
            Layout.preferredHeight: 92
        }

        // ---- equaliser ---------------------------------------------------
        RowLayout {
            visible: !window.compact
            Layout.fillWidth: true
            spacing: 8

            PanelButton {
                text: qsTr("equaliser")
                // Latched while the drawer is open, so the control reports the
                // state of the drawer rather than only being the way to it.
                activated: eqPanel.open
                onClicked: eqPanel.open = !eqPanel.open
            }

            // Bypass is a setting the machine is left in, not an action taken,
            // so it is a switch for the same reason shuffle and repeat are.
            ColumnLayout {
                spacing: 0
                Legend { text: qsTr("eq"); font.pixelSize: Tokens.sizeLegendSmall }
                SlideSwitch {
                    Layout.preferredHeight: Tokens.controlHeight
                    positions: [qsTr("out"), qsTr("in")]
                    current: Equaliser.enabled ? 1 : 0
                    onThrown: function(position) { Equaliser.enabled = position === 1 }
                }
            }

            // The preset in effect is a value the instrument reports, so it is
            // lit in a window rather than printed on a button. Clicking the
            // window opens the list — the field is both the report and the way
            // to change it, which is what a combo box is when it is drawn as
            // hardware.
            Readout {
                Layout.preferredWidth: Tokens.controlHeight * 4
                Layout.preferredHeight: Tokens.controlHeight
                face: Tokens.readoutText
                size: Tokens.sizeReadout
                ground: Tokens.displayBg
                inset: Tokens.gapControl

                // Dimmed while the equaliser is out of circuit: the preset is
                // still what would be applied, but it is not what is being
                // heard, and a readout at full brightness would claim it was.
                colour: Equaliser.enabled ? Tokens.readout : Tokens.readoutDim
                text: Equaliser.preset === "custom" ? qsTr("edited") : Equaliser.preset

                TapHandler { onTapped: presetMenu.open() }

                PanelMenu {
                    id: presetMenu
                    options: Equaliser.availablePresets()
                    current: options.indexOf(Equaliser.preset)
                    onChosen: function(index) { Equaliser.applyPreset(options[index]) }

                    Connections {
                        target: Equaliser
                        function onUserPresetsChanged() {
                            presetMenu.options = Equaliser.availablePresets()
                        }
                    }
                }
            }

            Item { Layout.fillWidth: true }
            PanelButton { text: qsTr("save"); onClicked: savePresetDialog.open() }
            PanelButton { text: qsTr("import .eqf"); onClicked: eqfFileDialog.open() }
            PanelButton { text: qsTr("reset"); onClicked: Equaliser.reset() }
        }

        // The equaliser is a raised surface: it is touched, not watched. The
        // gain readouts on it are lit because they report values, and the band
        // centres beneath are printed because they name controls — the same
        // division as everywhere else, and the reason the two are components
        // rather than differently configured Text items.
        PanelSection {
            id: eqPanel

            // Whether the drawer is pulled out, which is a different question
            // from whether it can be seen. Compact mode hides it without
            // closing it, so folding the panel away and opening it again
            // returns the drawer to how it was left.
            property bool open: false
            visible: open && !window.compact
            recessed: false
            Layout.fillWidth: true
            Layout.preferredHeight: eqRow.implicitHeight + Tokens.padSection * 2

            // Dimmed, not disabled: the curve stays readable and editable while
            // the equaliser is bypassed, but it is visibly not in circuit.
            opacity: Equaliser.enabled ? 1.0 : 0.45

            // A gain in a seven-segment face. DSEG7 Classic has a minus and no
            // plus — SPEC.md says the numeric face renders digits and separators
            // only, and this is what that means in practice — so a boost shows
            // unsigned, as the readout on a deck does. A '+' here would fall
            // back to a substituted system font in the middle of a lit field,
            // which is the failure the role rule exists to prevent.
            function gain(decibels) {
                return String(Math.round(decibels))
            }

            RowLayout {
                id: eqRow
                anchors.fill: parent
                anchors.margins: Tokens.padSection
                spacing: Tokens.gapControl

                // Preamp sits apart from the bands: it is a different quantity,
                // applied ahead of the filters rather than being one of them.
                ColumnLayout {
                    spacing: Tokens.padRow
                    Readout {
                        Layout.alignment: Qt.AlignHCenter
                        face: Tokens.readoutNumeric
                        size: Tokens.sizeLegend

                        // Three cells: a sign and two digits, which is what
                        // -12 to 12 needs. The ghost is the whole field lit, so
                        // the live value must be *right*-aligned into it — a
                        // centred single digit would sit between two unlit
                        // cells rather than in one of them, which no segmented
                        // display does.
                        ghost: "-88"
                        alignment: Text.AlignRight
                        text: eqPanel.gain(Equaliser.preamp)

                        // Its own window, because it stands on the chassis. A
                        // readout needs a ground darker than both of its layers
                        // or the unlit segments out-contrast the lit ones.
                        ground: Tokens.displayBg
                        inset: Tokens.hairline * 4
                    }
                    Slot {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredHeight: Tokens.faderTravel
                        Layout.preferredWidth: Tokens.thumbWidth
                        vertical: true
                        from: -12; to: 12
                        origin: 0
                        detent: 0
                        ticks: 5
                        value: Equaliser.preamp
                        onMoved: function(to) { Equaliser.preamp = to }
                    }
                    Legend { Layout.alignment: Qt.AlignHCenter; text: qsTr("pre") }
                }

                // A scored line, not a Controls separator: one hairline in the
                // bevel colour is what divides two areas of a moulded chassis.
                Rectangle {
                    Layout.fillHeight: true
                    Layout.preferredWidth: Tokens.hairline
                    color: Tokens.shellEdge
                }

                Repeater {
                    model: 10
                    delegate: ColumnLayout {
                        id: band
                        required property int index
                        spacing: Tokens.padRow

                        Readout {
                            Layout.alignment: Qt.AlignHCenter
                            face: Tokens.readoutNumeric
                            size: Tokens.sizeLegend
                            ghost: "-88"
                            alignment: Text.AlignRight
                            text: eqPanel.gain(Equaliser.bands[band.index])
                            ground: Tokens.displayBg
                            inset: Tokens.hairline * 4
                        }
                        Slot {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredHeight: Tokens.faderTravel
                            Layout.preferredWidth: Tokens.thumbWidth
                            vertical: true
                            from: -12; to: 12
                            // Flat is the origin and the detent both: the lit
                            // run reports a departure from flat rather than an
                            // amount of something, and flat is the position the
                            // control is returned to and cannot be found by eye.
                            origin: 0
                            detent: 0
                            ticks: 5
                            value: Equaliser.bands[band.index]
                            onMoved: function(to) { Equaliser.setBand(band.index, to) }
                        }
                        Legend {
                            Layout.alignment: Qt.AlignHCenter
                            text: Equaliser.bandLabels()[band.index]
                        }
                    }
                }
            }
        }

        // ---- play order and output --------------------------------------
        // Two slim plates rather than one. The controls at either end of this
        // row do different jobs — shuffle and repeat decide what plays next,
        // balance decides what comes out — and a single plate spanning both
        // would be mostly empty in the middle, which is a worse use of a
        // surface than leaving the chassis showing between two modules.
        RowLayout {
            visible: !window.compact
            Layout.fillWidth: true
            spacing: Tokens.gapSection

            PanelSection {
                recessed: false
                title: qsTr("play order")
                Layout.preferredWidth: orderRow.implicitWidth + Tokens.padSection * 2
                Layout.preferredHeight: orderRow.implicitHeight + Tokens.padSection * 2

                RowLayout {
                    id: orderRow
                    anchors.fill: parent
                    anchors.margins: Tokens.padSection
                    spacing: Tokens.gapControl

                // Settings, not actions, so they are switches and not buttons —
                // F-040 names the cycling buttons that used to be here as exactly
                // what it excludes. The lever reports the state; the marks beneath
                // it are printed on the chassis and never light up.
                ColumnLayout {
                    spacing: 0
                    Legend { text: qsTr("shuffle"); font.pixelSize: Tokens.sizeLegendSmall }
                    SlideSwitch {
                        Layout.preferredHeight: Tokens.controlHeight
                        positions: [qsTr("off"), qsTr("on")]
                        current: Playlist.shuffle ? 1 : 0
                        onThrown: function(position) { Playlist.shuffle = position === 1 }
                    }
                }
                ColumnLayout {
                    spacing: 0
                    Legend { text: qsTr("repeat"); font.pixelSize: Tokens.sizeLegendSmall }
                    SlideSwitch {
                        Layout.preferredHeight: Tokens.controlHeight
                        // Three detents rather than a boolean with a special case:
                        // a three-position slide switch is an ordinary object.
                        positions: [qsTr("off"), qsTr("all"), qsTr("one")]
                        current: Playlist.repeat
                        onThrown: function(position) { Playlist.repeat = position }
                    }
                }
                }
            }

            Item { Layout.fillWidth: true }

            PanelSection {
                recessed: false
                title: qsTr("output")
                Layout.preferredWidth: outputRow.implicitWidth + Tokens.padSection * 2
                Layout.preferredHeight: outputRow.implicitHeight + Tokens.padSection * 2

                RowLayout {
                    id: outputRow
                    anchors.fill: parent
                    anchors.margins: Tokens.padSection
                    spacing: Tokens.gapControl


                // Balance is set once and left, so it stays in the mixing section
                // with the play-order switches. Volume is not, and has moved up to
                // the transport row. Both are continuous controls that are set
                // rather than watched, so both carry a printed scale.
                Legend { text: qsTr("bal") }
                Slot {
                    Layout.preferredWidth: Tokens.controlHeight * 3
                    Layout.preferredHeight: Tokens.controlHeight
                    from: -1; to: 1

                    // Centre is the origin as well as the detent: the lit run
                    // reports a departure from centre, so a control set to the
                    // middle shows no run at all, which is exactly what "centred"
                    // should look like.
                    origin: 0
                    detent: 0
                    detentRange: 0.04
                    ticks: 5
                    value: Engine.balance
                    onMoved: function(to) { Engine.balance = to }
                }
                Readout {
                    Layout.preferredWidth: Tokens.sizeLegend * 4
                    face: Tokens.readoutNumeric
                    size: Tokens.sizeLegend
                    alignment: Text.AlignRight
                    // Nothing lit when centred. A seven-segment field cannot spell
                    // "centre" — it cannot tell 5 from S — and the absence of a
                    // reading against an unlit run is the clearer statement anyway.
                    ghost: "88"
                    text: Math.abs(Engine.balance) < 0.005
                          ? ""
                          : String(Math.round(Math.abs(Engine.balance) * 100))
                    ground: Tokens.displayBg
                    inset: Tokens.hairline * 4
                }
                Legend {
                    Layout.preferredWidth: Tokens.sizeLegend
                    text: Math.abs(Engine.balance) < 0.005 ? ""
                          : (Engine.balance < 0 ? qsTr("L") : qsTr("R"))
                }
                }
            }
        }
    }

    // Native choosers, from QtQuick.Dialogs. Multi-select for files because
    // F-010 asks for individual files, whole folders and a drag-and-drop
    // selection; all three funnel into Playlist.addPaths, which expands
    // directories and filters by suffix.
    FileDialog {
        id: addFilesDialog
        title: qsTr("Add files")
        fileMode: FileDialog.OpenFiles
        nameFilters: [qsTr("Audio files (*.flac *.mp3 *.ogg *.oga *.opus *.m4a *.aac *.wav *.aiff *.aif *.wv *.mpc)"),
                      qsTr("All files (*)")]
        onAccepted: Playlist.addPaths(selectedFiles)
    }

    FolderDialog {
        id: addFolderDialog
        title: qsTr("Add folder")
        onAccepted: Playlist.addPaths([selectedFolder])
    }

    FileDialog {
        id: openPlaylistDialog
        title: qsTr("Open playlist")
        nameFilters: [qsTr("Playlists (*.m3u *.m3u8 *.pls)"), qsTr("All files (*)")]
        onAccepted: Playlist.loadFrom(selectedFile)
    }

    FileDialog {
        id: savePlaylistDialog
        title: qsTr("Save playlist")
        fileMode: FileDialog.SaveFile
        defaultSuffix: "m3u8"
        nameFilters: [qsTr("Extended M3U (*.m3u8 *.m3u)"), qsTr("PLS (*.pls)")]
        onAccepted: Playlist.saveTo(selectedFile)
    }

    FileDialog {
        id: eqfFileDialog
        title: qsTr("Import Winamp equaliser preset")
        nameFilters: [qsTr("Winamp presets (*.eqf)"), qsTr("All files (*)")]
        onAccepted: Equaliser.importEqf(selectedFile)
    }

    // Controls' Dialog for what a dialog must get right — modality, focus,
    // Escape, centring — and nothing of its look: every part it would draw
    // from the style is replaced with the panel's own, as PanelMenu does with
    // Popup. The scrim is a token colour too, not the style's grey. IMP-017.
    Dialog {
        id: savePresetDialog
        anchors.centerIn: parent
        width: Tokens.controlHeight * 10
        modal: true
        padding: Tokens.padSection

        header: null
        footer: null
        background: PanelSection { recessed: false }
        Overlay.modal: Rectangle {
            color: Tokens.displayBg
            opacity: 0.6
        }

        onOpened: { presetName.text = ""; presetName.edit() }
        onAccepted: {
            if (!Equaliser.saveUserPreset(presetName.text))
                errorBanner.show(qsTr("A preset needs a name without a slash in it."))
        }

        // A child, not `contentItem:`, so the id inside it does not stop the
        // content being deferred. The dialog sizes itself from its one child.
        ColumnLayout {
            anchors.fill: parent
            spacing: Tokens.gapControl

            Legend { text: qsTr("save preset") }

            EntryField {
                id: presetName
                Layout.fillWidth: true
                placeholder: qsTr("preset name")
                onAccepted: savePresetDialog.accept()
            }

            RowLayout {
                spacing: Tokens.gapControl
                Item { Layout.fillWidth: true }
                PanelButton {
                    text: qsTr("cancel")
                    onClicked: savePresetDialog.reject()
                }
                PanelButton {
                    text: qsTr("save")
                    onClicked: savePresetDialog.accept()
                }
            }
        }
    }

    Connections {
        target: Equaliser
        function onImportFailed(message) { errorBanner.show(message) }
    }

    // The selection is source row numbers, so anything that changes what a
    // number names has to be answered here, whoever caused it. Sort, undo, open,
    // clear and a multi-row move all reset the model, after which no old number
    // means anything: the selection goes. Inserts, single removals and single
    // moves keep their rows, so the numbers are carried across instead. Answered
    // per call site, sort and undo were missed and remove then deleted tracks
    // nobody had selected (BUG-036).
    Connections {
        target: Playlist

        function onModelReset() {
            window.selection = []
            window.anchorRow = -1
            window.cursorRow = -1
        }

        function onRowsInserted(parent, first, last) {
            const count = last - first + 1
            window.remapSelection(r => r >= first ? r + count : r)
        }

        function onRowsRemoved(parent, first, last) {
            const count = last - first + 1
            window.remapSelection(r => r < first ? r : (r > last ? r - count : -1))
        }

        function onRowsMoved(parent, start, end, destination, row) {
            const count = end - start + 1
            window.remapSelection(r => {
                if (r >= start && r <= end)
                    return r - start + (row > start ? row - count : row)
                if (row > end && r > end && r < row)
                    return r - count
                if (row < start && r >= row && r < start)
                    return r + count
                return r
            })
        }
    }

    DropArea {
        anchors.fill: parent
        onDropped: function(drop) {
            if (drop.hasUrls)
                Playlist.addPaths(drop.urls)
        }
    }
}
