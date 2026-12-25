#!/bin/bash
# Everything, from an empty machine to the film. DATA must already hold ground, wood and music.
set -e
D=$(dirname "$0"); . "$D/settings.sh"
for need in ground wood music; do [ -e "$DATA/$need" ] || [ $need = music -a -e "$MUSIC" ] || { echo "missing: $DATA/$need"; exit 1; }; done
bash "$D/setup.sh"
bash "$D/graphics.sh" > "$WORK/graphics.log" 2>&1 & graphics=$!
bash "$D/film.sh"
wait $graphics || { cat "$WORK/graphics.log"; exit 1; }
bash "$D/cut.sh"
