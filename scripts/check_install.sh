#!/bin/sh
# Verify that the REAPER install matches this checkout and still parses.
set -eu

ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
DEST="${FXTB_INSTALL_DIR:-$HOME/Library/Application Support/REAPER/Scripts/FXThumbBrowser}"
PLUGINS_DIR="${FXTB_PLUGINS_DIR:-$HOME/Library/Application Support/REAPER/UserPlugins}"

if [ ! -d "$DEST" ]; then
  printf 'ERROR: install directory not found: %s\n' "$DEST" >&2
  exit 1
fi

failed=0
checked=0

check_file() {
  src="$1"
  dst="$2"
  checked=$((checked + 1))
  if [ ! -f "$dst" ]; then
    printf 'MISSING %s\n' "${dst#"$DEST"/}"
    failed=$((failed + 1))
  elif ! cmp -s "$src" "$dst"; then
    printf 'DIFF    %s\n' "${dst#"$DEST"/}"
    failed=$((failed + 1))
  fi
}

check_file "$ROOT/FXThumbBrowser.lua" "$DEST/FXThumbBrowser.lua"
check_file "$ROOT/README.md" "$DEST/README.md"
for src in "$ROOT"/modules/*.lua; do
  [ -f "$src" ] || continue
  check_file "$src" "$DEST/modules/$(basename "$src")"
done

if [ -f "$ROOT/native/reaper_fxthumb_window_arm64.dylib" ]; then
  check_file "$ROOT/native/reaper_fxthumb_window_arm64.dylib" "$PLUGINS_DIR/reaper_fxthumb_window_arm64.dylib"
fi

for required in "$DEST/data" "$DEST/thumbs"; do
  if [ ! -d "$required" ]; then
    printf 'MISSING %s\n' "${required#"$DEST"/}"
    failed=$((failed + 1))
  fi
done

if command -v luac >/dev/null 2>&1; then
  while IFS= read -r lua_file; do
    [ -f "$lua_file" ] || continue
    if ! luac -p "$lua_file" >/dev/null 2>&1; then
      printf 'SYNTAX  %s\n' "${lua_file#"$DEST"/}"
      failed=$((failed + 1))
    fi
  done <<EOF
$DEST/FXThumbBrowser.lua
$(find "$DEST/modules" -maxdepth 1 -name '*.lua' -type f | sort)
EOF
fi

if [ "$failed" -gt 0 ]; then
  printf 'check FAILED: %s file(s) checked, %s problem(s); run scripts/install.sh\n' "$checked" "$failed" >&2
  exit 1
fi

printf 'check OK: %s file(s) in sync at %s\n' "$checked" "$DEST"
