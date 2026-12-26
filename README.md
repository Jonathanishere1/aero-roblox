# AERO for Roblox

![AERO](docs/roblox-page/aero-thumbnail-1920x1080.png)

A Formula 1 engineering and driving game for Roblox: car models built after the real 2026 cars, all 25 circuits, eight labs and a drive mode.

An independent study project, not affiliated with Formula 1, the FIA, any team or Roblox. Team, partner and circuit names belong to their owners. See `NOTICE.md`.

## Open it

The packed place is not in this repository. Build it with [Rojo](https://rojo.space), then open the file in Roblox Studio and press Play:

```bash
rojo build -o AERO.rbxl
```

In a published game, "Allow Mesh / Image APIs" has to be on in Experience Settings, Security, or the cars stay invisible.

`docs/preview-labs.png` and `docs/preview-cars-studio.jpg` show it running in Studio.

## Controls

| In the labs | |
| --- | --- |
| Turn, move and zoom the view | drag, right-drag, scroll |
| Choose a part | click |
| Take the car apart | E |
| Labs | 1 to 8 |
| Play the lap | Space |
| Hide the panels | H |

| Driving | Keyboard | Controller |
| --- | --- | --- |
| Steer | A and D, or arrows | left stick |
| Throttle and brake | W and S, or arrows | triggers |
| Boost | Shift | A |
| Gears, when they are not automatic | Q and E | LB and RB |
| Camera | C | Y |
| Look back | B | X |
| Back on the road | R | D-pad down |
| Sound | M | |
| Pause | P | D-pad up |

Touch screens get buttons. Escape opens Roblox's own menu, so it cannot pause the drive.

## Change it

The Luau source is in `src`. The original web app that some tools and tests read from (`../aero`) no longer exists, so those do not run; the end of `HANDOFF.md` lists them. The tools are linked from `../ALPINE/.tools`, so that folder has to stay where it is, or `.tools` has to point somewhere else that has rojo, lune, luau and stylua.

| Command | What it does |
| --- | --- |
| `tools/build.sh` | translates the engine, checks every script, writes `build/AERO.rbxl` |
| `tools/cars/build.sh ferrari` | builds a team's car models again. The steps after it are in `HANDOFF.md` |
| `python3 tools/names.py` | finds partner names that the bodywork would cut off |
| `python3 tools/plate_names.py` | the same for the fins on the front wing plates |
| `tests/run.sh` | compares the Luau simulation with the original, value by value |
| `.tools/lune run tests/place` | opens the built place and checks that nothing is missing |
| `.tools/lune run tests/server` | tests saving against a slow data store that also fails once |
| `tests/ui/tracks.sh` | builds all circuits, three at a time |
| `tests/ui/par.sh "develop@evolution" "power"` | opens labs outside Studio and reports errors |
| `tests/ui/par.sh "compare small aero circuit"` | the same with two cars, in a window as small as Studio's |
| `.tools/lune run tests/ui/drive monaco 0.6` | drives a wet lap with a scripted driver |
| `.tools/lune run tests/ui/poles 1 3` | compares the laps with the 2026 poles, part 1 of 3 |
| `.tools/lune run tests/ui/pan spa 0 6` | reports how often the car leaves the picture of the replay cameras |
| `tools/open.sh build/AERO.rbxl` | opens the place in Studio |
| `.tools/lune run tools/look in.rbxl out.rbxl views.luau` | makes a test copy that steps through set views with a click |
| `.tools/lune run tests/ui/drag` | moves a slider in a tab that scrolls sideways |
| `.tools/lune run tests/ui/menus` | uses the menus in the garage and wind tunnel toolbars |

`src/shared/engine`, `src/shared/data` and `src/shared/circuits` are generated from `../aero` and should not be edited by hand. `src/shared/engine/JS.luau` and `src/shared/data/Real.luau` are the exceptions.

Read `HANDOFF.md` before working on it and `NOTICE.md` before publishing it.
