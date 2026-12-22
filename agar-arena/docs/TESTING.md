# Testing

## Automatic checks

```bash
./scripts/check.sh
```

To run only some spec files:

```bash
lune run tests/run.luau game netcode
```

The specs build the place with Rojo and run its real scripts on an emulated Roblox: one server and up to 30 clients in the same process, joined by a network with delay, jitter and loss, with data stores that can fail. They cover the rules, the packets, cheating attempts, prediction, wild cells, what is saved, what each screen says, where each shape is drawn and which sound is played. They have also been run once with a copy of the stand-in that delivers events late, as `Workspace.SignalBehavior = Deferred` does, and all of them passed: the game does not depend on that setting.

They cannot tell how the game looks, sounds, feels or performs. That needs Studio.

To write a spec: the arena has food and nothing else unless it asks for more. `Hazards = true` brings crystals and whirlpools, `Wild = true` brings wild cells, and `Pellets = 0` takes the food away.

## Checklist in Roblox Studio

Build and open the place first:

```bash
rojo build --output AgarArena.rbxlx
```

The keys L (grow), K (shrink), R (new cell) and X (experience) only exist in Studio. Each L makes your cells half as big again.

### 1. Start
1. Choose the *Test* mode and press Play (F5). The Workspace was empty while editing; now the arena appears behind the start screen, with wild cells fighting in it.
2. The output shows `[AGAR ARENA][Server][Main] 11/11 modules running` and `[AGAR ARENA][Client][Main] 21/21 modules running`, without red or orange lines from AGAR ARENA. If the place is not published, one line says that nothing will be saved: it is normal.
3. Press PLAY. The menu fades out, your cell appears and the camera comes closer. A ring surrounds it for four seconds: you are protected.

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
2. Go under a bigger one. The summary of your life appears, with who did it and the experience, and PLAY AGAIN takes you back at once.
3. Shoot half of your cell at a wild one that is running away. This is the most important move of the game: it has to feel good.

### 5. Crystals and whirlpools
1. With a small cell, go into a crystal: it covers you, and you can see yourself inside.
2. Press L until the crystals turn red, from a mass of about 160. Touch one: it breaks, and so do you. It grows again somewhere else after fourteen seconds.
3. Throw mass at a crystal: it slides away.
4. Go into a whirlpool: it drags you and turns you around. With a mass above 1000 you lose mass quickly, and lights come out of it.

### 6. Ranking and crown
1. The ranking has ten places. Grow until you are the first with more than 250: the crown appears over your biggest cell and on the minimap, and a message says it.
2. Names in grey are wild cells.

### 7. Menu
1. Press X a few times and open the skins: the ones of your level are unlocked. Choose one, and a colour, and play: that is how your cell looks.
2. Try each setting: music and effects, names, mass numbers, quality. The records say that they are not available if the place is not published.
3. Try the other language: *Test > Player Emulator*, turn on *Enable Test Profile* and choose a *Locale*. Every text has to fit.

### 8. Sound
Eating, dividing, throwing, joining, absorbing, being absorbed, breaking a crystal, winning the crown, going up a level and being close to a whirlpool: each one has its sound. Nothing should be tiring after five minutes. The original sounds and the music are heard once they are uploaded ([LAUNCH.md](LAUNCH.md)); until then you can listen to the files in `assets/sounds`.

### 9. Two players
1. Choose the *Server & Clients* mode with 2 clients and press Play (F7). *End Session* finishes it.
2. Each one sees the other move smoothly, divide and throw. Both see the same food and the same crystals.
3. Absorb one with the other: the one who has lost sees the summary, and behind it follows the winner.
4. Close one window: its cells disappear in the other.

### 10. Touch
1. Once, turn on *New Device Simulator* in *File > Beta Features* and restart Studio. Then enable *Device Simulator* in the *Test* menu and choose a phone in landscape.
2. The hint must talk about the finger. Drag anywhere: the joystick appears there. The two buttons on the right divide and throw, also while you move with the other thumb.
3. The ranking is shorter and the minimap is at the top left: nothing is under the thumbs.
4. If you can, try it on a real phone too: publish the place as a private game.

### 11. Bad network and slow devices
1. In the toolbar of the *Device Simulator* open *Network* and set 100 ms of latency and 30 ms of jitter. Your cells must still answer at once, and nobody should jump.
2. Press F3. While you move, `corrections` and `restarts` stay almost still. `quality` goes down by itself if the frame rate stays below 42.
3. Lower the graphics quality of Roblox to the minimum and grow to the maximum with L: the arena and the food are drawn up to the edges of the screen.

### 12. Saving, in a published place
Follow *Saving* in [LAUNCH.md](LAUNCH.md). Play, choose a skin, stop, play again: the level, the skin and the settings are still there.

## Look at this with care

The automatic checks cannot see any of this:

- The colours are vivid and flat, and the ring glows a little without dazzling.
- Cells look round, also the big ones, and their patterns turn without shaking.
- The food is easy to see and is never confused with a small cell nor with thrown mass.
- Names are just below their cell, also when it is divided.
- Nothing flickers where cells, crystals and lines overlap, at any zoom.
- The windows and the summary are well placed on a wide monitor, a phone with a notch and a tablet.

## Polishing

What to change when something does not feel right. All of it is in `src/shared/Config`; with `rojo serve` running, a change is in Studio the next time that you press Play.

| If you feel that... | Change |
|---|---|
| Everything is slow or fast | `Cell.BaseSpeed` |
| Big cells are too slow | `Cell.SpeedExponent` (closer to 0) and `Cell.MinSpeed` |
| Dividing does not reach, or reaches too far | `Cell.Split.LaunchDistance` and `LaunchPerRadius` |
| The pieces take too long to join | `Cell.Merge.Seconds` |
| It is too easy to be absorbed | `Cell.Absorb.MassRatio` and `Cover` |
| Growing takes too long | `Food.Count` and the mass of each kind |
| The arena is empty or crowded | `Arena.Radius` and `Bots.Total` |
| Wild cells are too hard, or silly | `Bots.Caution`, `Bots.Courage` and `Bots.Ambition` |
| Nobody can stop a giant | `Cell.DecayRate`, `Hazards.Crystals.Count` and `Hazards.Whirlpools.Drain` |
| The camera is too close or too far | `Camera.BaseViewHeight` and `ZoomExponent` |
| Levels go by too slowly | `Contest.Experience` and `Contest.Levels` |
| A sound is loud or tiring | Its `Volume` and its `Gap` in `Sounds` |
| A colour does not convince you | `Theme` |

If a value does not make sense with the others, the server does not start and says which one it is.
