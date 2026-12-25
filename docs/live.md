# Debug mode

`godot --path game -- --world=WORLD --data=DATA --live` lets you note what looks wrong while you
play, and lets a developer or a coding agent on the same computer mend the game as it runs.

## Notes

**F8** stops the game on its picture. Draw on what is wrong, type a line, then Enter keeps the
note and Escape drops it; a right click takes back the last stroke. Each note is a folder in
`user://notes`:

| File | Content |
|---|---|
| `picture.png`, `marked.png` | the picture, without and with the strokes |
| `note.json` | the text, the state of the game, and for each stroke what its middle and ends show |
| `save.json` | the saved game of that moment |
| `seen`, `answer.txt` | written by the tool below |

What a point shows is the ground or the sea with its place, and the trees that the line of sight
crosses, the nearest first: number, species, size, and `model`, the index in `flora.json` of the
plant Arbrume grew. A tree counts when the line passes within its crown radius, so several can
be listed. Grass and undergrowth are not named.

`things` names what else is near that line: boats, fires and other things built, pieces of houses,
deer, bears, fish, felled trunks, the rocks, stumps, fallen trunks and mushrooms of the forest floor, and the castaway when seen from behind.
Those of the forest floor carry their kind (`THINGS` in `native/world/src/floor.rs`), place, size
and `model`, which is again an index in `flora.json`.

`--new --script=res://checks/note.gd --note=FOLDER --out=FILE.png` shows the same view again in a
game of its own, to compare before and after.

## The running game

`python tools/live.py` talks to the game; without arguments it lists its commands.

| Change | Command | What happens |
|---|---|---|
| scripts, shaders | `push` | replaced in the running game, which keeps its values. When a file does not compile, the former version stays |
| `live.gd` | `handover FOLDER` | it does the reload itself and cannot replace itself: `push` refuses it, and pushes nothing |
| nodes built at the start, new classes, Rust, models, world or plant data | `handover FOLDER` | the build in that `game` folder loads minimised, then goes on at the same place, and the old one closes |

`push` runs no `_ready` or `setup` again: what those build changes with a handover. `wait` ends
as soon as there is a note or a new script or shader error. `answer` closes a note.

## The socket

The game listens on a free port of 127.0.0.1 and writes the port and a random key to
`user://live.json`. Every request is a line of JSON with that key. `run` executes any code, so
whoever can read that file can do what you can: use `--live` only on a computer you trust.
Without `--live` there is no socket, and F8 does nothing.
