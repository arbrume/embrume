# Test mode

`godot --path game -- --world=WORLD --data=DATA --test` lets you try what comes late in the game without
playing up to it. It keeps its saved game in `user://test-save.json` and never reads or writes that of
the normal game. Without `--test`, F9 and F10 do nothing. A new game does not ask who washes ashore: it is
the man, or the woman with `--who=woman`; **Change castaway** in the pause menu still asks.

**F9** stops the game and opens the menu, **F10** does the last thing picked there again: a chapter
from its beginning, a kind of weather, an hour.

| Column | What it does |
|---|---|
| Chapters | loads the game again as if you had played that far: the place, a fair day, and what you would carry |
| Weather | takes the place of the weather everywhere until you pick another, but the drawn clouds and their shadows stay those of the world; a storm in 2 or 10 minutes announces itself as any other |
| Time | goes on to the next dawn, noon, dusk or midnight; your fires do not burn down in between |
| No damage | blows, falls, cold and hunger take no health |

`--chapter=KEY` begins with a chapter at once; the keys are those of `Chapters.ALL` in
`game/scripts/chapters.gd`. With `--live` too, the notes of the [debug mode](live.md) keep the thing picked
last as `test`.

What you carry in a chapter follows from the graph of recipes (`graph.gd`): all tools, clothes and
medicine that the islands before can give, what the island asks for, and what its old station needs. So
a new recipe or island changes the chapters by itself. `checks/chapters.gd` begins each of them.

A chapter tells whether a place or a fight works. It does not tell whether the way there is too long
or too hard: that takes a real game.
