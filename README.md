# Easy Platform Choices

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

Put the mouse on a button to see what each click does. Far out on the map, a station with several platforms shows
small numbered buttons. Put the mouse on them to open the row.

## Settings

Use the gear next to the mod in the mod list.

- **Ctrl + click** and **Shift + click**: On or Off. Off makes it a normal click.
- **Debug log**: On writes each click to the game log. Use it to report a problem.

## Install

Subscribe on mod.io (the Mod Hub in the game) and enable the mod in the mod list. You can add or remove the mod at any
time. It changes only the user interface.

## Report a problem

Open a bug report: https://github.com/sebastiankessel/easy-platform-choices/issues/new?template=bug_report.yml

Enable the debug log in the mod settings and repeat the problem. Then add your mod list and the lines from `stdout.txt`
that start with `[kesso247_easy_platform_choices]`. The file is in
`Steam/userdata/<your Steam id>/3493540/local/crash_dump`. Copy it before you start the game again.

## Development

- `npm test` runs the specs outside the game (Lua on fengari).
- `tools/deploy.sh` copies the mod into the game's staging area.
- `docs/testing.md` is the test in the game, and what each test round found.
- The spec and the plan are in `docs/superpowers/`.

License: see `LICENSE.md`. Third-party code in the tools: see `THIRD_PARTY_NOTICES.md`.
