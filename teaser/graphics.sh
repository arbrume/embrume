#!/bin/bash
# Renders the labels and the logo animation with Remotion: graphics.sh [NAME...], all without arguments.
set -o pipefail
. "$(dirname "$0")/settings.sh"
V=v24.24.0; T=node-$V-linux-x64
export PATH=$WORK/node/bin:$PATH
if ! command -v node >/dev/null; then
  mkdir -p "$WORK/node"; cd "$WORK"
  curl -sfO https://nodejs.org/dist/$V/$T.tar.xz && curl -sf https://nodejs.org/dist/$V/SHASUMS256.txt | grep " $T.tar.xz" | sha256sum -c \
    && tar -xJf $T.tar.xz -C node --strip-components 1 || exit 1
fi
# Rendered from a copy, so that the packages stay out of the repository.
mkdir -p "$WORK/remotion"; cp -r "$HERE"/graphics/. "$WORK/remotion/"; cd "$WORK/remotion"
[ -d node_modules ] || npm ci --ignore-scripts --no-audit --no-fund 2>&1 | tail -3 || exit 1
npx tsc --noEmit -p . || exit 1
want=" $* "; bad=0
g() { [ "$want" = "  " ] || [[ "$want" == *" $1 "* ]] || return 0
  # Without the colour space, the logo's colours shift in the film.
  npx remotion render src/index.tsx $2 "$OVERLAYS/$1.mov" --props="$3" --codec=prores --prores-profile=4444 --pixel-format=yuva444p10le \
    --image-format=png --color-space=bt709 --concurrency=4 --log=error || bad=1; }
g reveal Reveal '{}'
g tundra Label '{"name":"Tundra","latin":"","frames":140,"top":470}'
g savanna Label '{"name":"Savanna","latin":"","frames":130}'
g jungle Label '{"name":"Tropical rainforest","latin":"","frames":130}'
g boreal Label '{"name":"Boreal forest","latin":"","frames":130}'
g beech Label '{"name":"European beech","latin":"Fagus sylvatica","frames":210}'
g oak Label '{"name":"Pedunculate oak","latin":"Quercus robur","frames":190}'
g pine Label '{"name":"Canary Island pine","latin":"Pinus canariensis","frames":170}'
ls -la "$OVERLAYS"; exit $bad
