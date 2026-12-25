# mod.io images and their screenshots

`tools/mod_images.py` builds the images. Put each screenshot in `assets/screenshots/` under the name below; one that is
missing shows as a placeholder. `python3 tools/mod_images.py OUT_DIR` writes drafts, `--final` writes `_metadata/`
(only when nothing is missing).

## Images in v2.0

Only the highlights (Seb, 2026-12-25). The images on undo, the tooltip, moving a stop, the view from far out and the
button looks are gone.

| # | Image | Screenshots |
|---|---|---|
| 0, 1 | Cover | `loop`, `best`, `wrong-side` |
| 2 | One button for each platform | `loop` |
| 3 | Pick the best platform | `best`, `busy` |
| 4 | See stops on the wrong side | `wrong-side` |
| 5 | Run a loop the other way too | `loop` |
| 6 | Add all the platforms at once | `station-free`, `station-alts` (from v1.3, without the line-count tags) |
| 7 | All platform states | `states` (from v1.3, without the line-count tags) |

## Screenshots

| File | What it shows |
|---|---|
| `loop` | A bus loop with four stops, the "+ CCW" button at the last one. |
| `wrong-side` | The opposite loop, its first stop moved to the wrong side. |
| `best` | A train station with eight platforms. Retouched: the star is the one with the dark edge, made after the shot. |
| `busy` | A truck station with 24 lines. Only the top row is used, the game's cargo bar covers the other. |
| `station-free` | A truck station, its stop selected, "+5 alt". |
| `station-alts` | The same after "+5 alt". |
| `states` | A train station with a platform the line uses, an alternative and no-entry ones. |
