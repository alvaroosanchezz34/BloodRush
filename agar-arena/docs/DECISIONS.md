# Decisions

Each entry says what was decided, why, and what it costs.

## Foundations

**1. A folder of its own.** AGAR ARENA lives in `agar-arena/`, with its own Rojo project, tools and docs. The repository already holds another game, and neither should be able to break the other. The folder can become a repository without changes.

**2. The arena is data, not physics.** The server simulates numbers and creates no parts. With Roblox physics, clients own the movement of their character and every part has to be replicated. The price is writing our own prediction and interpolation.

**3. No characters.** `CharacterAutoLoads` is off. A humanoid would bring physics, animations and default controls that this game does not use.

**4. Clients only say where they point and what they press.** Each tick has a place of the arena and two buttons, divide and throw. Everything else is a consequence that the server works out, so there is nothing to validate beyond the format and nothing to gain by lying. At first it was only a direction; with several cells each one has to go towards the same place, and that needs the place.

**5. Prediction with a shared step.** Client and server run the same `Body` with all the cells of a player: throwing, dividing, moving, pushing and joining. So the own cells answer at once and both reach the same result. The rule must stay deterministic: no time, no random numbers.

**6. Unreliable remotes for what is repeated.** Inputs and snapshots are replaced by the next one within milliseconds, so waiting for a lost one is worse than losing it. Each packet of inputs repeats the last ones, four in all, because losing the press of a button would be noticed. Everything that cannot be missed uses a single reliable remote, which keeps it in order.

**7. Perspective camera.** Roblox has an orthographic camera, but it was a Studio beta that could not be published when this was decided. The perspective is cancelled with arithmetic in `Canvas`; when the orthographic camera is available for live games, that code can be removed.

**8. The arena is drawn by each client.** It is decoration: the rules only need a radius. Nothing has to be replicated.

**9. No assets from outside.** Everything is made of parts and interface objects, also the icons and the pictures of the skins. There is nothing copied from other games. A round mesh of our own would replace three discs with one; it can be added when there is an account to publish it.

**10. Fixed sizes in the interface.** Texts do not use `AutomaticSize`, because it gives wrong sizes inside a `UIScale` in several known cases. A very long translation needs its label adjusted by hand.

**11. Tests run the real scripts.** `tests/harness/Engine.luau` emulates the part of Roblox that the game uses: instances, remotes with delay, jitter and loss, data stores, frames and input. The specs start a server and several clients in one process. It must be extended when the game uses a new part of the API, and it does not replace a test in Studio.

**12. Development keys go through the server.** L, K, R and X ask the server to change the mass, respawn or give experience, so what is seen is the real path. The remote is destroyed when the game does not run in Studio.

## Food

**13. All the food is sent once, then only what changes.** Sending only the food close to each player would bring problems: remembering what each client knows, and food that shows up late at the edges of the screen. Measured, the whole list takes 6 KB when joining and the changes about one more per second. The price is that a modified client can know where all the food is.

**14. A pellet is only a number.** Its kind, mass and colour depend on its number, so the arena always has the same proportion of each kind and there is nothing to send but the place. The price is that a rule such as "richer food in the centre" would need another design.

**15. Own bites are anticipated, the mass is not.** The pellet goes away at once for who eats it, because waiting would be noticed. The mass waits for the server: if two cells compete for the same pellet, a predicted mass would go up and then down. The delay is one round trip, and it is hard to notice: a small pellet makes a new cell only 2 % wider, and a big cell even less.

**16. Only the food on screen has parts.** 1250 parts would be a waste on a phone that shows 40. The arena is divided into squares; the ones that come into view take parts from a pool, and the ones that leave give them back. Parts that are not in use wait far away instead of leaving the Workspace, which is more expensive.

**17. The food lies on the playing surface and the scenery below it.** With perspective, what is at another height looks displaced towards the edges of the screen, and correcting it would mean moving every pellet on every frame. At exactly that height there is nothing to correct, and food costs nothing while it is still.

**18. Big cells lose mass slowly.** 0.2 % per second of what exceeds the starting mass, so staying big requires eating and a new player loses nothing. It is part of `Body`, so the client predicts it.

**19. The input clock waits after a start.** When `TickClock` restarts, inputs sent before are still arriving, and measuring them made it restart several times in a row on very bad connections. It ignores the first 8 ticks after each start.

## Competition

**20. Each client only receives the cells that fit on its screen.** `Sight` decides it with the same formula as the camera. A modified client cannot see who is coming from outside, and thirty divided players still fit in a phone connection. The price is preparing a different snapshot for each player, which is the most expensive thing that the server does: 2 ms, fifteen times per second.

**21. Nobody is absorbed by surprise when they appear.** New cells are protected for four seconds and appear far from the others. While it lasts they cannot absorb anybody either, so it is not a weapon.

**22. Dangers of our own.** Crystals and whirlpools do more than hurt: a crystal is a shelter for small cells and can be pushed against somebody, and a whirlpool takes mass from giants and gives it back to everybody. Both exist to make life hard for whoever is winning. Their place depends only on the tick, so the client can predict them.

**23. The king is visible to everybody.** The crown gives more experience for each second, and to compensate it appears on the minimap of all the players. It is a reason to reach the first place, a reason to leave it, and something to look for when one does not know where to go. On the cell it is worn on the upper edge and stops growing at 26 studs: bigger, it would hide those who run away from a huge king.

**24. Wild cells.** An arena with three players is empty, and every new game has hours with three players. They use the same door as the players, an intent for each tick, and they see less than a person. They are never presented as people: they have names of microorganisms, always written in grey, and the help says what they are. Absorbing one gives half the experience.

**25. Each wild cell has its own character.** With all of them equally prudent nobody was ever caught, and with all of them equally ambitious a few ate the rest. Now each one has its courage, its caution (which wears out with time) and the mass that is enough for it. It always leaves somebody to chase and somebody to run away from.

**26. Speeds and jumps that allow hunting.** Two cells of similar size run at almost the same speed, so nobody catches anybody by running. Dividing is what catches, and its jump grows with the size. In exchange, it leaves two halves that are weaker for a while.

## Progress

**27. The progress is added, never replaced.** Each save adds inside `UpdateAsync` what has changed since the last one. If two servers save the same player at the same time, or the data could not be read, nothing is lost and nothing has to be locked. The price is that two different choices of skin made at the same moment in two servers end with the last one.

**28. Everything is earned by playing.** The sixteen skins need levels or feats, and none of them gives an advantage. There is nothing to buy. Selling skins would only need a new kind of requirement in `Config/Skins` and a service that checks the purchase.

**29. Names are not written by anybody.** Players have the name of their Roblox account and wild cells one from a list, so there is no text to filter.

## Presentation

**30. Three levels of quality, chosen by measuring.** The device says little about what it can do, so the game measures its frame rate and lowers or raises the detail. Each failed attempt to go up makes the next one wait twice as long, so it does not go up and down forever. No level hides anything that others can see.

**31. Texts in the code.** `Config/Text` has every text in English and Spanish, and a check finds the ones that are missing. The tables of Roblox can translate too, but they live outside the repository and can not be checked. A language is one more table.

**32. Sounds made by a program.** `scripts/make-sounds.py` synthesizes them, so they are original and can be changed. They have to be uploaded to an account before Roblox can play them; until then each one has a substitute among the sounds that come with Roblox, and the game is never silent.

**33. Landscape only.** A phone held upright would show half of the arena to the sides, or everything half as big. Both are a disadvantage against the others.

**34. No gamepad.** The game needs to point at a place at any distance, and the sticks do not do it well. If the game has to be on consoles one day, `InputController` is the only place that has to learn it.
