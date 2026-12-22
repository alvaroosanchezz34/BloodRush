# AGAR ARENA

A competitive multiplayer survival game for Roblox: you are a cell, you grow by eating, you absorb smaller players and you fight to rule a circular arena. Built with Luau and Rojo, in independent phases.

**Status:** phase 2 (food and growth) is complete and waiting for validation in Roblox Studio. Phase 1 (foundations) is validated. See [docs/ROADMAP.md](docs/ROADMAP.md).

This folder is a complete project of its own. It shares the repository with another game but no code with it, and can be moved to its own repository as it is.

## What works today

- A circular arena, 1200 studs wide, with a top-down camera that follows the cell and zooms out as it grows.
- 1800 lights to eat, of three sizes. Eating makes the cell bigger and slower, and big cells lose mass slowly.
- Cells controlled with the mouse, or with a joystick that appears under the finger on touch screens.
- A server that decides everything that matters: clients only send the direction they want to go.
- Immediate, smooth movement in spite of network delay.
- Safe random spawning, start screen, mass counter and hints in English and Spanish.

## Quick start

You need Roblox Studio, Git and [Rokit](https://github.com/rojo-rbx/rokit), which installs the pinned tools.

```bash
cd agar-arena
```

```bash
rokit install
```

```bash
rojo build --output AgarArena.rbxlx
```

Open `AgarArena.rbxlx` in Roblox Studio and press **Play** (F5). The Workspace is empty while editing: the arena is built when the game starts.

To edit code and see the changes in Studio, install the plugin once with `rojo plugin install`, run the command below, and press **Connect** in the Rojo plugin with that same place open:

```bash
rojo serve
```

In Visual Studio Code open this folder, not its parent, so that the settings and the recommended extensions apply.

## Controls

| | Mouse and keyboard | Touch |
|---|---|---|
| Play | Click PLAY, Space or Enter | Tap PLAY |
| Move | Cell follows the cursor; close to the cell it slows down | Drag a finger anywhere |
| Performance and network figures | F3 | |
| Only in Studio: grow, shrink, respawn | L, K, R | |

## Tuning

Every value is in `src/shared/Config`, one file per topic: `Arena`, `Cell`, `Food`, `Camera`, `Input`, `Net`, `Theme`, `Text` and `Game`. They are frozen at runtime and checked when the server starts; a wrong value stops it with a message that names the value.

## Layout

| Path | In Roblox | Contents |
|---|---|---|
| `src/shared` | `ReplicatedStorage.Shared` | Configuration, simulation rules, packet formats, remotes, utilities |
| `src/server` | `ServerScriptService.Server` | `World` (pure logic) and `Services` (players, clock, spawning, food) |
| `src/client` | `StarterPlayerScripts.Client` | `Controllers`, `Netcode`, `Input` and `View` |
| `tests` | not included | Specs and a stand-in for Roblox that runs the real scripts |
| `docs` | not included | [Architecture](docs/ARCHITECTURE.md), [decisions](docs/DECISIONS.md), [testing](docs/TESTING.md), [roadmap](docs/ROADMAP.md) |

## Before each commit

```bash
./scripts/check.sh
```

It checks format, lint, build and the specs in about 20 seconds. On Windows, run it from Git Bash.
