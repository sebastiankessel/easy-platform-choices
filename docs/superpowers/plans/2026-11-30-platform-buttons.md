# Easy Platform Choices Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A TF3 GUI mod that shows one clickable button per platform on the map while a line is being built or edited, and turns clicks into the game's own add / insert / move / alternative actions.

**Architecture:** One late `react-replacement-config` replaces the game recipe `manager_hud_util.LineVehicleManagerHudIconMaster`; the replacement renders the original (captured at load time) and, for station icons, a row of platform buttons. Pure Lua modules (editor snapshot, platform list, action resolution, button state) hold all decisions and are tested outside the game; one thin recipe module draws and wires them.

**Tech Stack:** Lua 5.x as the TF3 GUI runs it (`.lua` files, the game's React-like `builtin`/`react` API), specs on fengari via a Busted-compatible runner (Node), bash for deploy.

**Spec:** `docs/superpowers/specs/2026-11-30-platform-buttons-design.md`. Mockup: https://claude.ai/artifact/JvYEpRb6rSUV3JoXXBgEai

## Global Constraints

- Follow `CLAUDE.md` in full; when the TF3 manual and it disagree, the manual wins.
- Commit every task on the feature branch `feat/platform-buttons`, never on `main`. Squash-merge into `main` only when the feature is finished and the user approves it (user rule, 2026-12-01). Don't push.
- Mod folder `src/kesso247_easy_platform_choices/`, `modId` `kesso247_easy_platform_choices`, name `Easy Platform Choices` (≤32 chars), summary ≤100 chars, tag `Script Mod` only, `severityAdd`/`severityRemove` `"None"`, `cosmetic: true`, `revision` 1.
- Content under `content/easy_platform_choices/gui/`. Runtime requires use `"kesso247_easy_platform_choices::/easy_platform_choices/gui/<file>.lua"`.
- Every variable `local`. Hooks declared unconditionally and in the same order on every render; everything after the hooks in `pcall`; on failure render `builtin.BoxLayout{}` for our part. The original icon always renders.
- No GUI-thread calls (`_()`, `api.util.getApplicationTime()`) inside `useStepStateTimer` callbacks.
- Log lines start `[kesso247_easy_platform_choices] `, each distinct text once (`log.once`).
- Stylesheets select only `R::Epc*` recipes and `epc-` classes.
- All line edits go through `CommonActionParams` (`addStop`, `changeMainTerminal`, `moveStop`, `selectAlternativeTerminal`, `switchMode`, `newLine`, `addStopHoveredStationRef`); never `api.cmd` from this mod.
- `addStop(details, n)` inserts at `n + 1`; `n == nil` appends.
- Selected stop = `n` of the editor mode `{"SEGMENT", n}`; `nil` = none. Same station = same `stationGroup`. Button number = `flatStationTerminalIndex1`.
- No code or assets from Better Interface. Files adapted from UI Overhaul (MIT, via the author's Line Manager Expanded repo) keep their header and are listed in `THIRD_PARTY_NOTICES.md`.
- Game build verified against: record the build number from the probe (Task 2) in `CLAUDE.md` and in `install.lua`'s header.

## Review Focus

1. **A platform used by two stops** (a line that passes the same platform twice): badge reads `3·7`, a badge click selects the first, plain click still adds. Test in Task 6.
2. **A station group with many platforms** (a 12-track station, a large bus terminal): the row wraps after 6 buttons instead of running off screen. Test in Task 7 (`row_layout`).
3. **Stale state between hover and click** (the stop was removed or another line opened): every click re-reads the editor snapshot; a stop number past the end of the path means "no selection". Test in Task 4.
4. **A mixed station group** (bus and tram terminals together, or cargo-only terminals on a passenger line): only terminals matching the line's carrier get buttons; mismatched cargo shows "can't be used" with its reason. Test in Task 5.
5. **The game changed the recipe or our code throws**: our part renders empty, the original still renders, one log line. Test in Task 7.

---

### Task 1: Tooling and mod skeleton

**Files:**
- Copy from `~/Development/line-manager-expanded` (keep headers): `tools/lua/run_specs.js`, `tools/lua/busted.lua`, `spec/support/fake_react.lua`, `spec/support/mock_engine.lua`
- Create: `spec/support/setup.lua` (adapted: `MOD_ID = "kesso247_easy_platform_choices"`), `package.json` (`"test": "node tools/lua/run_specs.js"`, `"deploy": "tools/deploy.sh"`, devDependency `fengari` `0.1.5`), `THIRD_PARTY_NOTICES.md` (UI Overhaul MIT notice, listing the four copied files)
- Create: `tools/deploy.sh` (written fresh): `tools/deploy.sh [mod-dir] [--remove]`; default mod dir `src/kesso247_easy_platform_choices`; staging `${TF3_STAGING:-~/Library/Application Support/Steam/userdata/*/3493540/local/staging_area}`; before replacing, copies back any `_metadata/*` file the repo lacks and prints `adopted _metadata/<f>; commit it`.
- Create: `src/kesso247_easy_platform_choices/mod.json`, `_metadata/modinfo.json` (English name/summary/description placeholder text that states what the mod does; final text in Task 9), `strings.json` (`{"en": {}}`), `content/easy_platform_choices/gui/log.lua`
- Test: `spec/package_spec.lua`, `spec/log_spec.lua`

**Interfaces:**
- Produces: `log.once(text: string)`; spec helpers `load_mod(name)` / `unload_mod()` from `setup.lua` (as in the source repo).

- [ ] **Step 1: Copy the four harness files and write `setup.lua`, `package.json`, `THIRD_PARTY_NOTICES.md`; run `npm install`.**
- [ ] **Step 2: Write `spec/package_spec.lua`** asserting: `modId` matches `^[a-z0-9_]+$` and equals the folder name; `revision` is an integer ≥ 1; modinfo `name` length ≤ 32, `summary` ≤ 100; `tags` ⊆ allowed and `#tags <= 3`; every file under `src/` has a lowercase name without spaces; no text file starts with a UTF-8 BOM. And `spec/log_spec.lua`: `log.once("a")` twice prints one line `[kesso247_easy_platform_choices] a`.
- [ ] **Step 3: `npm test`** — Expected: FAIL (mod files missing).
- [ ] **Step 4: Write the mod files, `log.lua` and `tools/deploy.sh` (`chmod +x`).**
- [ ] **Step 5: `npm test`** — Expected: all pass. `tools/deploy.sh` then `tools/deploy.sh --remove` — Expected: `deployed …` / `removed …`.
- [ ] **Step 6: Commit** `git add -A && git commit -m "Add mod skeleton and test tooling"`

---

### Task 2: In-game probe and decision gate

A throwaway mod `skessel_epc_probe` (folder `.planning/probe/skessel_epc_probe/`, ignored by git through `.planning/`) answers the spec's six probe questions on the current build. The user runs the game; Claude reads the log.

**Files:**
- Create: `.planning/probe/skessel_epc_probe/{mod.json,_metadata/modinfo.json}`, `content/epc_probe/gui/probe.res.lua` (react-replacement-config, `doReplaceFn = "late"`, `order = 999999999`), `content/epc_probe/gui/probe.script.lua`
- Create: `.planning/01-probe-results.md`

The probe's replacement of `LineVehicleManagerHudIconMaster` renders the original via `react.CallOriginalRecipe` plus one small `builtin.Button` labelled `P` on station icons, and logs (prefix `[epc_probe]`, each distinct line once):

1. that the replacement ran, the game build (`api.util.getBuildVersion` or the log header), and any other mod's `ReplaceRecipe` call on the same recipe (wrap `ReplaceRecipe` as Line Manager Expanded's probe did);
2. on each `P` click: `getModeState()` and the icon's `hudIconParam.entity`, `.index`, `details.station` fields (proves clicks reach us);
3. per icon: `stationGroup`, `stationIndex1`, `terminalIndex1`, `flatStationTerminalIndex1`, `hudIconParam.index`, and whether a group-level icon (terminalIndex1 nil) exists for every group;
4. for one terminal of each carrier: the full field list of `api.engine.getComponent(station, api.type.ComponentType.STATION).terminals[i]` and of the edge/node it references, plus any camera heading the API offers (search `api.gui.util`, the renderer component, `hudIconParam`);
5. clicking `P` with Shift cycles through calling `addStop(d, nil)`, `changeMainTerminal`, `selectAlternativeTerminal(n, …, true)`, `switchMode({"SEGMENT", 1})` and logs the line path before/after;
6. any zoom/scale/distance value on `hudIconParam` or the camera;
7. how a click handler reads Ctrl and Shift (the `onClick` argument, `api.gui.util`, or the mouse event the game's own handlers use); without a way, the plan's Ctrl/Shift actions go back to the user before Task 4.

- [ ] **Step 1: Write the probe; deploy it with `tools/deploy.sh .planning/probe/skessel_epc_probe`.**
- [ ] **Step 2: Ask the user to** enable the probe, load a save with bus, tram, train and ship stations, open the line editor on a new and an existing line, click `P` and Shift+`P` on a few stations, then quit. Read `crash_dump/stdout.txt` lines starting `[epc_probe]`.
- [ ] **Step 3: Write `.planning/01-probe-results.md`**, one section per question, with the decision for each:
  - Row on the group icon vs. one button on each per-terminal icon (spec § Where the buttons come from).
  - Arrow source: the field path for a terminal's stopping direction and the camera heading. If no heading exists, arrows are dropped and buttons go on the per-terminal icons (their position shows the side).
  - Zoom signal and threshold, or "no signal: no pill" (the pill is then dropped).
  - Whether another installed mod replaces the recipe.
- [ ] **Step 4: Decision gate.** If any answer contradicts the spec, stop and bring it to the user before Task 3. Record the build number in `CLAUDE.md` (GUI section).
- [ ] **Step 5: Deploy `--remove` the probe; commit** `CLAUDE.md` (no probe files) `git commit -m "Record probe findings for the line editor HUD"`

---

### Task 3: Editor snapshot

**Files:**
- Create: `src/.../gui/editor.lua`
- Test: `spec/editor_spec.lua`

**Interfaces:**
- Produces: `editor.snapshot(cp: CommonActionParams) -> Editor`, where
  `Editor = { mode: string, selected: integer|nil, creating: boolean, line: integer|nil, color: {r,g,b}|nil, carriers: {[carrier]=true}|nil, stops: { [n] = Stop|false } }` and
  `Stop = { group: integer, station: integer, terminal: integer, alts: { {station: integer, terminal: integer} } }` (all 1-based; `false` marks a waypoint so stop numbers equal path indices).
- Produces: `editor.stop_details(cp, n) -> LineUtil.StopSelectionDetails` (for `moveStop`), built as the game builds it in `manager_window.tl` for `MOVE_STOP`.

- [ ] **Step 1: Write `spec/editor_spec.lua`** with a fake `cp` (`getModeState`, `lineState:old()`, `creatingNewLineState:old()`):
  - `{"SEGMENT", 2}` → `selected == 2`; `{"SEGMENT", nil}` → `selected == nil`; `{"MOVE_STOP", details}` → `mode == "MOVE_STOP"`, `selected == nil`.
  - a path `{ {stop={stationGroup=10, station1=1, terminal1=2, alternativeTerminals={{station=0, terminal=3}}}}, {waypoint={}} }` → `stops[1] == {group=10, station=1, terminal=2, alts={{station=1, terminal=4}}}`, `stops[2] == false` (alternatives are 0-based in the game, 1-based here).
  - `selected` past `#stops` → `nil` (Review Focus 3).
  - no `lineState` → `stops == {}`, `line == nil`.
- [ ] **Step 2: `npm test editor`** — FAIL.
- [ ] **Step 3: Implement `editor.lua`.** Read carriers from `lineState:old().carrierFilter`; color from `.color`.
- [ ] **Step 4: `npm test editor`** — PASS.
- [ ] **Step 5: Commit** `git commit -m "Add editor snapshot"`

---

### Task 4: Click resolution

**Files:**
- Create: `src/.../gui/actions.lua`
- Test: `spec/actions_spec.lua`

**Interfaces:**
- Consumes: `Editor`, `Stop` (Task 3).
- Produces: `actions.resolve(ed: Editor, p: Platform, mods: {ctrl: boolean, shift: boolean}) -> Action` where `Platform = { group, station, terminal, flat }` (1-based) and
  `Action = { kind = "new_line"|"add"|"change_main"|"move"|"toggle_alt"|"none", stop: integer|nil, insert_after: integer|nil, add: boolean|nil, reason: string|nil }`.
- Produces: `actions.apply(cp, ed, p, action)` calling exactly one game function; `actions.select(cp, n)` = `cp.switchMode({"SEGMENT", n})`.

Rules (spec table), with `n = ed.selected`:

| Input | Action |
|---|---|
| `ed.creating` and no line | `new_line` |
| ctrl, target `t = n or #stops` (last non-waypoint), `stops[t].group == p.group`, platform ≠ main | `toggle_alt`, `stop = t`, `add = not already alt` |
| ctrl, other group / no stops / platform is main | `none` with reason `"other_station"` / `"no_stop"` / `"is_main"` |
| shift and `n` | `move`, `stop = n` (`none`, reason `"already"` if same platform) |
| shift and no `n` | as a plain click |
| plain, `n`, same group | `change_main`, `stop = n` (`none`, reason `"already"` if same platform) |
| plain, `n`, other group | `add`, `insert_after = n` |
| plain, no `n` | `add`, `insert_after = nil` |

`apply` mapping: `add` → `cp.addStop(details(p), insert_after)`; `change_main` → `cp.changeMainTerminal(stop, p.station, p.terminal)`; `move` → `cp.moveStop(editor.stop_details(cp, stop), details(p))`; `toggle_alt` → `cp.selectAlternativeTerminal(stop, p.station, p.terminal, add)`; `new_line` → `cp.newLine(details(p), {})`; `none` → nothing. `details(p)` = `{stationGroup, stationIndex1, station (entity, from the icon), terminalIndex1, flatStationTerminalIndex1}`.

- [ ] **Step 1: Write `spec/actions_spec.lua`**: one `it` per table row (assert the full `Action` table), plus `apply` tests with a recording fake `cp` asserting the exact function and arguments, including `addStop(d, 2)` for "insert after stop 2" and `addStop(d, nil)` for append.
- [ ] **Step 2: `npm test actions`** — FAIL.
- [ ] **Step 3: Implement `actions.lua`.**
- [ ] **Step 4: `npm test actions`** — PASS.
- [ ] **Step 5: Commit** `git commit -m "Add click resolution"`

---

### Task 5: Platforms of a station group

**Files:**
- Create: `src/.../gui/platforms.lua`
- Modify: `spec/support/mock_engine.lua` (station groups, stations, terminals as the probe logged them)
- Test: `spec/platforms_spec.lua`

**Interfaces:**
- Produces: `platforms.list(group: integer, ed: Editor) -> { PlatformInfo }` sorted by `flat`, where
  `PlatformInfo = Platform + { entity: integer, arrow: "one_way"|"both"|"end"|"none", angle: number|nil, length: number|nil, usable: boolean, reason: "cargo"|"too_short"|nil }`.

Rules: carriers filter by `ed.carriers` (nil = all, during new-line creation); `arrow`/`angle` from the field path and camera heading recorded in `.planning/01-probe-results.md` (`"none"` for ship and air, and for every type if the probe found no heading); `length` = `line_util.getTerminalLength` for rail only; `usable=false, reason="too_short"` from `api.engine.system.transportVehicleSystem.checkLineStopForVehicleOverlength` as `line_manager_panel.tl:191` uses it; `reason="cargo"` when the terminal neither loads nor unloads what the line carries (`passengersLoad/Unload`, `cargoLoad/Unload`).

- [ ] **Step 1: Write `spec/platforms_spec.lua`**: two stations in one group number 1..4 by flat index; a tram terminal in a bus group is left out for a bus line and kept when `carriers == nil`; a cargo-only terminal on a passenger line is `usable=false, reason="cargo"`; an overlength terminal is `reason="too_short"`; harbour terminals have `arrow="none"`.
- [ ] **Step 2: `npm test platforms`** — FAIL.
- [ ] **Step 3: Implement `platforms.lua`** (engine reads only; no GUI calls, so it is safe inside `useStepStateTimer`).
- [ ] **Step 4: `npm test platforms`** — PASS.
- [ ] **Step 5: Commit** `git commit -m "List a station group's platforms"`

---

### Task 6: Button state

**Files:**
- Create: `src/.../gui/look.lua`
- Test: `spec/look_spec.lua`

**Interfaces:**
- Produces: `look.button(ed: Editor, p: PlatformInfo, hovered: boolean) -> { state: "free"|"main"|"alt"|"selected"|"move_target"|"unusable", badge: string|nil, badge_kind: "main"|"alt"|nil, select_stop: integer|nil, tooltip_key: string }`.

Rules: `main` when some stop's main platform is `p` (badge = all such stop numbers joined with `·`, `select_stop` = the first); `selected` when that includes `ed.selected`; `alt` when only alternatives use it (dashed badge); `move_target` when `ed.selected`'s group is `p.group` and `p` is not its main; `unusable` overrides all except `main`/`selected`. Tooltip keys: `epc_tip_add`, `epc_tip_insert`, `epc_tip_move`, `epc_tip_cargo`, `epc_tip_too_short`, `epc_tip_alt_other_station`.

- [ ] **Step 1: Write `spec/look_spec.lua`**: each state once; badge `"3·7"` with `select_stop == 3` (Review Focus 1); unusable-but-main stays `main`.
- [ ] **Step 2–4: fail, implement, pass.**
- [ ] **Step 5: Commit** `git commit -m "Add button states"`

---

### Task 7: The recipe and its installation

**Files:**
- Create: `src/.../gui/buttons.lua` (recipes `EpcPlatformRow`, `EpcPlatformButton`), `buttons.css.lua`, `install.lua`, `install.script.lua`, `install.res.lua`
- Test: `spec/install_spec.lua`, `spec/buttons_spec.lua`

**Interfaces:**
- Consumes: Tasks 3–6.
- Produces: `install.late(replacement_api)`; `buttons.wrap(original: Recipe) -> Recipe` with the original's signature `(hudIconParam, commonActionParams)`; `buttons.row_layout(count: integer) -> {rows: integer, per_row: integer}` (at most 6 per row).

Behaviour:
- `install.res.lua`: `react-replacement-config`, `filePath = "kesso247_easy_platform_choices::/easy_platform_choices/gui/install.script"`, `doReplaceFn = "late"`, `order = 999999999`. `install.script.lua` requires `install.lua` inside `pcall` and logs a failure. `install.late` captures `LineVehicleManagerHudIconMaster`, logs `"another mod replaced LineVehicleManagerHudIconMaster; this mod replaces it again"` if `_react.recipeReplace` already holds it, and calls `ReplaceRecipe(original, buttons.wrap(original))`.
- `buttons.wrap`: declares its hooks first (hover state, editor snapshot via `useStepStateTimer` without GUI-thread calls), then in `pcall`: original via `react.CallOriginalRecipe(original, hudIconParam, cp)`; our row only when `details.station` is a station, the mode passes the spec's "When the buttons show" rule, and the icon is the one the probe chose (group or terminal). Returns `BoxLayout{ original, row }`; on error `BoxLayout{ original }` and `log.once`.
- Button click: read Ctrl/Shift the way `.planning/01-probe-results.md` (question 7) records; take a fresh `editor.snapshot`; `actions.resolve`; `actions.apply`; a `none` action shows its reason as the game's feedback (`cp.addFeedback(_(key), "Error", nil, 1)`) — `_()` is fine here, a click handler is on the GUI thread.
- Hover: `cp.addStopHoveredStationRef:set(details)` on enter, `:set(nil)` on leave; the game's terminal highlight as `manager_window.tl:697` does it, if `cp` exposes it (else skip; note in results).
- Badge click: `actions.select(cp, look.select_stop)`.
- Styles: classes `epc-row`, `epc-btn`, `epc-btn-<state>`, `epc-badge`, `epc-badge-alt`, colours from the mockup's button sheet; line colour from `Editor.color` set at render.

- [ ] **Step 1: Write `spec/install_spec.lua`** with `fake_react`: after `install.late`, the recipe is replaced; when `buttons.wrap`'s inner code throws (stub `platforms.list` to error), the result still contains the original's node and one log line (Review Focus 5); a second `install.late` with the recipe already replaced logs the clash line once.
- [ ] **Step 2: Write `spec/buttons_spec.lua`**: `row_layout(4) == {rows=1, per_row=4}`, `row_layout(12) == {rows=2, per_row=6}` (Review Focus 2); no row in `MAIN` without new-line creation, in `SEND_TO_LINE` and in `MOVE_STOP`; a row in `SEGMENT`.
- [ ] **Step 3: `npm test`** — FAIL.
- [ ] **Step 4: Implement the five files.**
- [ ] **Step 5: `npm test`** — PASS.
- [ ] **Step 6: In game.** `tools/deploy.sh`; the user builds a bus line, edits one (move, insert, Shift move, Ctrl alternative), and checks a train and a harbour line. Fix what fails; note each finding in `docs/testing.md`.
- [ ] **Step 7: Commit** `git commit -m "Show platform buttons in the line editor"`

---

### Task 8: Zoomed-out pills

Skip and note in `docs/testing.md` if Task 2 found no zoom signal.

**Files:**
- Modify: `buttons.lua`, `buttons.css.lua`
- Test: `spec/buttons_spec.lua`

**Interfaces:**
- Produces: `buttons.collapsed(zoom_value: number) -> boolean` using the threshold from `.planning/01-probe-results.md`.

- [ ] **Step 1: Test** `collapsed` just below and above the threshold; a pill shows the platform count and the line colour when any platform is on the line.
- [ ] **Step 2–4: fail, implement (hover expands the pill), pass.**
- [ ] **Step 5: In game:** zoom out on a city, hover a pill, pick a platform.
- [ ] **Step 6: Commit** `git commit -m "Collapse platform buttons when zoomed out"`

---

### Task 9: Texts, translations and release prep

**Files:**
- Modify: `strings.json` (every `epc_*` key in all game languages), `_metadata/modinfo.json` (final description per `CLAUDE.md`'s language rule: English, then Spanish, German, Simplified Chinese sections; AI-translation note on German and Chinese only), `README.md`, `docs/testing.md`
- Create: `_metadata/0.png` (1920×1080 screenshot, from the user)
- Test: `spec/strings_spec.lua`

- [ ] **Step 1: Write `spec/strings_spec.lua`**: every `epc_` key used in `src/` exists in `strings.json` for every language present in `en`'s set of languages; no unused keys.
- [ ] **Step 2–4: fail, write texts, pass.**
- [ ] **Step 5:** `npm test` all green; `tools/deploy.sh`; the user does a last pass with `docs/testing.md`.
- [ ] **Step 6: Commit** `git commit -m "Add texts and translations"`. Publishing follows `CLAUDE.md` § Publishing and is the user's call.
