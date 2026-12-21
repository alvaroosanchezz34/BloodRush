#!/usr/bin/env bash
# Every check that does not need Roblox Studio. Run it before each commit.
#   1. StyLua: formatting
#   2. selene: lint
#   3. Rojo: the place builds
#   4. Lune: the specs in tests/specs, against the real scripts
set -euo pipefail
cd "$(dirname "$0")/.."

echo "== stylua"
stylua --check src tests

echo "== selene"
[ -f roblox.yml ] || selene generate-roblox-std # needs internet, only once
selene src

echo "== rojo build"
mkdir -p build
rojo build --output build/AgarArena.rbxlx

echo "== tests"
lune run tests/run.luau

echo "All checks passed."
