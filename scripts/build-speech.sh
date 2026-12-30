#!/bin/zsh
# Builds the speech engine (Rust), a separate program the app starts only while it makes subtitles.
# The language model isn't part of the app; people download it from there.
#
#   scripts/build-speech.sh       build/speech.noindex/open-player-listen, if its source changed
#
# Uses the Rust in build/rust.noindex if there is one, else the cargo on the PATH. To put Rust just
# there, touching nothing else on the Mac:
#   export RUSTUP_HOME=$PWD/build/rust.noindex/rustup CARGO_HOME=$PWD/build/rust.noindex/cargo
#   curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal --no-modify-path
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
source="$root/Speech/open-player-listen"
out="$root/build/speech.noindex"
engine="$out/open-player-listen"
library="$out/tinyasr"
revision=c2e03f26442ab2e4b9e14c3919a85eede2f86d84

stamp() { cat "$source/Cargo.toml" "$source/Cargo.lock" "$source/src/main.rs" "$root/scripts/build-speech.sh" | shasum -a 256; }
[[ -x "$engine" && "$(cat "$engine.stamp" 2>/dev/null)" == "$(stamp)" ]] && exit 0

local_rust="$root/build/rust.noindex"
if [[ -x "$local_rust/cargo/bin/cargo" ]]; then
  export RUSTUP_HOME="$local_rust/rustup" CARGO_HOME="$local_rust/cargo" PATH="$local_rust/cargo/bin:$PATH"
fi
command -v cargo >/dev/null || { echo "Rust is needed for the speech engine (see scripts/build-speech.sh)"; exit 1; }
export MACOSX_DEPLOYMENT_TARGET=14.0 CARGO_TARGET_DIR="$root/build/speech.noindex/target"
# Keep this machine's folder names out of the program.
export RUSTFLAGS="--remap-path-prefix=${CARGO_HOME:-$HOME/.cargo}=/cargo --remap-path-prefix=$root=/open-player"
mkdir -p "$out"
if [[ "$(git -C "$library" rev-parse HEAD 2>/dev/null)" != "$revision" || ! -f "$library/Cargo.toml" ]]; then
  rm -rf "$library"
  git init --quiet "$library"
  git -C "$library" remote add origin https://github.com/dkaraush/tinyasr
  git -C "$library" sparse-checkout set --no-cone '/*' '!/models' '!/web' '!/checkpoints' '!/train'
  git -C "$library" fetch --quiet --depth 1 --filter=blob:none origin $revision
  git -C "$library" -c advice.detachedHead=false checkout --quiet FETCH_HEAD
fi
echo "Building the speech engine (a few minutes the first time)"
cargo build --quiet --release --locked --manifest-path "$source/Cargo.toml"
cp "$CARGO_TARGET_DIR/release/open-player-listen" "$engine"
stamp > "$engine.stamp"
