// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Shane Hartley
//
// The meter display: five modes over one texture and one meter source, cycled
// by clicking (F-033). Each mode is a fragment shader reading the same N×1
// texture; switching hides one and shows another, which is why it cannot drop
// a frame or interrupt anything.
//
// Its own file rather than part of Main.qml because tests/frame_bench renders
// it offscreen at 3840x2160 to answer AV-002's resolution clause. A benchmark
// over a *copy* of the shaders would measure whatever the copy had drifted
// into, and would go on reporting a pass after the real display had changed.

// Delegates here read ids from outside themselves, so they are bound to the
// context they are created in, and their roles come only from required
// properties. That lets the compiler resolve those lookups. IMP-015.
pragma ComponentBehavior: Bound

import QtQuick
import Ferrolux

// A well like every other, rather than a rectangle that happens to be the same
// colour as one. It carried literal hex and a literal radius from before the
// token set existed — which meant a theme could change every surface on the
// panel except the one the meters sit in.
PanelSection {
    id: meterPanel
    recessed: true

    // Band values, resident on the GPU. Draws nothing itself — it
    // exists to be sampled, and builds its texture during scene graph
    // synchronisation rather than when painted.
    MeterTexture {
        id: meterTexture
        source: Meters
        visible: false
        width: 1
        height: 1
    }

    // Spectrum bars, upright or reflected about the centre line. One
    // shader serves both: the mirrored form is the same bar logic over
    // a folded height coordinate.
    ShaderEffect {
        anchors.fill: parent
        anchors.margins: 4
        visible: Meters.mode === "spectrum" || Meters.mode === "spectrum-mirror"

        property variant source: meterTexture
        property real bandCount: Meters.bandCount
        property real gap: Visuals.spectrumGap
        property real capThickness: Visuals.spectrumCap
        property real mirrored: Meters.mode === "spectrum-mirror" ? 1.0 : 0.0
        property color barColour: Tokens.readout
        property color barColourLow: Tokens.readoutDim
        property color capColour: Tokens.readoutPeak

        fragmentShader: "qrc:/qt/qml/Ferrolux/qml/shaders/spectrum.frag.qsb"
    }

    // The same bands as the bar display, read as a continuous curve and
    // shaded in contour steps. Sampling between band centres is what
    // the texture's linear filtering was for.
    ShaderEffect {
        anchors.fill: parent
        anchors.margins: 4
        visible: Meters.mode === "flame"

        property variant source: meterTexture
        property real bandCount: Meters.bandCount
        property real ranks: Visuals.flameRanks
        property real frontHeight: Visuals.flameFront
        property real backHeight: Visuals.flameBack
        property real parallax: Visuals.flameParallax
        property real softness: Visuals.flameSoftness
        // A bound, not a look: it lets the shader dismiss an empty
        // pixel without sampling the texture. See BUG-016.
        property real ceiling: Meters.ceiling
        // Six-digit hex, deliberately. Qt reads an eight-digit colour as
        // #AARRGGBB — alpha *first* — not the #RRGGBBAA that most tools
        // emit, so "#e98b48ff" is not a light orange with full alpha but
        // a 91%-opaque purple. Leaving the alpha off avoids the question.
        property color frontColour: Tokens.flameFront
        property color backColour: Tokens.flameBack

        fragmentShader: "qrc:/qt/qml/Ferrolux/qml/shaders/flame.frag.qsb"
    }

    // Stereo VU: two needles, one shader instantiated per channel.
    Row {
        id: vuRow
        anchors.fill: parent
        anchors.margins: 4
        spacing: 6
        visible: Meters.mode === "vu"

        Repeater {
            model: 2
            delegate: ShaderEffect {
                required property int index
                // From the Row rather than from the panel less its margins
                // and spacing written out again, which repeated them.
                width: (vuRow.width - vuRow.spacing) / 2
                height: vuRow.height

                property real deflection: Meters.vu[index]
                property real peakIndicator: Meters.peakIndicators[index]
                property real aspect: width / Math.max(1, height)
                // The face the needle swings against is the well it sits in,
                        // so it follows the theme. Literal hexadecimal here
                        // meant a dark chassis would have arrived with one
                        // component still painted for the light one. Four
                        // pale tints remain literal; see IMP-006.
                        property color faceColour: Tokens.displayBg
                property color inkColour: Tokens.readoutDim
                property color needleColour: Tokens.readoutPeak
                property color overColour: Tokens.readout

                fragmentShader: "qrc:/qt/qml/Ferrolux/qml/shaders/vu.frag.qsb"
            }
        }
    }

    // Segmented peak ladder. The lit run follows the ballistic level and
    // the marked segment follows the faster peak indicator, which is the
    // pairing a hardware ladder shows.
    ShaderEffect {
        anchors.fill: parent
        anchors.margins: 4
        visible: Meters.mode === "ladder"

        // The lit run follows the ballistic level and the marked
        // segment is its held maximum, which is the arrangement a
        // hardware ladder shows. Driven by sample peak instead it would
        // sit near full on any modern master — correct, and useless.
        //
        // 0 VU lands at 80% of the ladder, so the hot segments above it
        // mean "over reference" rather than merely "loud".
        property real levelLeft: Math.min(1, Meters.vu[0] / 1.25)
        property real levelRight: Math.min(1, Meters.vu[1] / 1.25)
        property real peakLeft: Math.min(1, Meters.channelPeaks[0] / 1.25)
        property real peakRight: Math.min(1, Meters.channelPeaks[1] / 1.25)
        property real segments: Visuals.ladderSegments
        property real overFrom: Visuals.ladderOver
        property color offColour: Tokens.segmentOff
        property color onColour: Tokens.readout
        property color overOnColour: Tokens.segmentOver
        property color capColour: Tokens.readoutPeak

        fragmentShader: "qrc:/qt/qml/Ferrolux/qml/shaders/ladder.frag.qsb"
    }

    // Mode name, shown briefly after a change so a click has an answer.
    // Text rather than Controls' Label: this file is the only part of the
    // harness Phase 5 keeps, and a plain item is one less thing to unpick when
    // the panel replaces the surrounding window. It also lets frame_bench
    // render the display without instantiating a Controls style.
    Text {
        id: modeLabel
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 6
        color: Tokens.readoutDim
        font.family: Tokens.readoutText
        font.pixelSize: Tokens.sizeLegendSmall
        text: Meters.mode
        opacity: 0
        Connections {
            target: Meters
            function onModeChanged() { modeLabel.opacity = 1; modeFade.restart() }
        }
        Timer {
            id: modeFade
            interval: 1400
            onTriggered: modeLabel.opacity = 0
        }
        Behavior on opacity { NumberAnimation { duration: 250 } }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: Meters.cycleMode()
    }
}
