# Testing

## Automatic checks

```bash
./scripts/check.sh
```

To run only some spec files:

```bash
lune run tests/run.luau game netcode
```

And to divide them among several processes, which is what `check.sh` does, the first one of four:

```bash
lune run tests/run.luau part=1/4
```

The specs build the place with Rojo and run its real scripts on an emulated Roblox: one server and up to 30 clients in the same process, joined by a network with delay, jitter and loss, with data stores that can fail. They cover the rules, the modes and their rounds, groups, the weekly cup, the packets, cheating attempts, prediction, wild cells, the economy, purchases that fail half way, what is saved, what each screen says in each language, every window with a mouse, with a finger and with a gamepad, where each shape is drawn and which sound is played. They have also been run once with a copy of the stand-in that delivers events late, as `Workspace.SignalBehavior = Deferred` does, and all of them passed: the game does not depend on that setting.

They were tested too: more than four hundred faults were introduced in the game, one at a time, to see whether some spec noticed. Those that nobody noticed led to new specs. And they do not depend on luck: what is random comes from a seed, so that what fails can be repeated, and they have passed with other seeds too.

`chaos.spec` is different: its players touch anything at any moment, while others come and go, a month ends and purchases and data stores fail. Every few seconds each client has to have what the server knows, and in the end everybody has to be able to play again. To look for more, change its seeds.

They cannot tell how the game looks, sounds, feels or performs. That needs Studio.

To write a spec: the arena has food and nothing else unless it asks for more. `Hazards = true` brings crystals and whirlpools, `Wild = true` brings wild cells, and `Pellets = 0` takes the food away. For the specs it is always Wednesday, 13 January 2027 at noon, unless `Date` says something else.

## Checklist in Roblox Studio

Build and open the place first:

```bash
rojo build --output AgarArena.rbxlx
```

These keys only exist in Studio, so that nobody has to play for an hour to see something:

| Key | |
|---|---|
| L, K | Your cells are half as big again, or the other way round |
| R | A new cell |
| X | 500 of experience |
| G | 5000 sparks and 10 tickets |
| P | A tier of the pass |
| C | What the first one of the weekly cup wins |
| N | The next part of the round |

### 1. Start
1. Choose the *Test* mode and press Play (F5). The Workspace was empty while editing; now the arena appears behind the menu, with wild cells fighting in it.
2. The output shows `[AGAR ARENA][Server][Main] 18/18 modules running` and `[AGAR ARENA][Client][Main] 31/31 modules running`, without red or orange lines from AGAR ARENA. If the place is not published, one line says that nothing will be saved: it is normal, and it also means that every time you press Play you are somebody new.
3. The first thing is a present: sparks and a chest. Press CONTINUE.
4. Press PLAY. The menu fades out, your cell appears and the camera comes closer. A ring surrounds it for four seconds: you are protected.
5. A card at the bottom explains the game while you play, one thing at a time: moving, absorbing, dividing and throwing when you are big enough (press L), crystals and whirlpools when there is one nearby. What you do before being told is not explained. After three lives there is only a reminder of the keys.
6. In a published place, whoever comes for the first time does not see the menu: they go straight to play, and the present waits until that life ends. To see it again in Studio, delete your own key of `Progress1`, scope `Studio`, in **Configurations > Data stores manager** of the Creator Dashboard.

### 2. Moving and eating
1. The cell goes to the cursor, slows down close to it and stops on it. The nucleus leans towards where it is going.
2. Go over the lights. Each one goes into your cell as soon as you touch it and the mass goes up: 1 for cyan, blue and violet, 2 for pink and green, 5 for gold. Nothing shakes when eating.
3. Press L several times: the cell grows, moves more slowly and the camera moves away.
4. Go to the border at an angle: the cell slides along the ring and never crosses it.

### 3. Dividing and throwing
1. With a mass above 160, press Space: half of the cell shoots towards the cursor. Three times give eight pieces, and then it does nothing.
2. Move around: the pieces travel together, push each other without shaking and join again after about twelve seconds.
3. Hold W: a ball of mass comes out towards the cursor every moment and falls ahead. Eat them again.

### 4. Absorbing
1. Grow and go over a smaller cell: it is absorbed when you cover its centre, and a message at the top says who it was.
2. Go under a bigger one. The summary of your life appears, with who did it, the experience, the sparks and the missions that you have advanced, and PLAY AGAIN takes you back at once.
3. Shoot half of your cell at a wild one that is running away. This is the most important move of the game: it has to feel good.

### 5. Crystals and whirlpools
1. With a small cell, go into a crystal: it covers you, and you can see yourself inside.
2. Press L until the crystals turn red, from a mass of about 160. Touch one: it breaks, and so do you. It grows again somewhere else after fourteen seconds.
3. Throw mass at a crystal: it slides away.
4. Go into a whirlpool: it drags you and turns you around. With a mass above 1000 you lose mass quickly, and lights come out of it.

### 6. Ranking and crown
1. The ranking has ten places. Grow until you are the first with more than 250: the crown appears over your biggest cell and on the minimap, and a message says it.
2. Names in grey are wild cells.

### 7. Modes
1. In the menu, touch the card of TEAMS. The arena behind it changes in a moment, and when you play a message says which team is yours. Your cell has its colour, whatever paint you had chosen.
2. Go over somebody of your colour: nothing happens. Over another colour: they are absorbed. The mass of the three teams is above, with the time that is left.
3. Press N: the round ends, the winner is shown and another one begins.
4. LAST CELL, and PLAY: a countdown of ten seconds, and everybody starts at once. After 30 seconds the border begins to close, on the floor and on the minimap. Press N to reach the end.
5. Let somebody absorb you: your place and your prize appear at once, and you see how the round goes on.
6. FRENZY: smaller and faster, and up to twelve pieces.

### 8. Chests and gachapon
1. Press G a few times and open CHESTS. Open one of each: it shakes, it opens, and the prize appears with the colour of its rarity. EQUIP puts it on.
2. In GACHAPON, take one turn and then ten. While something opens, a touch goes to the end.
3. The chances are always in sight.

### 9. Shop
1. The offers of the day, the week and the month, with the time that is left. Buying asks twice: SURE?
2. Write the code ARENA. The second time, it says that you have already used it.
3. The packs say TRY IT, only in Studio: they are given without paying. In the published game they are hidden until they have a product ([LAUNCH.md](LAUNCH.md)).

### 10. Pass and missions
1. Press P a few times: each one completes a tier. CLAIM takes everything that is waiting.
2. TRY IT opens the premium track, and what was already completed can be claimed.
3. In MISSIONS, take the daily gift. The missions of the day and of the week advance when a life ends, not in the middle of it.

### 11. Collection
1. Skins, colours, hats, trails and bursts, with what each one needs. The ones that come in chests can also be bought here.
2. Put on a hat, a trail and a burst, and play: the hat is on your biggest cell, the trail appears when you move and the burst when you absorb somebody.
3. Go from the top to the bottom quickly: it should not stop for a moment.

### 12. The weekly cup and the rest of the menu
1. Open WEEKLY CUP after some lives: your points are the sum of your ten best ones of the week. The list and the records say that they are not available if the place is not published.
2. In PRIZES, see what each place wins. Press C in the menu: you receive what the first one does, and its skin is in your collection. The chests of 1000, 2500 and 5000 points arrive by themselves when you get there.
3. Try each setting: music and effects, names, mass numbers, quality, who can invite you.
4. Try the other languages: *Test > Player Emulator*, turn on *Enable Test Profile* and choose a *Locale*, Spanish or Portuguese. Every text has to fit.

### 13. Sound
Eating, dividing, throwing, joining, absorbing, being absorbed, breaking a crystal, winning the crown, going up a level and being close to a whirlpool; the start of a round, the border when it begins to close and winning one; opening a chest and seeing the prize. Each one has its sound. Nothing should be tiring after five minutes. The original sounds and the music are heard once they are uploaded ([LAUNCH.md](LAUNCH.md)); until then you can listen to the files in `assets/sounds`.

### 14. Two players
1. Choose the *Server & Clients* mode with 2 clients and press Play (F7). *End Session* finishes it.
2. Each one sees the other move smoothly, divide and throw. Both see the same food and the same crystals.
3. Absorb one with the other: the one who has lost sees the summary, and behind it follows the winner.
4. Take one of them to another arena: they stop seeing each other, and the cards of the menu say how many players there are in each one.
5. In PLAY WITH FRIENDS invite the other one. The invitation appears at the top, also in the middle of a match, and is answered with its buttons; Y is to accept. Now both are in the same group: they go to the same arena and, in TEAMS, to the same team; each one sees the other on the map, even far away.
6. The *Party Simulator*, in the *Test* tab of Studio, puts both of them in the same party of Roblox: they begin already in a group.
7. Close one window: its cells disappear in the other.

### 15. Touch
1. Once, turn on *New Device Simulator* in *File > Beta Features* and restart Studio. Then enable *Device Simulator* in the *Test* menu and choose a phone in landscape.
2. The hint must talk about the finger. Drag anywhere: the joystick appears there. The two buttons on the right divide and throw, also while you move with the other thumb.
3. The ranking is shorter and the minimap is at the top left: nothing is under the thumbs.
4. Open every window of the menu. All of it can be read, and the lists move with the finger.
5. If you can, try it on a real phone too: publish the place as a private game.

### 16. Gamepad and television
1. In the *Device Simulator* choose a console, and press *Virtual controller* if the gamepad does not appear. A real one that is connected to the computer works too.
2. The interface is bigger and stays away from the edges of the screen, and the buttons show the picture of the key that they need.
3. The left stick or the cross go from one button to another, A presses it, B goes back, L1 and R1 change the part of a window and the right stick moves a list. Go to the end of the collection: what is chosen has to be always in view.
4. Play: the left stick moves the cell, faster the more it is pushed, and the cross does too; A or R2 divide, and X or L2 throw mass for as long as they are pressed.
5. Open the menu of Roblox in the middle of a match: the cell stops, and it does not go on by itself when the menu closes.
6. Move the mouse and then the stick again: the keys that are shown change with what you use.

### 17. Bad network and slow devices
1. In the toolbar of the *Device Simulator* open *Network* and set 100 ms of latency and 30 ms of jitter. Your cells must still answer at once, and nobody should jump.
2. Press F3. While you move, `corrections` and `restarts` stay almost still. `quality` goes down by itself if the frame rate stays below 42.
3. Lower the graphics quality of Roblox to the minimum and grow to the maximum with L: the arena and the food are drawn up to the edges of the screen.

### 18. Saving, in a published place
Follow *Saving* in [LAUNCH.md](LAUNCH.md). Play, open a chest, choose a skin, stop, play again: the level, the sparks, what came out of the chest, the skin and the settings are still there, and there is no second present. In the published game you are somebody new again: what is done in Studio is kept apart.

If you create a product, buy it once yourself in the published game and check that what you have bought is still there when you come back.

## Look at this with care

The automatic checks cannot see any of this:

- The colours are vivid and flat, and the ring glows a little without dazzling.
- Cells look round, also the big ones, and their patterns turn without shaking.
- The food is easy to see and is never confused with a small cell, with thrown mass nor with a trail.
- Names are just below their cell, also when it is divided.
- Hats do not shake, and in the middle of a fight it is still clear who is bigger.
- Nothing flickers where cells, crystals, trails and lines overlap, at any zoom.
- The windows and the summary are well placed on a wide monitor, a phone with a notch and a tablet.
- Every list shows what it should, on a small window and on a big one: the collection has no empty rows, the pass opens at the tier where you are and the cup at your place. The lists measure themselves for this ([why](DECISIONS.md)), and it is the first thing to look at in a real screen.
- When a list moves, the pictures are cut at its edge. If the shapes that are turned come out of it, look at `ClipsDescendantsSupportsRotation` in *StarterGui*: it has to be *Default* or *Enabled*.

## Polishing

What to change when something does not feel right. All of it is in `src/shared/Config`; with `rojo serve` running, a change is in Studio the next time that you press Play.

| If you feel that... | Change |
|---|---|
| Everything is slow or fast | `Cell.BaseSpeed`, or `Speed` of one mode in `Modes` |
| Big cells are too slow | `Cell.SpeedExponent` (closer to 0) and `Cell.MinSpeed` |
| Dividing does not reach, or reaches too far | `Cell.Split.LaunchDistance` and `LaunchPerRadius` |
| The pieces take too long to join | `Cell.Merge.Seconds`, or `Merge` of one mode |
| It is too easy to be absorbed | `Cell.Absorb.MassRatio` and `Cover` |
| Growing takes too long | `Food.Count` and the mass of each kind |
| An arena is empty or crowded | `Radius` and `Population` of its mode |
| A round is too long, or closes too soon | `Round.Seconds` and `Round.Closing` of its mode |
| Wild cells are too hard, or silly | `Bots.Caution`, `Bots.Courage` and `Bots.Ambition` |
| They go after a player too soon, or too late | `Mercy` of its mode, and `Guide.Mercy` for the first lives |
| Nobody can stop a giant | `Cell.DecayRate`, `Hazards.Whirlpools.Drain`, or `Decay` and `Crystals` of its mode |
| The camera is too close or too far | `Camera.BaseViewHeight` and `ZoomExponent` |
| Levels go by too slowly | `Contest.Experience` and `Contest.Levels` |
| Chests come too often, or too seldom | `Economy.SparksPerExperience` and the prices of `Shop` |
| The pass is too long | `Pass.Points` |
| The cards of the first lives come too early, or insist too much | `Guide` |
| The cup is too long, or its prizes too big | `Cup.Lives`, `Cup.Goals` and `Cup.Prizes` |
| The stick is too sensitive, or too slow | `Input.Stick` |
| A sound is loud or tiring | Its `Volume` and its `Gap` in `Sounds` |
| A colour does not convince you | `Theme`, or `Paints` |

If a value does not make sense with the others, the server does not start and says which one it is.
