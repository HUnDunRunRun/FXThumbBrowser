#!/bin/sh
set -u

ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
export FXTB_ROOT="$ROOT"

failed=0
count=0
for test in "$ROOT"/tests/test_*.lua; do
  [ -f "$test" ] || continue
  count=$((count + 1))
  printf '\n=== %s ===\n' "$(basename "$test")"
  if ! lua "$test"; then
    failed=$((failed + 1))
  fi
done

printf '\n=== summary: %s test file(s), %s failed ===\n' "$count" "$failed"
exit "$failed"
