# Testing Platform Picker in the game

`npm test` covers the logic outside the game. This page is the in-game pass, and what each finding taught us.

## Setup

1. `tools/deploy.sh` copies the mod into the staging area.
2. Enable Platform Picker in the mod list. Any position works: it runs at a fixed late priority and draws
   another mod's replacement of the same icons (Scramjet Line View) inside its own.
3. Mod settings: Ctrl+click and Shift+click on, **Debug log on**. Every click is then logged to
   `crash_dump/stdout.txt` with the line before and after, and so is any line change that no click of ours made.
4. Restart the game after a deploy that changes `buttons.css.lua`: stylesheets load at startup.

## The pass

- Build a new bus line with platform buttons only; edit it: click another platform of the selected stop's station
  (moves the stop), a platform of another station (inserts after the selected stop), the selected stop's own
  platform (removes the stop; refused for the line's only stop).
- Shift+click a platform of another station (the stop moves there, keeps its place). Ctrl+click a platform of the
  selected stop's station (adds, then removes an alternative), and of another station (the message names the stop
  and the station to pick).
- Click an alternative of the selected stop: it becomes the stop's platform, and the old one becomes an alternative.
- Start the game's own stop move (click a stop number on the map): the buttons stay. Click a platform of the same
  station, then again one of another station: the stop moves, keeps its place and is selected. No stop is added.
- Hover: the tooltip has a line each for Click, Shift+click and Ctrl+click.
- Train station zoomed in: buttons don't cover each other at any camera angle; lengths under the numbers; a track
  too short or a cargo-only platform shows a no-entry sign.
- A dark line color: the alternative's outline stands out.
- Zoom out over a city: beyond 1000 m each station with two or more platforms folds into numbered mini buttons
  with a caret; hover one to open its row, move away and it folds back. One-platform stations keep their button.
- The game's own behavior is untouched: Scramjet's plate, a normal station click, the stop-move mode.

## v2.0.1 check: demolished station (not tested in the game yet)

On a copy of a save, with a train line that has vehicles and stops at stations A and B:

- Demolish A. Open B's station window, then open the line in the line manager and edit it. The game keeps running.
- B's buttons are there and work. The stop at A is still on the line; the mod doesn't change it.
- Repeat where A has two stations in its group and only one is demolished, and where only a platform that the line has
  as an alternative is removed.
- A healthy line still shows the no-entry sign on a track too short for its trains.

## v1.3 checks

Passed in the game, reported by Seb on 2026-12-24 (v1.3.0, revision 16; tested from the shorter list on PR 23).

- **Insert before**: Ctrl + Shift + click with stop 2 selected puts the new stop at 2. With no stop selected, it is the
  new stop 1.
- **"+n alt"**: select a stop in the middle of a line at a station with several platforms. The tooltip lists the
  platforms; the arrows on them point the same way as on the stop's own. Click: all become alternatives at once. At an
  end of an out-and-back line it offers both directions. Set "All platforms button" to All platforms: both directions
  everywhere. Set "Two-way tracks" to Off: a train stop says that the direction is not known.
- **Undo**: remove a stop, wait half a second, click the arrow: the stop is back with its alternatives, cargo and
  waiting time, and selected. Do it after add, move, alternative and "+n alt" too, and several times in a row.
  Change the line in the game's window after a click: the arrow goes away.
- **Icons**: passenger, cargo and mixed platforms show the right ones; train platforms keep their length beside them.
- **Hide unusable platforms**: no-entry platforms go, in rows and zoomed out; one the line already uses stays.
- **Button size**: small, normal, large, zoomed in and out; rows don't cover each other.
- **Color-blind mode**: check mark on a stop's platform, white outline on alternatives, white number tile zoomed out.
- Each setting also switches in the Mod Settings window, at once. (Replaced by the mod's own window, below.)

## v2.0 checks: traffic and smart choice

Passed in the game, reported by Seb on 2026-12-25. The opposite loop came after that; he reported the same day that it
works well.

- **Lines per platform**: open a line at a busy station. Each button has a tag with the number of other lines; the
  tooltip names them. 0 is green, 1 or 2 amber, 3 or more red. The line being edited isn't counted. Rows with the extra
  line of text don't cover each other or the game's icons, at all three button sizes.
- **Star on a yellow or orange line** (not tested in the game yet): the star has a dark edge and is easy to see.
- **Suggested platform**: one star per station with two or more platforms. Select a stop, then another: the star follows
  the direction to that place in the line. With "Two-way tracks" off, trains get the star by the number of lines only.
- **Return trip**: make A - B - C. The two-arrow button is beside stop C. Click: B is added again, on the other side.
  Undo takes it out. A station with one platform keeps it and the game shows a message.
- **Opposite loop**: open a bus line round a block. At its last stop there is a button with two round arrows and "+ CCW"
  (or "+ CW"), and no return trip button. Click: the game asks. Cancel: nothing changes. Click again and accept: a new
  line with the first stop kept, the others in reverse on the other side, the same color, and the direction in its
  name. The button is gone from both lines, since each has its opposite now.
- **Same loops as Line Names**: k247_loop.lua is the same file in both mods (compare with `cmp`). A Local line with CW
  or CCW in its name has the opposite-loop button, and one without has not.
- **Wrong-side warning**: put the middle stop of a bus line on the wrong side of the road. The sign appears and the
  tooltip names the platform on the other side. No sign at the end points.
- **Settings**: the four new ones switch at once, in our window and in K247 Control Panel. The window fits the screen.
- **Large save**: zooming and clicking in the line editor stay as smooth as before.

## Settings window checks (not tested in the game yet)

- **Icon**: a "1" with an arrow in the mod buttons at the top of the screen, sharp, same size as the ones next to it.
- **Window**: the icon opens it and closes it again; X, Esc and right-click close it, and the icon opens it after that.
  All 15 settings fit, in five groups, with margins and the buttons lined up at both sides. The mouse on a setting shows what it does.
- **Explanations**: each setting has one under its name, in small gray text, at most four lines, not cut off and not under
  the buttons. The whole window fits on the screen. The tooltips still show the longer text.
- **Help tab**: says what each click and icon does, in the same look. The window keeps its width from tab to tab. Switch
  Shift + click off: its line in the help turns gray and says (Off).
- **Switching**: button size, hide unusable and color-blind mode change the buttons on the map at once.
- **Saving**: switch two settings, save, load: both stay. Debug log is back to its starting value.
- **Earlier choices**: a save with settings changed in the Mod Settings window keeps them.
- **Mod Settings**: with that mod on, it has no Platform Picker page.

## Task 7 findings (2026-12-01, build 40444)

| # | Finding | Fix |
|---|---|---|
| R1 | Hover didn't say what Ctrl and Shift do | Tooltip lines for Click, Shift+click, Ctrl+click |
| R2 | Error for a click that changes nothing; a wrong Ctrl click didn't say what to pick | Quiet no-op; message names stop and station |
| R3, R4 | Same-station and Shift clicks sometimes added a stop | Each button in its own `HudIconChildConfig`; the hovered-station ref cleared on click |
| R5 | Unusable platforms hard to tell apart | Dimmed plus a no-entry sign |
| R6 | Outline too thick, rounded; wide buttons clipped | Own square textures; one-pixel `borderImage` (nine-slice coordinates are in UI units, half an @2x file's pixels) |
| R7 | Clicking an alternative dropped the old platform | Old platform re-added as an alternative, one edit per frame |
| R8 | No way to remove a stop | Second click on the selected stop's own platform |
| R9 | Train buttons overlapped depending on the camera | Positions read from the game's icon nodes every 4 frames, overlapping ones side by side |
| R10 | Alternative outline invisible on dark line colors | Outline 80 % towards white on dark colors |
| R11 | The stop-number badge was confusing | Removed |

## Task 8 findings (2026-12-01)

| # | Finding | Fix |
|---|---|---|
| R1 | Pills switched too late and were too small | Collapse above 1000 m, open below 800 m (camera distance); bigger |
| R2 | Opening on hover | Worked as built |
| R3 | Folded back too slowly | About 0.2 s after the mouse leaves |
| R4 | A bare number didn't say what the pill is | Numbered mini buttons in the buttons' looks, caret under them (user's pick); numbers centered |

Not ours: a station-window crash ("attempt to call field '?'" in `StationGroupWindowContent`) also appears in crash
reports from before this mod existed.
