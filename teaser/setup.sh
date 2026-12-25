#!/bin/bash
# On an empty Ubuntu 24.04 machine, as root: tools, the game's library, the world and its plants.
set -eo pipefail
. "$(dirname "$0")/settings.sh"
apt-get update -q >"$WORK/apt.log" 2>&1
apt-get install -yq --no-install-recommends build-essential pkg-config cmake clang curl ffmpeg xz-utils xvfb xauth fonts-dejavu-core python3-numpy \
  libnss3 libatk1.0-0t64 libatk-bridge2.0-0t64 libcups2t64 libxdamage1 libgbm1 libasound2t64 libpango-1.0-0 libcairo2 libxcomposite1 >>"$WORK/apt.log" 2>&1
[ -x ~/.cargo/bin/cargo ] || curl -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal >"$WORK/rustup.log" 2>&1
export PATH=~/.cargo/bin:$PATH
cargo build --release --manifest-path "$REPO/native/Cargo.toml" 2>&1 | tail -3
[ -e "$WORLD/world.json" ] || "$CARGO_TARGET_DIR/release/worldgen" 21 "$WORLD" | tail -2
mkdir -p "$DATA/flora"
[ -e "$DATA/flora/flora.json" ] || "$CARGO_TARGET_DIR/release/flora" "$WORLD" "$DATA/flora" | tail -2
