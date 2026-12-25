# mod.io images and their screenshots

`tools/mod_images.py` builds the images. Put each screenshot in `assets/screenshots/` under the name below; one that is
missing shows as a placeholder. `python3 tools/mod_images.py OUT_DIR` writes drafts, `--final` writes `_metadata/`
(only when nothing is missing).

## Images in v1.3

| # | Image | Against v1.2 |
|---|---|---|
| 0, 1 | Cover | Changed: undo in the text, new screenshots |
| 2 | One button for each platform | Changed: icons, and "click the platforms in order" from the removed slide |
| 3 | Add all the platforms at once | New |
| 4 | Undo a click | New |
| 5 | See what each click does | Changed: Ctrl + Shift + click |
| 6 | Move a stop to the other side of the road | Kept (`assets/slides/`) |
| 7 | All platform states | Changed: new screenshot with the icons |
| 8 | Far out on the map | Kept (`assets/slides/`) |
| 9 | Change how the buttons look | New |

Removed: "Make a new line" (one line of it is now in image 2) and "When a click can't work".

## Screenshots to take

Whole screen (⌘⇧3), default settings unless it says otherwise. Cropping is done later. With Mod Settings, the settings
change while the game runs.

| File | What to show |
|---|---|
| `station-free` (done) | A truck station, its stop selected, "+5 alt", mouse on a platform. Used in images 3, 4 and 5. |
| `station-alts` (done) | The same after "+5 alt", mouse on the undo arrow. Used in images 3 and 4. |
| `map` (done) | A tram line, Line Manager open, 3 or more stations in view. Retouched: what other mods add to the Line Manager is painted out (groups, statistics, extra buttons), checked against the game's source. The cover cuts its map from it. |
| `bus-stop` (done) | One stop of that line, zoomed in. |
| `states` (done) | A train station with a platform the line uses, an alternative and no-entry ones; the free one is the stop at the top right. |
| `hidden` (done) | The station of `states` with Hide unusable platforms on. |
