# Roadmap

One phase at a time. A phase is finished when its criteria are met, `./scripts/check.sh` passes and the owner has validated it in Roblox Studio. Only then does the next one start.

## Phase 1: foundations (validated on 2026-12-22)

Project structure, tools, central configuration, circular arena, top-down camera, cell controlled with mouse or touch, spawning.

| Criterion | Checked automatically | Needs Studio |
|---|---|---|
| The project builds and the format, lint and specs are clean | Yes | |
| Server and clients start without errors or warnings | Yes, emulated | Real output window |
| The arena is a large circle, without gaps or flicker | Geometry | Look |
| The camera follows the cell from above and zooms out as it grows | Yes | Feel |
| The cell follows the cursor, slows down close to it and stops on it | Yes | Feel |
| The joystick appears under the finger and ignores a second finger and the buttons | Yes | Emulator or phone |
| Players appear in a free place inside the arena | Yes | |
| Nobody can move faster, grow or leave the arena by sending false packets | Yes | |
| Movement stays smooth with 200 ms of ping, jitter and lost packets | Yes, simulated network | Feel |
| 60 frames per second on a computer and on a mid-range phone | No | Yes |

## Phase 2: food and growth (waiting for validation in Studio)

Food spread over the arena, eating, growing, slow loss of mass.

| Criterion | Checked automatically | Needs Studio |
|---|---|---|
| There are always 1800 pellets, spread evenly and never two together | Yes | Look |
| A cell eats what it covers and grows by exactly that mass | Yes | |
| Only the server decides who eats what; nobody can grow by sending packets | Yes | |
| Every pellet that is eaten appears again in another place | Yes | |
| Big cells lose mass slowly and new ones lose nothing | Yes | |
| All the players see the same food, also who joins late | Yes | |
| Own bites are seen at once, also with 400 ms of ping | Yes, simulated network | Feel |
| Eating does not shake the cell or the camera | Yes | Feel |
| Only the food on screen has parts | Yes | |
| Eating and growing feel good: pace, sizes, colours | Pace, with simulated players | Feel |
| 60 frames per second on a computer and on a mid-range phone | No | Yes |

One change from the proposal: all the food is sent when joining, instead of only the food close to each player. Decision 13 explains why.

## Next phases (proposal, to be agreed one by one)

3. **Absorbing.** Size difference needed, absorbing other players, end of the round for the absorbed one and coming back.
4. **Competition.** Live ranking, summary of each life, reasons to stay on top.
5. **Advanced moves.** Splitting, throwing mass, dangers of our own design.
6. **Progress.** Saved statistics, our own cosmetics, settings.
7. **Launch.** Sound, effects, performance on real devices, icon and page of the experience.
