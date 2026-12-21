# Testing

## Automatic checks

```bash
./scripts/check.sh
```

To run only some spec files:

```bash
lune run tests/run.luau game netcode
```

The specs build the place with Rojo and run its real scripts on an emulated Roblox: one server and up to 30 clients in the same process, joined by a network with delay, jitter and loss. They cover the rules, the packets, cheating attempts, prediction, the joystick, what the interface shows and where each disc is drawn.

They cannot tell how the game looks, feels or performs. That needs Studio.

## Checklist in Roblox Studio

Build and open the place first:

```bash
rojo build --output AgarArena.rbxlx
```

### 1. Start
1. Press Play with the *Test* mode (F5). The Workspace was empty while editing; now the arena appears behind the start screen.
2. The output shows `[AGAR ARENA][Server][Main] 4/4 modules running` and `[AGAR ARENA][Client][Main] 7/7 modules running`, without red or orange lines from AGAR ARENA.
3. Press PLAY. The menu fades out, your cell appears and the camera comes closer.

### 2. Movement and camera
1. The cell goes to the cursor, slows down close to it and stops on it. The nucleus leans towards where it is going.
2. Press L several times: the cell grows, moves more slowly and the camera moves away. K does the opposite. R gives you a new cell in another place.
3. Go to the border at an angle: the cell slides along the ring and never crosses it.
4. Press F3: `corrections` and `restarts` stay almost still while you move.

### 3. Two players
1. Choose *Server & Clients* in the test mode menu, with 2 clients, and press Play (F7).
2. Press PLAY in both windows. Each one sees the other move smoothly, with its name and another colour.
3. Make one bigger with L: it is drawn over the small one. Cells do not absorb each other yet; that is a later phase.
4. Close one window: its cell disappears in the other. *End Session* finishes the test.

### 4. Touch
1. Turn on the device emulator (*Test* menu; the new version is called *Device Simulator* and is enabled in *File > Beta Features*) and choose a phone in landscape.
2. Press Play. The hint must talk about the finger. Drag anywhere: the joystick appears there and the cell goes that way. When released, the cell stops.
3. If you can, try it on a real phone too: publish the place as a private experience.

### 5. Bad network
1. In the *Device Simulator* toolbar open *Network* and set 100 ms of latency and 30 ms of jitter.
2. Your cell must still answer at once and nobody should jump.

### 6. Graphics quality
Lower the graphics quality to the minimum, grow to the maximum with L and check that the arena is drawn up to the edges of the screen.

## Look at this with care

These things have never been seen running on the real engine:

- The colours are vivid and flat, and the ring glows a little without dazzling.
- Cells look round, also the big ones.
- Names are just below their cell.
- Nothing flickers where discs, lines or cells overlap, at any zoom. Try it with four clients or more, all on the same spot.
- The interface is well placed on a wide monitor, a phone with a notch and a tablet.
