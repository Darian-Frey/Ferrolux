# Improvements

Catalogue of code-quality improvements, refactors, and architectural
changes proposed during development. Per the project workflow,
improvements are **logged here when noticed, not silently applied**
(see Maintenance Rule 8). The author decides whether to apply, defer,
or decline.

This is the dual of BUGS.md: bugs are things that are broken,
improvements are things that work but could be better.

Status vocabulary: suggested | applied | declined | deferred.
Effort vocabulary: trivial | small | medium | large.

Every entry requires a `Trade-offs:` field. An entry without one is a
feature request, not an improvement candidate, and should be rejected
at review time.

See DECISIONS.md D-011 for why this catalogue lives in the repository.

---

## Suggested

### IMP-014 `acceptance_transport`'s preroll timeout is too short for a heavily loaded machine
**Status:** suggested
**Effort:** trivial
**Found:** 2026-09-10, running the harness under load to verify BUG-027's fix
**Related:** F-001, F-002, AV-001, BUG-029

Under one spinning thread per core, the harness's first section failed once in
six runs: `prerolls to Paused` did not complete inside its 10 s spin, and the
seven checks after it in that section failed as consequences — no state, no
duration, no seek. The section opens the real audio device through PulseAudio,
and under that load the open took longer than the wait.

Not the product. The section never calls `setNextSource`, so the rehearsal
added for BUG-027 is not involved, and `stress-audio.sh` — which is designed
for load — passed in the same session with zero underruns. It is a harness
written for a quiet machine being run on a busy one, and it is logged because a
check that fails under load looks exactly like a regression to whoever runs it
next while a build is going on in another window.

**Trade-offs:** Raising the timeout to 30 s makes the failure rarer without
changing what is checked; the cost is a slower failure when preroll genuinely
breaks. Leaving it means anyone who sees this has to know it is load. Neither is
a real problem and this is logged rather than fixed because BUG-029 was the same
shape — a harness condition mistaken for a defect — and the entry is the cheaper
half of a fix.

### IMP-013 `measure-frames.sh` fails a run on one spike its own note says to disregard
**Status:** suggested
**Effort:** small
**Found:** 2026-09-09, gathering BENCHMARKS.md
**Related:** AV-002, F-031, F-032, F-033

The offscreen pass marks a mode MISSED if any frame exceeds the budget. Its
closing note says the opposite: *"A 'holds\*' there means the mean and the late
count both pass but one frame ran over budget — this loop shares the GPU with the
desktop, so a lone spike is not attributable to the shader."* The note is right
and the rule does not follow it.

Observed while taking the baseline: three sweeps of the same build, a minute
apart. Two passed. The third failed on flame, one frame at 26.592 ms out of six
hundred, against a mean of 9.271 ms and 44.4% headroom — comfortably inside
AV-002's requirement on every figure except the one that decides the verdict.

This is the same reasoning F-033 already had to work out for itself: a rate is
not a cause, and on a machine sharing a GPU with a compositor the background
drops one or two frames in twenty seconds regardless. `verify-mode-switch.sh`
answers it by attributing drops to the event under test and reporting the run's
total as a note; `measure-frames.sh` has no event to attribute to, so it would
need a different rule — a small number of late frames tolerated, or a percentile
rather than a maximum.

**Trade-offs:** A tool that fails intermittently on correct code is a tool people
stop running, which is what BUG-029 cost the desktop harness. Against that,
loosening a pass rule is exactly how a real regression gets absorbed, and the
maximum is the figure that would catch a shader with a pathological worst case —
BUG-016's flame at 26.9 ms mean was found by this tool being strict. The
replacement needs to keep that. Doing nothing is defensible: the run can simply
be repeated, and a reader who knows to repeat it loses nothing. The cost is that
nobody who has not read this entry knows to.

### IMP-012 The gapless handover costs milliseconds on a streaming thread, and nothing bounds it
**Status:** suggested
**Effort:** large
**Found:** 2026-09-07, implementing AV-001's detection
**Related:** AV-001, F-005, F-030, D-002

`aboutToFinish` answers `about-to-finish` by writing the next URI with
`g_object_set`. That call is measured at **2.0 ms on an idle machine and 4.2 ms
under load**, against 4.6 µs for everything the application does around it. It
runs on a streaming thread, which is the thread AV-001 exists to keep clear.

Nothing here is wrong. It is the documented way to do gapless playback in
GStreamer, `playbin3` is entitled to spend that time setting up the next source,
and the sink did not underrun in either condition — the ring buffer is deep
enough to cover it. The concern is that **no part of that sentence is under this
project's control.** The margin is whatever the sink's buffer happens to be, the
cost is whatever `playbin3` does with a URI, and the measurement says the cost
more than doubles when the machine is busy. A slower machine, a smaller buffer,
a source that needs a network round trip to open, and the same code starves the
device.

What could be done, in ascending order of cost:

- **Nothing, and watch it.** `tools/stress-audio.sh` now prints the figure on
  every run, so a change that doubles it again is visible rather than inferred.
  This is the current position.
- **Warm the next source before the handover**, so that whatever `g_object_set`
  does is already done. There is no supported way to ask `playbin3` for this;
  it would mean pre-rolling a second pipeline, which is most of a hand-built
  gapless implementation.
- **Stop using `playbin3`.** A hand-built `uridecodebin` chain would put the
  handover under this project's control and its timing under this project's
  measurement. That reverses D-002, and D-002 was taken for good reasons.

**Trade-offs:** The first option accepts a risk on hardware slower than the
reference machine, in exchange for keeping the pipeline that D-002 chose and the
gapless behaviour F-005 needs. The second and third both trade a substantial
amount of new code — and every failure mode that comes with owning a pipeline —
against a margin that is currently, on the evidence, sufficient. Doing either
now would be optimising against a symptom nobody has observed; the reason to log
it is that if the symptom ever is observed, it will be an intermittent dropout
on somebody else's machine, and this entry is what turns a week of investigation
into an afternoon.

## Applied

### IMP-019 The C++ objects reach QML as context properties, so no tool can check a line that uses them
**Status:** applied
**Effort:** medium
**Found:** 2026-12-23, applying IMP-015
**Related:** IMP-015, BUG-023

`main.cpp:225-231` hands QML seven objects with `setContextProperty`: `Engine`,
`Playlist`, `PlaylistView`, `Equaliser`, `Meters`, `Theme` and `Visuals`.
`frame_bench` sets three of them (`Meters`, `Theme`, `Visuals`) the same way.
A context property has no type that qmllint or the QML compiler can see, so
every read of one is an "Unqualified access". After IMP-015 that is 108 of
qmllint's 109 such warnings: `Engine` 22, `Playlist` 21, `Meters` 21,
`Visuals` 19, `Equaliser` 17, `Theme` 6 and `PlaylistView` 2. The one left
over is `Binding`, unresolved because `qml6-module-qtqml` is not installed.

The cost is more than noise. Nothing checks a property name or a method's
arguments on those objects before the line runs. A misspelt
`Engine.positon` is a silent `undefined` at run time, and only on the path
that reaches it. The bindings that read them also stay out of the compiler,
and those are most of the panel.

The fix is to register them as QML singletons under the same names:
`QML_ELEMENT` and `QML_SINGLETON` on each class, with a static `create()`
that returns the instance `Player` (or `main.cpp`, for `Theme` and
`Visuals`) already owns, marked `CppOwnership`. The classes' headers join
the `Ferrolux` module's sources so `qmltyperegistrar` can describe them. QML
keeps reading `Engine.state`, unchanged except that it now resolves.
`qmlRegisterSingletonInstance` would be shorter, but it is a run-time
registration and the tools would see no more than they do now.

**Trade-offs:** It touches the C++ in four modules (`core`, `library`,
`meters` and `ui`), `main.cpp` and `frame_bench`. None of those headers
includes anything from QtQml today, and afterwards each will. Ownership is the
risk: a singleton the engine believes it owns is deleted twice at exit, so each
`create()` has to set `CppOwnership`, and the exit path has to be checked
under the debug build. Against that, qmllint stops reporting 108 lines nobody reads,
and a wrong name on those objects becomes a build-time warning, not a value
that is silently undefined.

**Applied 2026-12-24**, without touching the seven classes. The trade-off
assumed `QML_ELEMENT` and `QML_SINGLETON` on each class, so every header in
`core`, `library`, `meters` and `ui` would have taken QtQml. Instead, a
`QML_FOREIGN` wrapper per object in one new header, `app/QmlSingletons.h`,
declares it under its old name. `app/` is already the module that knows all the
others. Each wrapper's `create()` returns the instance `main()` hands it before
the load, with `CppOwnership`. All seven owners are declared above the engine
in `main()`, so the engine is destroyed first. The context properties are
gone. No QML changed apart from imports.

Two things the entry did not foresee, both found on the first run, when every
singleton was undefined:

- **Qt 6.4 never ran the module's registration.** `qt_add_qml_module` generates
  `qml_register_types_Ferrolux()` and registers it to run when the engine
  resolves `import Ferrolux`. This application points the engine at the
  module's resource itself (BUG-023), so it never does: `qmlTypeId` found none
  of the seven even after the load. `main()` now calls the function, beside the
  `MeterTexture` registration that was already done by hand. The generated
  file also includes the header by bare name, so `src/app` joined the
  application's include path.
- **A type is visible only where its module is imported.** A context property
  was visible everywhere. `Tokens.qml`, `SettingsWindow.qml` and
  `Shortcuts.qml` read these objects without `import Ferrolux`, so now they
  import it.

The ownership risk was checked, not assumed. The player was started offscreen,
played, and asked to quit over MPRIS: exit status 0. With the `CppOwnership`
line removed for a moment, the same quit aborted with `free(): invalid pointer`,
status 134, which is the double delete the trade-off described.
`tools/verify-desktop.sh`, run against the debug build, passes all 30 checks,
the clean quits among them.

qmllint went from 109 unqualified accesses to 1, the `Binding` that
`qml6-module-qtqml` would resolve, and from 418 warnings in all to 282, with no
new kind. None of the 282 concerns these objects. Every property and method the
QML uses on them now resolves against the real type, so the check the entry
asked for found nothing misspelt. The build is clean, all eight CTest suites
pass, and the application runs with a playlist loaded and reports no QML error.
`frame_bench` keeps its three context properties: it loads `MeterDisplay.qml`
from the source tree without this module's registration, so for it they are
still the right mechanism. It builds, but was not run here, since it needs a
GPU and a display.

**Hand-tested 2026-12-24** on the debug build, in a window, by the user. The
themes, the settings window, transport from the buttons and the keyboard,
the playlist filter, the equaliser and its presets all work as before. The
window closed to the prompt with nothing in the log but the engine's own
lines.

### IMP-021 The playlist's drop line is coloured by the desktop palette
**Status:** applied
**Effort:** trivial
**Found:** 2026-12-24, applying IMP-020
**Related:** IMP-017, IMP-020, IMP-006, AV-005

The line that shows where a dragged selection will land (`Main.qml:631`) is
`color: palette.highlight`. That is the window's Qt palette, which comes from
the desktop and the Controls style, not from the token set. It is the only
place the QML reads `palette`. Every other colour in the window now comes
from `Tokens`, so in every theme the drop line is whatever highlight the
desktop has, typically a blue the panel uses nowhere else. Its height is
also a bare `2`, not a token metric, so unlike the rows it lands between,
it does not grow with `Tokens.scale`.

The fix is one colour and one size: a token colour, and a height in
hairlines.

**Trade-offs:** Which colour is a design decision, not a mechanical one. A
selected row is filled with `readout`, so a `readout` line beside one would
merge into it. `readoutPeak` stands apart but means "over the limit"
elsewhere. `ink` is a legend colour, not a lamp. The desktop highlight has the
one merit of differing from everything on the panel, which is what a drop
target wants. Whichever is chosen needs looking at against a selected row in
all four themes.

**Applied 2026-12-24.** The author chose `ink`. Before choosing, each candidate
was rendered offscreen in three places: between two unlit rows, at the top
edge of a selection, and between two selected rows, in ember and anodised.
`readout` vanished into a selection, as the trade-off expected.
`readoutPeak` and `readoutDim` were faint against it, the first inside a
selection and the second at its edge. The desktop highlight showed everywhere
but belongs to no theme. `ink` was the one token that showed in all three
places in both themes. Its cost is the one the trade-off named: it is the
legend colour, not a lamp's.

The height is `Tokens.hairline * 4`, not the `* 2` this entry first proposed.
`hairline` is 0.5 px in every token set, so `* 2` would have halved the line to
1 px. Four hairlines is the old 2 px at scale 1, and grows with the panel. With
that, `palette` is read nowhere in the QML.

Captured offscreen at the three positions, the line shows as a light 2 px
rule in each. The build is clean, all eight CTest suites pass, qmllint is
unchanged at 418 warnings, and the application reports no QML error.

Tried by hand on 2026-12-24 in the debug build: the line shows in ink between
unlit rows, beside a selection and inside one, each drop lands where the line
was, and it follows the theme's ink when the theme changes. The session printed
no QML error.

### IMP-020 The scrollbars are still drawn by the Controls style
**Status:** applied
**Effort:** small
**Found:** 2026-12-23, applying IMP-017
**Related:** IMP-017, AV-005, CHANGELOG.md 1.0.0

The playlist's scrollbar is `ScrollBar.vertical: ScrollBar {}` (`Main.qml:604`).
The key guide and the settings window each scroll in a `ScrollView`
(`KeyGuide.qml:43`, `SettingsWindow.qml:51`), which brings the style's
default scrollbars with it. None of the three sets a `contentItem` or
`background`, so their handles and tracks come from whichever Controls style is
in effect. The 1.0.0 changelog lists "a scrollbar" among the pieces of Controls
kept as "behaviour rather than appearance". The behaviour is Controls', but
so is the appearance: the playlist's is the most visible piece of the window
the theme does not reach, and the one a long playlist shows all the time.

IMP-017 settled the pattern: keep the Controls type for what it does, and
replace what it draws, as `PanelMenu` does with `Popup` and the save-preset
dialog now does with `Dialog`. Here that is one `PanelScrollBar.qml`, a
`ScrollBar` whose `background` is a slot well in `displayBg` and whose
`contentItem` is a raised handle in the panel's own colours, used in all three
places.

**Trade-offs:** One new component, and a visible change that wants looking at
in all four themes, and at every scale `verify-scaling.sh` covers, since a thin
handle is exactly what AV-005 warns goes wrong at 1.5×. The style's scrollbar
also decides when to show itself and how wide to be when hovered. Keeping
`ScrollBar` keeps its policy, but the hover behaviour has to be written again
or dropped.

**Applied 2026-12-24.** `qml/PanelScrollBar.qml` is built on
`QtQuick.Templates`' `ScrollBar`, not Controls', so nothing in it comes from a
style. The template provides the behaviour: dragging, paging on a click in the
slot, following the Flickable, and `active` while in use. Everything visible
is drawn in the file. The handle is the slide switch's lever turned on end,
the same moulding lit from above, darker while held. The slot is a groove a
shade darker than the well. The handle is never shorter than it is wide. It
appears and fades as the stock bar did, shown while in use and gone 450 ms
after, then faded over 200 ms, so it does not flicker between turns of the
wheel. The stock bar's widening on hover is dropped, which the trade-off
allowed. The playlist attaches it as before. The key guide and settings window
give it to their `ScrollView`s with the placement the style's own `ScrollView`
uses, and switch the horizontal bar off, since nothing scrolls sideways.

One change the entry did not foresee. The stock bar was translucent and had no
slot, so the rows showed through it. This one is opaque, and the first capture
showed it covering the last digit of every duration while it was up. The
playlist now has a `rowWidth`: the list, less a lane for the bar once there is
anything to scroll. The rows and the drop line both use it, so a programme
too short to scroll keeps its full width.

Checked offscreen. All three bars are the panel's (`PanelScrollBar_QMLTYPE`),
each on its view's right edge, 11 px wide at scale 1, with the horizontal bar
hidden. The playlist's is out while the list moves and at opacity 0 two seconds
after. In all four themes at device pixel ratios 1, 1.5 and 2, the rows stop at
675 of the list's 686 px and the handle sits in its own lane. Captured at
device resolution, the edges stay crisp as the ratio rises. Anodised's handle is
the lowest in contrast, dark grey in a darker slot, which is that theme's
slide-switch lever too. The build is clean, all eight CTest suites pass, and
the application reports no QML error. qmllint gives 13 more warnings, all in
the new file: twelve are the `Tokens` noise every file carries, and one, that
`Qt::Orientation` cannot be resolved, is the tooling's, from the same missing
type information as `Binding`. `verify-scaling.sh` was not run. It drives real
windows from the release build with one track loaded, which never shows a bar.

Tried by hand on 2026-12-24 in the debug build with an 80-entry programme: the
bar appears on the wheel and fades without flickering, the durations stop short
of it, the handle darkens when dragged and a click in the slot pages, a short
programme is back to full width with no bar, the drop line spans the rows, the
key guide and settings window scroll with the same bar, and it is visible in
all four themes. The session printed no QML error.

### IMP-018 `MouseArea` where `TapHandler` fits
**Status:** applied
**Effort:** small
**Found:** 2026-12-22, QML review
**Related:** BUG-041

`PanelButton` (`PanelButton.qml:139`) and `SlideSwitch` (`SlideSwitch.qml:106`)
use a MouseArea only for press and click; `PanelMenu` already uses TapHandler
and HoverHandler for the same job. MouseArea takes an exclusive grab and does
not combine well with Flickables or pointer handlers. `PanelButton`'s `pressed`
alias (`PanelButton.qml:33`) maps onto `TapHandler.pressed`, and
`SlideSwitch` uses only the click's x, which the tap point gives.

**Trade-offs:** Handlers are the current Qt Quick idiom and behave better inside
the settings window's ScrollView, but the swap touches two controls used all
over the panel and needs the press and cancel behaviour rechecked by hand. The
`Slot` MouseArea (BUG-041) is the stronger candidate for the same change, since
there the missing cancel handling is an actual bug.

**Applied 2026-12-23**, to the two controls the entry names. `PanelButton` and
`SlideSwitch` now use a `TapHandler`, and `pressed` still aliases onto it.
`SlideSwitch` reads the tap point from `eventPoint.position`, inside an item
that fills the track, so a click on the printed marks below it still throws
nothing. `Slot` keeps its MouseArea: BUG-041 gave it the cancel handling it
lacked, and it needs drag, not taps. The playlist's and the meter's
MouseAreas were outside this entry and are unchanged.

Two things the swap could have broken were measured against Qt 6.4.2 before
relying on them, with a small offscreen harness that sends mouse events, first
to bare handlers and then to the real components loaded from the module:

- **A long hold.** The documentation says a press held past
  `longPressThreshold` reports `longPressed` instead of a tap. In 6.4 it still
  reports `tapped` (and `longPressed` as well), so a held button still clicks,
  as it did under MouseArea. Setting the threshold to 0, the obvious way to
  switch long-press off, makes every press a long press and no press a tap, so
  the comment on the handler says to leave it alone.
- **Leaving the button.** Under the default `DragThreshold`, a pointer that
  leaves in one large step, as a quick flick does, was never seen to leave: the
  face stayed down after the release, and the next hover over the button
  reported a click nobody made. Under `WithinBounds` the press lets go the
  moment the pointer leaves, nothing stays down, and no click follows, in
  steps or in one jump. Both controls use `WithinBounds`.

That gives up the passive grab the trade-off counted in the handler's favour,
since `WithinBounds` takes the exclusive grab while the pointer is inside. A
Flickable can still take a drag from it, as it could from the MouseArea, so
the settings window's ScrollView behaves as before rather than better. One
difference from MouseArea remains, and it is the usual one for a button: a
press that slides off and back before the release is not a click.

With the real components: a quick click, a 1.5 s hold and an 8 px wobble each
click once and leave the face up; a release off the button does not click and
leaves nothing pressed; the switch throws to the third clicked. The build is
clean, all eight CTest suites pass, qmllint gives the same 405 warnings, and
the application runs with a playlist loaded and reports no QML error.

Tried by hand on 2026-12-23 in the debug build: buttons click and spring back,
a two-second hold still clicks, sliding off or flicking off a button cancels
the press with nothing left down and no click on hovering back, the settings
window's theme buttons work and it still scrolls, and both slide switches throw
to the position clicked, including from `one` straight back to `off`, while a
click on the printed marks does nothing. The session printed no QML error.

### IMP-017 `EntryField` outlived the filter field, and the save-preset dialog is drawn from a Controls style
**Status:** applied
**Effort:** small
**Found:** 2026-12-22, QML review
**Related:** CHANGELOG.md ("Nothing in the window is drawn from a Qt Quick Controls style any longer"), docs/CLAUDE.md §Status

Two halves of one loose end. `EntryField.qml` is the panel's own lit text
field, written for the playlist filter (its header names the `filter` legend).
The filter field was taken out (`Main.qml:448-451`) and `EntryField` is now
created nowhere.

Meanwhile the one place text is typed, the save-preset dialog
(`savePresetDialog`, `Main.qml:1103-1121`), is a Controls `Dialog` with
`standardButtons` and a Controls `TextField`, so its frame, buttons, field and
placeholder all come from whichever Controls style is in effect. That
contradicts the CHANGELOG line and the "nothing in the window comes from a
desktop theme" claim in docs/CLAUDE.md, at least while the dialog is open.

**Trade-offs:** Rebuilding the dialog from `PanelSection`, `PanelButton` and
`EntryField` makes the claim true, at the cost of re-implementing focus, Enter
and Escape handling and modality that `Dialog` gives for free (and `EntryField`
would need an `accepted` signal). Keeping the stock dialog is cheaper, and then
`EntryField` can be deleted and the claim narrowed to the main panel. Either
is better than a component that looks in use and a sentence that is not quite
true.

**Applied 2026-12-23**, by a third way the author chose over both of those:
keep `Dialog` for what a dialog must get right, and replace everything it would
draw. That is how `PanelMenu` already treats `Popup`, so the window now has one
rule for Controls rather than two. `savePresetDialog` keeps `modal`, Escape,
focus and centring from `Dialog`; its `header` and `footer` are `null`, its
`background` is a raised `PanelSection`, the scrim behind it is `displayBg` at
60% rather than the style's grey, and its content is a `Legend`, an
`EntryField` and two `PanelButton`s, cancel and save. `standardButtons` is gone.
`EntryField` gains an `accepted` signal for Enter and an `edit()` function,
because focus given to its Rectangle would land on the frame and no key would
reach the text.

The layout is the dialog's child rather than its `contentItem:`. Written the
other way, qmllint warned that the id inside it stopped the content being
deferred. The width is `Tokens.controlHeight * 10` (340 px at scale 1, against
the 320 literal), so it scales with the panel.

Checked offscreen with the dialog opened from a temporary timer: it is 340 by
119 and centred in the window, focus lands in the field's `TextInput`, and the
shortcut guard reads that as typing, so the single-key shortcuts stand aside
while a name is typed. The build is clean and all eight CTest suites pass. The
application reports no QML error, and qmllint gives the same 405 warnings as
before, with nothing new.

Tried by hand on 2026-12-23 in the debug build: the plate, legend, lit field
and panel buttons draw as intended over a dimmed window; the caret is in the
field on opening and typing reaches it without firing shortcuts; Enter and
`save` both save, Escape and `cancel` both close without saving, a name with a
slash shows the banner, the field is empty each time it opens, and clicks
behind the dialog do nothing. The session printed no QML error.

### IMP-016 Unused ids, one of which hides a shader property
**Status:** applied
**Effort:** trivial
**Found:** 2026-12-22, QML review
**Related:** BUG-038

Six ids are assigned and never referenced in code (some appear in comments
only): `frame` (`Main.qml:186`), `sortButton` (`Main.qml:472`), `presetField`
(`Main.qml:784`), `entry` (`PanelMenu.qml:136`), `lever` (`SlideSwitch.qml:63`)
and `glyph` (`TransportGlyph.qml:13`). The last is the one that matters: the
root's id `glyph` has the same name as the shader uniform property `glyph`
(`TransportGlyph.qml:24`), which must keep its name because ShaderEffect binds
uniforms by name (`transport.frag:31`). Inside the file `glyph` resolves to the
id, so the next edit that means the uniform will get the item.

**Trade-offs:** Removing them costs nothing and loses nothing except a name to
grab later. Leaving `TransportGlyph`'s as it is keeps a trap; renaming it to
`root` keeps an id without the clash.

**Applied 2026-12-23.** All six ids are removed; each was checked first and
none is referenced from code in its own file or any other, nor named in a
comment or another document. `TransportGlyph` keeps no id at all rather than
taking `root`, since nothing would use that either, and a comment where the id
was says why there is none, so the next person to reach for `glyph` is told
what it would shadow.

The build is clean and all eight CTest suites pass; the application runs
offscreen with a playlist loaded and reports no QML error; and qmllint, which
does not report unused ids, gives the same 405 warnings as before. Nothing
user-visible changes. Tried by hand on 2026-12-23 in the debug build: the
transport symbols, the lit Play and Pause marks, the shade button's arrow, the
playlist's play mark, the preset menu, the slide switches, the sort button and
saving a preset all behave as before, and the session printed no QML error.

### IMP-015 Delegates reach outer ids without `pragma ComponentBehavior: Bound`
**Status:** applied
**Effort:** small
**Found:** 2026-12-22, QML review (the Qt Company's `qt-qml-review` skill)
**Related:** BUG-034, BUG-044

Delegates in seven files read ids from outside the delegate, and their model
roles unqualified, without declaring `pragma ComponentBehavior: Bound`:
`Main.qml` (the playlist delegate from line 591 reads `window`, `list` and
roles such as `isCurrent`, `artist`, `title`, `duration`; the equaliser
Repeater from line 909 reads `eqPanel`), `KeyGuide.qml:73` (an inner delegate
reads the outer delegate's id), `PanelMenu.qml:122-151` (`menu.*`),
`SlideSwitch.qml:98`, `Shortcuts.qml:141`, `MeterDisplay.qml:95-96` and
`Slot.qml:159-171`. Without the pragma these lookups go through the dynamic
context, so the QML compiler cannot compile them, and they make up most of the
130 "Unqualified access" warnings qmllint reports. Most of these delegates
already declare `required` properties, so the change is mostly adding the
pragma and qualifying role reads through the delegate's id.

In `MeterDisplay.qml` the VU delegate also sizes itself from `meterPanel`
minus literal margins (8, 6) that repeat `anchors.margins: 4` and `spacing: 6`;
sizing from the Row would remove that duplication at the same time.

**Trade-offs:** Bound scope turns some lookups that work today into errors, so
every delegate in those files has to be checked, not just the ones named here;
the gain is compiled bindings and a qmllint run quiet enough to notice real
warnings in. Nothing user-visible changes either way.

**Applied 2026-12-23**, in eight files rather than seven: `SettingsWindow.qml`
has a delegate too and takes the pragma with the rest. Each file now declares
`pragma ComponentBehavior: Bound`, and every role a nested item reads goes
through its delegate's id: `row.` for the playlist's `isCurrent`,
`metadataState`, `artist`, `title` and `duration`; a new `band` id for the
equaliser's `index`; `key` in `KeyGuide.qml`; `option` in `PanelMenu.qml`. The
VU delegate in `MeterDisplay.qml` now sizes itself from the Row
(`(vuRow.width - vuRow.spacing) / 2` and `vuRow.height`), which is the same
size without the margins and spacing written out a second time.

One claim above was wrong. The pragma's lookups were 24 of the 133
"Unqualified access" warnings, not most of them: 108 of the rest are the seven
objects `main.cpp` sets with `setContextProperty` (`Engine`, `Playlist`,
`PlaylistView`, `Equaliser`, `Meters`, `Theme`, `Visuals`). A context property
is unqualified to qmllint and to the compiler whatever the delegates declare;
only registering those objects as QML singletons would change that (IMP-019).
The last one is `Binding`, unresolved for want of `qml6-module-qtqml`. (First
written as 107 of the rest; corrected 2026-12-23 when IMP-019 counted them by
name.)

qmllint went from 133 unqualified accesses to 109, all 24 of the delegates' gone
and none left but the context properties and `Binding`, and from 423 warnings in all to
405 with no new kind of warning. The build is clean and all eight CTest suites
pass, and the application runs offscreen with a playlist loaded and reports no
QML error. That run does instantiate the delegates: with one role read put back
as `model.isCurrent`, which Bound forbids, it reported `ReferenceError: model
is not defined` at once. Nothing user-visible changes, as the trade-off said.
Tried by hand on 2026-12-23 in the debug build with eight fixture tracks: the
playlist's mark, text and durations, selection and dragging, the equaliser's
readouts, sliders and labels, the VU meters, the preset menu, the key guide,
the settings window's theme buttons and the shortcuts all behave as before,
and the session printed no QML error.

### IMP-010 `platform/` has four classes and no automated coverage
**Status:** applied
**Effort:** medium
**Found:** 2026-09-06, finishing F-052
**Related:** F-015, F-050, F-051, F-052, IMP-004

`Settings`, `MprisService`, `MediaKeys`, `SingleInstance` and `CommandLine` are
between them most of Phase 6, and not one of them is touched by any of the six
suites. Every one has been verified by hand — a bus client, synthesised keysyms,
a settings round trip, four launch forms — and none of those checks will run
again unless somebody remembers to run them.

Some of it genuinely cannot be a unit test: a D-Bus service needs a session bus,
and media keys need a settings daemon. That is the same argument that made
`measure-frames.sh` and `verify-scaling.sh` tools rather than tests, and the
same answer would serve — a script that starts the player, drives it over the
bus, and asserts. The hand checks already written are most of such a script.

But part of it needs no bus at all and is the part most likely to break
silently. `CommandLine::name` and `CommandLine::mode` are a wire protocol
between two processes: if they stop round-tripping, a `--replace` from a file
manager silently becomes the bare default and the user's playlist is appended to
instead of replaced. That is a pure function over four values and wants nothing
but a test.

**Trade-offs:** The pure part is cheap but pulls `app/Player.h` and therefore
GStreamer's headers into a suite that needs neither, which is either an awkward
link or a reason to move the mapping somewhere lighter — and moving it to suit a
test is the tail wagging the dog. The scripted part costs a session bus in CI,
which the project does not have and may not want; a check that cannot run on the
build machine joins AV-002 and AV-005 as a thing people forget. Against both:
`platform/` is the layer whose failures are least visible from inside the
application, because every one of them looks like the desktop being odd.

**Applied 2026-09-07**, split the way the entry said it would have to be.

`tests/platform_test` is the part that needs nothing but the build: 28 checks
over `CommandLine`'s mapping between `Player::Open` and its wire words. The
trade-off warned that this would drag GStreamer into a suite that needs none of
it — it does not, because `core/Engine.h` forward-declares its pipeline rather
than including the headers, so the enum costs Qt and nothing else. `parse` was
changed to take its arguments instead of reaching for
`QCoreApplication::arguments()`, which is what makes the flag mapping testable
at all: `arguments()` is fixed when the application is constructed and only one
of those exists at a time. That is a function taking its input rather than a
mapping moved to suit a test.

The default is checked hardest, because it is the one that fails silently. An
unrecognised word must mean the form that does not play — otherwise a newer
instance sending a word an older one has never heard starts music at somebody,
which is BUG-015 across a process boundary.

`tools/verify-desktop.sh` is the rest: 27 checks driving a real player over the
bus — MPRIS's interfaces, properties, transport and `PropertiesChanged`; the
single-instance hand-off and each flag form; a session saved and restored; and
the settings surviving a launch byte for byte. A tool rather than a suite for
the reason AV-002 and AV-005 are, and the entry's second worry answered as far
as it can be: it needs a session bus, so a build machine without one still
cannot run it.

Two things it does that the hand checks did not. **It is hermetic** —
`XDG_CONFIG_HOME` and `XDG_DATA_HOME` point into a temporary directory, so it
cannot disturb the settings of whoever runs it. Every earlier round of this
checking altered them and had to put them back by hand, and one of those rounds
paused somebody's browser video. And **it asks the player to quit rather than
killing it**, over MPRIS, needing no display: the first draft used `pkill` and
six checks failed, because SIGTERM does not reach `aboutToQuit` and every save
happens there. The tool had reproduced a lesson already written down in
CLAUDE.md, which is the argument for encoding these checks rather than
remembering them.

Writing it also found a defect in itself worth recording: `tr -d 'int64 '`
deletes the *characters* `6` and `4`, so the position comparison was run on
mangled numbers and passed by luck. It now uses `sed`, and the restored figure
is asserted to sit at or just past the observed one rather than merely above
zero.

Eight suites, 355 checks.


### IMP-008 Media keys do nothing under a bare window manager
**Status:** applied
**Effort:** medium
**Found:** 2026-09-06, implementing F-051
**Related:** F-051, F-050, AV-005

`platform/MediaKeys` registers with a desktop settings daemon, and F-050 covers
the desktops that route media keys through MPRIS instead. Between them that is
GNOME, Cinnamon, MATE, KDE and anything built on them, on X11 and Wayland
alike. What is left over is X11 with a bare window manager — i3, openbox,
awesome and their like — where there is no daemon to register with and nothing
listening on MPRIS, so the keys do nothing at all.

The fix is the `XGrabKey` that F-051's note originally assumed, on the four
`XF86Audio` keysyms, repeated across the modifier combinations that Num Lock and
Scroll Lock produce, with an event filter to match. It is not written, and the
reason is worth stating: a global grab takes a key away from every other
application on the machine, and this one could not be tested here — the session
that would exercise it is exactly the session this was not developed on. A grab
that is wrong in a way nobody noticed does not lose a feature, it eats somebody's
keyboard.

Wayland with no daemon cannot be fixed at all: there is no global grab to make,
by design. That case is MPRIS or nothing, and it is the compositor's decision.

**Trade-offs:** A global grab is the only mechanism available, and it takes the
key from every other application on the machine for as long as Ferrolux runs —
including from a player that would have handled it better. It cannot be made
polite the way the daemon registration can, because there is nobody to hand the
key back to and no way to know who wanted it. Against that, the case it fixes
is a real one: on a bare window manager the keys currently do nothing at all.
The deciding factor is that the fix cannot be tested on any machine available
here, and an untested global grab fails by swallowing a key silently rather
than by not working.

**Worth doing when** there is a bare-WM session to test in, or a user reports it.
Not before: the failure it prevents is invisible on the machines available, and
the failure it could introduce is not.

**Applied 2026-09-07.** `platform/X11MediaKeys` grabs the four `XF86Audio`
keysyms on the root window when no settings daemon answered. It is reached only
in that case, so on an ordinary desktop it is compiled and never runs.

**The condition this was deferred against was made rather than waited for.**
"Worth doing when there is a bare-WM session to test in" — Xephyr is one: a
nested X server with no window manager and no settings daemon, on which keys can
be synthesised without any of them reaching the real session. That last point
matters as much as the first; the previous round of media-key testing paused a
browser video because global keys go wherever the daemon sends them.

**Two real defects turned up that no amount of reading would have found**, which
is the entry's own argument for not writing this blind:

1. `MediaKeys::attach` returned early when there was no session bus at all —
   before the fallback was constructed. A bare window manager frequently has no
   session bus, so the one case a global grab exists for was the one case that
   could never reach it.
2. **A grab must not be claimed and released by activity the way a registration
   is**, and the first version did exactly that, inheriting IMP-009's rule.
   Under a bare window manager there may be no manager to focus the window, and
   nothing plays until a key starts it — so "wanted" could never become true,
   and the keys did nothing at all. The distinction is real and now written
   down: letting go of a *registration* gives the keys back to another player;
   letting go of a *grab* gives them to nobody, because a session with no daemon
   has nobody to give them to. The grab is therefore held for the run.

The grab is also careful about the things a hand-written global hotkey usually
gets wrong. Every combination of the three locking modifiers is taken
separately, or the key works until somebody presses Num Lock and then silently
stops. Xlib reports a refused grab asynchronously and by default kills the
process, so an error handler catches `BadAccess` and the key is left to whoever
already holds it, with the partial grab undone rather than left behind.

Verified in the nested session with no window manager, no settings daemon and no
D-Bus: play started, next advanced twice, previous went back, stop stopped. On
the real desktop, no grab is attempted and the daemon registration is unchanged.
`find_package(X11)` is optional, so a Wayland-only or headless machine still
builds and compiles the class to a stub — confirmed by building with X11
disabled and checking the grab is absent from the binary.

Wayland with no daemon remains unfixable, by design: there is no global grab to
make, and that is the compositor's decision.


### IMP-007 SPEC.md's settings table does not say which keys exist
**Status:** applied
**Effort:** small
**Found:** 2026-09-06, gathering the keys into `platform/Settings`
**Related:** F-015, F-042, SPEC.md §Settings

The table listed twenty-seven keys with a type, a default and a note. Three of
them were not read or written by any code in the tree — `ui/geometry`,
`session/playlist` and `session/position` — and nothing in the table
distinguished them from the twenty-four that were. It is twenty-nine keys and
one such row now; see below.

Two of the three were honestly pending — `session/playlist` and
`session/position` were F-015's, and F-015 landed on 2026-09-07, bringing
`session/track` and `session/order` with it. **`ui/geometry` is the one that
remains, and it belongs to no feature entry at all**, which is why it was worth
recording rather than assuming somebody had it in hand: a documented setting
that nothing implements and nothing is committed to implementing is a promise
the file is making on the application's behalf.

That the count went from three to one without anybody checking is the argument
for the fix rather than against it. Nothing would have said so.

**Trade-offs:** A status column adds a field that has to be kept true, and a
document that lies about its own status column is worse than one that says
nothing — SPEC.md currently claims nothing, which is at least honest. A test
that walks the table cannot be fooled that way, but it couples the document's
formatting to a test, so reflowing a table breaks a build. The cheaper half is
that both fixes are small; the real cost of neither is that a reader takes the
table as a description of the program when three of its rows are a plan.

Gathering the keys into one class is what made this visible: every string in
SPEC.md §Settings is now in `platform/Settings` except those three, so the gap
is a diff rather than a memory. It also makes the table checkable, which is the
suggestion — a status column, or a check that walks the table and asserts each
key appears in `Settings`. The second would have caught BUG-019, where a key was
written on exit and never read on start.

**Applied 2026-09-07**, as the check rather than the status column — and it
turned out to want both. `tests/spec_test` parses the settings table and holds
it to the source **in both directions**: every unmarked key must be implemented,
and every key marked `**Planned.**` must *not* be. A one-way check rots in
whichever direction nobody is watching, which is how this entry came about — the
orphan count fell from three to one when F-015 landed and nothing anywhere said
so.

`ui/geometry` is the one that remained and is now marked. The marker is the
status column the trade-off was wary of, with the objection answered: a document
that lies about its own status column is worse than one that says nothing, so
the markers are checked rather than trusted.

It would have caught BUG-019 — that key was in the table, in the saving code and
absent from the restoring code, and it took a lit field on the panel before
anyone noticed.

**The coupling the trade-off warned about is real and was not argued away.**
Reflowing the settings table breaks this suite, and the failure would look like
a code problem when it is a formatting one — so the check verifies it found the
table at all, and names `SPEC.md §Settings` and the exact header row it expected
when it did not. Each of the four failure modes was provoked against a copy of
the tree before the suite was believed: an unmarked orphan, an invented key, a
stale marker, and the table renamed out from under it.

Seven suites now, 328 checks. IMP-004 landed first and made the seventh cheap.


### IMP-004 The `check()` test helper is duplicated across every suite
**Status:** applied
**Effort:** trivial
**Found:** 2026-09-02, review after Phase 3
**Related:** BUILD.md §Tests

`acceptance_transport`, `playlist_model_test`, `metadata_reader_test`,
`equaliser_test`, `meters_test` and `tokens_test` each define their own identical
`check()` and failure counter, about fifteen lines apiece. It was four suites
when this was written.

**Trade-offs:** A shared `tests/Check.h` removes the duplication but couples
every suite to one header, and each is currently a single self-contained file
that can be read start to finish without following an include. Fifteen lines
repeated a few times is cheap; the coupling is permanent. Worth doing only if
more suites appear or the helper grows beyond printing a line.

**Deferred 2026-09-02.** Trigger: a fifth test suite.

**The trigger has fired, twice.** `meters_test` arrived in Phase 4 and
`tokens_test` in Phase 5, so the helper is now copied six times rather than
four, and the shared header would be shaped by six real callers. The condition
this was deferred against no longer holds; whether to act on that is still the
author's, but it should be decided rather than left to drift — the count only
goes up.

**Applied 2026-09-07.** `tests/Check.h` holds `check`, the counter and a
`summary()` that prints the last line and returns the exit status. All six
suites use it and none defines its own; 78 lines went and 30 came back, and the
header itself is 65 — **so the saving in lines is roughly nothing, and that was
never the point.**

The point is what the copies had already done. `tokens_test`'s `check` was
missing the `std::fflush` the other five had, so a suite that aborted mid-run
lost its buffered tail — and the tail is the part naming the check it died on.
Several of these drive a real GStreamer pipeline and can abort. Nobody
introduced that difference deliberately; it is what six copies of fifteen lines
do on their own.

**What was given up** is exactly what the trade-off above named: a suite is no
longer a single file that can be read start to finish without following an
include. That was a real property and it is gone. It bought a helper that
cannot drift again, and one place to change when the output format changes —
which it will, because the count of `[pass]` lines is how the checks in this
project are counted.

The output is byte-identical: 321 checks pass in Debug and Release, and a
deliberate failure still prints its detail, reports `FAILED (2 failures)` and
exits non-zero.


### IMP-011 The window still calls itself a Phase 5 harness
**Status:** applied
**Effort:** trivial
**Found:** 2026-09-07, implementing F-043
**Related:** F-050, F-040

`Main.qml` sets the window title to `Ferrolux RS-1 — Phase 5 harness`. It was
accurate when it was written and it is what the window manager, the task
switcher and every screenshot have said since. MPRIS reports the same
application as `Ferrolux RS-1`, so the desktop is already being told two
different names for it.

"Harness" in particular stopped being true somewhere in Phase 5, when the panel
became the application rather than a scaffold around one.

**Trade-offs:** None technically — it is one string. It is logged rather than
changed because what the window should be called is a presentation decision
about the product, not a defect: `Ferrolux RS-1` matches MPRIS and the badge on
the panel, but the author may want the version, the playing track, or nothing
but `Ferrolux`. Picking one silently would be choosing on the author's behalf,
and the choice shows up in every screenshot of the project.

**Applied 2026-09-07.** The author chose `Ferrolux RS-1`: it is the badge on the
panel and what MPRIS already reports, so the desktop now has one name for one
application instead of two.

The track is deliberately *not* in the title, which was the other candidate and
is what most players do. It is already published to the shell through MPRIS
metadata, so a lock screen and a panel applet have it without the window
carrying it — and a window that renames itself every three minutes is a window
nobody can find twice in a task switcher. The panel is where the track is
displayed; the title is the desktop's handle on the application.

The secondary windows keep `Ferrolux — settings` and `Ferrolux — keys` rather
than repeating the model code. In a window list the three group under the same
first word, which is what that prefix is for.

Nothing depended on the old string: `tools/verify-scaling.sh` and
`tools/measure-frames.sh` find the window by `WM_CLASS`, not by title.


### IMP-009 Ferrolux keeps the media keys even when it is not the player being used
**Status:** applied
**Effort:** small
**Found:** 2026-09-06, reported by the author from watching the F-051 testing
**Related:** F-051, F-050

`MediaKeys::attach()` is called once at startup and the registration is renewed
only when the settings daemon restarts. The daemon gives the media keys to
whichever application registered *last*, so launching Ferrolux takes them from
whatever had them and does not hand them back until Ferrolux exits — including
when Ferrolux is idle with nothing loaded and the other application is the one
actually playing. Press play expecting the video in the browser and the silent
music player answers instead.

The convention this misses is that a media player re-registers when its window
is activated, so the most recently *used* player holds the keys rather than the
most recently *started* one. That is why the daemon takes a timestamp at all —
the ordering is meant to be maintained, not established once.

**The fix is small**: re-register on window activation, which means `MediaKeys`
needs the window it already refuses to know about. `MprisService` and `Settings`
both take one as a plain `QObject`, so the shape exists; a connection to the
window's `activeChanged` calling `attach()` again is most of it. Worth deciding
whether an idle player should re-register at all, or only one that has something
loaded — the second is friendlier and is a condition rather than a signal.

**Trade-offs:** Holding the keys unconditionally is simpler and has one
advantage worth naming — the keys always reach Ferrolux while it runs, so they
never appear to break. Claiming on activity means there are moments when a
press does not reach the player, and a user who does not know the rule will read
that as unreliable rather than as polite. The rule therefore has to be one that
can be stated in a sentence, or it is worse than the blunt version. Against
that: taking a key from an application that is actively using it is a fault the
user notices immediately and cannot diagnose, which is exactly how this was
found.

Not applied inline when first logged, per Maintenance Rule 8: it is a change to
how the application behaves towards other applications, which is the author's
call rather than a defect to be quietly corrected.

**Applied 2026-09-06**, with the author choosing that a paused Ferrolux should
keep the keys: pause is the state a player is left in when the user means to
come back, so Play should resume the music rather than something else. In
practice a browser re-registers the moment its own video starts, so this only
decides who wins when nothing else is playing.

The keys are now claimed on activity rather than on existence. `MediaKeys` takes
the window — read by property name, as `Settings` and `MprisService` already
do — and re-evaluates on three things: the engine's state, the current row, and
the window's focus.

**Reading the engine's state turned out to be insufficient, in a way that put
the original defect straight back.** A track loaded from the command line sits
at `Engine::Paused` on row 0 having never made a sound, which is the same state
as a session paused halfway through. A rule written as "playing, or paused with
a track" therefore claimed the keys at launch — the exact behaviour this entry
exists to stop. It was caught by instrumenting the decision rather than by
reasoning about it. What is remembered instead is whether playback has actually
happened since the last stop.

Verified by watching `GrabMediaPlayerKeys` and `ReleaseMediaPlayerKeys` on the
bus rather than by pressing keys, so the test could not disturb whatever else
was playing — which is how the defect was found in the first place. The
sequence: grab on launch while focused; **release** when focus moves away and
nothing has played; grab when playback starts even though still unfocused; keep
through a pause; **release** on stop.


### IMP-005 `main.cpp` owns all inter-module wiring and will not scale to Phase 6
**Status:** applied
**Effort:** medium
**Found:** 2026-09-02, review after Phase 3
**Related:** F-015, F-050, F-051, F-052, ARCHITECTURE.md §Module responsibilities

Every connection between the engine, the playlist and the metadata reader is a
lambda in `main()`. At present that is a virtue — the whole control flow is
readable on one screen, which is why it was written that way. Phase 6 adds
MPRIS2, media keys, single-instance enqueue and session restore, each of which
needs to observe and command the same objects, and the function will stop being
readable well before all four land.

A `Player` facade owning the wiring is the obvious shape, and ARCHITECTURE.md
does not currently name one.

**Trade-offs:** Introducing it now adds an indirection layer to something that
does not yet need one, and the right seams are not visible until the Phase 6
features exist to shape them — building the facade early risks designing it for
the wrong four consumers. Leaving it means Phase 6 begins with a refactor
instead of a feature. The decision is when, not whether.

**The trigger has arrived: Phase 6 is next.** `main()` has also grown since this
was written — it now restores and saves the theme, the compact state and the
inverted display alongside everything it already did. The question this entry
poses is due now rather than deferred, and the honest answer is probably that
the first Phase 6 feature should be the facade rather than MPRIS2.

**Deferred 2026-09-02.** Trigger: Phase 6, once MPRIS2 (F-050), media keys
(F-051), single-instance enqueue (F-052) and session restore (F-015) exist.
Deferred on information rather than effort — the seams a `Player` facade should
expose are not visible until those four consumers do, and a facade designed for
guesses about them would be worse than the refactor it saves. Phase 6 should
open by building it, not by discovering it is needed.

**Applied 2026-09-06**, as Phase 6's opening move rather than after the four
consumers existed. Its own text disagreed with itself on that — the deferral
condition said the trigger was Phase 6 *once* MPRIS2, media keys, enqueue and
session restore existed, while the paragraph above it said Phase 6 should open
by building the facade. The second reading was taken, on the grounds that all
four consumers already have written acceptance criteria in FEATURES.md, so the
seams could be shaped against a specification rather than against guesses; the
alternative was wiring four desktop services into `main()` and then unpicking
them.

`src/app/Player` owns the engine, the playlist, the metadata reader, the meter
source and the filter view, holds all fifteen connections between them, and
offers the transport surface MPRIS2 and the media keys both need. `main()` drops
from 378 lines to 307 and no longer contains a single `connect`.

**`app/` is a new module, and the reason it is not `core/`** is that `core/`,
`library/`, `meters/` and `ui/` include nothing from one another — verified, not
assumed — and each is testable alone because of it. Putting the facade in
`core/` would have made `core/` depend on `library/` and `meters/` and turned
"core owns the pipeline" into "core owns everything". `app/` is instead declared
to be the one module allowed to know about several peers, which is exactly what
`main()` was doing unnamed. `platform/` will call into it rather than into
`core/`, so the desktop code couples one way.

The facade adds no policy. Play order still belongs to `PlaylistModel` and the
three-second rule on `previous` still belongs to `Engine`; `Player::previous()`
calls the engine and lets the engine's own signal route back to the model,
rather than deciding anything itself. Its one piece of judgement is
`Player::Open` — what should happen to paths arriving from outside — because
that is the one question neither of the others can answer alone. Which
command-line flag selects which mode is left to F-052 and deliberately not
encoded in the names.

Verified by driving the panel under XTest, since no suite covers the wiring and
the wiring is the whole of what moved: a directory loads paused at 1 of 217,
play populates the stream format, next advances, previous after three seconds
restarts the current track rather than going back — F-002's rule intact through
the facade — pause holds and stop resets to zero. 321 checks still pass in Debug
and Release.

### IMP-006 The meter shaders carry literal colours, so a theme cannot reach them
**Status:** applied
**Effort:** small
**Noticed:** 2026-09-04, while making the meter well a `PanelSection`
**Applied:** 2026-09-05
**Related:** F-044, D-004, SPEC.md §Design tokens, CLAUDE.md §Conventions

`qml/MeterDisplay.qml` passed literal hexadecimal to its shaders. The convention
is explicit that QML uses design tokens and never literal colours, and the reason
is F-044: a variant is "a token set over the same geometry", so anything holding a
literal is geometry a variant cannot reach. Under a set that changed the lamp the
whole panel would have changed and the meters would have stayed amber.

Six were exact matches for existing tokens and were substituted directly.

**The other five turned out not to need tokens at all**, which is why this closed
without touching SPEC.md's palette. Measured in HSL against `readout`, every one
of them is the same lamp at a different hue and lightness:

| role | offset from the lamp |
|------|----------------------|
| cap, VU needle | +3°, same saturation, +0.21 lightness |
| flame far rank | +4.5°, ×1.16 saturation, +0.23 lightness |
| flame near rank | −11°, ×0.91 saturation, +0.05 lightness |
| over-reference segment | −22.6°, ×0.92 saturation, +0.02 lightness |
| unlit segment | the well with 7.5% of the lamp bled into it |

That is what a physical display does — one phosphor, driven harder or softer —
so they are derived in `qml/Tokens.qml` rather than written down. A set that
changes the lamp now gets its cap, its flame and its warning tier for free, and
no set has to specify five values that are a function of one it already has.

Fitted rather than guessed, and verified twice. Against the literals they
replace, the worst channel error over all five modes is **3/255**, which is below
what the eye resolves — the flame's two in particular were tuned by eye by the
author over several passes, and the point of fitting was to keep that work. And
with the lamp temporarily set to VFD green, the peak tier moved from 39.3° to
145.0° while the lamp moved from 36° to 142°: the offset is preserved, so the
derivation follows rather than coincides.

**Trade-offs:** A variant can no longer tune the flame independently of the lamp.
That is the intended constraint rather than a cost — the flame *is* the lamp, and
a set that could disagree with itself about what colour its display is would be a
set that eventually does. Where a future finish genuinely needs a second lamp
colour — a two-colour ladder with real red over-segments, say — that is a palette
token and a SPEC.md change, and it should be argued on its own rather than
smuggled in as a default.

### IMP-003 `PlaylistModel::moveSelection` is quadratic in the selection size
**Status:** applied
**Effort:** small
**Found:** 2026-09-02, measured during review after Phase 3
**Related:** F-011, AV-008

The method tests `rows.contains(row)` inside two passes over the whole list, so
cost grows as rows × selected. Measured on a 20,000-entry playlist moving a
10,000-row selection: **790 ms in a Debug build, 66 ms in Release.** The Debug
figure sits just inside the one-second bound the test asserts and would exceed
it on slower hardware or a larger list.

A `QSet<int>` or a `QBitArray` mask over the row range makes both passes linear.

**Trade-offs:** A mask costs one allocation of `rowCount()` bits per move, which
is nothing, but it adds a second representation of the selection that has to
stay in step with the sorted list already being used for ordering. The current
form is obviously correct on inspection, and a ten-thousand-row drag is not a
gesture anyone performs by accident. This is a real cost that may never be paid.

**Applied 2026-09-02.** A `QBitArray` over the row range replaces the membership
test against the sorted list, making both passes linear. Measured on the same
20,000-entry, 10,000-row-selection case:

| Build | Before | After |
|-------|--------|-------|
| Debug | 790 ms | **8 ms** |
| Release | 66 ms | **1 ms** |

The benchmark that motivated the entry is a permanent check, so the improvement
cannot silently regress.


### IMP-001 `MetadataReader` carries dead state and never signals completion
**Status:** applied
**Effort:** small
**Found:** 2026-09-02, review after Phase 3
**Related:** F-010, F-015, AV-008

`m_outstanding` is incremented for every batch enqueued and reset by `cancel()`,
but never decremented when a batch finishes. `idle()` is declared and emitted
only from `cancel()`, so it fires when work is abandoned and never when work is
done. Nothing consumes either, so nothing is currently wrong — but the state
reads as if completion were tracked, and the next person to want "tell me when
the playlist has finished populating" will believe it already works.

That signal has real uses coming: session restore (F-015) should not save a
playlist mid-read, and sorting by duration is meaningless until durations exist.

**Trade-offs:** Removing both is trivial and honest, but discards a hook that
Phase 6 will want and that costs little to keep. Implementing it properly means
each batch posting a completion back to the owner thread — one extra queued
invocation per 64 files, negligible against the tag reading itself, but it adds
a second cross-thread path to reason about where there is currently one.

**Applied 2026-09-02.** Each batch now carries its completion note in the same
queued invocation as its results, so a delivered batch and its bookkeeping
cannot be observed out of order, and a batch cancelled after doing its work
skips both. `idle()` fires once when every enqueued batch has reported, and
`progressChanged(completed, total)` is added for the progress reporting a large
import wants. Cancelling resets the counters rather than decrementing them by
work that will never report. Four checks cover it, including that a second run
reports once rather than firing immediately on stale counters.


## Declined

### IMP-002 `Engine::poll()` re-queries duration on every rendered frame
**Status:** declined
**Effort:** trivial
**Found:** 2026-09-02, review after Phase 3
**Related:** F-003, AV-002, ARCHITECTURE.md §Key invariants item 4

Position genuinely changes every frame; duration almost never does. `poll()`
issues both queries unconditionally, so a duration query runs sixty times a
second to return the same answer. `GST_MESSAGE_DURATION_CHANGED` already resets
the cache to −1, so the query could run only while `m_duration < 0`.

**Trade-offs:** The saving is small — a duration query is not expensive — and
the current code is robust by brute force: if an element ever fails to post
`DURATION_CHANGED` when the duration becomes known, polling still discovers it
on the next frame, whereas the conditional version would leave the row reading
`--:--` forever. Trading a self-healing property for a minor saving is only
worth it if the query proves to cost something measurable, which it has not.

**Declined 2026-09-02.** The saving is real but unmeasured and almost certainly
negligible; the property being traded away is not. Polling unconditionally means
that if any element ever fails to post `DURATION_CHANGED` when a duration
becomes known, the next frame discovers it anyway. The conditional version would
leave that row reading `--:--` for the life of the track, and the failure would
be intermittent and format-specific — the most expensive kind to diagnose.

Recorded as declined rather than left suggested so that the next reader finds
the reasoning instead of re-proposing it. Reopen only if duration polling shows
up in a profile, which would require it to cost something it currently does not.


## Deferred

*None.*

