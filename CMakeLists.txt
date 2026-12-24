# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Shane Hartley
#
# Ferrolux RS-1 — Phase 1 (transport core).
#
# Toolchain minimums come from BUILD.md, with one correction: that document
# names Qt 6.5, which is unattainable on the reference platform. See BUG-001.
# Qt 6.4 is what Phase 1 actually requires and what is enforced here.

cmake_minimum_required(VERSION 3.21)

# The one place the version is written. `main.cpp` had its own copy and the two
# disagreed for five phases — 0.1.0 here against 0.2.0 there — so a package built
# from this tree would have carried a different number from the binary inside it.
# See BUG-032. `FERROLUX_VERSION` below is how the code gets it.
project(ferrolux
    VERSION 1.0.0
    DESCRIPTION "A cassette futurism audio player for Linux"
    LANGUAGES CXX
)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

find_package(Qt6 6.4 REQUIRED COMPONENTS Core Gui Qml Quick OpenGL ShaderTools DBus)
qt_standard_project_setup()

find_package(PkgConfig REQUIRED)
pkg_check_modules(GStreamer REQUIRED IMPORTED_TARGET gstreamer-1.0>=1.20)
pkg_check_modules(TagLib REQUIRED IMPORTED_TARGET taglib>=1.12)
pkg_check_modules(GStreamerApp REQUIRED IMPORTED_TARGET gstreamer-app-1.0>=1.20)
# For `gst_type_find_helper_for_buffer`, which lets a next source be refused
# before it can damage the track playing — BUG-027. It ships with GStreamer core
# rather than as a separate package, so this adds nothing to the requirements.
pkg_check_modules(GStreamerBase REQUIRED IMPORTED_TARGET gstreamer-base-1.0>=1.20)

qt_add_executable(ferrolux
    src/main.cpp
    src/platform/CommandLine.cpp
    src/platform/CommandLine.h
    src/platform/SingleInstance.cpp
    src/platform/SingleInstance.h
    src/platform/MediaKeys.cpp
    src/platform/MediaKeys.h
    src/platform/X11MediaKeys.cpp
    src/platform/X11MediaKeys.h
    src/platform/MprisService.cpp
    src/platform/MprisService.h
    src/platform/Session.cpp
    src/platform/Session.h
    src/platform/Settings.cpp
    src/platform/Settings.h
    src/app/Player.cpp
    src/app/Player.h
    src/app/QmlSingletons.h
    src/core/Engine.cpp
    src/core/Engine.h
    src/core/StreamTimer.cpp
    src/core/StreamTimer.h
    src/core/TypeFinders.cpp
    src/core/TypeFinders.h
    src/core/Equaliser.cpp
    src/core/Equaliser.h
    src/meters/MeterSource.cpp
    src/meters/MeterSource.h
    src/meters/MeterTexture.cpp
    src/meters/RenderThreadGuard.cpp
    src/meters/RenderThreadGuard.h
    src/meters/MeterTexture.h
    src/meters/FrameTimer.cpp
    src/meters/FrameTimer.h
    src/ui/ThemeTokens.cpp
    src/ui/ThemeTokens.h
    src/ui/VisualSettings.cpp
    src/ui/VisualSettings.h
    src/library/PlaylistEntry.h
    src/library/PlaylistModel.cpp
    src/library/PlaylistModel.h
    src/library/MetadataReader.cpp
    src/library/MetadataReader.h
    src/library/PlaylistIO.cpp
    src/library/PlaylistIO.h
    src/library/PlaylistFilter.cpp
    src/library/PlaylistFilter.h
)

# RESOURCE_PREFIX is pinned rather than left to default: Qt 6.4 places QML
# resources under /<URI>/ and Qt 6.5 changed the default to /qt/qml/<URI>/, so
# an unpinned prefix makes the load path depend on the Qt version in use.
# Fragment shaders for the meter display modes, compiled to .qsb by qsb at
# build time. Requires qt6-shadertools-dev; see BUILD.md.
qt_add_shaders(ferrolux "ferrolux_meter_shaders"
    PREFIX "/qt/qml/Ferrolux"
    FILES
        qml/shaders/spectrum.frag
        qml/shaders/vu.frag
        qml/shaders/ladder.frag
        qml/shaders/flame.frag
        qml/shaders/transport.frag
)

# A QML file carrying `pragma Singleton` is only registered as one if the
# generated qmldir says so, and that comes from this source property rather than
# from the pragma. Without it the type still registers, `Tokens` still resolves
# to an object, and every property on it reads as undefined — which surfaces as
# colours failing to assign rather than as anything naming the singleton.
set_source_files_properties(qml/Tokens.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)

qt_add_qml_module(ferrolux
    URI Ferrolux
    VERSION 1.0
    RESOURCE_PREFIX /qt/qml
    QML_FILES
        qml/Main.qml
        qml/MeterDisplay.qml
        qml/Tokens.qml
        qml/Readout.qml
        qml/DisplayPanel.qml
        qml/Legend.qml
        qml/TransportGlyph.qml
        qml/PanelButton.qml
        qml/PanelSection.qml
        qml/Slot.qml
        qml/SlideSwitch.qml
        qml/PanelMenu.qml
        qml/PanelScrollBar.qml
        qml/EntryField.qml
        qml/SettingsWindow.qml
        qml/SettingRow.qml
        qml/Shortcuts.qml
        qml/KeyGuide.qml
)

# The four bundled faces (D-012) and the token sets (SPEC.md §Design tokens),
# compiled in rather than installed alongside. A panel that renders correctly
# only where its fonts happen to be installed is not resolution-independent
# chrome, it is a skin with an external dependency — and the point of D-012 was
# to remove exactly that class of surprise.
#
# Licence texts travel with the faces. They are redistributed under the SIL Open
# Font License 1.1, which requires the notice to accompany the font, and a
# notice left out of the binary is a notice that did not accompany anything.
qt_add_resources(ferrolux "ferrolux_panel_assets"
    PREFIX "/"
    FILES
        resources/fonts/DSEG7Classic-Regular.ttf
        resources/fonts/DSEG14Classic-Regular.ttf
        resources/fonts/Handjet-Panel.ttf
        resources/fonts/IBMPlexSansCondensed-Regular.ttf
        resources/fonts/OFL-DSEG.txt
        resources/fonts/OFL-Handjet.txt
        resources/fonts/OFL-IBMPlexSansCondensed.txt
        resources/themes/ferric.json
        resources/themes/anodised.json
        resources/themes/glacier.json
        resources/themes/ember.json
)

target_compile_definitions(ferrolux PRIVATE
    FERROLUX_VERSION="${PROJECT_VERSION}"
)
target_include_directories(ferrolux PRIVATE src)

# qmltyperegistrar includes each header that declares a QML type by its bare
# file name, so the directory of app/QmlSingletons.h has to be on the path too
# (IMP-019). Only app/: nothing else in src/ declares one.
target_include_directories(ferrolux PRIVATE src/app)

# IMP-008. The media-key grab of last resort, for X11 sessions with no settings
# daemon. Optional on purpose: a Wayland-only or headless machine still builds,
# and `X11MediaKeys` compiles to a stub that reports it cannot help.
find_package(X11)
if(X11_FOUND)
    message(STATUS "X11 found — media keys will fall back to a global grab")
else()
    message(STATUS "X11 not found — media keys rely on a settings daemon or MPRIS")
endif()

target_link_libraries(ferrolux PRIVATE
    Qt6::Quick
    # MPRIS2 (F-050). Only the application links it: the point of platform/ is
    # that nothing else acquires a dependency on D-Bus, and no test suite does.
    Qt6::DBus
    PkgConfig::GStreamer
    PkgConfig::GStreamerBase
    PkgConfig::TagLib
)

if(X11_FOUND)
    target_link_libraries(ferrolux PRIVATE X11::X11)
    target_compile_definitions(ferrolux PRIVATE FERROLUX_HAVE_X11)
endif()

enable_testing()

# AV-002's offscreen half. Renders qml/MeterDisplay.qml — the same file the
# application instantiates, not a copy — through QQuickRenderControl at an
# arbitrary size, with a fence after each frame so the interval is the true
# cost of one. This is what answers the 3840x2160 and 30% headroom clauses that
# a managed window on this display cannot.
#
# Not registered with ctest. It needs a GPU and a display connection, and a
# machine that has neither would report a failure that says nothing about the
# code. tools/measure-frames.sh runs it.
qt_add_executable(frame_bench
    tests/frame_bench.cpp
    src/meters/FrameTimer.cpp
    src/meters/FrameTimer.h
    src/ui/ThemeTokens.cpp
    src/ui/ThemeTokens.h
    src/meters/MeterSource.cpp
    src/meters/MeterSource.h
    src/meters/MeterTexture.cpp
    src/meters/RenderThreadGuard.cpp
    src/meters/RenderThreadGuard.h
    src/meters/MeterTexture.h
    src/ui/VisualSettings.cpp
    src/ui/VisualSettings.h
)
target_include_directories(frame_bench PRIVATE src)
target_link_libraries(frame_bench PRIVATE Qt6::Quick Qt6::OpenGL)

# The QML is loaded from the source tree rather than from a resource, so that
# editing a shader and re-running the benchmark needs no rebuild of anything
# but the shader itself.
target_compile_definitions(frame_bench PRIVATE
    FERROLUX_QML_DIR="${CMAKE_CURRENT_SOURCE_DIR}/qml"
    FERROLUX_RESOURCE_DIR="${CMAKE_CURRENT_SOURCE_DIR}/resources")

# The same shaders under the same resource prefix, so the fragmentShader paths
# inside MeterDisplay.qml resolve in this target exactly as they do in the app.
qt_add_shaders(frame_bench "frame_bench_meter_shaders"
    PREFIX "/qt/qml/Ferrolux"
    FILES
        qml/shaders/spectrum.frag
        qml/shaders/vu.frag
        qml/shaders/ladder.frag
        qml/shaders/flame.frag
)

# Phase 1 acceptance harness. Drives core/Engine headlessly against the
# criteria in ROADMAP.md Phase 1; needs two audio files passed on the command
# line, so it is registered only when FERROLUX_TEST_FLAC and
# FERROLUX_TEST_MP3 are set at configure time.
qt_add_executable(acceptance_transport
    tests/acceptance_transport.cpp
    tests/Check.h
    # F-002's next and previous cannot be exercised against `Engine` alone: play
    # order belongs to the playlist (invariant 5) and only `app::Player` holds
    # both. That is why those clauses went unverified for four phases.
    src/app/Player.cpp
    src/app/Player.h
    src/library/PlaylistFilter.cpp
    src/library/PlaylistFilter.h
    src/library/MetadataReader.cpp
    src/library/MetadataReader.h
    src/core/Engine.cpp
    src/core/Engine.h
    src/core/StreamTimer.cpp
    src/core/StreamTimer.h
    src/core/Equaliser.cpp
    src/core/Equaliser.h
    src/library/PlaylistModel.cpp
    src/library/PlaylistModel.h
    src/library/PlaylistIO.cpp
    src/library/PlaylistIO.h
    src/meters/MeterSource.cpp
    src/meters/MeterSource.h
)
target_include_directories(acceptance_transport PRIVATE src)
target_link_libraries(acceptance_transport PRIVATE Qt6::Core PkgConfig::GStreamer PkgConfig::GStreamerBase PkgConfig::TagLib)

# Phase 5 token set. Asserts that resources/themes/ferric.json still says what
# SPEC.md §Design tokens says it says, that every token qml/Tokens.qml names is
# present, and that the four faces load and report the family names the set asks
# for. Each of those is a way for the panel to go quietly wrong: a token that
# resolves to nothing draws black, and a face that fails to load substitutes a
# system font mid-readout.
# IMP-010. The parts of platform/ that need nothing but the build — which is
# CommandLine's wire protocol. The rest needs a session bus and two processes,
# and is tools/verify-desktop.sh.
qt_add_executable(platform_test
    tests/platform_test.cpp
    tests/Check.h
    src/platform/CommandLine.cpp
    src/platform/CommandLine.h
)
target_include_directories(platform_test PRIVATE src)
target_link_libraries(platform_test PRIVATE Qt6::Core)
add_test(NAME platform COMMAND platform_test)

# IMP-007. Reads the documents rather than the build: it holds SPEC.md
# §Settings and the source to each other, in both directions.
qt_add_executable(spec_test
    tests/spec_test.cpp
    tests/Check.h
)
target_include_directories(spec_test PRIVATE src)
target_link_libraries(spec_test PRIVATE Qt6::Core)
add_test(NAME spec COMMAND spec_test ${CMAKE_CURRENT_SOURCE_DIR})

qt_add_executable(tokens_test
    tests/tokens_test.cpp
    tests/Check.h
    src/ui/ThemeTokens.cpp
    src/ui/ThemeTokens.h
)
target_include_directories(tokens_test PRIVATE src)
target_link_libraries(tokens_test PRIVATE Qt6::Gui)
add_test(NAME tokens COMMAND tokens_test "${CMAKE_CURRENT_SOURCE_DIR}")

# Phase 2 playlist tests. Pure logic over URLs, so these are self-contained.
qt_add_executable(playlist_model_test
    tests/playlist_model_test.cpp
    tests/Check.h
    src/library/PlaylistModel.cpp
    src/library/PlaylistModel.h
    src/library/PlaylistIO.cpp
    src/library/PlaylistIO.h
    src/library/PlaylistFilter.cpp
    src/library/PlaylistFilter.h
)
target_include_directories(playlist_model_test PRIVATE src)
target_link_libraries(playlist_model_test PRIVATE Qt6::Core)
add_test(NAME playlist COMMAND playlist_model_test)

qt_add_executable(metadata_reader_test
    tests/metadata_reader_test.cpp
    tests/Check.h
    src/library/MetadataReader.cpp
    src/library/MetadataReader.h
)
target_include_directories(metadata_reader_test PRIVATE src)
target_link_libraries(metadata_reader_test PRIVATE Qt6::Core PkgConfig::TagLib)

qt_add_executable(equaliser_test
    tests/equaliser_test.cpp
    tests/Check.h
    src/core/Equaliser.cpp
    src/core/Equaliser.h
)
target_include_directories(equaliser_test PRIVATE src)
target_link_libraries(equaliser_test PRIVATE Qt6::Core PkgConfig::GStreamer PkgConfig::GStreamerApp)
add_test(NAME equaliser COMMAND equaliser_test)

qt_add_executable(meters_test
    tests/meters_test.cpp
    tests/Check.h
    src/ui/VisualSettings.cpp
    src/ui/VisualSettings.h
    src/meters/MeterSource.cpp
    src/meters/MeterSource.h
    src/meters/MeterTexture.cpp
    src/meters/RenderThreadGuard.cpp
    src/meters/RenderThreadGuard.h
    src/meters/MeterTexture.h
)
target_include_directories(meters_test PRIVATE src)
target_link_libraries(meters_test PRIVATE Qt6::Core Qt6::Quick)
add_test(NAME meters COMMAND meters_test)

if(FERROLUX_TEST_FLAC AND FERROLUX_TEST_MP3)
    add_test(NAME transport
        COMMAND acceptance_transport ${FERROLUX_TEST_FLAC} ${FERROLUX_TEST_MP3})
    add_test(NAME metadata
        COMMAND metadata_reader_test ${FERROLUX_TEST_FLAC} ${FERROLUX_TEST_MP3})
endif()

include(GNUInstallDirs)

install(TARGETS ferrolux
    BUNDLE  DESTINATION .
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
)

# The desktop entry and its icon. Without these the application is a binary
# somebody has to know the name of: no launcher entry, no "Open with", and on
# Wayland no icon on the window, because the compositor finds that through the
# desktop file named by `setDesktopFileName` rather than from the window itself.
#
# The icon is scalable rather than a set of rendered sizes, which is the
# project's founding argument (D-003, F-041) applied to the one asset that lives
# outside the window.
install(FILES resources/ferrolux.desktop
    DESTINATION ${CMAKE_INSTALL_DATADIR}/applications
)
install(FILES resources/icons/ferrolux.svg
    DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps
)

# ---- packaging --------------------------------------------------------------
# A `.deb` for Debian and Ubuntu derivatives, which is Phase 7's fifth
# deliverable and the thing standing between this project and somebody who has
# not installed a compiler.
#
# The version comes from `project(... VERSION ...)` like everything else, which
# is the point of BUG-032's fix: a package that said one number while the binary
# inside it said another is precisely what that bug would have produced the first
# time this file existed.
set(CPACK_PACKAGE_NAME "ferrolux")
set(CPACK_PACKAGE_VENDOR "Shane Hartley")
set(CPACK_PACKAGE_DESCRIPTION_SUMMARY "${PROJECT_DESCRIPTION}")
set(CPACK_PACKAGE_VERSION "${PROJECT_VERSION}")
set(CPACK_PACKAGE_CONTACT "Shane Hartley <shane.hartley06@googlemail.com>")
set(CPACK_RESOURCE_FILE_LICENSE "${CMAKE_CURRENT_SOURCE_DIR}/LICENSE")
set(CPACK_PACKAGE_HOMEPAGE_URL "https://github.com/Darian-Frey/Ferrolux")
set(CPACK_STRIP_FILES ON)

set(CPACK_GENERATOR "DEB")
set(CPACK_DEBIAN_PACKAGE_SECTION "sound")
set(CPACK_DEBIAN_PACKAGE_PRIORITY "optional")
set(CPACK_DEBIAN_FILE_NAME DEB-DEFAULT)

# `dpkg-shlibdeps` reads the binary and finds everything it links: Qt, GLib,
# GStreamer core, TagLib. That is most of the dependency list and none of it has
# to be maintained by hand.
set(CPACK_DEBIAN_PACKAGE_SHLIBDEPS ON)

# **What it cannot find is the part that matters most.** GStreamer plugins are
# opened at run time by the registry, not linked, so nothing in the binary
# mentions `flacparse` or `wavpackdec` and `shlibdeps` has no way to know they
# are needed. A package built without these installs cleanly, launches, shows a
# panel, and then plays nothing — the failure F-001 spent a phase on, delivered
# by the packaging rather than by the code.
#
# The sets are named rather than the individual plugins because Debian ships
# them that way. `-good` carries FLAC, Vorbis and WAV; `-bad` carries Musepack
# and WavPack; `-ugly` carries MP3; `-base` carries the analysis elements the
# meters are built on (`level`, `spectrum`) and `playbin3` itself.
set(CPACK_DEBIAN_PACKAGE_DEPENDS
    "gstreamer1.0-plugins-base, gstreamer1.0-plugins-good, gstreamer1.0-plugins-bad, gstreamer1.0-plugins-ugly, gstreamer1.0-pulseaudio | gstreamer1.0-alsa"
)

include(CPack)
