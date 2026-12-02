#!/usr/bin/env bash
# Static checks run before every commit and in CI:
#   1. StyLua formatting
#   2. selene lint (Roblox + TestEZ standard library)
#   3. Rojo build of the game place and the test place
set -euo pipefail
cd "$(dirname "$0")/.."

echo "== stylua"
stylua --check src tests

echo "== selene"
selene src tests

echo "== rojo build (game)"
out_dir="$(mktemp -d)"
trap 'rm -rf "$out_dir"' EXIT
rojo build default.project.json --output "$out_dir/BloodRush.rbxlx"

echo "== rojo build (tests)"
mkdir -p DevPackages # test place mounts DevPackages; empty until `wally install`
rojo build test.project.json --output "$out_dir/BloodRush-Tests.rbxlx"

echo "All static checks passed."
