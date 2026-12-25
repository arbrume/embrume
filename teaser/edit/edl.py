"""The cut of the teaser: writes edl.json. Seconds; `from` counts within the take."""
import json, sys
S = []
def shot(take, start, length, say=(), over=(), **more):
    S.append({"take": take, "from": start, "len": length, "say": list(say), "over": list(over), **more})
MARK = {}
def mark(name): MARK[name] = sum(s["len"] for s in S)

NIGHT = "eq=gamma=1.28:saturation=1.05"
STORM = "eq=contrast=1.06:saturation=0.85:gamma=1.08,colorbalance=bs=0.05:bm=0.04"
# 1. waking
shot("waking", 1.3, 6.9, [["m-sand", 1.9]])
shot("waking", 12.0, 2.4)
shot("shore", 0.6, 7.0, [["w-how", 0.4]])
shot("alone", 1.8, 7.1, [["m-hello", 0.3]])
shot("islands", 0.5, 6.4, [["w-island", 0.6]], out=0.5)
# 2. living
mark("living")
shot("woods", 0.6, 4.6, [["m-plan", 0.4]], [["oak", 0.8]])
shot("pluck", 0.3, 2.7)
shot("trees", 0.4, 5.2, [["w-trees", 0.7]], [["beech", 0.6]])
shot("canopy", 1.0, 2.3)
shot("craft", 0.3, 6.0, [["m-axe", 0.2]])
shot("timber", 0.6, 6.6, [["m-timber", 2.3]], [["pine", 0.3]])
shot("fishing", 5.0, 7.5, [["w-fish", 0.9]])
shot("deer", 0.4, 3.6, [["m-deer", 0.2]])
shot("spear", 2.2, 2.7)
shot("hut", 0.5, 5.4)
shot("door", 0.3, 5.2, [["w-door", 0.5]])
# 3. the light
mark("night")
shot("rain", 0.6, 4.4, [["w-rain", 0.3]])
shot("bed", 0.7, 3.7)
shot("light", 0.4, 7.1, [["m-light", 0.3]], look="eq=gamma=1.12")
shot("stones", 0.4, 4.0, [["w-lit", 1.0]], look="eq=gamma=1.12")
shot("fade", 0.0, 6.6, [["m-hill", 1.1]])
# 4. the sea
mark("sea")
shot("raft", 0.0, 6.2, [["m-float", 0.1]])
shot("sailing", 1.0, 3.4)
mark("storm")
shot("turning", 0.8, 6.0, [["w-weather", 0.4]], look=STORM)
shot("gale", 3.8, 4.8, [["m-hold", 1.4]], look=STORM)
shot("gale_deck", 1.0, 3.1, look=STORM)
mark("land")
shot("landfall", 3.0, 5.4, [["w-land", 0.7]], **{"in": 0.5})
shot("tundra", 0.8, 4.4, [["m-snow", 0.7]], [["tundra", 1.4]])
shot("boreal", 0.4, 2.5, [], [["boreal", 0.1]])
shot("savanna", 0.6, 2.5, [], [["savanna", 0.1]])
shot("jungle", 0.6, 2.5, [], [["jungle", 0.1]])
mark("away")
shot("away", 0.6, 7.8, [["w-leaving", 1.2]], [["reveal", 6.5]])
S.append({"len": 7.8})
end = sum(s["len"] for s in S)
m = MARK
music = [
    {"file": "1-awakening.mp3", "from": 20, "at": 0.5, "to": m["living"] + 1.5, "in": 3, "out": 3, "gain": -1},
    {"file": "3-island.mp3", "from": 0, "at": m["living"] - 0.5, "to": m["night"] + 1.5, "in": 1, "out": 3, "gain": -9},
    {"file": "2-beacon.mp3", "from": 0, "at": m["night"] + 1, "to": m["sea"] + 1.0, "in": 5, "out": 3, "gain": -13},
    {"file": "sailing/01-open-sea.mp3", "from": 60, "at": m["sea"] - 0.8, "to": m["storm"] + 1.2, "in": 1.5, "out": 2.5, "gain": -11},
    {"file": "5-storm.mp3", "from": 60, "at": m["storm"] - 0.5, "to": m["land"] + 0.6, "in": 2, "out": 1.6, "gain": -8},
    {"file": "sailing/09-land-in-sight.mp3", "from": 60, "at": m["land"] - 0.2, "to": end, "in": 3, "out": 4, "gain": -11},
]
at = 0
dips = []
for s in S:
    if s.get("take") == "fishing": dips = [[at + 0.3, at + 4.2, 0.4]]  # under her murmur
    at += s["len"]
json.dump({"shots": S, "music": music, "dips": dips, "amb": -4, "crf": 20}, open(sys.argv[1], "w"), indent=1)
print(f"{end:.1f} s", {k: round(v, 1) for k, v in m.items()})
at = 0
for s in S:
    for name, t in s.get("over", []):
        if name == "reveal": print("end card at frame", round((at + t) * 60))
    at += s["len"]
