# Roadmap

**Where it is now:** version 2.1.0, the one to publish. The first version, phases 1 to 7, was the game itself. On 2026-12-22 the owner asked for more: modes, skins, chests and a gachapon, a shop with offers of the day, the week and the month, a battle pass, and whatever else was worth adding. That was version 2.0. Then came the next step, to leave the game ready for its first release: groups, a weekly cup and everything that was missing for it. That is version 2.1, which is complete, passes every automatic check and is waiting for the owner to try it in Studio and publish it.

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
| All the texts in every language, and they fit on every screen | Yes | Look |

## Phase 7: launch

| Criterion | Automatic | Studio |
|---|---|---|
| Sound for everything that matters, softer when it is far away | Yes | Listen to it |
| Original sounds and music | Made and measured, not listened to | Listen to them, upload them |
| Splashes and ripples, never more than what a phone can draw | Yes | Look |
| The detail goes down when the device cannot keep up and comes back later | Yes | Old phone |
| 60 frames per second on a computer and on a mid-range phone | No | Yes |
| Icon, thumbnails, descriptions and steps to publish | Made | [LAUNCH.md](LAUNCH.md) |

## Version 2: more to play and more to collect

**Modes**

| Criterion | Automatic | Studio |
|---|---|---|
| Four arenas in the same server; changing takes one touch and nobody sees the ones of another arena | Yes | Fast enough? |
| Teams are balanced, their members cannot absorb each other and the heaviest team wins | Yes | Is it clear who is who? |
| In Last cell nobody comes back, the border closes for everybody at the same time and the last one wins | Yes | Tense at the end? |
| Nobody waits for others: a round begins with whoever is there and wild cells | Yes | |
| Frenzy is faster and lives are shorter | Measured, simulated matches | Fun? |
| Four arenas at once do not cost the server too much | Measured outside Roblox | *MicroProfiler* |

**Cosmetics**

| Criterion | Automatic | Studio |
|---|---|---|
| All different, 178 in five rarities, and all of them can be obtained | Yes | Look |
| None hides a cell or gives any advantage | Geometry | Look |
| The collection shows them all, says how to get each one and moves smoothly on a phone | Yes, except how smooth it is | Old phone |

**Economy**

| Criterion | Automatic | Studio |
|---|---|---|
| Only the server gives and takes; nothing can be had without paying it, nor twice | Yes | |
| Chests and gachapon follow the odds that they show, and always give something | Yes, tens of thousands of each | Exciting? |
| Offers of the day, the week and the month, the same everywhere, and always cheaper | Yes | |
| The pass has a season each month, twenty tiers, and nothing of what was completed is lost | Yes | |
| Missions, daily gift, codes, friends and weekend | Yes | |
| There is something new from the first day, and still after two months | Measured, three months simulated | Pace |
| A purchase with Robux is never lost nor granted twice | Yes, emulated | A real one, in the published game |

## Version 2.1: ready for the first release

**With others**

| Criterion | Automatic | Studio |
|---|---|---|
| Friends make a group in two touches, or are already in one when they come from the same party of Roblox | Yes | With a real friend |
| A group goes to the same arena and to the same team, and its members see each other on the map | Yes | Easy to find each other? |
| Nobody can be bothered with invitations, nor use a group to win points | Yes | |
| A cup every week among all the servers, with prizes for the first hundred and something for everybody | Yes, emulated data stores | Published game |
| A prize is never lost nor given twice, also when a data store fails or somebody comes back weeks later | Yes | |

**First minutes and devices**

| Criterion | Automatic | Studio |
|---|---|---|
| Whoever comes for the first time is playing in seconds, and each thing is explained when it is useful | Yes | Somebody who has never seen the game |
| The first lives are long enough to learn | Measured, simulated players: half of them last more than a minute | The same person |
| Everything can be done with a gamepad, also every window | Yes, emulated | A real gamepad |
| On a television everything is bigger and away from the edges | Yes, emulated | A real one |
| The lists show what they should on any screen | Yes, with both ways in which Roblox could measure | The collection, on a small window |
| English, Spanish and Portuguese, and all of it fits on every screen | Yes | Look |

**To publish it**

| Criterion | Automatic | Studio |
|---|---|---|
| The charts of Roblox say where new players stop, where sparks go and how each mode is played | Yes, emulated | Published game |
| What is saved of a player can be deleted by Roblox | | Seven templates, in [LAUNCH.md](LAUNCH.md) |
| A server that is open for hours does not grow nor slow down | Six hours and hundreds of visits, emulated | |

## Ideas for later

None of them is needed to launch. They are here so that they are not forgotten.

- A mode with two giants that everybody else has to wear down together.
- Clubs with their own colours, and a goal of the week for all their members.
- Emotes: a drawing that shows over the cell for a moment.
- Watching a friend who is playing, or the end of a round after falling.
- Events of a few days with their own arena (a night with fog, crystals everywhere).
- Exchanging repeated cosmetics between players: it needs a lot of care with cheating, and the rules of Roblox about it.
