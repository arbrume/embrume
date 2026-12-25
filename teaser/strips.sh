#!/bin/bash
# A sheet of pictures of each take, one every 0.75 s, in WORK/strips: strips.sh [TAKE...]
. "$(dirname "$0")/settings.sh"
mkdir -p "$WORK/strips"
[ $# = 0 ] && set -- $(cat "$PLATES"/*.txt | cut -d' ' -f2)
for take in "$@"; do
  list=$(grep -l "^TAKE $take " "$PLATES"/*.txt | head -1); [ -n "$list" ] || { echo "no take $take"; continue; }
  read -r _ _ a b < <(grep "^TAKE $take " "$list")
  ffmpeg -v error -y -ss "$(python3 -c "print($a/60)")" -i "${list%.txt}.avi" -t "$(python3 -c "print(($b-$a)/60)")" \
    -vf "fps=4/3,scale=480:-1,tile=4x5" -frames:v 1 -q:v 4 "$WORK/strips/$take.jpg" </dev/null &
done; wait
