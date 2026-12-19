#!/bin/sh
# Copy the runnable script and modules into REAPER, without touching user data.
set -eu

ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
DEST="${FXTB_INSTALL_DIR:-$HOME/Library/Application Support/REAPER/Scripts/FXThumbBrowser}"
PLUGINS_DIR="${FXTB_PLUGINS_DIR:-$HOME/Library/Application Support/REAPER/UserPlugins}"
DRY_RUN=0

if [ "${1:-}" = "--dry-run" ]; then
  DRY_RUN=1
  shift
fi

if [ "$#" -gt 0 ]; then
  printf 'Usage: %s [--dry-run]\n' "$0" >&2
  exit 2
fi

if [ ! -f "$ROOT/FXThumbBrowser.lua" ]; then
  printf 'ERROR: source repo not found at %s\n' "$ROOT" >&2
  exit 1
fi

if [ "$DRY_RUN" = 0 ]; then
  mkdir -p "$DEST/modules" "$DEST/data" "$DEST/thumbs"
fi

copy_if_changed() {
  src="$1"
  dst="$2"
  if [ -f "$dst" ] && cmp -s "$src" "$dst"; then
    return 0
  fi
  if [ "$DRY_RUN" = 1 ]; then
    printf 'would copy %s\n' "${dst#"$DEST"/}"
    return 0
  fi
  mkdir -p "$(dirname "$dst")"
  cp "$src" "$dst"
  printf 'copied %s\n' "${dst#"$DEST"/}"
}

copy_if_changed "$ROOT/FXThumbBrowser.lua" "$DEST/FXThumbBrowser.lua"
copy_if_changed "$ROOT/README.md" "$DEST/README.md"

for src in "$ROOT"/modules/*.lua; do
  [ -f "$src" ] || continue
  copy_if_changed "$src" "$DEST/modules/$(basename "$src")"
done

if [ -f "$ROOT/native/reaper_fxthumb_window_arm64.dylib" ]; then
  if [ "$DRY_RUN" = 0 ]; then
    mkdir -p "$PLUGINS_DIR"
  fi
  if [ "$DRY_RUN" = 1 ]; then
    if [ ! -f "$PLUGINS_DIR/reaper_fxthumb_window_arm64.dylib" ] || ! cmp -s "$ROOT/native/reaper_fxthumb_window_arm64.dylib" "$PLUGINS_DIR/reaper_fxthumb_window_arm64.dylib"; then
      printf 'would copy reaper_fxthumb_window_arm64.dylib -> UserPlugins\n'
    fi
  elif [ ! -f "$PLUGINS_DIR/reaper_fxthumb_window_arm64.dylib" ] || ! cmp -s "$ROOT/native/reaper_fxthumb_window_arm64.dylib" "$PLUGINS_DIR/reaper_fxthumb_window_arm64.dylib"; then
    cp "$ROOT/native/reaper_fxthumb_window_arm64.dylib" "$PLUGINS_DIR/reaper_fxthumb_window_arm64.dylib"
    printf 'copied reaper_fxthumb_window_arm64.dylib -> UserPlugins\n'
  fi
fi

if [ "$DRY_RUN" = 1 ]; then
  printf 'install dry-run OK: %s\n' "$DEST"
else
  printf 'install OK: %s\n' "$DEST"
fi
