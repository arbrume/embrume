"""Talks to a running Embrume in debug mode (`--live`). docs/live.md tells how to work with it.

    python live.py wait                 waits for a note or a new error, tells it, and ends
    python live.py notes [--all]        the notes not yet answered
    python live.py state                where the player is, the hour, the weather, the settings
    python live.py picture FILE.png     what the game shows now
    python live.py run CODE | -         runs GDScript that knows `game`; `return` gives a value
    python live.py push [FILE...]       puts scripts and shaders of this checkout into the game
    python live.py say TEXT             shows a line in the game
    python live.py answer NUMBER TEXT   closes a note, and says so in the game
    python live.py handover FOLDER      goes on in the build whose `game` folder is given
"""

import json
import os
import socket
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
HOME = Path(os.environ["APPDATA"], "Godot") if os.name == "nt" else Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share"), "godot")
USER = HOME / "app_userdata/Embrume"
HOT = {".gd", ".gdshader", ".gdshaderinc"}
# The script that does the reload: Godot crashes when it replaces itself.
BUSY = ROOT / "game/scripts/live.gd"


class Game:
    """The socket of the running game: one line of JSON each way."""

    def __init__(self):
        self.door = json.loads((USER / "live.json").read_text("utf8"))
        self.socket = socket.create_connection(("127.0.0.1", self.door["port"]), 5)
        self.rest = b""

    def send(self, do, **more):
        self.socket.sendall((json.dumps({"key": self.door["key"], "do": do, **more}) + "\n").encode())

    def line(self, seconds):
        self.socket.settimeout(seconds)
        while b"\n" not in self.rest:
            part = self.socket.recv(1 << 16)
            if not part:
                raise ConnectionError("the game closed the connection")
            self.rest += part
        line, self.rest = self.rest.split(b"\n", 1)
        return json.loads(line)

    def ask(self, do, seconds=60, **more):
        self.send(do, **more)
        return self.line(seconds)


def game():
    try:
        return Game()
    except (OSError, ValueError):
        sys.exit("no game in debug mode is running")


def show(reply):
    print(json.dumps(reply, indent=1, ensure_ascii=False))
    if "failed" in reply:
        sys.exit(1)


def notes(name):
    """Folders of the notes that lack a file of this name."""
    folders = sorted((USER / "notes").glob("[0-9]*"))
    return [f for f in folders if (f / "note.json").exists() and not (f / name).exists()]


def tell(folder):
    note = json.loads((folder / "note.json").read_text("utf8"))
    print(f"NOTE {note['number']}: {note['text']}\n  {folder / 'marked.png'}")
    for mark in note["marks"]:
        for place, sees in mark["sees"].items():
            trees = ", ".join(f"{t['species']} #{t['id']} model {t['model']} at {t['distance']} m" for t in sees["trees"][:3])
            things = ", ".join(t["what"] for t in sees["things"])
            far = f" at {sees['distance']} m" if "distance" in sees else ""
            print(f"  {place if mark['drawn'] else 'middle of the picture'}: {sees['surface']}{far}; trees: {trees or 'none'}; things: {things or 'none'}")


def wait():
    known_file = USER / "live-errors.json"
    known = json.loads(known_file.read_text("utf8")) if known_file.exists() else []
    link = None
    while True:
        fresh = notes("seen")
        for folder in fresh:
            tell(folder)
            (folder / "seen").touch()
        if fresh:
            return
        try:
            if link is None:
                link = Game()
                link.send("listen")
            event = link.line(1.0)
        except TimeoutError:
            continue
        except (OSError, ValueError):
            link = None
            time.sleep(1.0)
            continue
        error = event.get("error")
        if error and error["kind"] in ("script", "shader") and [error["where"], error["what"]] not in known:
            known.append([error["where"], error["what"]])
            known_file.write_text(json.dumps(known[-200:]), "utf8")
            print(f"ERROR {error['kind']} {error['where']}: {error['what']}\n{error['trace']}")
            return


def git(*arguments):
    return subprocess.run(["git", "-C", str(ROOT), *arguments], capture_output=True, check=False)


def even(data):
    return data.replace(b"\r\n", b"\n")


def push(files):
    """Copies the files and reloads them; puts the former ones back when they fail."""
    if not files:
        names = git("diff", "--name-only", "HEAD", "--", "game/scripts", "game/shaders").stdout.decode().split()
        files = [ROOT / n for n in names]
    if BUSY in (Path(f).resolve() for f in files):
        sys.exit("live.gd cannot be replaced while it runs: hand over to a new build instead; nothing was pushed")
    link = game()
    target = Path(link.door["game"])
    pushed = target / ".godot/pushed"
    before = {}
    for file in map(Path, files):
        name = file.resolve().relative_to(ROOT / "game")
        old = target / name
        if file.suffix not in HOT or not old.exists():
            sys.exit(f"{name} cannot be replaced in a running game: build, then hand over")
        now, ours = even(old.read_bytes()), git("show", f"HEAD:game/{name.as_posix()}").stdout
        last = pushed / name
        if now not in (even(ours), even(file.read_bytes())) and not (last.exists() and even(last.read_bytes()) == now):
            sys.exit(f"{name} of the running game has changes that this checkout lacks: merge them first")
        before[name] = (old.read_bytes(), file.read_bytes())
    if not before:
        sys.exit("nothing to push")
    same_place = target.resolve() == (ROOT / "game").resolve()
    for name, (_, new) in before.items():
        (target / name).write_bytes(new)
    reply = link.ask("reload", files=[f"res://{n.as_posix()}" for n in before])
    for name, (old, new) in before.items():
        if "failed" not in reply:
            (pushed / name).parent.mkdir(parents=True, exist_ok=True)
            (pushed / name).write_bytes(new)
        elif not same_place:
            (target / name).write_bytes(old)
    show(reply)


def answer(number, text):
    folder = USER / "notes" / f"{int(number):04d}"
    if not (folder / "note.json").exists():
        sys.exit(f"there is no note {number}")
    (folder / "seen").touch()
    (folder / "answer.txt").write_text(text, "utf8")
    try:
        Game().ask("say", text=f"Note {int(number)}: {text}")
    except (OSError, ValueError):
        print("answered; no game is running to say it")


def main():
    sys.stdout.reconfigure(encoding="utf8")
    do, rest = (sys.argv[1], sys.argv[2:]) if len(sys.argv) > 1 else ("", [])
    if do == "wait":
        wait()
    elif do == "notes":
        for folder in notes("none" if "--all" in rest else "answer.txt"):
            tell(folder)
    elif do == "state":
        show(game().ask("state"))
    elif do == "picture" and rest:
        show(game().ask("picture", file=str(Path(rest[0]).resolve())))
    elif do == "run" and rest:
        show(game().ask("run", 600, code=sys.stdin.read() if rest[0] == "-" else rest[0]))
    elif do == "push":
        push(rest)
    elif do == "say" and rest:
        show(game().ask("say", text=" ".join(rest)))
    elif do == "answer" and len(rest) > 1:
        answer(rest[0], " ".join(rest[1:]))
    elif do == "handover" and rest:
        show(game().ask("handover", 240, game=str(Path(rest[0]).resolve())))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
