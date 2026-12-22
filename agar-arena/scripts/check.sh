#!/usr/bin/env bash
# Every check that does not need Roblox Studio. Run it before each commit.
#   1. StyLua: formatting
#   2. selene: lint
#   3. Rojo: the place builds
#   4. Lune: the specs in tests/specs, against the real scripts. They are shared between as
#      many processes as this computer has cores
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
parts=$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 2)
pids=()
for part in $(seq 1 "$parts"); do
	lune run tests/run.luau "part=$part/$parts" >"build/tests-$part.txt" 2>&1 &
	pids+=($!)
done
failed=0
for index in "${!pids[@]}"; do
	wait "${pids[$index]}" || failed=1
	# What went well needs no attention.
	grep -v -E '^  ok |\.spec\.luau$' "build/tests-$((index + 1)).txt" || true
done
if [ "$failed" -ne 0 ]; then
	echo "Some tests failed."
	exit 1
fi

echo "All checks passed."
