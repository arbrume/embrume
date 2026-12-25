#!/bin/bash
# Films the takes in the game: film.sh ["NAME|TAKE,TAKE|ARGUMENTS"...], side by side. Without arguments, all of them.
. "$(dirname "$0")/settings.sh"
if [ $# = 0 ]; then
  bash "$0" "m1|waking,alone|--who=man" "m2|shore,trees|--who=woman" "m3|islands,canopy|--who=man" "m4|woods,pluck,craft|--who=man" \
    "m5|timber|--who=man" "m6|fishing|--who=woman" "m7|deer|--who=man" "m8|hut|--who=woman" || exit 1
  exec bash "$0" "n1|night_in|--who=woman" "n2|light,stones|--who=man" "n3|raft,sailing|--who=man" "n4|gale|--who=man" \
    "n5|turning,landfall|--who=woman" "n6|away|--who=woman" "n7|tundra,savanna|--who=man" "n8|jungle,boreal|--who=man"
fi
for need in "$WORLD/world.json" "$DATA/flora/flora.json" "$DATA/ground" "$DATA/wood"; do [ -e "$need" ] || { echo "missing: $need"; exit 1; }; done
cd "$REPO"; mkdir -p game/bin "$WORK/import" "$WORK/logs"
# A new file, not new content: a running game would crash on it.
cp --remove-destination "$CARGO_TARGET_DIR/release/libembrume_godot.so" game/bin/
[ -e game/.godot ] || ln -sfn "$WORK/import" game/.godot
trap 'rm -f "$REPO/game/override.cfg"' EXIT
printf '[editor]\nmovie_writer/video_quality=0.95\nmovie_writer/mjpeg_quality=0.95\n' > game/override.cfg
# Twice: on a new machine the first run may end before every model is written.
for i in 1 2; do "$GODOT_BIN" --path game --headless --import; done > "$WORK/logs/import.log" 2>&1
grep -A3 "SCRIPT ERROR\|SHADER ERROR\|Parse Error" "$WORK/logs/import.log" | head -40
for c in "$@"; do IFS='|' read -r name takes args <<< "$c"
  ( home=$WORK/home/$name log=$WORK/logs/$name.log; rm -rf "$home"; mkdir -p "$home"
    XDG_DATA_HOME=$home timeout "${LIMIT:-1500}" xvfb-run -a -s "-screen 0 1920x1080x24" "$GODOT_BIN" --path game --resolution 1920x1080 \
      --write-movie "$PLATES/$name.avi" --fixed-fps 60 -- --world="$WORLD" --data="$DATA" --new --script=res://checks/film.gd --takes="$takes" $args > "$log" 2>&1
    echo "exit $?" >> "$log"; grep "^TAKE" "$log" > "$PLATES/$name.txt" ) &
done; wait
bad=0
for c in "$@"; do IFS='|' read -r name takes _ <<< "$c"; echo "== $name"
  grep "^TAKE\|FAIL\|ERROR\|rror:\|^exit" "$WORK/logs/$name.log" | head -40
  grep -q "^exit 0" "$WORK/logs/$name.log" && [ -s "$PLATES/$name.txt" ] || bad=1
done
exit $bad
