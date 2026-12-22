# Architecture

## The idea in one paragraph

The server keeps the arena as plain numbers and advances it 30 times per second. Clients tell it where they point and which buttons they press, nothing else. Fifteen times per second it answers each one with a compact binary snapshot of the cells that fit on their screen. The food and the crystals are sent once, and after that only what changes. Each client draws everything by itself: its own cells are predicted so that they answer at once, and the others are interpolated between snapshots.

```
 CLIENT                                                SERVER
 InputController   mouse, keys, joystick -> intent
       |
 PredictedBody     simulates its own cells             InputBuffer        one intent per tick
       |  PlayerInput (up to 30/s, unreliable) ------>      |      WildBrain  the same, for wild cells
       |                                               ArenaWorld.Step    eat, absorb, move
       |  <------------- Snapshot (15/s, unreliable)        |
 WorldController   corrects and interpolates           SimulationService  clock and snapshots
       |  <------------- WorldEvent (reliable)              |
 EventController   each thing at its moment            EventService, LifeService, ContestService...
       |
 Camera -> Whirlpools -> Cells and crystals -> Food -> Effects -> Interface -> Sound
```

## Modules

**Shared** (`src/shared`)
- `Config`: every tuning value, frozen. `ConfigValidator` checks ranges and relations when the server starts.
- `Simulation/Body`: one tick of all the cells of a player: throw, divide, move, push each other, join. The only place where cells move.
- `Simulation/CellMath` (size, speed, who can absorb whom), `Sight` (what fits on a screen), `Whirlpools` and `Crystals` (dangers), `FoodField` and `Pellets` (food), `CellId`, `Intent`.
- `Net`: the binary packets, one codec each.
- `Progress/Levels` (what a life is worth), `Progress/Choices` (what a player can choose).
- `Util`: `Loader`, `Log`, `Signal`, `RateLimiter`, `Freeze`.

**Server** (`src/server`)
- `World`: logic without Roblox instances. `ArenaWorld` (state and rules), `InputBuffer`, `SpawnPlanner`, `WildBrain`.
- `Progress`: `Profile` (what is saved of a player, as data) and `Stores` (requests to the data stores, with retries).
- `Services`, by priority: `Roster` (who exists), `Player` (sessions), `Progress` (load, choose, save), `Simulation` (clock), `Spawn`, `Life` (deaths and merit), `Event`, `Contest` (ranking and crown), `Wild`, `Records`, `Dev` (Studio only).

**Client** (`src/client`)
- `Netcode`: `TickClock`, `Predictor`, `PredictedBody` (own cells), `SnapshotClock`, `CellTrack` (the others).
- `Controllers`: one per topic. `View`: everything that creates instances. `Input`: the logic of the joystick.

The only scripts are `Main.server.luau` and `Main.client.luau`. They call the Loader, which runs `Init` on every module by priority, then `Start`, and on the client one `Update` per frame, also by priority. A module that fails is reported and does not stop the others.

## Simulation

- `radius = 0.9 * sqrt(mass)`, so the area on screen is proportional to the mass.
- `max speed = 42 * (mass / 20) ^ -0.2`, never below 10 studs per second.
- The velocity follows the input exponentially. At the border the outward part is removed, so cells slide along it.
- A cell loses 0.2 % per second of the mass it has above the starting mass.

| Mass | Radius | Speed | Studs visible from top to bottom | Jump of each half | Joins again after |
|---|---|---|---|---|---|
| 20 (start) | 4.0 | 42.0 | 96 | cannot divide | |
| 100 | 9.0 | 30.4 | 138 | 61 | 12 s |
| 1000 | 28.5 | 19.2 | 231 | 102 | 17 s |
| 12000 (limit of one cell) | 98.6 | 11.7 | 405 | 251 | 35 s |

**Order of a tick** (`ArenaWorld.Step`): everybody throws, divides, moves and joins; the big cells that touch a crystal are shattered and the broken crystals grow again; cells are absorbed, from the biggest eater to the smallest; the mass that was in the air lands or pushes a crystal; food is eaten, the smallest cell first; the whirlpools throw out what they have taken.

**Absorbing.** 25 % more mass, and covering the other cell up to a bit beyond its centre. A cell with protection neither absorbs nor is absorbed.

**Dangers.** The place of a whirlpool depends only on the tick, so nothing about it is sent and the client predicts its pull. A crystal only moves when thrown mass hits it, and from then on its place also depends only on the tick.

**Wild cells.** They run through the same door as players: an intent per tick. They see 75 % of what a player of their size would, decide five times per second, and each one has its own courage, caution and ambition. One that is content with its mass stops hunting and gives away what is left over.

**Pace**, with a simulated player who plays well among 23 wild cells (18 matches of 10 minutes, the middle value): a mass of 100 in half a minute, 500 in three minutes and 1000 in five; the best mass is around 3400, sometimes above 9000; it absorbs almost two cells per minute and loses one or two lives.

## Food

There are always 1250 pellets: 72 % of mass 1, 22 % of mass 2 and 6 % of mass 5. A pellet is only a number: its kind and colour depend on it and never change, so the only thing to send is where it is. The 240 numbers after them belong to thrown mass (10 each), which exists until somebody eats it.

## Network

| Remote | Direction | Reliable | Contents |
|---|---|---|---|
| `ClientReady` | to server | yes | The client can receive data |
| `RequestSpawn` | to server | yes | Wants cells; the server decides whether and where |
| `PlayerInput` | to server | no | Tick and the last 4 intents: a place and the actions |
| `SaveChoice` | to server | yes | Skin, colour or setting; the server checks that it is unlocked |
| `DevCommand` | to server | yes | Studio shortcuts; destroyed in live servers |
| `Snapshot` | to client | no | Tick, own cells with full precision, the others on screen in 8 bytes each |
| `WorldEvent` | to client | yes | Everything else: `Roster`, `Contender`, `Gone`, `Arena`, `Events`, `Ranking`, `LifeOver`, `KingFell`, `Profile`, `Records` |

**Measured traffic**, for each player, with 30 of them, 20 ms of jitter and 1 % of lost packets. It does not include what Roblox adds to each packet:

| Situation | Down | Up |
|---|---|---|
| Everybody has just appeared | 1.5 KB/s | 0.5 KB/s |
| Masses from 60 to 2500 | 2.3 KB/s | 0.5 KB/s |
| Everybody big and divided, 160 cells in the arena | 13.4 KB/s | 0.5 KB/s |

The events are between a sixth and two fifths of what goes down; the rest is almost all snapshots.

The first message with the arena takes 6 KB. A snapshot that does not fit in 900 bytes, the documented limit of an unreliable remote, goes in several parts, and each of them is useful without the others.

**Own cells.** The client runs a few ticks ahead of the server, so that every input arrives just before it is needed. Each snapshot says how early inputs are arriving, and `TickClock` speeds up or slows down by up to 8 % to keep that margin. When a snapshot disagrees with the prediction, `Predictor` replaces that past state and replays the inputs made since; the visible difference fades out. Dividing, throwing, joining and the pull of the whirlpools are predicted too.

**Other cells.** They are drawn 3.5 ticks (about 0.12 s) in the past, between two snapshots. If snapshots stop they glide on for up to 4 ticks, and any error fades out afterwards.

**Events.** What happens to others waits until the screen reaches the moment in which it happened, so that a pellet goes away when their cell arrives and not before. What the player does is not delayed: own bites and throws are seen at once, and undone if the server does not confirm them.

**What a modified client can do.** Choose where to point and when to press, which is what a player does. Position, speed and mass are never read from the network, and there is no message to say that something has been eaten or absorbed. It receives only the cells that fit on a screen, so there is nothing to reveal behind it; it can know where all the food is. The server uses exactly one intent per tick, so sending more does not make a cell faster. Packets of the wrong type or size are dropped, and every remote has a rate limit per player.

## Progress

`Profile` never saves a copy: each save adds what has changed since the last one, inside `UpdateAsync`. So two servers can save the same player at the same time without losing anything. It is saved every 150 seconds, when the player leaves and when the server closes. If reading fails, the player plays with an empty profile that is only added to the real one, never written over it. If the player comes back at once, the server waits for the previous visit to be saved.

The records of all the servers are an ordered data store with the best mass of each player.

## Rendering

- **Shapes:** everything is made of boxes and flat discs, without textures or meshes. A Roblox cylinder has 24 sides, so a large disc is two or three of them, each turned a little.
- **Arena:** 409 static parts, created once by each client from `ArenaBlueprint`.
- **Cells:** from 4 to 36 parts each, depending on their size on screen, their skin and the quality. Only those on screen are drawn, and their parts are reused.
- **Food:** one part for each pellet on screen: about 40 for a new cell and 640 in the widest view. Food that is only lying there costs nothing.
- **Moving:** everything that moves on a frame goes in one `BulkMoveTo`.
- **Heights:** the food lies on the playing surface, `Arena.FloorY`. The scenery is below it and the cells are above, sorted by size, with the crystals among them.
- **Perspective:** the camera looks straight down but has perspective, so what is higher than the playing surface looks bigger and displaced. `Canvas` resizes and moves each shape to cancel it, and everything appears exactly where the simulation says.
- **Quality:** three levels change the number of parts of each disc, from which size the details are drawn, the number of drops and the bloom. In automatic, `QualityController` goes down when the frame rate drops and tries to come back after a while. No level hides information.
- **Light:** white ambient light and no sun. The colours on screen are the ones in `Config.Theme`.
- **Screens:** nobody sees more than a 16:9 screen would. The interface is designed for 1280 x 720 and scaled to the real screen.

## Cost of the server

With 240 cells, which is 30 players in 8 pieces each: 0.9 ms per tick, 30 times per second, and 1.9 ms for the snapshots of all of them, 15 times per second. That is less than 6 % of the time of the server. Measured outside Roblox; the real figure is in the *MicroProfiler*.

## Adding things

- **A tuning value:** `Config/<Topic>`, and a rule in `ConfigValidator`.
- **A skin:** one entry at the end of `Config/Skins` and its name in `Config/Text`. Never change the `Id` of one that exists.
- **A sound:** `Config/Sounds`, and a call to `SoundController`.
- **A language:** another table in `Config/Text`.
- **A competitive rule:** `ArenaWorld.Step` if it is about what happens between cells, `Body.step` if the client has to predict it. Never in the client alone.
- **Something that happens in the arena:** a new kind of event in `EventCodec`.
- **Something visible:** a controller that reads `WorldController`, and a view.
