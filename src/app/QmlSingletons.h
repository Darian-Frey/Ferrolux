// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Shane Hartley
//
// app/QmlSingletons.h — the objects QML talks to, declared as QML singletons.
//
// They were context properties, set on the root context in `main()`. A context
// property has no type that qmllint or the QML compiler can see, so every line
// of QML that reads one was unchecked — 108 of qmllint's 109 "Unqualified
// access" warnings — and a misspelt property on one was a silent `undefined`
// at run time, on whichever path reached it. IMP-019.
//
// Declared here, as `QML_FOREIGN` wrappers, rather than with `QML_ELEMENT` on
// the classes themselves, so that `core/`, `library/`, `meters/` and `ui/` stay
// as they were: none of them includes anything from QtQml, and none needs to
// know it is shown in QML at all. `app/` is already the one module allowed to
// know about every other, which is the knowledge this file needs.
//
// The objects are not the engine's. `Player` owns five of them and `main()`
// the other two, and every one outlives the engine, so each factory below
// returns the existing object with C++ ownership. Left to its default, the
// engine would delete them when it was destroyed, and they would then be
// deleted a second time by their owners.
//
// The names are the ones the context properties had, so no QML changed for
// this: `Engine.state` reads as it did, and now resolves to a type.

#pragma once

#include <QJSEngine>
#include <QQmlEngine>
#include <QThread>
#include <qqmlintegration.h>

#include "core/Engine.h"
#include "core/Equaliser.h"
#include "library/PlaylistFilter.h"
#include "library/PlaylistModel.h"
#include "meters/MeterSource.h"
#include "ui/ThemeTokens.h"
#include "ui/VisualSettings.h"

namespace ferrolux::app::qml {

// The factory every wrapper shares. One instance, set by `main()` before the
// QML is loaded; one engine, the one that first asks; and C++ ownership, so the
// engine never deletes what it was lent.
template <typename T>
T *lend(T *instance, QJSEngine *engine)
{
    Q_ASSERT_X(instance, "QmlSingletons", "a singleton was read before main() set it");
    Q_ASSERT(engine->thread() == instance->thread());
    QJSEngine::setObjectOwnership(instance, QJSEngine::CppOwnership);
    return instance;
}

struct EngineSingleton
{
    Q_GADGET
    QML_FOREIGN(ferrolux::core::Engine)
    QML_NAMED_ELEMENT(Engine)
    QML_SINGLETON
public:
    inline static ferrolux::core::Engine *instance = nullptr;
    static ferrolux::core::Engine *create(QQmlEngine *, QJSEngine *engine)
    {
        return lend(instance, engine);
    }
};

struct EqualiserSingleton
{
    Q_GADGET
    QML_FOREIGN(ferrolux::core::Equaliser)
    QML_NAMED_ELEMENT(Equaliser)
    QML_SINGLETON
public:
    inline static ferrolux::core::Equaliser *instance = nullptr;
    static ferrolux::core::Equaliser *create(QQmlEngine *, QJSEngine *engine)
    {
        return lend(instance, engine);
    }
};

struct PlaylistSingleton
{
    Q_GADGET
    QML_FOREIGN(ferrolux::library::PlaylistModel)
    QML_NAMED_ELEMENT(Playlist)
    QML_SINGLETON
public:
    inline static ferrolux::library::PlaylistModel *instance = nullptr;
    static ferrolux::library::PlaylistModel *create(QQmlEngine *, QJSEngine *engine)
    {
        return lend(instance, engine);
    }
};

struct PlaylistViewSingleton
{
    Q_GADGET
    QML_FOREIGN(ferrolux::library::PlaylistFilter)
    QML_NAMED_ELEMENT(PlaylistView)
    QML_SINGLETON
public:
    inline static ferrolux::library::PlaylistFilter *instance = nullptr;
    static ferrolux::library::PlaylistFilter *create(QQmlEngine *, QJSEngine *engine)
    {
        return lend(instance, engine);
    }
};

struct MetersSingleton
{
    Q_GADGET
    QML_FOREIGN(ferrolux::meters::MeterSource)
    QML_NAMED_ELEMENT(Meters)
    QML_SINGLETON
public:
    inline static ferrolux::meters::MeterSource *instance = nullptr;
    static ferrolux::meters::MeterSource *create(QQmlEngine *, QJSEngine *engine)
    {
        return lend(instance, engine);
    }
};

struct ThemeSingleton
{
    Q_GADGET
    QML_FOREIGN(ferrolux::ui::ThemeTokens)
    QML_NAMED_ELEMENT(Theme)
    QML_SINGLETON
public:
    inline static ferrolux::ui::ThemeTokens *instance = nullptr;
    static ferrolux::ui::ThemeTokens *create(QQmlEngine *, QJSEngine *engine)
    {
        return lend(instance, engine);
    }
};

struct VisualsSingleton
{
    Q_GADGET
    QML_FOREIGN(ferrolux::ui::VisualSettings)
    QML_NAMED_ELEMENT(Visuals)
    QML_SINGLETON
public:
    inline static ferrolux::ui::VisualSettings *instance = nullptr;
    static ferrolux::ui::VisualSettings *create(QQmlEngine *, QJSEngine *engine)
    {
        return lend(instance, engine);
    }
};

} // namespace ferrolux::app::qml
