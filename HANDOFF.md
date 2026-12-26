# Handoff

Last updated 26 December 2026.

## State

**Public for ages 16+ since 26 December** (place 133815615409156, universe 10794811454), with the owner's yes. **Publishing over this place now changes the live game. Ask first.** Genre Sports & Racing / Racing. Rated **Moderate**: Violence (Repeated/Mild), because cars hit walls, and Unplayable gambling content, because of Monaco's casino building (`make.casino` in `Sights.luau`); removing it and answering again should give Mild. Under-16s cannot play: that needs the 1,000 Robux fee (or Plus/Premium) and 100 engaged 16+ players. The partner and team names are still the real ones, which `NOTICE.md` warns about. Sections below that call the game private are older.

All eight labs, driving, saving and all 25 circuits are written, and `build/AERO.rbxl` is built. The code is on GitHub (Jonathanishere1/aero-roblox, public).

### The realism pass (finished 24 December)

The owner asked for near-realistic cars and for everything to look less AI generated.

- Cars: finer models for all 11 teams, clean paint edges, and carbon, cloth, rubber, helmet and metal pictures drawn in `Assets.luau`. `Car.luau` gives paint its varnish and metal its polish.
- Shadow: Studio here draws no real-time shadows, so each car carries a painted one (`SHADE` in `Assets.luau`, `self.shade` in `Car.luau`). It fades when the car is taken apart.
- Garage: `Room.luau` replaces the grid room. Its light is low on purpose (`Stage.light("studio")`). Brighter values burn out white paint.
- Screens: neutral greys, no outlines on cards, one control strip above each 3D view (`UI.strip`, `UI.below`), figures as lists (`UI.figures`), plainer wording (`UI.why` rewrites the engine's sentences).
- Loading takes a larger share of each frame when frames are long, so a circuit no longer takes several times as long on a slow screen (`breathe` in `Assets.luau`).
- Tyres use Roblox's Rubber material and suits its Fabric. Smooth plastic shone like chrome in a low sun (`dress` in `Car.luau`).
- The saw-tooth vents along the engine cover and the cross inside the air intake are part of the Blender model, not faults.
- Rain is brighter than it was. The replay map is hidden when the view is too low for it.
- Code from before this pass: `build/before-realism/`. Going back also needs `Rig.luau` to call `Stage.floor`, and the models and textures converted again.

### The track and sky pass (finished 25 December)

The owner asked for far more detail in the tracks and the sky. Everything beside the road is an impression, not measured data.

- Land: real ground heights around every circuit (`tools/land.py`, `Land.luau`), water, fields, and hills to the horizon (`Far.luau`).
- Landmarks at 13 circuits stand at their real latitude and longitude, some far ones drawn nearer and smaller (`Sights.luau`). Shapes are simplified.
- Sky (`Sky.luau`, `Sun.luau`): the sun stands where it stands at the usual local start time on the race date, calculated from latitude and longitude. The start times are in `Sun.luau`, by hand. Clouds, haze, city glow, helicopter, birds and airship are chosen per place.
- Rain: drops, distant sheets, splashes and grey mist follow the camera. The mist colour looks odd in the code (cream) because Roblox mixes it with blue skylight; on screen it is grey.
- Road wear (`Wear.luau`): patches, trenches, old lines, floor scrapes, fretting, drains, covers, timing loops, cables and standing water. Kerbs lose paint and blacken where cars cross (`T.over` in `Road.luau`).
- Barriers and fences: blocks and beams of different ages, gates, plates and mended mesh (`Walls.luau`).
- Trees (`Flora.luau`): eight kinds, closed woods with a border of single trees, meadows with flowers. The border trees were the expensive part (2.9 million triangles at Monza before they were made lighter), so check `Flora.wood` first if a park gets slow.
- Buildings (`City.luau`): five kinds of front on pictures 24 m wide, built balconies, terraces, chimneys, roof plant.
- See-through pictures on the road need `material = Asphalt`, or they shine like plastic.
- `Detail.luau` compared seconds with milliseconds and never adapted. It now shortens the view distances when a picture takes over 15 ms.

### The real-car pass (25 December)

The owner asked for more car detail and for the parts to be those of the real 2026 cars. How it was measured, and how far to trust it, is in `tools/cars/MEASURED.md`.

- Shapes: the models are now built here, by `tools/cars`, team by team from side-on photographs of the real cars: nose, wing plates, floor boards, inlets, sidepods, cooling openings, engine cover, fin and rear wing. Good to 2 or 3 cm from the side. Widths and hidden faces are impressions.
- Wheels: nine spoke and cover designs with the painted rings, collars and nut colours of each team (`tools/rings.py`, `WHEEL` and `NUT` in `Car.luau`).
- Suspension: Red Bull and Racing Bulls now have push rods in front, and Cadillac pull rods. The original app had these three the other way round.
- Paint: all 11 liveries drawn again after the photographs (`tools/livery.js`). `tools/names.py` reports any partner name that the bodywork would cut off, `tools/plate_names.py` any that the small fins on the front wing would hide.
- Names: every part shows its name, article and component class from the FIA 2026 rules, and what can be seen of it on the real car (`src/shared/data/Real.luau`). Facts read from photographs carry the label "Observed", not "Verified".
- The aerodynamic model still uses the original shape numbers. Only the suspension layouts and the Mercedes front flap changed there (`tools/corrections.mjs`), so the tunnel does not know the new shapes. The sizes on screen are those of the new models.
- To change a car: edit `tools/cars/aerogeo/teams.py`, then `tools/cars/build.sh <team>`, `node tools/cars/optimize.mjs <team>`, `python tools/cars/export_params.py`, `node tools/models.mjs <team>`, `python3 tools/cars/side_map.py <team>`, `node tools/textures.mjs <team>`, `python3 tools/names.py`, `tools/build.sh`. The Python that builds the models is `../aero/blender/.venv/bin/python`.

### Checked in Roblox Studio

- After the real-car pass, on 25 December: all 11 cars in the garage from the front and the back, with their new shapes and paint. 60 frames a second, 7 to 13 ms on the graphics card, about 340 draw calls and 300,000 triangles, no script errors. It drops for a second or two while another car loads. While another program rendered a video it ran at 30 to 40. The paint was corrected after that look (names behind the wing fins and on the cooling slots, silver that came out white) and the corrected cars were seen again. One change came after that and was seen only in the stand-in: smoother paint edges on the shoulders (`smooth` in `tools/livery.js`).
- Studio's light makes silver and grey paint much brighter than the stand-in does. Choose those colours in Studio, not from the test pictures.

Seen running earlier, from 24 December on, in Studio on an M1 Mac, in the small game window (about 800 by 540) that Studio leaves between its side panels:

- After the track and sky pass, on 25 December: Monaco, Spa (dry and wet), Monza, Red Bull Ring, Marina Bay, Zandvoort, Baku, Sepang and Suzuka with all of it; Albert Park, COTA, Yas Marina and Las Vegas with the sky only. 60 frames a second in every view, 7 to 12 ms on the graphics card, 400 to 780 draw calls, 440,000 to 990,000 triangles. No script errors. The other circuits were built and drawn only outside Studio.
- After the realism pass: all 11 cars from the front, and the six smaller teams' and Aston Martin's from the rear as well; all eight labs; Albert Park by day from the chase, TV, trackside, onboard and cockpit cameras; Marina Bay at night; Spa in the rain. The place starts in 4 to 5 seconds without script errors.
- A whole driven lap at Albert Park by the scripted driver (`Drive.pilot`): valid, 1:26.490, then a second lap against its own ghost.
- Cost, from Studio's own counters on that Mac: a car in the garage 4 to 5 ms of processor time a frame, 330 draw calls and 300,000 triangles; the drive 6 to 7 ms on average, 10 ms at worst, up to 455 draw calls and 376,000 triangles with the ghost. Studio reports no graphics-card time, so that part is unknown. Loading six cars in a row did not raise memory.
- Before the pass: all eight labs with their tabs, dropdowns, sliders and tables; a search on the worker threads (609 cars in 41 seconds); Silverstone in the wet and Lusail at night; the drive screen and the start of a drive. Drawing Spa took 7 to 11 ms a frame.

### Checked outside Studio only

These ran in a stand-in for Roblox (`tests/ui/fake.luau`) that runs the real client code and draws it. It is close to Roblox but it is not Roblox.

- The Luau simulation matches the original in all 21 groups of `tests/run.sh`.
- Every lab and every bottom tab opens without errors at four window sizes.
- The simulated lap is within 4 % of all 22 dry 2026 poles, 0.6 % slow on average (`tests/ui/poles.luau`). Weakest: Lusail +3.7 %, COTA +3.2 %.
- All 25 circuits build. Spa, Silverstone, Suzuka, Marina Bay and Baku were also built wet. All tests were run again after the track and sky pass and once more after the real-car pass (25 December).
- A scripted driver finishes valid laps at Albert Park, Monza and Monaco wet (25 December), and Silverstone wet (24 December). The lap is saved and reads back the same.
- Race distance, strategy search, all five development searches, diagnosis, every circuit and uncertainty finish without errors.
- Stored cars load. Damaged ones do not stop the start.
- After the real-car pass: no partner name is cut off by the bodywork (`tools/names.py`), and the lap comparison with the 2026 poles gives the same result as before.
- The server keeps data when a player leaves during a write, retries a failed write, and refuses unknown names, broken text and oversized text.

### Not checked by anyone yet

1. Driving by hand with keys, a controller or touch. Studio pauses a drive while its window is not in front, and only the scripted driver has driven a whole lap, in the stand-in and in Studio.
2. Sound. It is made from Roblox's built-in sounds and nobody has listened to it.
3. Saving. It needs a published place with API access turned on. In an unpublished place everything works but is forgotten on leaving, and the car list says so.
4. The true frame rate. Studio slows down to 15 frames a second in the background, so only the processor's work per frame was measured.
5. The labs in a full-size window in Roblox itself. The stand-in has drawn them up to 2560 wide.

`tools/open.sh` opens the place, `tools/log.sh "AERO" 20` follows its log. If Studio says it found a recovery file for AERO, press Ignore: those files are copies of earlier test builds.

## Better than the original

These live only in this version. The same faults are still in `../aero`.

- The telemetry channel "Grip balance, front over rear" was always zero. It is now calculated (`Sim.luau`).
- Brake discs cooled far too fast while driving. They now follow the simulation's equations (`Driven.luau`).
- Straight-mode wings shut above 1.2 g while driving, about 1.2 s a lap at Albert Park. They now open by the grip that is left.
- The response surface was drawn as if seen from below.
- Montreal (68) and Sepang (55) held the laps that were run. Both now hold the scheduled distance, 70 and 56, with the shortened one beside it. The Sepang figure comes from the 305 km rule, not from a published page (`tools/data.mjs`).
- The table that gives a lap its downforce at each ride height was too coarse. It was wrong by 4.8 % on average and by 48 % at worst. The finer one is wrong by 0.25 % and 1.3 % (`Sim.map`, checked by `tests/ui/table.luau`).
- The air drawn in the tunnel did not follow the ride height. Now it does (`Flow.luau`, `Tunnel.luau`).
- A searched car was solved with four passes and the main lap with six, so the same car had two lap times. Both use six now.
- The TV and trackside cameras lost a fast car for 10 to 14 % of the frames, and trackside cameras stood only at corners, up to 490 m from the car. The aim now travels with the car, and long straights have cameras of their own (`tests/ui/pan.luau`, `tests/ui/cameras.luau`).

Added: tyre heat, wear, fuel and brake heat while driving; driven laps kept and compared in Telemetry; eight more channels; the Pieces and Lap figures tabs; corner speeds, turns and sectors on the lap graphs; peak and marker values on the others; car body shapes that change with a part's specification. The tank never runs dry while driving. In the tunnel: a speed sweep, slices through the air with their figures, pressure along the wings and the floor, and the effect of one step of each setting. In the power lab: times between speeds.

## Different from the original

Not possible in Roblox:

- force feedback and raw data from a Logitech wheel
- the live airflow solve. The tunnel shows the stored airflow, scaled by the car's loads
- STL export, airflow import, and importing or exporting car files

Reduced:

- the cars have far fewer triangles than the originals, which hold over a million
- a search tries 600 cars by default and 3,000 at most (originally 1,200 and 5,000). Uncertainty runs 200 laps, 1,000 at most (originally 400 and 2,000). Players' devices run scripts slower

Not brought over:

- bare carbon, wireframe and cross-section views
- suspension links that stretch
- CSV export, chart data tables, logarithmic scales
- the stored results database. Kept laps last until the player leaves

## How it fits together

- `src/shared` is made by `tools/ts2luau.mjs` and `tools/data.mjs` from `../aero`. The corrections to the original's facts are in `tools/corrections.mjs`. `src/assets` is made by `tools/models.mjs`, `tools/textures.mjs` and `tools/flow.mjs` from the models that `tools/cars` builds.
- The server hands out models as packed text (`AeroFetch`) and stores saves (`AeroLoad`, `AeroSave`). Everything else runs on the player's device.
- `Store` holds the state, `Sim` runs the engine a slice at a time, `App` builds the labs in `Labs/`, `Stage` owns the camera, `Rig` and `Car` the cars, `Track` the circuits, `Drive` the driving.
- 1 stud is 0.28 m.

## Where things were tricky

- Roblox allows only a few changeable meshes and images at once. `Assets.finished` turns each one into fixed content as soon as it is made.
- A script that reads `getfenv` loses Luau's optimisations. One call made the searches ten times slower.
- The worker script must be stored with `Disabled`, not `Enabled`, in `Run.meta.json`.
- The drive does not start its lights until the car's models have loaded.
- A sky made from changeable images is drawn black and lights nothing. The studio uses Roblox's own `indoor512` sky and four lamps (`Stage.luau`).
- A `UIGradient` on a button also colours its text, so `UI.button` writes the word in a label of its own.
- `UI.new` scales `TextSize` for each font. Code that sets `TextSize` later has to multiply by 1.3 itself.
- Night races need strong even light: Roblox does not light a whole circuit with lamps. See `Stage.light`.
- A tab with `least` in its definition keeps that width and scrolls sideways in a smaller window. `L.wide()` tells a lab how much room it has.
- Roblox compiles scripts in a published game without native code on players' devices. One simulated candidate takes about 92 ms that way on an M1, against 42 ms with it.

## Before publishing

- The team, partner and tyre names are trademarks. See `NOTICE.md`.
- Turn on the Mesh and Image APIs in the game settings. Roblox asks for ID verification for that.
- Turn on Studio access to API services to test saving.

## Renamed to AERO (25 December 2026)
The project was called APEX. Folders, code, the place file, painted names and the desktop apps now say AERO; "apex" is left only where it means the inside of a corner. The renamed place was opened in Studio the same day: garage, wind tunnel, power unit, circuit screen, two driving views and six circuits, and `docs/preview-labs.png` and `docs/preview-circuits.png` were retaken from it. The web app now keeps saved cars in a browser database called `aero`; cars saved under the old name are still in the old `apex` database and do not show.

## More room for the car (2026-12-25)

- `App.luau` `place()`: the side panels take at most 20 % and 26 % of a small window (23.5 % on the right in a large one), and the bottom panel at most 35 % of the height. Charts that no longer fit keep a readable height and scroll.
- `App.luau` `measure()` finds how much of the 3D view the toolbar and bottom labels cover; `Stage.setOver` / `Stage.clear` pass that to every camera, so the car is centred in what is left. A label that comes and goes with the pointer needs the attribute `Loose`, or the camera will move.
- The camera follows window size until someone moves it by hand. `Stage.look` takes `long = true` for a whole car.
- Views under 520 units high: the circuit instruments show only speed, gear, revs and pedals (beside the play bar when under 350); the wind tunnel text is a tooltip at every size. The "Start the tour" and "Quiz me" buttons now sit in the garage toolbar.
- `tests/ui/smoke` takes a window size such as `960x383`, and `apart` for the taken-apart car.
- Checked with the drawn test screens only. Not yet seen in Studio, so `docs/preview-labs.png` still shows the old proportions.

## Calmer look (2026-12-25)

- Keep it this way: red is for Drive and the one main action of a panel; toolbar switches are plain words until they are on (`UI.button` with `quiet`); no divider under every row; no outlines on controls; corners of 3 or 4.
- Calculated numbers carry no label, because nearly all are; Sources says so. Estimated, verified, observed and procedural ones are still named in words.
- Lists name a team only where a part differs from the rest of the car.
- `UI.select` with `menu = true` is a list of actions (the View menus). The wind tunnel display is chosen from "Show".
- The footer shows the lap and links only; Undo appears when there is something to undo.
- Colours `C.field` (inputs) and `C.pick` (chosen) replace the loose hex values.

## Published privately (2026-12-25)

- The game is on Roblox as "AERO", private (owner and collaborators only). Place 133815615409156, universe 10794811454: https://www.roblox.com/games/133815615409156
- "Allow Mesh / Image APIs" was turned on in Experience Settings, Security, on 2026-12-25 with the owner's yes; Roblox showed no ID prompt. Checked in a Studio playtest of the cloud copy right after: the Ferrari and the garage appear, "AERO ready in 4.3 s". Not yet checked in the Roblox player itself, and only that one car and lab were looked at.
- The cloud copy takes about two minutes to open in Studio (40 MB). It says "Connecting to server..." the whole time; do not restart it.
- "Enable Studio Access to API Services" is still off, so a Studio playtest logs a DataStore error (`AeroSaves1`). Saving has to be tested in the live game, or with that switch on.
- No testers have been invited. The owner picks them (File, Invite early testers; up to 10 friends).
- `docs/preview-labs.png` was retaken in Studio with the calmer layout.

## Pictures for the Roblox page (2026-12-25)

- `docs/roblox-page/aero-thumbnail-1920x1080.png` and `aero-icon-1024.png`. Both uploaded on 2026-12-25 and past Roblox's review: icon, and the picture on the Experience Detail Page. The Home Page thumbnail (`docs/roblox-page/aero-home-1920x1080.png`, `tools/cover/scene.py -- home`) is uploaded and Active, and the page has an emoji description (saved on Roblox only).
- Rendered in Blender from the game's own car model (`build/cars`, Ferrari shape) in AERO's own paint: no team, partner or tyre names. No car in the game has this paint.
- To change them: `python3 tools/cover/livery.py`, then `~/Applications/Blender.app/Contents/MacOS/Blender -b -P tools/cover/scene.py -- cover|icon <absolute path.png> 100 96` (about a minute each; the first run ever compiles for several minutes). The letters use Titillium Web, copied from Studio to `build/cover/title.ttf`.

## The original app is gone (2026-12-25)

The owner deleted `../aero` on purpose. This folder is now the only copy of AERO's code, models and data.

- Still works: the game, and packing `src` into a place with `.tools/rojo build` (tried 25 December). `tools/ts2luau.mjs` fails, so edit the Luau in `src/shared/engine` by hand; it is the source now.
- Does not work until changed: `tools/data.mjs`, `flow.mjs`, `textures.mjs`, `models.mjs`, `inspect.mjs`, `tools/cars/build.sh`, `tools/cars/optimize.mjs`, `tests/cases.mjs` and the drawn test screens (`tests/ui/scene.html`). They took their libraries, Python or source from `../aero`. New car paint or shapes need these first.

## Bug hunt (2026-12-26)

Friends could not open the game. The cause is not in the code: Roblox reports the game as private and "unrated" (`ContextualPlayabilityUnrated`). Two things on the Creator Dashboard unblock it, both the owner's: the maturity and compliance questionnaire, and the access setting.

The whole client and server were then read for faults, small ones included, and reviewed a second time. The worst ones found:

- Saved cars never came back on the next visit and were then overwritten (`Config.luau` called a list function on a name). The version published on 25 December had this.
- The wind tunnel could stop every other lab from opening after a part was changed with the bodywork coloured.
- "Air slices" did not open on the smallest phones.
- A failed or slow load of saved data could be overwritten. Now nothing is written over a record that was not read.
- The rest: many smaller faults, such as wrong or stale texts, keys, cameras, rounding faults, leftovers between labs, and controls or captions that ran off small screens.

Second pass the same day, after the owner said a small fault was still there. Every tab, dialog, list and driving screen was drawn at the owner's own window size (1440x773, from the Roblox log) and looked at. Found and fixed:

- The garage's tour card was taller than the picture on a laptop, so "Previous" and "Next" could not be reached. It now scrolls and its buttons stay at the bottom.
- A copy of the reference car said "Reference car for every comparison. Read-only." although it can be changed. Saved copies are corrected when they load.
- Names cut a letter short: "Red Bull Racing" when fitting a part, Suzuka in both circuit lists, Barcelona-Catalunya.
- About a dozen tabs had to be scrolled sideways at that size. Charts had numbers on top of each other, and temperatures said "C" instead of "°C".
- The same corner of the same lap had one speed in the circuit lab and another in Telemetry (164 and 159 km/h in turn 2 of Albert Park). Both now search the same stretch of road.
- With another team's part fitted, the garage list cut "Front wing mainplane". It now shows the team's three letters.
- The Pause, Camera and Reset buttons could still be pressed behind the pause menu, and the menu then showed the wrong camera.
- In the cockpit the speed panel covered half of the steering wheel's own display. It is hidden there now, except on phones.
- Long numbers have a comma (12,053 rpm) and negative ones a true minus sign, through `UI.num`.
- `UI.edges` covers the strips beside a phone's notch.

Played in Studio on 26 December (view about 990x550): all eight labs, the tour, a new McLaren beside the Ferrari, the replay, the drive menu, start lights, all four cameras, pause and leave. No script errors. Throttle taps move the car.

**Published privately** on 26 December at 10:28 over the 25 December version (same place, 133815615409156). Studio reported success; the live copy has not been opened in the Roblox player since.

**Not yet done:** a full lap driven by hand, sound, and saving in the live game are still untested.

- `tests/ui/dialogs [WxH] [touch]` opens the dialogs, lists, tour, quiz and drive menu. `tests/ui/tabs WxH draw` and `tests/ui/dialogs` write each screen to `build/ui/*.html` to look at. `tests/ui/drive` also takes a window size.
- `tests/all.sh` runs every check, four at a time, in about three minutes. New: `tests/ui/fixes` (these faults), `tests/ui/saved` (cars from an earlier visit), `tests/ui/tabs WxH [touch] [compare]` (opens all 56 tabs and fails on a warning or on words that run off their panel).
- `zsh tools/build.sh` works without `../aero` again.
- For new rows of controls: `UI.rest` gives a remark the room that is left, `L.span` sizes the player, `UI.middle` keeps a message in sight, `UI.words` says "tap" on a phone.
