# Platform Picker

Called Easy Platform Choices before version 2.0.

A Transport Fever 3 mod. It adds a button for each platform on the map when you make or change a line. Each button
shows the platform number and the direction in which vehicles stop. Use the buttons to select the correct track or
side of the road.

## What a click does

- Click a platform to add a stop. If a stop is selected, the new stop goes after it.
- Click a different platform of the same station to move the selected stop to it.
- Click the platform of the selected stop again to remove the stop.
- Shift + click a platform to move the selected stop to it. The stop order does not change.
- When you move a stop with the game's own stop-number button, click a platform to move the stop to it.
- Ctrl + click a platform to add or remove an alternative platform.
- Ctrl + Shift + click a platform to add a stop before the selected stop, or a new first stop if none is selected.
- Click "+3 alt" next to the platforms to add the others as alternatives. It adds only platforms in the same
  direction, except where the line turns around (the stops before and after are at the same station).
- Click the undo arrow to take back your last click on a platform button. It goes back up to 10 clicks on the line.

## Picking a platform

- A tag on each button shows how many other lines use the platform: green for none, amber for 1 or 2, red for 3 or more.
  The tooltip has their names.
- A star marks the platform that suits the line best: the line can use it, vehicles stop in the line's direction, and it
  has the fewest other lines.
- A warning sign marks a road or tram stop of the line where vehicles stop facing the wrong way. This is checked in a
  straight line from stop to stop, so it can be wrong on roads with many bends.
- When a line has three or more stops and no way back, a button at its last stop adds the way back on the platforms on
  the other side (A - B - C becomes A - B - C - B). A station with no other side keeps the same platform.
  On a loop, a line that ends near its first stop, the button creates a new line the other way round instead (CW or
  CCW). The game asks you first, and the new line has no vehicles yet.

Put the mouse on a button to see what each click does. Far out on the map, a station with several platforms shows
small numbered buttons. Put the mouse on them to open the row.

## Settings

Click the mod's icon (a "1" with an arrow) at the top of the screen. Changes apply at once and are kept in the savegame,
except the debug log. The gear next to the mod in the mod list sets the starting values.

- **Ctrl + click** and **Shift + click**: On or Off. Off makes it a normal click.
- **Ctrl + Shift + click**: On or Off. Off makes it a Ctrl + click.
- **All platforms button** ("+3 alt"): Same direction (default), All platforms or Off.
- **Undo button** and **Return trip button**: On or Off.
- **Lines per platform**: Off, Number, or Number + color (default).
- **Suggested platform** (the star) and **Wrong-side warning**: On or Off.
- **Two-way tracks**: which side trains keep to, for the direction arrows and the same-direction choice.
- **Passenger and cargo icons**: On or Off.
- **Hide unusable platforms**: Off or On.
- **Button size**: Small, Normal or Large.
- **Color-blind mode**: Off or On. A check mark shows the platform a stop uses; alternatives get a white outline.
- **Debug log**: On writes each click to the game log. Use it to report a problem.

## Install

Subscribe on mod.io (the Mod Hub in the game) and enable the mod in the mod list. You can add or remove the mod at any
time. It changes only the user interface.

## Report a problem

Open a bug report: https://github.com/sebastiankessel/easy-platform-choices/issues/new?template=bug_report.yml

Enable the debug log in the mod's settings and repeat the problem. Then add your mod list and the lines from `stdout.txt`
that start with `[kesso247_easy_platform_choices]`. The file is in
`Steam/userdata/<your Steam id>/3493540/local/crash_dump`. Copy it before you start the game again.

## Development

- `npm test` runs the specs outside the game (Lua on fengari).
- `tools/deploy.sh` copies the mod into the game's staging area.
- `docs/testing.md` is the test in the game, and what each test round found.
- The spec and the plan are in `docs/superpowers/`.

License: see `LICENSE.md`. Third-party code in the tools: see `THIRD_PARTY_NOTICES.md`.
