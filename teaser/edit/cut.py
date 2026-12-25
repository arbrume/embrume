"""Cuts the teaser: shots, graphics, subtitles last, and the sound.

cut.py EDL.json OUT.mp4 [sound], run by cut.sh, which sets the folders."""
import json, subprocess, sys, pathlib, re, os
from concurrent.futures import ThreadPoolExecutor
E = json.load(open(sys.argv[1])); OUT = sys.argv[2]
FPS = 60
M, G, S, MU, HERE = (pathlib.Path(os.environ[k]) for k in ("PLATES", "OVERLAYS", "VOICES", "MUSIC", "HERE"))
T = pathlib.Path(os.environ["WORK"]) / "cut"; T.mkdir(exist_ok=True)

def ff(*a, need=True):
    p = subprocess.run(["ffmpeg", "-hide_banner", "-y", *map(str, a)], capture_output=True, text=True)
    if need and p.returncode: sys.exit(p.stderr[-3000:])
    return p.stderr

takes = {}
for log in M.glob("*.txt"):
    for name, a, b in re.findall(r"TAKE (\S+) (\d+) (\d+)", log.read_text()):
        takes[name] = (log.with_suffix(".avi"), int(a), int(b))

shots, at = E["shots"], 0
for i, s in enumerate(shots):
    s["n"] = round(s["len"] * FPS); s["at"] = at / FPS; at += s["n"]
total = at / FPS

def shot(i):
    s = shots[i]; out = T / f"shot{i:02}.mkv"; d = s["n"] / FPS
    fade = lambda k: s.get(k, 0)
    look = [f"fade=t=in:d={fade('in')}"] * bool(fade("in")) + [f"fade=t=out:d={fade('out')}:st={d - fade('out')}"] * bool(fade("out"))
    if "take" not in s:
        ff("-f", "lavfi", "-i", f"color=black:s=1920x1080:r={FPS}", "-f", "lavfi", "-i", "anullsrc=r=48000:cl=stereo", "-t", d, *enc(), out); return
    file, a, b = takes[s["take"]]; first = a + round(s.get("from", 0) * FPS)
    if first + s["n"] > b + 2: print(f"!! {s['take']} is short by {(first + s['n'] - b) / FPS:.2f} s")
    v = ",".join(["setpts=PTS-STARTPTS", *([s["look"]] if s.get("look") else []), *look, "format=yuv420p"])
    fi, fo = max(fade("in"), .03), max(fade("out"), .03)
    au = f"aresample=48000,volume={s.get('amb', 0)}dB,afade=t=in:d={fi},afade=t=out:d={fo}:st={d - fo},apad"
    ff("-ss", f"{first / FPS - .002:.4f}", "-i", file, "-vf", v, "-af", au, "-frames:v", s["n"], "-t", d, *enc(), out)

def enc(): return ["-c:v", "libx264", "-preset", "veryfast", "-crf", "12", "-bf", "0", "-r", FPS, "-pix_fmt", "yuv420p", "-c:a", "pcm_s16le", "-ar", "48000", "-ac", "2"]

fresh = len(sys.argv) < 4  # with a third argument, only the sound is made again
if fresh:
  with ThreadPoolExecutor(4) as pool: list(pool.map(shot, [i for i in range(len(shots))]))
if fresh: (T / "list.txt").write_text("".join(f"file 'shot{i:02}.mkv'\n" for i in range(len(shots))))
if fresh: ff("-f", "concat", "-safe", "0", "-i", T / "list.txt", "-c", "copy", T / "base.mkv")

# ---- subtitles ----
words = json.load(open(S / "words.json", encoding="utf-8"))
def stamp(t): c = round(t * 100); return f"{c // 360000}:{c // 6000 % 60:02}:{c // 100 % 60:02}.{c % 100:02}"
said, lines = [], []
for s in shots:
    for key, t in s.get("say", []):
        said.append((key, s["at"] + t))
said.sort(key=lambda x: x[1])
for key, t in said:
    for w in words[key]:
        a, b = t + w[1], t + w[2]
        lines.append([a, b, w[0]])
for k, (a, b, w) in enumerate(lines):
    ends = [s['at'] + s['len'] for s in shots if s['at'] + s['len'] >= b - .05]
    lines[k][1] = min(b + .45, ends[0] - .03, lines[k + 1][0] - .02 if k + 1 < len(lines) else total)
(T / "subs.ass").write_text("""[Script Info]
ScriptType: v4.00+
PlayResX: 1920
PlayResY: 1080
[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, OutlineColour, BackColour, Bold, Italic, Spacing, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV
Style: Say,Barlow Condensed Medium,66,&H00FFFFFF,&H20100C0A,&H60000000,0,0,1,1,4,2,2,200,200,70
[Events]
Format: Layer, Start, End, Style, Text
""" + "".join(f"Dialogue: 0,{stamp(a)},{stamp(b)},Say,{{\\fad(80,80)}}{w}\n" for a, b, w in lines))

# ---- picture ----
def picture():
    ins, chain, last = ["-i", T / "base.mkv"], [], "0:v"
    n = 1
    for s in shots:
        for g, t in s.get("over", []):
            ins += ["-i", G / f"{g}.mov"]; a = s["at"] + t
            chain.append(f"[{n}:v]setpts=PTS-STARTPTS+{a:.4f}/TB[g{n}];[{last}][g{n}]overlay=eof_action=pass:enable='gte(t,{a:.4f})'[v{n}]"); last = f"v{n}"; n += 1
    chain.append(f"[{last}]ass={T}/subs.ass:fontsdir={HERE}/graphics/public,format=yuv420p[v]")
    ff(*ins, "-filter_complex", ";".join(chain), "-map", "[v]", "-an", "-c:v", "libx264", "-preset", "medium", "-crf", E.get("crf", 17), "-r", FPS, "-color_primaries", "bt709", "-color_trc", "bt709", "-colorspace", "bt709", T / "picture.mp4")

# ---- sound ----
def lift(x, phrases):
    """Brings the murmured phrases of a line up towards -22 dB, by 11 dB at most."""
    import numpy as np
    g = np.zeros(len(x))
    for _, a, b in phrases:
        i, j = round(a * 48000), round(b * 48000)
        g[i:j] = np.clip(-22 - 20 * np.log10(np.sqrt(np.mean(x[i:j] ** 2)) + 1e-6), 0, 11)
    n = 4800; g = np.convolve(np.pad(g, n // 2, mode="edge"), np.ones(n) / n, "same")[n // 2:n // 2 + len(x)]
    return np.clip(x * 10 ** (g / 20)[:, None], -.85, .85)

def voices():
    """Lays each line at its place, at one loudness; placed by samples, since a graph of filters lost their ends."""
    import numpy as np, wave
    out = np.zeros((round(total * 48000) + 48000, 2))
    for key, t in said:
        r = ff("-i", S / f"{key}.mp3", "-af", "ebur128", "-f", "null", "-")
        loud = float(re.findall(r"I:\s+(-?[\d.]+) LUFS", r)[-1])
        raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(S / f"{key}.mp3"), "-af", f"volume={-17 - loud}dB,alimiter=limit=0.8:level=0,afade=t=in:d=0.02", "-ar", "48000", "-ac", "2", "-f", "f32le", "-"], capture_output=True).stdout
        x = lift(np.frombuffer(raw, "<f4").reshape(-1, 2), words[key]); k = round(t * 48000); x = x[:len(out) - k]; out[k:k + len(x)] += x
    with wave.open(str(T / "voices.wav"), "wb") as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(48000)
        w.writeframes((np.clip(out[:round(total * 48000)], -1, 1) * 32767).astype("<i2").tobytes())

def sound():
    ins, c, n = ["-i", T / "base.mkv"], [], 1
    voices(); ins += ["-i", T / "voices.wav"]; n = 2
    c.append("[1:a]asplit=3[talk][key][key2]")
    mu = []
    for m in E["music"]:
        ins += ["-ss", m.get("from", 0), "-i", MU / m["file"]]; d = m["to"] - m["at"]
        c.append(f"[{n}:a]aresample=48000,aformat=channel_layouts=stereo,atrim=0:{d},afade=t=in:d={m.get('in', 2)},afade=t=out:d={m.get('out', 2)}:st={d - m.get('out', 2)},volume={m.get('gain', 0)}dB,adelay={round(m['at'] * 1000)}:all=1[m{n}]"); mu.append(f"[m{n}]"); n += 1
    dip = "".join(f",volume='1-{1 - k}*clip(min((t-{a:.2f})/0.6,({b:.2f}-t)/0.6),0,1)':eval=frame" for a, b, k in E.get("dips", []))
    duck = "sidechaincompress=threshold=0.02:ratio={}:attack=120:release=1100:makeup=1"
    c.append(f"{''.join(mu)}amix=inputs={len(mu)}:normalize=0:duration=longest,apad,atrim=0:{total}{dip}[mus];[mus][key]{duck.format(8)}[mud]")
    c.append(f"[0:a]apad,atrim=0:{total},volume={E.get('amb', 0)}dB[amb];[amb][key2]{duck.format(3)}[amd]")
    c.append("[talk]asplit[talk1][st];[mud]asplit[mud1][sm];[amd]asplit[amd1][sa]")
    c.append("[talk1][mud1][amd1]amix=inputs=3:normalize=0:duration=longest[mix]")
    ff(*ins, "-filter_complex", ";".join(c), "-map", "[mix]", "-t", total, "-c:a", "pcm_f32le", T / "mix.wav", "-map", "[st]", "-t", total, T / "talk.wav", "-map", "[sm]", "-t", total, T / "music.wav", "-map", "[sa]", "-t", total, T / "amb.wav")
    goal = "loudnorm=I=-14:TP=-1.5:LRA=14"
    r = ff("-i", T / "mix.wav", "-af", goal + ":print_format=json", "-f", "null", "-"); j = json.loads(r[r.rindex("{"):r.rindex("}") + 1])
    ff("-i", T / "mix.wav", "-af", f"{goal}:measured_I={j['input_i']}:measured_TP={j['input_tp']}:measured_LRA={j['input_lra']}:measured_thresh={j['input_thresh']}:offset={j['target_offset']}:linear=true,aresample=48000", "-c:a", "pcm_s24le", T / "master.wav")

with ThreadPoolExecutor(2) as pool: [f.result() for f in ([pool.submit(picture)] if fresh else []) + [pool.submit(sound)]]
ff("-i", T / "picture.mp4", "-i", T / "master.wav", "-map", "0:v", "-map", "1:a", "-c:v", "copy", "-c:a", "aac", "-b:a", "320k", "-movflags", "+faststart", OUT)
(T / "cuts.txt").write_text(" ".join(f"{s['at']:.4f}" for s in shots[1:]))
print(f"total {total:.2f} s"); [print(f"{s['at']:7.2f} {s['len']:5.2f} {s.get('take', '-')} {[k for k, _ in s.get('say', [])]}") for s in shots]
