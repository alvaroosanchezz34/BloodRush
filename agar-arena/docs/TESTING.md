# Testing

## Automatic checks

```bash
./scripts/check.sh
```

To run only some spec files:

```bash
lune run tests/run.luau game netcode
```

A spec that needs exact masses or an empty arena starts the engine with `Pellets = 0`.

The specs build the place with Rojo and run its real scripts on an emulated Roblox: one server and up to 30 clients in the same process, joined by a network with delay, jitter and loss. They cover the rules, the packets, cheating attempts, prediction, eating and growing, the joystick, what the interface shows and where each disc is drawn.

They cannot tell how the game looks, feels or performs. That needs Studio.

## Checklist in Roblox Studio

Build and open the place first:

```bash
rojo build --output AgarArena.rbxlx
```

### 1. Start
1. Press Play with the *Test* mode (F5). The Workspace was empty while editing; now the arena appears behind the start screen, full of small lights.
2. The output shows `[AGAR ARENA][Server][Main] 5/5 modules running` and `[AGAR ARENA][Client][Main] 9/9 modules running`, without red or orange lines from AGAR ARENA.
3. Press PLAY. The menu fades out, your cell appears and the camera comes closer.

### 2. Movement and camera
1. The cell goes to the cursor, slows down close to it and stops on it. The nucleus leans towards where it is going.
2. Press L several times: the cell grows, moves more slowly and the camera moves away. K does the opposite. R gives you a new cell in another place.
3. Go to the border at an angle: the cell slides along the ring and never crosses it.
4. Press F3: `corrections` and `restarts` stay almost still while you move.

### 3. Food and growth
1. Go over the lights. Each one goes into your cell as soon as you touch it, and the mass lights up and rises: 1 for cyan, blue and violet, 2 for pink and green, 5 for gold.
2. Eat for a minute without stopping. You should reach a mass of about 150, clearly bigger and a little slower. Nothing shakes when eating.
3. Press L until the mass is above 1000 and stay still: it goes down by about 2 every second. Press R and stay still: with a mass of 20 it does not go down.
4. Go across the arena. The food is already there when a new area comes into view; it never appears late at the edges.
5. Press F3: `pellets drawn` is about 60 with a small cell and no more than 550 at the maximum size.

### 4. Two players
1. Choose *Server & Clients* in the test mode menu, with 2 clients, and press Play (F7).
2. Press PLAY in both windows. Each one sees the other move smoothly, with its name and another colour.
3. Both see the same food. When one eats a light, it goes into that cell in the other window too.
4. Make one bigger with L: it is drawn over the small one. Cells do not absorb each other yet; that is phase 3.
5. Close one window: its cell disappears in the other. *End Session* finishes the test.

### 5. Touch
1. Turn on the device emulator (*Test* menu; the new version is called *Device Simulator* and is enabled in *File > Beta Features*) and choose a phone in landscape.
2. Press Play. The hint must talk about the finger. Drag anywhere: the joystick appears there and the cell goes that way. When released, the cell stops.
3. If you can, try it on a real phone too: publish the place as a private experience.

### 6. Bad network
1. In the *Device Simulator* toolbar open *Network* and set 100 ms of latency and 30 ms of jitter.
2. Your cell must still answer at once, the lights must go away as soon as you touch them, and nobody should jump.

### 7. Graphics quality
Lower the graphics quality to the minimum, grow to the maximum with L and check that the arena and the food are drawn up to the edges of the screen.

## Look at this with care

The automatic checks cannot see any of this:

- The colours are vivid and flat, and the ring glows a little without dazzling.
- Cells look round, also the big ones.
- The food is easy to see, glows a little, and is never confused with a small cell.
- A light that is eaten is seen going into the cell, over it and not under it.
- Names are just below their cell.
- Nothing flickers where discs, lines or cells overlap, at any zoom. Try it with four clients or more, all on the same spot.
- The interface is well placed on a wide monitor, a phone with a notch and a tablet.
