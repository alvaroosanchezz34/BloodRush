#!/usr/bin/env bash
# Static checks run before every commit and in CI:
#   1. StyLua formatting
#   2. selene lint (Roblox + TestEZ standard library)
#   3. Rojo build of the game place and the test place
#   4. Offline unit tests with Lune (specs that do not need Roblox Studio)
set -euo pipefail
cd "$(dirname "$0")/.."

echo "== stylua"
stylua --check src tests tools

echo "== selene"
selene src tests

echo "== rojo build (game)"
out_dir="$(mktemp -d)"
trap 'rm -rf "$out_dir"' EXIT
rojo build default.project.json --output "$out_dir/BloodRush.rbxlx"

echo "== rojo build (tests)"
mkdir -p DevPackages # test place mounts DevPackages; empty until `wally install`
rojo build test.project.json --output "$out_dir/BloodRush-Tests.rbxlx"

echo "== unit tests (lune, offline)"
lune run tools/lune/run-tests.luau > "$out_dir/tests.log" 2>&1 || { cat "$out_dir/tests.log"; exit 1; }
tail -n 1 "$out_dir/tests.log"

echo "All checks passed."
