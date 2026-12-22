# AGAR ARENA

A competitive multiplayer survival game for Roblox: you are a cell, you grow by eating, you absorb everybody smaller than you and you fight to rule a circular arena. Built with Luau and Rojo, without external assets.

**Status:** version 1.0.0, with every phase of the [roadmap](docs/ROADMAP.md) implemented. What it needs now is to be played: the checks run the real scripts on an emulated Roblox, but only a test in Roblox Studio and on real devices can tell how it looks, sounds and feels. [docs/TESTING.md](docs/TESTING.md) has the checklist and [docs/LAUNCH.md](docs/LAUNCH.md) the steps to publish it.

This folder is a complete project of its own. It shares the repository with another game but no code with it, and can be moved to its own repository as it is.

## The game

- **Eat** the lights to grow. The bigger, the slower.
- **Absorb** whoever has a quarter less mass than you, by covering their centre. New cells are protected for four seconds.
- **Divide** in two to jump on somebody, up to eight pieces, which join again after a while. **Throw mass** to weigh less, to feed somebody or to push a crystal.
- **Crystals** shelter small cells and shatter big ones. Thrown mass pushes them, so they are also a weapon.
- **Whirlpools** drag everybody and wear giants down; what they lose comes out as food.
- **The crown** is for the biggest cell. Everybody sees where the king is.
- **Wild cells** fill the arena when there are few players, and make room for them as they arrive. Each one has its own character.
- Each life gives experience. Levels and feats unlock 16 **skins**. Progress, choices and settings are saved, and there is a list of world records.
- In English and Spanish, for computers, phones and tablets.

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
| Move | The cells follow the cursor; close to them they slow down | Drag a finger anywhere |
| Divide | Space or left click | Upper button |
| Throw mass | W, E or right click; hold it to repeat | Lower button; hold it to repeat |
| Performance and network figures | F3 | |
| Only in Studio: grow, shrink, respawn, experience | L, K, R, X | |

## Tuning

Every value is in `src/shared/Config`, one file per topic. They are frozen at runtime and checked when the server starts; a wrong value stops it with a message that names the value.

| File | What it changes |
|---|---|
| `Arena`, `Camera`, `Theme` | Size of the arena, how much is seen, every colour |
| `Cell` | Speed, absorbing, dividing, joining, throwing, loss of mass, protection |
| `Food`, `Hazards` | Pellets, crystals and whirlpools |
| `Bots` | How many wild cells there are and how brave, cautious and ambitious they are |
| `Contest`, `Skins` | Ranking, crown, experience, levels and what unlocks each skin |
| `Sounds`, `Quality`, `Settings` | Sounds and volumes, levels of detail, options of the player |
| `Text` | Every text, in each language |
| `Net`, `Progress`, `Input`, `Game` | Network, saving, keys, version |

## Layout

| Path | In Roblox | Contents |
|---|---|---|
| `src/shared` | `ReplicatedStorage.Shared` | Configuration, simulation rules, packet formats, remotes, utilities |
| `src/server` | `ServerScriptService.Server` | `World` (pure logic), `Progress` (saving) and `Services` |
| `src/client` | `StarterPlayerScripts.Client` | `Controllers`, `Netcode`, `Input` and `View` |
| `assets` | not included | The original sounds, the icon and the thumbnails, ready to upload |
| `tests` | not included | Specs and a stand-in for Roblox that runs the real scripts |
| `docs` | not included | [Architecture](docs/ARCHITECTURE.md), [decisions](docs/DECISIONS.md), [testing](docs/TESTING.md), [roadmap](docs/ROADMAP.md), [launch](docs/LAUNCH.md) |

## Before each commit

```bash
./scripts/check.sh
```

It checks format, lint, build and the specs in about a minute and a half. On Windows, run it from Git Bash.
