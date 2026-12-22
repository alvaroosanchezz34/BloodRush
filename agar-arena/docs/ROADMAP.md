# Roadmap

**Where it is now:** version 1.0.0. Phase 1 was validated by the owner in Roblox Studio on 2026-12-22. That same day the owner asked for all the remaining phases to be built in one go, to polish the finished game afterwards. Phases 2 to 7 are complete and pass every automatic check, and they are waiting for the owner to try them in Studio.

In the tables, *Automatic* means that a spec checks it, with the real scripts on an emulated Roblox. *Studio* is what only a person can tell; [TESTING.md](TESTING.md) has the steps.

## Phase 1: foundations (validated on 2026-12-22)

Project structure, tools, central configuration, circular arena, top-down camera, cell controlled with mouse or touch, spawning.

| Criterion | Automatic | Studio |
|---|---|---|
| The project builds and the format, lint and specs are clean | Yes | |
| Server and clients start without errors or warnings | Yes | Real output window |
| The arena is a large circle, without gaps or flicker | Geometry | Look |
| The camera follows the cell from above and zooms out as it grows | Yes | Feel |
| The cell follows the cursor, slows down close to it and stops on it | Yes | Feel |
| The joystick appears under the finger and ignores a second finger and the buttons | Yes | Emulator or phone |
| Nobody can move faster, grow or leave the arena by sending false packets | Yes | |
| Movement stays smooth with 200 ms of ping, jitter and lost packets | Yes, simulated network | Feel |

## Phase 2: food and growth

| Criterion | Automatic | Studio |
|---|---|---|
| There is always the same amount of food, spread evenly and never two pellets together | Yes | Look |
| A cell eats what it covers and grows by exactly that mass; only the server decides it | Yes | |
| Big cells lose mass slowly and new ones lose nothing | Yes | |
| All the players see the same food, also who joins late | Yes | |
| Own bites are seen at once, also with 400 ms of ping | Yes, simulated network | Feel |
| Only the food on screen has parts | Yes | |

## Phase 3: absorbing

| Criterion | Automatic | Studio |
|---|---|---|
| With 25 % more mass, covering somebody's centre absorbs them and adds all their mass | Yes | Does it feel fair? |
| Nobody absorbs anybody of their own size, nor two cells the same prey | Yes | |
| New cells appear far from the others and are protected for four seconds | Yes | Is the ring clear? |
| The cell that disappears is seen going into the one that eats it | Yes | Look |
| At the end of a life there is a summary, with who did it, and playing again takes one click | Yes | Feel |
| Each client only receives the cells that fit on its screen | Yes | |

## Phase 4: competition

| Criterion | Automatic | Studio |
|---|---|---|
| The ranking has the first ten and the place of the player | Yes | Readable? |
| The crown is for the biggest, does not jump between two that are almost equal, and is seen on the minimap | Yes | Look |
| The records of all the servers, one for each player | Yes, emulated data stores | Published game |
| Wild cells fill the arena when there are few players and leave as they arrive | Yes | Are they fun? |
| There is always somebody bigger and somebody smaller | Measured, simulated matches | Feel |

## Phase 5: advanced moves

| Criterion | Automatic | Studio |
|---|---|---|
| Dividing launches half of each cell towards the cursor, up to eight pieces | Yes | Does it catch? |
| The pieces push each other without shaking and join when it is time | Yes | Feel |
| Throwing costs more mass than what is thrown and has a rhythm | Yes | Feel |
| All of it is seen at once, also with a bad connection, and nobody can do it more often than allowed | Yes, simulated network | Feel |
| Crystals shelter small cells, shatter big ones, can be pushed and grow again elsewhere | Yes | Look and feel |
| Whirlpools drag everybody, wear giants down and give back what they take | Yes | Too strong? |

## Phase 6: progress

| Criterion | Automatic | Studio |
|---|---|---|
| Each life gives experience; levels and feats unlock the skins | Yes | Pace |
| Everything is saved, also when the server closes, when somebody comes back at once and when Roblox fails for a while | Yes, emulated data stores | Published game |
| Nobody can choose a skin that they have not unlocked | Yes | |
| Settings: music, effects, names, mass numbers and quality | Yes | |
| All the texts in English and Spanish, and they fit on every screen | Yes | Look |

## Phase 7: launch

| Criterion | Automatic | Studio |
|---|---|---|
| Sound for everything that matters, softer when it is far away | Yes | Listen to it |
| Original sounds and music | Made and measured, not listened to | Listen to them, upload them |
| Splashes and ripples, never more than what a phone can draw | Yes | Look |
| The detail goes down when the device cannot keep up and comes back later | Yes | Old phone |
| 60 frames per second on a computer and on a mid-range phone | No | Yes |
| Icon, thumbnails, descriptions and steps to publish | Made | [LAUNCH.md](LAUNCH.md) |

## Ideas for later

None of them is needed to launch. They are here so that they are not forgotten.

- Teams, or a mode with a time limit.
- An arena that shrinks at the end of a round.
- Daily missions and seasons with their own ranking.
- Skins for sale, without any advantage.
- Controls for a gamepad, to be on consoles.
