# Architecture

## The idea in one paragraph

The server keeps the arena as plain numbers and advances it 30 times per second. Clients send it a direction, nothing else. Fifteen times per second it answers with a compact binary snapshot of every cell. The food is sent once, and after that only what has been eaten. Each client draws everything by itself: its own cell is predicted so that it answers at once, and the others are interpolated between snapshots.

```
 CLIENT                                             SERVER
 InputController   mouse or joystick -> direction
       |
 PredictedCell     simulates its own cell           InputBuffer        one input per tick
       |  PlayerInput (30/s, unreliable) ---------->      |
       |                                            ArenaWorld.Step    every cell eats, then moves
       |  <---------- Snapshot (15/s, unreliable)         |
 WorldController   corrects and interpolates        SimulationService
       |  <---------- WorldEvent (reliable)         SpawnService       who exists, who left
 FoodController    applies and anticipates bites    FoodService        the food, then the bites
       |
 CameraController, CellViewController, FoodViewController, HudController
```

## Modules

**Shared** (`src/shared`)
- `Config`: every tuning value, frozen. `ConfigValidator` checks ranges and relations when the server starts.
- `Simulation/CellMath`: mass to radius and speed. `Simulation/CellMotion`: one tick of a cell, its loss of mass, movement and the border.
- `Simulation/FoodField`: where the pellets are, divided into squares to search quickly. `Simulation/Pellets`: what each one is.
- `Net/InputCodec`, `Net/SnapshotCodec`, `Net/FoodCodec`: the binary packets. `Net/Position`: how a place travels in them.
- `Util`: `Loader`, `Log`, `Signal`, `RateLimiter`, `Freeze`.

**Server** (`src/server`)
- `World`: logic without Roblox instances. `ArenaWorld` (state, who eats what), `InputBuffer` (inputs of one player), `SpawnPlanner` (where cells and pellets appear).
- `Services`: `PlayerService` (sessions, colours), `SimulationService` (clock and snapshots), `SpawnService` (cells in and out), `FoodService` (tells the clients about the food), `DevService` (Studio only).

**Client** (`src/client`)
- `Controllers`: `Arena`, `Input`, `World`, `Food`, `Camera`, `CellView`, `FoodView`, `Hud`, `Debug`.
- `Netcode`: `TickClock`, `Predictor`, `PredictedCell` (own cell), `SnapshotClock`, `CellTrack` (the others).
- `Input`: `PointerAim`, `Joystick`. `View`: everything that creates instances.

The only scripts are `Main.server.luau` and `Main.client.luau`. They call the Loader, which runs `Init` on every module by priority, then `Start`, and on the client one `Update` per frame, also by priority: input, world, food, camera, drawing of cells and food, interface. A module that fails is reported and does not stop the others.

## Simulation

- `radius = 0.9 * sqrt(mass)`, so the area on screen is proportional to the mass.
- `max speed = 42 * (mass / 20) ^ -0.2`, never below 10 studs per second.
- The velocity follows the input exponentially. At the border the outward part is removed, so cells slide along it.
- A cell loses 0.2 % per second of the mass it has above the starting mass.

| Mass | Radius | Speed | Studs visible from top to bottom |
|---|---|---|---|
| 20 (start) | 4.0 | 42.0 | 96 |
| 100 | 9.0 | 30.4 | 138 |
| 1000 | 28.5 | 19.2 | 231 |
| 12000 (limit) | 98.6 | 11.7 | 405 |

## Food

There are always 1800 pellets. A cell eats those whose centre is under it, and each one appears again at once in another random place, not too close to the others. On each tick a different cell goes first, so nobody has priority over a pellet that two of them reach together.

| Pellet | Share | Mass | Radius | Colour |
|---|---|---|---|---|
| Small | 72 % | 1 | 0.9 | Cyan, blue, violet |
| Medium | 22 % | 2 | 1.25 | Pink, green |
| Big | 6 % | 5 | 1.8 | Gold |

A pellet is only a number from 1 to 1800. Its kind and colour depend on that number and never change, so the only thing to send is where it is.

Pace of growth, measured with simulated players that chase the closest pellet with human reactions: a mass of about 160 after one minute, 300 after two and 620 after five.

## Network

| Remote | Direction | Reliable | Contents |
|---|---|---|---|
| `ClientReady` | to server | yes | The client can receive data |
| `RequestSpawn` | to server | yes | Wants a cell; the server decides whether and where |
| `PlayerInput` | to server | no | Tick and the last 3 directions |
| `DevCommand` | to server | yes | Studio shortcuts; destroyed in live servers |
| `WorldEvent` | to client | yes | `State`, `Added`, `Removed`: who exists and who owns each cell |
| | | | `Food`: where every pellet is, once. `Bites`: what has been eaten since the last snapshot |
| `Snapshot` | to client | no | Tick, own cell with full precision, the others in 8 bytes each |

**Sizes.** A snapshot for 30 players takes 262 bytes; the documented limit of an unreliable remote is 900, which 109 cells would reach. The food takes 7.2 KB, once for each player that joins, and each bite 8 bytes. Payload per client with 30 players who do nothing but eat: 0.5 KB/s up and 4.4 KB/s down, of which 0.6 are bites.

**Own cell.** The client runs a few ticks ahead of the server, so that every input arrives just before it is needed. Each snapshot says how early inputs are arriving and `TickClock` speeds up or slows down by up to 8 % to keep that margin. When a snapshot disagrees with the prediction, `Predictor` replaces that past state and replays the inputs made since; the visible difference fades out.

**Other cells.** They are drawn 3.5 ticks (about 0.12 s) in the past, between two snapshots. If snapshots stop they glide on for up to 4 ticks, and any error fades out afterwards.

**Bites.** The bites of the others wait until the screen reaches the moment in which they happened, so that a pellet goes away when their cell arrives and not before. The own ones do not wait: the client does the same search that the server is about to do, and removes the pellet as soon as its cell is over it. If the server does not confirm it within 20 ticks, the pellet comes back. This only affects what is seen: the mass always comes in a snapshot, and then the prediction is replayed with the new speed.

**What a modified client can do.** Choose its direction, which is what a player does. Position, speed and mass are never read from the network, and there is no message to say that something has been eaten. It can also know where all the food is, beyond its screen. The server uses exactly one input per tick, so sending more packets does not make a cell faster. Packets of the wrong type or size are dropped. Inputs, requests to appear and development commands have a rate limit per player; `ClientReady` only counts once.

## Rendering

- **Arena:** 425 static parts, created once by each client from `ArenaBlueprint`. No textures or meshes.
- **Cells:** 11 flat discs and a name each. Views are reused, and all of them move with one `BulkMoveTo` per frame.
- **Food:** one glowing disc for each pellet on screen, taken from a pool: about 60 for a new cell and 530 in the widest view. Food that is only lying there costs nothing: in a normal frame one to three of those parts change.
- **Heights:** the food lies on the playing surface, `Arena.FloorY`. All the scenery is below it and the cells are above.
- **Round shapes:** a Roblox cylinder has 24 sides. Large discs are three cylinders in the same place, each turned a little.
- **Perspective:** the camera looks straight down but has perspective, so what is higher than the playing surface looks bigger and displaced. The discs of the cells are resized and moved to cancel it, and everything appears exactly where the simulation says.
- **Order:** bigger cells are drawn over smaller ones. Between two of the same size, the newest is on top.
- **Light:** white ambient light and no sun. The colours on screen are the ones in `Config.Theme`.
- **Screens:** nobody sees more than a 16:9 screen would. Interface and names scale with the screen.

## Adding things

- **A tuning value:** `Config/<Topic>`, a rule in `ConfigValidator`.
- **A kind of pellet:** `Config/Food`, and its colours in `Config/Theme`.
- **A competitive rule:** `ArenaWorld.Step` or a service. Never in the client.
- **Something every client must know:** a new kind of `WorldEvent` if it is an event, a field in `SnapshotCodec` if it changes all the time.
- **Something visible:** a controller in `src/client/Controllers` that reads `WorldController`.

**Known limits for later phases.** When cells can split, `SnapshotCodec` must accept several own cells, `FoodController` must anticipate the bites of all of them, and `CellViewController` should only draw the cells on screen.
