# Easy Platform Choices: design

Date: 2026-11-30
Mod: Transport Fever 3, GUI/script mod
Mockup: https://claude.ai/artifact/JvYEpRb6rSUV3JoXXBgEai (prototype + button sheet)

## Intent

When you build or edit a line in TF3, picking the right platform (terminal) at a station is fiddly. You have to zoom in close to see the platforms, and clicking a station often picks the wrong one: the wrong side of the road for a bus, the wrong track for a train. The fix is one clear button per platform on the map while the line editor is open, showing its number and the direction vehicles stop in, so the right one is one click away at normal zoom.

Prior art: the "Better Interface" mod's "Pick the right platform" feature (buttons per platform, an arrow for direction, Ctrl + click for an alternative). Its weakness, and the reason for this mod: once a line exists, moving a stop to another platform or adding a stop in the middle is hard. This mod must make editing as easy as building. No code is borrowed from that mod.

## Goals

- One button per platform for every station on screen whose carrier matches the line being built or edited: train, tram, bus, truck, ship, air (and any other station type the game exposes as terminals).
- Each button shows the game's own terminal number and, where it makes sense, an arrow for the direction vehicles stop in.
- Build a line by clicking buttons: each click adds a stop at the end.
- Edit a line with the same buttons:
  - select a stop (in the line list, or by the stop-number badge on its button);
  - click another platform at the same station to move the selected stop there (it keeps its place in the line);
  - click a platform at any other station to insert a new stop after the selected one;
  - Shift + click a platform at any station to move the selected stop there (fixes a stop on the wrong side of the road even when the two sides are separate stations);
  - Ctrl + click a platform at the selected stop's station to add or remove it as an alternative.
- Hovering a button previews the result in the line panel's preview row (the game's own). No 3D terminal highlight (not reachable by mods; the user dropped it, 2026-12-01).
- Buttons stay readable and clickable at normal zoom. When zoomed far out, a station shrinks to a pill with its platform count; hovering it opens the full row.
- Three states, clear at a glance (user's choice, 2026-12-01, look "C"): unused (neutral grey), a stop's platform (filled with the line's colour), an alternative (dark plate, 1 px outline in the line's colour, "alt"). No mark for the selected stop. A click that can't do anything shows the game's own error message saying why.
- Settings (mod params, user's request 2026-12-01): Ctrl+click on/off, Shift+click on/off (both on by default; off means a modified click acts as a plain click), and a debug log (off by default) that logs every click with the line before and after, for bug reports.

## Non-goals

- Changing how lines are saved, cancelled, validated or priced. The game's line editor does all of that.
- Waypoints, depots, signals, vehicle lists.
- Map icons outside the line editor (normal view, layers).
- A new line panel. The game's panel stays; we only feed it.

## Anti-goals (a failure even if it works)

- Any path where an error in our code blanks the game's UI or crashes the game.
- Line changes that bypass the game's in-progress edit state, so the panel and the line disagree.
- Clicks that land on the wrong platform, or hidden rules the player can't see (every action is previewed or explained in a tooltip).
- Breaking the game's own behaviour for players who don't use the buttons (normal clicking on stations must keep working).
- Copying code or assets from Better Interface or other mods.

## Constraints

- Follow `CLAUDE.md` (TF3 manual rules, GUI-modding notes, publishing rules). Notably: every Lua variable `local`; pcall everything after the hooks and render an empty layout on failure; hooks declared unconditionally and in the same order; no GUI-thread calls in `useStepStateTimer` callbacks; prefix log lines with the mod id.
- Only one replacement per recipe is active. Scramjet Line View replaces the same recipe; ours chains: it draws the earlier replacement (`_react.recipeReplace[react.GetRecipeId(recipe)]`) if there is one, else the original (verified 2026-12-01).
- GUI internals change between game builds. Pin the build we verified against in the code and the docs.
- Mod id: `kesso247_easy_platform_choices` (author prefix as in the author's other mod). Name "Easy Platform Choices" (≤32 chars). Tag `Script Mod`. English first, other languages through `strings.json` and the description policy in `CLAUDE.md`.

## Approaches

**A. Wrap the line editor's map-icon recipe (chosen).** Replace `manager_hud_util.LineVehicleManagerHudIconMaster` (game file `gui/line_vehicle_mgmt/manager_hud_util.tl`) through a `react-replacement-config`. The replacement calls the original (captured at load time with `react.CallOriginalRecipe`) and, for station icons, adds our platform button row. Buttons call the editor's own functions passed in as `CommonActionParams`. The game anchors each icon in the world for us. Trade-off: a clash with any mod replacing the same recipe, and exposure to GUI changes between builds.

**B. Our own map layer (rejected).** Draw buttons ourselves and send `api.cmd.makeLineUpdateCmd` directly. Avoids the recipe clash but has to compute screen positions itself, and its edits bypass the line the player is editing in the panel, so unsaved panel changes and ours would fight. More code, worse result.

**C. Replace the whole line-editor window (rejected).** Far larger surface, far more fragile across builds, and clashes with every mod touching the line manager.

The user picked A.

## How it works (decided)

### Where the buttons come from

Findings from the game sources (build in the install on 2026-11-30, `gui.zip`):

- While the line editor is open, `manager_window.tl` sets the map-icon master to `manager_hud_util.LineVehicleManagerHudIconMaster(hudIconParam, commonActionParams)`.
- For stations, that recipe renders `HudStationWithLineStops(commonActionParams, stationDetails, hudIconParam)`. The game creates such icons per terminal (`stationDetails.terminalIndex1` set) and per station group (`terminalIndex1` nil). Those icons already show stop-number buttons with `onClick`, so clickable buttons inside map icons are possible.
- `LineUtil.StationSelectionDetails` = `{ stationGroup, stationIndex1, station, terminalIndex1, flatStationTerminalIndex1 }`. `flatStationTerminalIndex1` is the number the game shows the player; our buttons show the same number.

Decided after the probe (build 40444, `.planning/01-probe-results.md`): far out, where the game shows one icon per station group, one row of buttons below it (a button per station/terminal pair, ordered by `flatStationTerminalIndex1`). Zoomed in, where the game shows one icon per terminal and keeps the group icon invisible, one button above each terminal's icon and stop badge, and the row is hidden. Where two terminals' icons overlap on screen (both kerbs of a bus stop), their buttons sit side by side in screen order. A station group with two station-level icons draws one row.

### When the buttons show

Builder check finding: the same map-icon recipe is used in several editor modes (`getModeState()[1]`). Decided (Claude's call):

- **SEGMENT** (a line is open in the editor): buttons on, filtered to the line's carrier, in the line's colour.
- **MOVE_STOP** (the game's own stop-move mode, entered from its stop-number buttons): buttons on (user, 2026-12-25; off before). A click on any platform moves that stop there and selects it, with or without a modifier. Off while a waypoint is moved. The game's own station click there is untouched.
- **MAIN while creating a new line** (`creatingNewLineState` true): buttons on for every station; a click calls the game's `newLine(details, …)` exactly as its own station click does, and the editor then moves to SEGMENT. Filtered by carrier once the line has one.
- **MAIN otherwise** (vehicle management) and **SEND_TO_LINE**: buttons off, to keep vehicle management uncluttered.

### What "selected stop" and "same station" mean

- **Selected stop** = the game's `{"SEGMENT", n}` state. That is the state the game itself enters when you click a stop in the line list, and it already means "insert after stop n". Our stop-number badge puts the editor in that state too (not MOVE_STOP). No selection = the editor's default insert position (end of line).
- **Same station** = same station group (`stationGroup`), which is what the player sees as one station, and the scope of the game's own alternatives and `moveStop`.

### What each button does

All edits go through the game's own `CommonActionParams` functions, never a command of our own. Note: `addStop(details, n)` inserts at position `n + 1`, so "insert after stop n" passes `n`.

| Player action | Game function |
|---|---|
| Click, no stop selected | `addStop(details, insertAtStopNumber)` with the editor's current insert position (end of line by default) |
| Click, stop n selected, other station | `addStop(details, n)`; the new stop (n + 1) becomes selected |
| Click, stop n selected, same station | `changeMainTerminal(n, stationIndex1, terminalIndex1)` |
| Click, stop n selected, on stop n's own platform (user's decision, 2026-12-01) | `removeStop(stopDetails(n))`; refused with a message when n is the line's only stop (the game would delete the line) |
| Shift + click, stop n selected, any station (user's decision, 2026-11-30) | `moveStop(stopDetails(n), details)`: the stop moves to this platform and keeps its place in the line, even when the platform belongs to another station group (e.g. kerbside stops built as two stations). With no stop selected, Shift + click acts as a plain click |
| Ctrl + click, same station as the selected stop (or the last stop if none selected) | `selectAlternativeTerminal(n, stationIndex1, terminalIndex1, add)` |
| Click stop-number badge | `switchMode({"SEGMENT", n})` |
| Hover | `addStopHoveredStationRef:set(details)` (the panel's preview row) |
| Esc | deselect (the editor's existing behaviour, kept) |

Ctrl + click on a platform at another station does nothing and shows a tooltip explaining why.

In SEGMENT n the game's own station click inserts after stop n. Ours does the same for other stations; for the same station it moves the stop instead. That difference is the point of the mod and is shown in the hover preview.

### Button content and states

- Number: `flatStationTerminalIndex1`.
- Arrow: the direction vehicles stop in, turned to follow the camera. Road and tram: from the edge of the station's network that meets the terminal's vehicle node, projected to the screen with `api.gui.camera.world2Screen` on the main thread (a tick in a wrapper of the editor window). Trains: no direction source found in the probe, so no mark (no guess). Harbours and airports: no arrow.
- Train platforms also show their length (`line_util.getTerminalLength`).
- "Can't be used": cargo/passenger mismatch with the line, or too short for the line's vehicles (the game's own `checkLineStopForVehicleOverlength`). Tooltip says which.
- States and colours: the three states above. Line colour is the `COLOR` component of the line being edited; a line not saved yet has none and uses a neutral teal. On light line colours the number and arrow are dark.

### Zoom

Full row at normal zoom; a pill with the platform count when zoomed far out (threshold chosen in the probe, ideally from the camera distance the game's own HUD uses); hover expands the pill.

### Failure handling

Everything after the React hooks is wrapped in `pcall`. On any error our part renders an empty layout and logs one prefixed line; the original icon always renders. If the original recipe's signature has changed (a new game build), the mod logs it once and renders only the original.

## Probe before building

A short in-game probe (as in the author's other mod) must confirm, on the current build:

1. The replacement of `LineVehicleManagerHudIconMaster` takes effect and the original still renders through `CallOriginalRecipe`.
2. Buttons inside the icon receive clicks (the recipe calls `react.setMouseTransparent(true)`; the game's stop-number buttons show it can work, but our nesting must be checked).
3. Which icons exist per station group vs per terminal, and where they sit on screen.
4. How to read a terminal's stopping direction for road, tram, rail, ship and air.
5. Calling `addStop`, `changeMainTerminal`, `selectAlternativeTerminal` and the stop-selection mode from our buttons updates the panel exactly as the game's own clicks do, for both new and existing lines.
6. A usable zoom signal for collapsing to pills.

## Left to the builder

- File layout under `content/` and the exact recipe/stylesheet names (our own class prefix).
- Colours and spacing in the game's stylesheet system, matching the mockup.
- The zoom threshold value.
- Strings and translations.
- Tests in the style of the author's other mod (`spec/`, busted-style specs for pure logic: action resolution from state, label/arrow choice).
