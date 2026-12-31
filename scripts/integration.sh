#!/bin/sh
# Requires the debug outputs of moon build --target all.
set -eu
for backend in wasm wasm-gc js native; do
  result="$(moon run cmd/main --target "$backend" -- 20 10 3 4 pieces loose)"
  printf '%s\n' "$result" | grep -Fq '16 箱 + 2 盒 + 2 件'
  result="$(moon run cmd/main --target "$backend" -- 20 10 3 4 cases whole)"
  printf '%s\n' "$result" | grep -Fq '应发 240 件'
  status=0
  result="$(moon run cmd/main --target "$backend" -- 20 10 3 4 pieces whole)" || status=$?
  test "$status" -eq 1
  printf '%s\n' "$result" | grep -Fq '余 8 件'
  status=0
  moon run cmd/main --target "$backend" -- 2147483648 10 3 4 cases whole >/dev/null || status=$?
  test "$status" -eq 2
  status=0
  result="$(moon run cmd/main --target "$backend" -- 20 10 3 4 pieces maybe)" || status=$?
  test "$status" -eq 2
  printf '%s\n' "$result" | grep -Fq 'whole 或 loose'
  printf 'CLI on %s: OK\n' "$backend"
done
node cmd/batch/check.mjs
node web/build.mjs
node web/check.mjs
node cmd/audit/check.mjs
node web/check-desk.mjs
node scripts/render_example.mjs --check
python3 scripts/package_demo.py
