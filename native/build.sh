#!/bin/sh
set -eu

ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
OUT="$ROOT/native/reaper_fxthumb_window_arm64.dylib"

clang++ -std=c++17 -fobjc-arc -O2 -arch arm64 \
  -mmacosx-version-min=10.13 \
  -framework AppKit -framework Foundation \
  -dynamiclib -install_name @rpath/reaper_fxthumb_window_arm64.dylib \
  "$ROOT/native/reaper_fxthumb_window.mm" \
  -o "$OUT"

printf 'built %s\n' "$OUT"
