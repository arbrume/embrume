# Folders and programs of the teaser. Set any of them in the environment to use another.
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); REPO=$(dirname "$HERE")
export HERE REPO
export WORK=${WORK:-$HERE/work}                # everything made here: large, and can be made again
export PLATES=${PLATES:-$WORK/plates}          # the takes filmed in the game
export OVERLAYS=${OVERLAYS:-$WORK/overlays}    # the graphics, with their transparency
export WORLD=${WORLD:-$WORK/w21} DATA=${DATA:-$WORK/data}
export MUSIC=${MUSIC:-$DATA/music} VOICES=${VOICES:-$HERE/voices}
export GODOT_BIN=${GODOT_BIN:-godot}
export CARGO_TARGET_DIR=${CARGO_TARGET_DIR:-$WORK/target}
mkdir -p "$WORK" "$PLATES" "$OVERLAYS"
