# AGAR ARENA

A competitive multiplayer survival game for Roblox: you are a cell, you grow by eating, you absorb everybody smaller than you and you fight to rule a circular arena. Built with Luau and Rojo, without external assets.

**Status:** version 2.1.0, complete and ready to be published once it has been tried ([roadmap](docs/ROADMAP.md)). The checks run the real scripts on an emulated Roblox, but only a test in Roblox Studio and on real devices can tell how it looks, sounds and feels. [docs/TESTING.md](docs/TESTING.md) has the checklist and [docs/LAUNCH.md](docs/LAUNCH.md) the steps to publish it.

This folder is a complete project of its own. It shares the repository with another game but no code with it, and can be moved to its own repository as it is.

## The game

- **Eat** the lights to grow. The bigger, the slower.
- **Absorb** whoever has a quarter less mass than you, by covering their centre. New cells are protected for four seconds.
- **Divide** in two to jump on somebody, up to eight pieces, which join again after a while. **Throw mass** to weigh less, to feed somebody or to push a crystal.
- **Crystals** shelter small cells and shatter big ones. Thrown mass pushes them, so they are also a weapon.
- **Whirlpools** drag everybody and wear giants down; what they lose comes out as food.
- **The crown** is for the biggest cell. Everybody sees where the king is.
- **Wild cells** fill the arena when there are few players, and make room for them as they arrive. Each one has its own character. Except in *Last cell*, none of them goes after somebody who has just begun.
- **Whoever arrives for the first time** goes straight to play, and the game explains each thing when it is about to be useful.

### Modes

All of them run in the same server, each one in its own arena, and changing takes one touch on its card in the menu.

| Mode | What happens |
|---|---|
| **Classic** | The endless arena, and the only one that counts for the world records |
| **Teams** | Coral, Azure and Amber, in rounds of six minutes. Nobody absorbs their own team, and the heaviest team wins |
| **Last cell** | One life per round and a border that closes. The last one standing wins |
| **Frenzy** | A small arena, more speed, twelve pieces that join soon, and more experience |

### With others

- **Groups** of up to six friends, who go together to the same arena and to the same team, see where the others are and earn more. With an invitation, with the party of Roblox or by joining a friend.
- **The weekly cup**, among the players of all the servers: the ten best lives of each week give points, the first hundred win prizes and exclusive cosmetics, and everybody can win up to three chests.
- **World records** of the biggest cells.

### What is earned

- **178 cosmetics** of five rarities: 65 skins, 37 paints, 31 hats, 25 trails and 20 bursts for when somebody is absorbed. None of them gives any advantage.
- **Sparks**, the currency, are only earned by playing: lives, rounds, levels, missions and gifts. They are not sold.
- **Three chests** and a **gachapon** with a collection of the week. Their odds are always in sight, they never come out empty, and nothing is repeated while there is something new.
- **Offers** of the day, of the week and of the month, which change at the same time everywhere.
- **Missions** of the day and of the week, a daily gift, codes, and more sparks for playing with friends and at weekends.
- **A pass** each month with twenty tiers, a free track and a premium one that can be bought with sparks. What was not claimed is given when the month ends.
- Optionally, three packs and the premium pass for Robux: they say exactly what they contain, and stay hidden until their products are created ([how](docs/LAUNCH.md)).

In English, Spanish and Portuguese, for computers, phones, tablets and consoles. Progress, choices and settings are saved.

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

Open `AgarArena.rbxlx` in Roblox Studio and press **Play** (F5). The Workspace is empty while editing: the arenas are built when the game starts.

To edit code and see the changes in Studio, install the plugin once with `rojo plugin install`, run the command below, and press **Connect** in the Rojo plugin with that same place open:

```bash
rojo serve
```

In Visual Studio Code open this folder, not its parent, so that the settings and the recommended extensions apply.

## Controls

| | Mouse and keyboard | Touch | Gamepad |
|---|---|---|---|
| Move | The cells follow the cursor; close to them they slow down | Drag a finger anywhere | Left stick, or the cross |
| Divide | Space or left click | Upper button | A or R2 |
| Throw mass | W, E or right click; hold it to repeat | Lower button; hold it to repeat | X or L2; hold it to repeat |
| Menus | The mouse; Enter to play | The finger | Left stick or cross, A to press, B to go back, L1 and R1 for the parts of a window, right stick for the lists |
| Performance and network figures | F3 | | |

Only in Studio, to try things without waiting for them:

| Key | |
|---|---|
| L, K | Grow, shrink |
| R | Appear again |
| X | Experience |
| G | Sparks and tickets for the gachapon |
| P | A tier of the pass |
| C | What the first one of the weekly cup wins |
| N | The next part of the round |

## Tuning

Every value is in `src/shared/Config`, one file per topic. They are frozen at runtime and checked when the server starts; a wrong value stops it with a message that names the value.

| File | What it changes |
|---|---|
| `Modes` | The arenas: size, hazards, wild cells, speed, rounds, teams, border and prizes of each mode |
| `Arena`, `Camera`, `Theme` | What the arena is made of, how much is seen, every colour |
| `Cell` | Speed, absorbing, dividing, joining, throwing, loss of mass, protection |
| `Food`, `Hazards` | Pellets, crystals and whirlpools |
| `Bots` | How brave, cautious and ambitious the wild cells are, and what they wear |
| `Contest` | Ranking, crown, experience and levels |
| `Economy` | Sparks per experience, prizes of the levels, daily gifts, friends and weekend |
| `Rarities`, `Shop` | Prices, odds of the chests and the gachapon, offers, welcome, packs for Robux |
| `Pass`, `Missions` | Tiers and seasons of the pass, missions of the day and of the week |
| `Cup`, `Party` | Points, places and prizes of the weekly cup; size of the groups and invitations |
| `Guide` | When each thing is explained to a new player, and for how long |
| `Skins`, `Paints`, `Hats`, `Trails`, `Bursts`, `Glyphs` | The cosmetics: how each one looks and how it is obtained |
| `Sounds`, `Quality`, `Settings` | Sounds and volumes, levels of detail, options of the player |
| `Text`, `Names` | Every text, with a file for each language, and the names of the cosmetics |
| `Net`, `Progress`, `Input`, `Game` | Network, saving, keys and sticks, name of the game and version |

The codes are the exception: they are in `src/server/Progress/Codes.luau`, because what is in `shared` can be read by anybody.

## Layout

| Path | In Roblox | Contents |
|---|---|---|
| `src/shared` | `ReplicatedStorage.Shared` | Configuration, simulation rules, economy that both sides calculate, packet formats, remotes, utilities |
| `src/server` | `ServerScriptService.Server` | `World` (pure logic), `Progress` (economy and saving) and `Services` |
| `src/client` | `StarterPlayerScripts.Client` | `Controllers`, `Netcode`, `Input` and `View` |
| `assets` | not included | The original sounds, the icon and the thumbnails, ready to upload |
| `tests` | not included | Specs and a stand-in for Roblox that runs the real scripts |
| `docs` | not included | [Architecture](docs/ARCHITECTURE.md), [decisions](docs/DECISIONS.md), [testing](docs/TESTING.md), [roadmap](docs/ROADMAP.md), [launch](docs/LAUNCH.md) |

## Before each commit

```bash
./scripts/check.sh
```

It checks format, lint, build and the specs, in three or four minutes with four cores. On Windows, run it from Git Bash.
