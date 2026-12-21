# Architecture

## The idea in one paragraph

The server keeps the arena as plain numbers and advances it 30 times per second. Clients send it a direction, nothing else. Fifteen times per second it answers with a compact binary snapshot of every cell. Each client draws the arena and the cells by itself: its own cell is predicted so that it answers at once, and the others are interpolated between snapshots.

```
 CLIENT                                             SERVER
 InputController   mouse or joystick -> direction
       |
 PredictedCell     simulates its own cell           InputBuffer        one input per tick
       |  PlayerInput (30/s, unreliable) ---------->      |
       |                                            ArenaWorld.Step    CellMotion for every cell
       |  <---------- Snapshot (15/s, unreliable)         |
 WorldController   corrects and interpolates        SimulationService
       |  <---------- WorldEvent (reliable)         SpawnService       who exists, who left
 CameraController, CellViewController, HudController
```

## Modules

**Shared** (`src/shared`)
- `Config`: every tuning value, frozen. `ConfigValidator` checks ranges and relations when the server starts.
- `Simulation/CellMath`: mass to radius and speed. `Simulation/CellMotion`: one tick of movement and the border.
- `Net/InputCodec`, `Net/SnapshotCodec`: the two binary packets.
- `Util`: `Loader`, `Log`, `Signal`, `RateLimiter`, `Freeze`.

**Server** (`src/server`)
- `World`: logic without Roblox instances. `ArenaWorld` (state), `InputBuffer` (inputs of one player), `SpawnPlanner` (where to appear).
- `Services`: `PlayerService` (sessions, colours), `SimulationService` (clock and snapshots), `SpawnService` (cells in and out), `DevService` (Studio only).

**Client** (`src/client`)
- `Controllers`: `Arena`, `Input`, `World`, `Camera`, `CellView`, `Hud`, `Debug`.
- `Netcode`: `TickClock`, `Predictor`, `PredictedCell` (own cell), `SnapshotClock`, `CellTrack` (the others).
- `Input`: `PointerAim`, `Joystick`. `View`: everything that creates instances.

The only scripts are `Main.server.luau` and `Main.client.luau`. They call the Loader, which runs `Init` on every module by priority, then `Start`, and on the client one `Update` per frame, also by priority: input, world, camera, cells, interface. A module that fails is reported and does not stop the others.

## Simulation

- `radius = 0.9 * sqrt(mass)`, so the area on screen is proportional to the mass.
- `max speed = 42 * (mass / 20) ^ -0.2`, never below 10 studs per second.
- The velocity follows the input exponentially. At the border the outward part is removed, so cells slide along it.

| Mass | Radius | Speed | Studs visible from top to bottom |
|---|---|---|---|
| 20 (start) | 4.0 | 42.0 | 96 |
| 100 | 9.0 | 30.4 | 138 |
| 1000 | 28.5 | 19.2 | 231 |
| 12000 (limit) | 98.6 | 11.7 | 405 |

## Network

| Remote | Direction | Reliable | Contents |
|---|---|---|---|
| `ClientReady` | to server | yes | The client can receive data |
| `RequestSpawn` | to server | yes | Wants a cell; the server decides whether and where |
| `PlayerInput` | to server | no | Tick and the last 3 directions |
| `DevCommand` | to server | yes | Studio shortcuts; destroyed in live servers |
| `WorldEvent` | to client | yes | `State`, `Added`, `Removed`: who exists and who owns each cell |
| `Snapshot` | to client | no | Tick, own cell with full precision, the others in 8 bytes each |

**Sizes.** A snapshot for 30 players takes 262 bytes; the documented limit of an unreliable remote is 900, which 109 cells would reach. Payload per client with 30 players: 0.5 KB/s up and 3.8 KB/s down.

**Own cell.** The client runs a few ticks ahead of the server, so that every input arrives just before it is needed. Each snapshot says how early inputs are arriving and `TickClock` speeds up or slows down by up to 8 % to keep that margin. When a snapshot disagrees with the prediction, `Predictor` replaces that past state and replays the inputs made since; the visible difference fades out.

**Other cells.** They are drawn 3.5 ticks (about 0.12 s) in the past, between two snapshots. If snapshots stop they glide on for up to 4 ticks, and any error fades out afterwards.

**What a modified client can do.** Choose its direction, which is what a player does. Position, speed and mass are never read from the network. The server uses exactly one input per tick, so sending more packets does not make a cell faster. Packets of the wrong type or size are dropped. Inputs, requests to appear and development commands have a rate limit per player; `ClientReady` only counts once.

## Rendering

- **Arena:** 425 static parts, created once by each client from `ArenaBlueprint`. No textures or meshes.
- **Cells:** 11 flat discs and a name each. Views are reused, and all of them move with one `BulkMoveTo` per frame.
- **Round shapes:** a Roblox cylinder has 24 sides. Large discs are three cylinders in the same place, each turned a little.
- **Perspective:** the camera looks straight down but has perspective, so a disc that is higher looks bigger. Each disc is resized and moved to cancel it, and everything appears exactly where the simulation says.
- **Order:** bigger cells are drawn over smaller ones. Between two of the same size, the newest is on top.
- **Light:** white ambient light and no sun. The colours on screen are the ones in `Config.Theme`.
- **Screens:** nobody sees more than a 16:9 screen would. Interface and names scale with the screen.

## Adding things

- **A tuning value:** `Config/<Topic>`, a rule in `ConfigValidator`.
- **A competitive rule:** `ArenaWorld.Step` or a service. Never in the client.
- **Something every client must know:** a new kind of `WorldEvent` if it is an event, a field in `SnapshotCodec` if it changes all the time.
- **Something visible:** a controller in `src/client/Controllers` that reads `WorldController`.

**Known limits for later phases.** Thousands of food pellets do not fit this snapshot: they need events and an area of interest. When cells can split, `SnapshotCodec` must accept several own cells and `CellViewController` should only draw the ones on screen.
