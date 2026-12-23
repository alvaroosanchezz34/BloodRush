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

**12. Development keys go through the server.** L, K, R, X, G, P, C and N ask the server to change the mass, appear again, give experience, sparks, a tier of the pass or the first prize of the cup, or go on to the next part of the round, so what is seen is the real path. The remote is destroyed when the game does not run in Studio.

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

**28. Nothing gives an advantage.** In the first version everything was unlocked by playing and there was nothing to buy. Since 2.0 there are chests, a shop and a pass, but what they give is only how a cell looks. A skin fits inside its membrane, a hat is only on the biggest cell and leaves most of it in sight, a trail falls under the cells, half transparent, and a burst is gone in about a second. None of them hides a cell nor makes it look bigger or smaller.

**29. Names are not written by anybody.** Players have the name of their Roblox account and wild cells one from a list, so there is no text to filter.

## Presentation

**30. Three levels of quality, chosen by measuring.** The device says little about what it can do, so the game measures its frame rate and lowers or raises the detail. Each failed attempt to go up makes the next one wait twice as long, so it does not go up and down forever. No level hides anything that others can see.

**31. Texts in the code.** `Config/Text` has every text in English, Spanish and Portuguese, with a file for each language; the names of the cosmetics are in `Config/Names`, side by side. The specs find the ones that are missing and the ones that do not fit on some screen. The tables of Roblox can translate too, but they live outside the repository and can not be checked; they can still be used for the rest of the languages ([how](LAUNCH.md)).

**32. Sounds made by a program.** `scripts/make-sounds.py` synthesizes them, so they are original and can be changed. They have to be uploaded to an account before Roblox can play them; until then each one has a substitute among the sounds that come with Roblox, and the game is never silent.

**33. Landscape only.** A phone held upright would show half of the arena to the sides, or everything half as big. Both are a disadvantage against the others.

**34. With a gamepad the stick says how fast, not how far.** Until 2.1 there was no gamepad, because a mouse points at a place at any distance and a stick does not. The joystick of the phones had already solved it: the target is put ahead of the cells, at the distance at which they go as fast as the stick says, and a little farther when they are apart. What is lost is joining the pieces around a point, which a mouse does better. Buttons and sticks are read with the [Input Action System](https://create.roblox.com/docs/input/input-action-system), because Roblox plans to retire [the older way](https://create.roblox.com/docs/reference/engine/classes/ContextActionService).

## Modes

**35. An arena for each mode, all in the same server.** With a place for each mode, a game that begins would have its few players divided among four servers, and each change would be a loading screen. Here each server has the four arenas, each one with its own `ArenaWorld`, and changing is a matter of an instant. An arena with nobody in it sleeps: it is not simulated, and when somebody arrives it wakes up with its wild cells already there. The price is that a server with its players spread over the four works more than with all of them together; it was measured, and there is plenty of room ([figures](ARCHITECTURE.md#cost-of-the-server)).

**36. A mode is a set of numbers.** `Ground` holds what an arena is like (size, speeds, pieces, dangers, teams and a border that can close), and both sides build it from the same line of `Config/Modes`. The code never asks which mode it is, only what its rules say. The place of a border that closes depends only on the tick, like the whirlpools, so the client predicts it.

**37. Going to another arena ends the life, and it counts.** Taking the mass along would be an advantage and a way to escape. Losing it with nothing in exchange would make people afraid of trying the other modes.

**38. Only the endless arena counts for the records.** In the others the mass depends on how long the round is and how fast the cells go. Records of different things cannot be compared. The weekly cup does count all the modes, because it measures experience and not mass (59).

**39. The rounds wait for the players and not the other way round.** In the mode of the last cell, the arena is as new until somebody wants to play, and ten seconds later it begins with whoever is there and the wild cells that are missing. When no players are left it ends at once. Whoever falls knows their place and their prize in that moment and can go to another mode. In Teams one can get in at any time, and is paid for the time that they have played.

**40. Teams are given, not chosen.** Each player goes where there are fewer players, and each wild cell where there are fewer cells. If they could be chosen, everybody would go with the ones who are winning. Friends who want the same team make a group, which goes together (57). Whoever leaves the arena in the middle of a round and comes back returns to their team, so leaving is not a way of choosing either.

**41. The colour of the team replaces the paint.** Knowing who can absorb you matters more than the colour that somebody has chosen. The pattern of the skin and the hat stay.

## Economy

**42. What is random is never sold.** Sparks, chests and tickets are only earned by playing. What can be paid with Robux says exactly what it contains: three packs and the premium track of the pass, which has no chests. A pack never turns into sparks either, not even when somebody already has what comes in it. Roblox has [rules for random items](https://create.roblox.com/docs/production/monetization/paid-random-items) that are bought with Robux, directly or through a currency, and some countries do not allow them; and many of the players of a game like this one are children. The price is giving up what makes most money in other games.

**43. The odds are in sight and there is always something.** Each chest and the gachapon show their odds and never come out empty. While there is something new of a rarity nothing of it is repeated, and what is repeated gives back sparks. The gachapon remembers how long it has been without something good. There are no wheels, no reels and no *almost*: Roblox does not allow gambling, not even simulated, and this must not look like it.

**44. What depends on the date is calculated, not sent.** The offers, the missions, the gifts and the season come from the number of the day, the week or the month (`Calendar`, `Dice`), in UTC. The client shows them and the server checks them with the same modules, all the servers agree, and nobody has to prepare anything. The price is that an update that changes the lists also changes the offers of that day.

**45. The season of a month never changes.** `Pass.season` goes from month to month since the beginning, so a season that is added with its first month does not move the ones before. With a simple remainder, adding one would change the season in the middle of the month, with people who have already paid for it.

**46. What has been completed in the pass is not lost.** What was not claimed is given on the first visit of the next month, and a season comes back when all the others have had their turn. The usual thing is to make players afraid of missing something. This game prefers them to come back because they want to.

**47. The rules of the economy do not know Roblox.** In `Progress/Economy`, each function receives a profile, a date and, when it is needed, luck, and says what has been won or why it is not possible. `EconomyService` only listens, checks the format and answers. So a spec can try three months of the pass in a second.

**48. A purchase is granted once, and only when it is saved.** `PurchaseService` waits for the progress of the player to be read, adds what they have bought together with the number of the receipt, saves it, and only then tells Roblox that it is finished. If something fails, Roblox asks again on the next visit; if it asks twice, the number is already there. The player sees what they have bought at once in any case.

**49. Prices come from playing three months.** Three kinds of player were simulated for 90 days: one who plays 20 minutes four days a week, another one 35 minutes six days, and another one 75 minutes every day. With the final prices and the prizes of the weekly cup, they have from 13 to 45 cosmetics after a week, from 53 to 71 after a month and from 78 to 86 after three, and all of them can finish the free track of the pass each month. If something in `Config/Economy`, `Config/Shop` or `Config/Pass` changes much, it is worth simulating it again.

**50. An old server keeps what it does not know.** During an update there are servers of both versions. `Profile` saves again the fields that it does not recognise and never lowers the version of the data, so a visit to an old server does not erase what the new one has given.

**51. What costs a lot is pressed twice.** The button changes to *SURE?* for two and a half seconds. A window in the middle would do the same and be in the way of the ones who are sure.

**52. Prizes wait.** What arrives while somebody plays is shown in the menu, when the life ends. Nothing covers the game.

**53. The collection only draws what is in view.** Each picture is made of dozens of frames, and there are 178. `CollectionWindow` has the rows that fit in the window and uses them again while it moves.

**54. Codes are only in the server.** Everything in `ReplicatedStorage` can be read by a modified client. For the same reason there is no list of codes anywhere in the interface.

**55. Studio has its own data.** Once a place is published, Studio can use its real data stores, and there are keys there that give mass, sparks and tiers of the pass. A test would leave them in the profile of whoever is developing, and a cell made with a key would be the first of the world records. So `Stores.Scope` opens the stores of Studio in a scope of their own. The published game keeps the scope that a store has by default, which is where the first version saved.

**56. The lists cut turned shapes because Roblox does it now.** The pictures of the cosmetics are made of frames, many of them turned, and for years Roblox drew turned frames outside of the window that should cut them. It cuts them since 24 September 2026, with `ClipsDescendantsSupportsRotation` in *StarterGui*, which is on by default ([announcement](https://devforum.roblox.com/t/opt-out-phase-introducing-clipping-support-for-rotated-elements-path2d/4737864)). The usual remedy, a `CanvasGroup` for each list, needs memory for a picture of the whole list and is less sharp.

## With friends and against everybody

**57. Groups without a leader.** Anybody in a group can invite and everybody can leave; there is nobody to ask for permission and nobody who can throw somebody out. A group ends when only one player is left. It takes in the party of Roblox by itself: whoever has already said there that they want to play together must not have to say it again. It is not saved, because tomorrow it can be another one.

**58. A group helps to find each other, not to win.** Outside of Teams its members can absorb each other, as anybody can, and the window says it. If they could not, six friends would be a team in an arena where nobody else has one. They can feed each other, as strangers can, and it costs what it always costs: part of the mass that is thrown is lost. In *Last cell* the map does not even show where the others are, because there knowing it decides too much.

**59. The cup counts the ten best lives of the week.** If all of them counted, it would be for whoever has more time; with only the best one, for whoever is lucky once. From 800 points on a life is worth less and less, so that one of an hour is not worth more than all the others. Simulated with three kinds of player, the one who plays six and a half times more ends a usual week with 1.8 times the points. In the modes with rounds a life is worth one and a half, since it cannot last more than the round.

**60. There is something for everybody in the cup.** With only prizes for the first hundred, it would mean nothing to almost anybody. So there are also three chests for points: in the same simulation, whoever plays a little gets the first two in most weeks, and the third one is for whoever plays almost every day. The prizes of the list are sparks and chests, which everybody can obtain in other ways, and five cosmetics that only say *I was there*.

**61. The list of the week is only a copy.** The points are in the profile of each player, and any server can write them again in the list. So a data store that fails, or a server that closes suddenly, delays a mark but does not lose it. The five lists take turns, because an ordered store cannot be emptied at once, and the number of the week goes in front of each mark.

**62. Nothing is earned without playing.** Absorbing the same player counts three times and then once every two minutes, also from one life to the next, and somebody of the own group never counts. Without this limit two friends in an empty server could give points to each other all afternoon. The mass at the start of a life is not worth anything either: when it was, somebody who only came and went in *Frenzy* earned three times as much as somebody who played well. For the same reason, what happens in a private server does not count for the cup.

## The first minutes, and every device

**63. The first time, straight to play.** Whoever has never been here does not find a menu with a shop, chests and a pass: they are a cell, with a card that says how to move. The menu and the first present come after that life. Whoever arrives after a friend waits a moment, to appear where the friend is.

**64. Each thing is explained when it is useful.** A page of instructions is not read, and what is read is forgotten before it can be used. `GuideController` waits until there is something to divide, or a crystal nearby, and says only that. What a player does before being told is not explained to them any more. It never stops the game, and its card is far from the cells and from the buttons.

**65. A navigation of our own for the gamepad.** Roblox has one, but it could not be tried here, because it needs Studio or a console, and with lists that move it had to work at the first attempt. Ours only looks at where the buttons are, so the specs can go through every window with it. The price is that it has to be maintained.

**66. The lists measure themselves.** The documentation does not say whether `CanvasPosition` is counted in the pixels of the interface or in those of the screen, which are not the same inside of a `UIScale`; [what has been measured](https://devforum.roblox.com/t/1670886) points to the screen. The collection only draws the rows in view, so with the wrong unit it would draw others. Now `Scroll` measures where the content is with an invisible frame, and works in both cases.

**67. Metrics that only listen.** `MetricsService` is the last one to start, nobody calls it and it cannot stop anything. It tells Roblox three things that its charts cannot know: where new players stop, where sparks come from and go, and how each mode is played.

**68. What is saved of a player can be deleted by Roblox.** Somebody can ask Roblox to delete everything that is known about them, also in the data stores of each game. Every store has the identifier of the player in its key, and nothing about somebody is saved in the data of another one, so the [templates](https://create.roblox.com/docs/cloud-services/data-stores/right-to-be-forgotten) of the Creator Dashboard are enough, without any code that could fail. The names in the lists are asked to Roblox each time and never saved.

**69. A television is another screen, not only a bigger one.** It is seen from three metres away and may not show its edges, so everything is a fifth bigger and stays away from them ([recommendations](https://create.roblox.com/docs/production/publishing/console-guidelines)). What decides it is the size of the display that Roblox tells, not the gamepad: a computer with a gamepad is still seen from close.

**70. The wild cells wait for whoever is learning.** Whoever has just arrived is the smallest one, so when the protection ended they were prey for every wild cell around. Simulated with a player who decides a little more than once per second and points badly, half of the lives in *Classic* ended before 25 seconds, and in three out of four they had not absorbed anybody. Now the wild cells neither hunt a player nor run over them until the player has reached a mass, two and a half times bigger in the first three lives. The same player lasts a minute and a half, and only 4 % of those lives end before 20 seconds. Whoever knows how to play earns the same as before. A longer protection would have been simpler, but nobody learns with it: they cannot be absorbed, and they cannot absorb anybody either. Other players do not wait, or it would be a way of hiding from them. In *Last cell* the wild ones do not wait either: the last one wins, and not eating would be the best idea.

**71. Roblox may translate only what is in English.** It can translate what a game shows, also for players who have asked for it in their settings, and it takes for granted that all of it is in the language of the game. What the game says in Spanish or in Portuguese is already translated, and the name of a player is not a word: somebody called *Rose* would have another name in each country. So both have `AutoLocalize` off, and the languages that the game does not have are left to Roblox.
