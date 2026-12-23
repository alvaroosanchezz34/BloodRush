# Architecture

## The idea in one paragraph

The server keeps an arena for each mode as plain numbers, and advances the ones where there is somebody 30 times per second. Clients tell it where they point and which buttons they press, nothing else. Fifteen times per second it answers each one with a compact binary snapshot of the cells that fit on their screen. The food and the crystals of their arena are sent when they arrive in it, and after that only what changes. Each client draws everything by itself: its own cells are predicted so that they answer at once, and the others are interpolated between snapshots. What is not the game itself (sparks, chests, offers, missions, the pass, groups) works by asking: the client says what it wants and the server decides.

```
 CLIENT                                                SERVER
 InputController   mouse, keys, joystick, gamepad -> intent
       |
 PredictedBody     simulates its own cells             InputBuffer        one intent per tick
       |  PlayerInput (up to 30/s, unreliable) ------>      |      WildBrain  the same, for wild cells
       |                                               ArenaWorld.Step    eat, absorb, move
       |  <------------- Snapshot (15/s, unreliable)        |
 WorldController   corrects and interpolates           SimulationService  clock and snapshots
       |  <------------- WorldEvent (reliable)              |
 EventController   each thing at its moment            EventService, RoundService, LifeService...
       |
 Camera -> Whirlpools -> Cells and crystals -> Trails -> Food -> Effects -> Interface -> Sound

 ShopController    what the player asks for            EconomyService     checks the request
       |  Trade (reliable) ------------------------->  Economy            decides, and Profile adds it
 RewardController  <------- Reward, Profile, Refused   ProgressService    saves it a few seconds later
```

## Modules

**Shared** (`src/shared`)
- `Config`: every tuning value, frozen, and the texts, with a file for each language. `ConfigValidator` checks ranges and relations when the server starts.
- `Simulation/Body`: one tick of all the cells of a player: throw, divide, move, push each other, join. The only place where cells move.
- `Simulation/Ground`: the arena of a mode, its rules and where its border is on every tick. The same one on both sides.
- `Simulation/CellMath` (size, speed, who can absorb whom), `Sight` (what fits on a screen), `Whirlpools` and `Crystals` (dangers), `FoodField` and `Pellets` (food), `CellId`, `Intent`.
- `Net`: the binary packets, one codec each.
- `Progress/Levels` (what a life is worth), `Progress/Items` (every cosmetic, and whose it is), `Progress/Choices` (what a player can choose, and what the client knows about its own player).
- `Economy`: what both sides calculate from the date and the configuration. `Calendar`, `Dice` (random numbers that depend on a seed), `Offers`, `Missions`, `Pass`, `Loot` (odds, and what comes out), `Cup` (what each life is worth in the weekly cup, and what each place wins).
- `Util`: `Loader`, `Log`, `Signal`, `RateLimiter`, `Freeze`.

**Server** (`src/server`)
- `World`: logic without Roblox instances. `ArenaWorld` (state and rules), `InputBuffer`, `SpawnPlanner`, `WildBrain`.
- `Progress`: `Profile` (what is saved of a player, as data), `Economy` (the rules of what is won, spent and bought), `Codes`, `Names` (of the players in a list who are not here) and `Stores` (requests to the data stores, with retries, and kept apart in Studio).
- `Services`, by priority: `Roster` (who exists, in which arena, team and group), `Player` (sessions, changes of arena), `Progress` (load, choose, save), `Simulation` (arenas and clock), `Spawn`, `Round`, `Life` (deaths and merit), `Event`, `Economy` (requests), `Purchase` (Robux), `Friend`, `Party` (groups), `Contest` (ranking and crown), `Wild`, `Records`, `Cup` (the weekly cup), `Dev` (Studio only), `Metrics` (the charts of Roblox).

**Client** (`src/client`)
- `Netcode`: `TickClock`, `Predictor`, `PredictedBody` (own cells), `SnapshotClock`, `CellTrack` (the others).
- `Controllers`: one per topic. `View`: everything that creates instances. `Input`: the logic of the sticks.

The only scripts are `Main.server.luau` and `Main.client.luau`. They call the Loader, which runs `Init` on every module by priority, then `Start`, and on the client one `Update` per frame, also by priority. A module that fails is reported and does not stop the others.

## Modes and arenas

| | Classic | Teams | Last cell | Frenzy |
|---|---|---|---|---|
| Radius | 500 | 500 | 420, closing to 70 | 340 |
| Pellets | 1250 | 1250 | 1250 | 1000 |
| Crystals, whirlpools | 16, 3 | 16, 3 | 12, none | 10, 2 |
| Players and wild cells | 24 | 24 | 24 | 20 |
| Mass at the start | 20 | 30 | 40 | 60 |
| Mass until which the wild cells leave a player alone | 60 | 60 | none | 90 |
| Pieces | 8 | 8 | 8 | 12 |
| Speed, wait to join | normal | normal | x 1.1, x 0.7 | x 1.3, x 0.35 |
| Loss of mass of the big ones | normal | normal | normal | x 8 |
| Experience | normal | normal | normal | x 1.5 |
| Rounds | no | 360 s, 3 teams | up to 200 s, the last one wins | no |
| Counts for the records | yes | no | no | no |
| Points for the weekly cup | normal | x 1.5 | x 1.5 | normal |
| A group sees its members on the map | yes | yes | no | yes |

All of it is in `Config/Modes`. `Ground` is what the rest of the code reads; nothing asks which mode it is.

**The arenas of a server.** `SimulationService` has one for each mode, all with the same tick, so a client that changes does not have to start its clock again. An arena is awake while somebody is in it, playing or looking. Asleep, it stays as it was and costs nothing; when it wakes up it takes the current tick and `WildService` fills it before the player sees it.

**Changing.** The menu asks with `ChooseMode`. The server ends the life if there is one, moves the player in `RosterService`, tells both arenas, and sends `Enter` with everybody who is in the new one, followed by its food and crystals. The client throws away what it knew and starts from there. If the answer does not come, because there is a limit of changes per player, it asks again: the last card that was touched is what counts.

**Rounds** (`RoundService`):

| State | |
|---|---|
| Gathering | Only where a single life is played. Nobody can get in; it starts ten seconds after somebody wants to |
| Playing | Until the time is over, one cell is left or there are no players left. The border begins to close after 30 s and takes 130 s to stop |
| Over | The result, for a few seconds. Teams goes on to another round and Last cell goes back to waiting |

Whoever falls in Last cell is told their place and their prize in that moment (`Judge`). In Teams the prize depends on the time played: from half of the round on, the whole of it.

## Groups

What the interface calls a group is a `Party` in the code: up to six players of the same server, without a leader. `PartyService` is the only one that puts somebody in a group or takes them out, and there are three doors:

- **An invitation**, which lasts 30 seconds. Who can invite is a setting: everybody, friends or nobody. Whoever says no does not receive another one from the same player for three minutes, and who asks always receives the same answer, whatever the reason was.
- **The party of Roblox**: those who arrive in the same one (`Player.PartyId`) are together from the start. To leave the group is to say no to that party until it changes.
- **Coming after a friend**, with an invitation of Roblox or with the button to join them. Until it is known whether they are friends, the client has been told `Expected`, so that a first match waits a moment for the group.

What being in a group changes is read by others from `Contender.Party`: `RosterService` puts its members in the same team, unless that decides a round in which one of them has already played (from the next one, then); `ContestService` sends their places with the ranking, for the map; `SimulationService` lets whoever has no cells watch the others; and `FriendService` counts them as friends for the experience. Whoever gets into a group goes to the arena where it is. Outside of Teams its members can absorb each other, and the window says so.

## Simulation

The figures of this section are the ones of the Classic mode.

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

**Wild cells.** They run through the same door as players: an intent per tick. They see 75 % of what a player of their size would, decide five times per second, and each one has its own courage, caution and ambition. One that is content with its mass stops hunting and gives away what is left over. They leave alone whoever has just begun a life: until the player has weighed what the mode says (`Mercy`), they neither hunt them nor run over them. In the first three lives that mass is two and a half times as much.

**Pace**, with a simulated player who plays well among 23 wild cells (18 matches of 10 minutes, the middle value): a mass of 100 in half a minute, 500 in three minutes and 1000 in five; the best mass is around 3400, sometimes above 9000; it absorbs almost two cells per minute and loses one or two lives.

## Food

There are always 1250 pellets in an arena, or the share that its mode says: 72 % of mass 1, 22 % of mass 2 and 6 % of mass 5. A pellet is only a number: its kind and colour depend on it and never change, so the only thing to send is where it is. The 240 numbers after them belong to thrown mass (10 each), which exists until somebody eats it. A border that closes takes the pellets that are left outside, and they do not come back until the next round.

## Network

| Remote | Direction | Reliable | Contents |
|---|---|---|---|
| `ClientReady` | to server | yes | The client can receive data |
| `RequestSpawn` | to server | yes | Wants cells, or has changed their mind; the server decides whether, when and where |
| `ChooseMode` | to server | yes | Wants to go to another arena |
| `PlayerInput` | to server | no | Tick and the last 4 intents: a place and the actions |
| `SaveChoice` | to server | yes | A cosmetic or a setting; the server checks that it is theirs |
| `Trade` | to server | yes | Open a chest, turn the gachapon, buy, claim the pass or the gift, write a code |
| `Party` | to server | yes | Invite somebody, accept, decline, leave the group |
| `DevCommand` | to server | yes | Studio shortcuts; destroyed in live servers |
| `Snapshot` | to client | no | Tick, own cells with full precision, the others on screen in 8 bytes each |
| `WorldEvent` | to client | yes | Everything else. Of the arena: `Enter`, `Contender`, `Gone`, `Arena`, `Events`, `Ranking`, `KingFell`, `Round`. Of the player: `Waiting`, `LifeOver`, `Profile`, `Reward`, `Refused`, `Friend`, `Party`, `Expected`, `Invitation`, `PartyAnswer`. Of the server: `Crowds`, `Records`, `Cup` |

**Measured traffic**, for each player, with 30 of them in the same arena, 20 ms of jitter and 1 % of lost packets. It does not include what Roblox adds to each packet:

| Situation | Down | Up |
|---|---|---|
| Everybody has just appeared, in Classic | 1.6 KB/s | 0.4 KB/s |
| The same in Last cell, at the start of a round | 2.0 KB/s | 0.4 KB/s |
| Masses from 60 to 2500, in Classic | 2.4 KB/s | 0.4 KB/s |
| The same in Teams, each one divided in two | 4.9 KB/s | 0.4 KB/s |
| Everybody big and in eight pieces, in Classic | 16.0 KB/s | 0.5 KB/s |
| Everybody big and in twelve pieces, in Frenzy | 13.5 KB/s | 0.3 KB/s |

The events are between a fifth and two fifths of what goes down; the rest is almost all snapshots. What does not belong to the arena (progress, prizes, requests) is a message of some hundred bytes from time to time.

The first message with the arena takes 6 KB. A snapshot that does not fit in 900 bytes, the documented limit of an unreliable remote, goes in several parts, and each of them is useful without the others.

**Own cells.** The client runs a few ticks ahead of the server, so that every input arrives just before it is needed. Each snapshot says how early inputs are arriving, and `TickClock` speeds up or slows down by up to 8 % to keep that margin. When a snapshot disagrees with the prediction, `Predictor` replaces that past state and replays the inputs made since; the visible difference fades out. Dividing, throwing, joining and the pull of the whirlpools are predicted too.

**Other cells.** They are drawn 3.5 ticks (about 0.12 s) in the past, between two snapshots. If snapshots stop they glide on for up to 4 ticks, and any error fades out afterwards.

**Events.** What happens to others waits until the screen reaches the moment in which it happened, so that a pellet goes away when their cell arrives and not before. What the player does is not delayed: own bites and throws are seen at once, and undone if the server does not confirm them.

**What a modified client can do.** Choose where to point and when to press, which is what a player does, and ask for things that it cannot pay. Position, speed and mass are never read from the network, and there is no message to say that something has been eaten, absorbed or won. It receives only the cells that fit on a screen, so there is nothing to reveal behind it; it can know where all the food is. The server uses exactly one intent per tick, so sending more does not make a cell faster. Packets of the wrong type or size are dropped, and every remote has a rate limit per player.

## Economy

- **What is earned.** When a life ends, `Economy.finishLife` turns it into experience, sparks (0.15 for each point), points of the pass and progress of the missions, and `settle` gives what the new levels are worth. Only the mass that was won counts, not the one at the start, and absorbing the same player counts three times and then once every two minutes (`Contest.SamePlayer`). Friends in the same server add 10 % each, up to three, and weekends 50 %.
- **What is spent.** `Trade` carries an action and what it is about, never a price nor a prize. `Economy` finds the price in the configuration, throws the dice with the generator of the engine and changes the profile, all in the same step, so two requests at once cannot spend the same sparks. The answer is `Reward`, with what has been won, or `Refused`, with the reason.
- **What changes with the date.** Each day, week and month has a number, one more than the one before, in UTC. The offers and the missions of a period come from its number with `Dice`; the client only needs to know what time it is in the server.
- **Days, weeks and months of a player** (`Term`): counters, missions that have been completed, offers that have been bought and, in the one of the month, points and tiers of the pass. When the period changes everything starts over; before that, what was left in the pass of the old month is given.
- **Odds.** `Loot` chooses the rarity and then something of it that the player does not have, while there is something left. The gachapon counts the turns without anything epic and without anything legendary (`Luck`), and half of what comes out belongs to the collection of the week.
- **Robux.** `PurchaseService` is the only one that listens to Roblox. The products are in `Config/Shop` and `Config/Pass`; with a 0, what they sell is not shown.

## The weekly cup

Every life gives points: its experience, without what friends and weekends add, and less and less from 800 on. The ten best of the week add up. The rules are in `Economy/Cup`, and both sides use them, so a player sees their new place as soon as a life ends.

- **The list of a week** is an ordered data store with a hundred places, and there are five that take turns. Each mark is the number of the week followed by the points, so what is left of an old week is always below the first mark of a new one, and nothing has to be deleted.
- **The points** are part of the profile (`Term` of the week), and the list only has a copy. If a server cannot send one, the next server where the player goes sends it.
- **The prizes** of a week are given ten minutes after it ends, when the last marks have arrived: at once to those who are playing, and to the others when they come back, for up to four weeks. `Profile` remembers the last week that has been paid. There are also chests for everybody who reaches 1000, 2500 and 5000 points: they arrive with the summary of the life that does it.
- **What does not count:** a private server. And in the experience of any life, absorbing the same player more than three times, or somebody of the own group: it would be a way of giving points to each other.

## Progress

`Profile` never saves a copy: each save adds what has changed since the last one, inside `UpdateAsync`. So two servers can save the same player at the same time without losing anything. It is saved every 150 seconds, when the player leaves and when the server closes. If reading fails, the player plays with an empty profile that is only added to the real one, never written over it. If the player comes back at once, the server waits for the previous visit to be saved. What has been won or bought is saved a few seconds later, without waiting for the 150.

Each field has its own way of being added: counters are added up, the biggest mass and the cosmetics are joined, of the choices the last one stays, and of two days, weeks or months the last one. The data has a version. Fields that a version does not know are saved again as they were, because during an update there are servers of two versions.

The records of all the servers are an ordered data store with the best mass of each player. Each store is saved with the identifier of its player, so that Roblox can delete what belongs to somebody who asks for it ([how](LAUNCH.md)).

## Metrics

`MetricsService` listens to what already happens and tells it to the analytics of Roblox: the first steps of a new player (arriving, playing, the end of the first life, playing again, the third life and the tenth), where sparks come from and where they go, and how long and how well each mode is played. Nothing depends on it: if Roblox fails, it says so once and the game goes on. In Studio nothing is sent.

## Rendering

- **Shapes:** everything is made of boxes and flat discs, without textures or meshes. A Roblox cylinder has 24 sides, so a large disc is two or three of them, each turned a little.
- **Arena:** from 385 to 409 static parts, created by each client from `ArenaBlueprint` the first time that it arrives in it. While the border closes the ring moves at once, the floor is cut to its size and the lines of the grid adjust a few on each frame.
- **Cells:** from 4 to 46 parts each, depending on their size on screen, their skin and the quality, and up to 18 more for a hat. Only those on screen are drawn, and their parts are reused.
- **What cells wear:** the skin is inside the membrane; the hat only goes on the biggest cell of each player, turned upwards; the trail falls behind it, under all the cells; the burst appears where somebody has been absorbed. `Glyphs` are the small shapes that trails and bursts repeat. In the interface, `Showcase` draws the same figures with frames.
- **Food:** one part for each pellet on screen: about 40 for a new cell and 640 in the widest view. Food that is only lying there costs nothing.
- **Moving:** everything that moves on a frame goes in one `BulkMoveTo`.
- **Heights:** the food lies on the playing surface, `Arena.FloorY`. The scenery is below it and the cells are above, sorted by size, with the crystals among them.
- **Perspective:** the camera looks straight down but has perspective, so what is higher than the playing surface looks bigger and displaced. `Canvas` resizes and moves each shape to cancel it, and everything appears exactly where the simulation says.
- **Quality:** three levels change the number of parts of each disc, from which size the details are drawn, the number of drops and the bloom. In automatic, `QualityController` goes down when the frame rate drops and tries to come back after a while. No level hides information.
- **Light:** white ambient light and no sun. The colours on screen are the ones in `Config.Theme`.
- **Collection:** 178 pictures of dozens of frames each. Only the rows in view have frames, and they are used again while it moves.
- **Screens:** nobody sees more than a 16:9 screen would.

## Interface

- **Size.** Everything is designed for 1280 x 720 and scaled to the real screen by `ScreenController`, with one `UIScale`. On a television (`GuiService.ViewportDisplaySize`) it is a fifth bigger, stays away from the edges and hides the chat window while there is a gamepad.
- **Devices.** `InputController` says which one is in use (`Scheme`: pointer, touch or gamepad) and changes when the player changes. `KeyView` draws the key that does something, with the picture that Roblox has for each gamepad.
- **Gamepad.** `FocusController` is a navigation of our own: it chooses the nearest button in a direction, from where the buttons really are, and moves the lists so that it can be seen. Everything that can be pressed goes through `Ui.addPress`, so a new button works with a gamepad without doing anything else. `SelectionOrder` says which one a screen begins with, from the lowest.
- **Lists.** `Scroll` measures where the content of a list is instead of trusting `CanvasPosition`, and `areaOf` is the only one that asks Roblox where something is, because the tests have to answer in its place.
- **The first visit.** Whoever has never played goes straight to a match, and the menu and the first present wait until it ends. `GuideController` explains one thing at a time, when it is about to be useful, for three lives; until the twentieth there is only a reminder of the keys.
- **Texts.** `language` chooses the one of the player, or English when there is no file for it, and `say` puts the numbers and the names in. Only what is in English is left to the automatic translation of Roblox, and never the name of a player.

## Cost of the server

| Situation of an arena | Each tick (30/s) | Snapshots of all (15/s) | Of the time |
|---|---|---|---|
| 8 players and the wild cells, in a few pieces | 0.3 ms | 0.2 ms | 1 % |
| 8 players and the wild cells, everybody divided | 1.3 ms | 0.9 ms | 5 % |
| 30 players in 8 pieces each, 240 cells | 1.9 ms | 4.5 ms | 12 % |
| 30 players in Frenzy, in 12 pieces each, 360 cells | 2.0 ms | 6.5 ms | 16 % |

So the four arenas at once are between 4 % and 20 %, and dividing the players among them does not cost more than having them all together at their worst. The first version takes the same for the third case on the same computer. Measured outside Roblox; the real figure is in the *MicroProfiler*.

## Adding things

- **A tuning value:** `Config/<Topic>`, and a rule in `ConfigValidator`.
- **A cosmetic:** one entry in the file of its kind (`Skins`, `Paints`, `Hats`, `Trails`, `Bursts`) with its rarity and its origin (`Unlock`), and its name in `Config/Names`. A skin has to fit inside its membrane; the specs say if it does not. Never change the `Id` of one that exists.
- **A season of the pass:** at the end of `Config/Pass.Seasons`, with `Since`, its cosmetics with `pass(n)`, two colours in `Theme.Seasons` and its name in `Text`.
- **A chest, an offer or a pack:** `Config/Shop`. The odds that are shown come from there.
- **A mission:** `Config/Missions`, with one of the statistics of a life (`Levels.emptyLife`). With a new statistic, `LifeService` has to count it.
- **A code:** `src/server/Progress/Codes.luau`.
- **A mode:** `Config/Modes`, at the end, with its texts and its colour in `Theme.Modes`. If it needs a rule that does not exist, add it to all of them with its usual value, and read it from `Ground`.
- **A sound:** `Config/Sounds`, and a call to `SoundController`.
- **A language:** another file in `Config/Text`, a column in `Config/Names`, and its two letters in the lists of both. The specs find what is missing and what does not fit.
- **A window:** `MenuController:Add` with its button of the menu, and its name in the specs `screens`, `chaos`, `interface` and `texts`.
- **Something that can be bought or claimed:** a function in `Progress/Economy`, an action in `EconomyService` and the text of its `Reward`.
- **A competitive rule:** `ArenaWorld.Step` if it is about what happens between cells, `Body.step` if the client has to predict it. Never in the client alone.
- **Something that happens in the arena:** a new kind of event in `EventCodec`.
- **Something visible:** a controller that reads `WorldController`, and a view.
