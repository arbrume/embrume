# The teaser

A film of 2 min 44 s made only of pictures from the game. No narrator: a man and a woman, each alone, ask what the viewer asks.
The film itself is not in the repository.

| | |
|---|---|
| `script.md` | the shots, the lines, and the question behind each |
| `voices/` | the lines, and in `words.json` the seconds of each phrase, which time the subtitles |
| `../game/checks/film.gd` | stages the takes in the game |
| `edit/edl.py` | the cut: shots, voices, labels, music and grading |
| `edit/cut.py` | cuts, lays the graphics, burns the subtitles and mixes the sound |
| `edit/notes.md` | what was learned, and what to do better next time |
| `graphics/` | labels and logo animation, in [Remotion](https://github.com/remotion-dev/remotion) |
| `logo/` | the logo of Embrume, and the scripts that draw it |

## Make the film

You need Ubuntu 24.04 with a graphics card that runs Vulkan, root, Godot 4.7, and about 100 GB of free disk for the takes.
Put `ground`, `wood` (see [Data files](../docs/data.md)) and `music` in the data folder, then:

```sh
WORK=/big/disk/teaser GODOT_BIN=/path/to/godot bash teaser/make.sh
```

It ends with `WORK/teaser.mp4`. The steps, which can be run alone:

| Command | Makes |
|---|---|
| `setup.sh` | tools, the game's library, world 21 and its plants |
| `film.sh` | the takes; `film.sh "x\|deer\|--who=man"` films one again |
| `strips.sh` | a sheet of pictures of each take: look at them before cutting |
| `graphics.sh` | the labels and the logo animation; `graphics.sh reveal` only the logo |
| `cut.sh` | the film, its loudness, and sheets of pictures in `WORK/look`; `cut.sh sound` only the sound |
| `card.sh OLD.mp4 NEW.mp4 FRAME` | a new end card on a finished film, without the takes |

Settings, all from the environment, with their defaults in `settings.sh`:

| | |
|---|---|
| `WORK` | everything made; `teaser/work` by default, which git ignores |
| `PLATES` | the takes; `WORK/plates` |
| `OVERLAYS` | the rendered graphics; `WORK/overlays` |
| `WORLD`, `DATA` | the world and the game's data; `WORK/w21`, `WORK/data` |
| `MUSIC`, `VOICES` | the music, `DATA/music`; the lines, `teaser/voices` |
| `GODOT_BIN` | the Godot program; `godot` |
| `EDL` | another edit list, as JSON; made from `edit/edl.py` by default |

The music is not in the repository. The cut uses `1-awakening`, `2-beacon`, `3-island`, `5-storm`, `sailing/01-open-sea` and
`sailing/09-land-in-sight`, all `.mp3`.

## Change the logo

`logo/make.py` draws it from `logo/shapes.json`, and `logo/export.py` hands it to the animation. Run both in `logo/`:

```sh
uv run --with resvg-py python make.py && uv run --with resvg-py python export.py
```

## Sources

The voices are synthetic, made with ElevenLabs. The font of the labels and subtitles is [Barlow](https://github.com/jpt/barlow),
under the SIL Open Font License (`graphics/public/OFL.txt`). `cut.py` follows the working rules of
[video-use](https://github.com/browser-use/video-use): join shots without coding them again, subtitles last, loudness in two passes.
