# Decisions

Each entry says what was decided, why, and what it costs.

**1. A folder of its own.** AGAR ARENA lives in `agar-arena/`, with its own Rojo project, tools and docs. The repository already holds another game, and neither should be able to break the other. The folder can become a repository without changes.

**2. The arena is data, not physics.** The server simulates numbers and creates no parts. With Roblox physics, clients own the movement of their character and every part has to be replicated. The price is writing our own prediction and interpolation.

**3. No characters.** `CharacterAutoLoads` is off. A humanoid would bring physics, animations and default controls that this game does not use.

**4. Clients send directions only.** The mouse position or the finger never reaches the server, only a vector of length 0 to 1 for each tick. There is nothing to validate beyond its format, and nothing to gain by lying.

**5. Prediction with a shared step.** Client and server run the same `CellMotion`, so the own cell moves without waiting for the server and both reach the same result. The rule must stay deterministic.

**6. Unreliable remotes for what is repeated.** Inputs and snapshots are replaced by the next one within milliseconds, so waiting for a lost one is worse than losing it. Each input packet repeats the last three. Announcements use a single reliable remote, which keeps them in order.

**7. Perspective camera.** Roblox has an orthographic camera, but it is a Studio beta that cannot be published yet. The perspective is cancelled with arithmetic in `CellView`; when the orthographic camera is available for live games, that code can be removed.

**8. The arena is drawn by each client.** It is decoration: the rules only need a radius. Nothing has to be replicated, and each device could draw less detail later.

**9. No external assets.** Everything is made of parts and interface objects. There is nothing copied from other games and nothing to upload. A round mesh of our own would replace three discs with one; it can be added when there is an account to publish it.

**10. Fixed sizes in the interface.** Texts do not use `AutomaticSize`, because it gives wrong sizes inside a `UIScale` in several known cases. A very long translation needs its label adjusted by hand.

**11. Tests run the real scripts.** `tests/harness/Engine.luau` emulates the part of Roblox that the game uses: instances, remotes with delay, jitter and loss, frames and input. The specs start a server and several clients in one process. It must be extended when the game uses a new part of the API, and it does not replace a test in Studio.

**12. Development keys go through the server.** L, K and R ask the server to change the mass or respawn, so what is seen is the real path. The remote is destroyed when the game does not run in Studio.

**13. All the food is sent once, then only the bites.** The roadmap proposed sending only the food close to each player. Measured, the whole list takes 7 KB when joining and the bites of 30 players take half a kilobyte per second, so an area of interest would save little and would bring problems: remembering what each client knows, and food that shows up late at the edges of the screen. The price is that a modified client can know where all the food is.

**14. A pellet is only a number.** Its kind, mass and colour depend on its number, so the arena always has the same proportion of each kind and there is nothing to send but the place. The price is that a rule such as "richer food in the centre" would need another design.

**15. Own bites are anticipated, the mass is not.** The pellet goes away at once for who eats it, because waiting would be noticed. The mass waits for the server: if two cells compete for the same pellet, a predicted mass would go up and then down. The delay is one round trip, and it is hard to notice: a small pellet makes a new cell only 2 % wider, and a big cell even less.

**16. Only the food on screen has parts.** 1800 parts would be a waste on a phone that shows 60. The arena is divided into squares of 50 studs; the ones that come into view take parts from a pool, and the ones that leave give them back. Parts that are not in use wait far away instead of leaving the Workspace, which is more expensive.

**17. The food lies on the playing surface and the scenery below it.** With perspective, what is at another height looks displaced towards the edges of the screen, and correcting it would mean moving every pellet on every frame. At exactly that height there is nothing to correct, and food costs nothing while it is still.

**18. Big cells lose mass slowly.** 0.2 % per second of what exceeds the starting mass, so staying big requires eating and a new player loses nothing. It is part of `CellMotion`, so the client predicts it.

**19. The input clock waits after a start.** When `TickClock` restarts, inputs sent before are still arriving, and measuring them made it restart several times in a row on very bad connections. It ignores the first 8 ticks after each start.
