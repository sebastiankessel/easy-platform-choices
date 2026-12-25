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
| `map` | A bus line with 4 stops, Line Manager open, 3 or more stations in view. `map-crop` is cut from it. |
| `bus-stop` | One bus stop of that line, zoomed in, both platforms. |
| `states` | A train station with a platform the line uses, an alternative, a free one and a no-entry one. |
| `alt-before`, `alt-after` | A station with 4 or more platforms in the middle of a line, its stop selected. Mouse on "+n alt" with the tooltip open, then the same view after the click. |
| `undo-before`, `undo-after` | Click a stop's platform again to remove the stop. Mouse on the undo arrow, then the same view after the click. |
| `tooltip` | A stop selected, mouse on another platform of the same station: four lines in the tooltip. |
| `size-small`, `size-large` | One view of a station, Button size on Small, then Large. |
| `hide` | The view of `states`, Hide unusable platforms on. |
| `colour-blind` | The view of `states`, Colour-blind mode on. |
