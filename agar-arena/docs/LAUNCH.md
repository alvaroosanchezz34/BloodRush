# Launch

What has to be done by hand to publish the game, in order. The names of menus and the requirements of Roblox were read in its documentation in December 2026, and they change often: if something does not match, the documentation wins.

## 1. Test it in Studio

Follow [TESTING.md](TESTING.md). Nothing below makes sense until the game feels right.

## 2. Choose the name

*AGAR ARENA* is the name that the project started with, and it is better to change it before publishing. *AGAR.IO* is a [registered trademark](https://trademarks.justia.com/866/94/agar-86694995.html), and the company of that game has already asked for a project to be taken down for having, among other things, *agar* in its address: it says that this word alone makes people think of its game ([letter of 2015](https://git.randommeaninglesscharacters.com/github/dmca/src/branch/master/2015/2015-07-30-Agario.md)). Everything else here was made for this game, so do not let the name be what gets it removed. For the same reason, do not mention the other game in the description nor in the pictures.

A suggestion: **CELL CROWN**. It says what the game is about, it is as long as the present name, so the menu stays the same, and no game called like that was found in December 2026. Whatever you choose, look for it first on Roblox and in a search engine.

The name is in `Title`, in `src/shared/Config/Game.luau`, and drawn in `thumbnail-1`. Nothing that is saved depends on it.

## 3. Publish it, still private

In Studio, **File > Publish**. In *Game details*, write the name, the genre and the description of section 7, and press **Save**. Until it is released, only you and the people with permission to edit it can play.

Then, in the [Creator Dashboard](https://create.roblox.com/dashboard/creations), select the game:

1. **Configurations > Places**, the start place, **Access**: set *Maximum Visitor Count* to **30**. The network and the arenas are designed for that number. If you change it, change `MaxPlayers` in `Config/Game` too.
2. Playable devices: computer, phone, tablet and, once you have played a whole match with a gamepad, console. Portable computers such as the ROG Ally [count as consoles](https://devforum.roblox.com/t/handheld-consoles-recategorized-from-desktop-to-console/3968021). It is not made for VR. This option has moved several times; look for *Devices* in **Audience > Access Settings**.

## 4. Saving

Progress and records use data stores, which work by themselves in the published game. To try them in Studio the place has to be published and you need **File > Experience Settings > Security > Enable Studio Access to API Services**. Without it the game works, tells in the output that it cannot save, and everything starts from zero each time.

What is saved in Studio is kept apart from the published game, in the scope `Studio` of the same stores. You can press the keys that give sparks or mass without touching what anybody has, nor the records; and your own progress is not the same in both.

Once there are players, their progress depends on some names. Never change:

- The `Id` of a cosmetic or of a chest, the `StoreName` and the `RecordsName` of `Config/Progress`, nor the `StoreName` of `Config/Cup`.
- The order of the seasons of the pass. New ones go at the end, with the month in which they start.
- A code: written in another way it is another code, and everybody can use it again.

### When a player asks for their data to be deleted

Players can ask Roblox to delete everything about them, and that includes what your game has saved. Roblox [does it by itself](https://create.roblox.com/docs/cloud-services/data-stores/right-to-be-forgotten) if you tell it once where to look. In the Creator Dashboard, select the game, **Configurations > Data stores manager**, tab **RTBF Deletion**, **Create Template**, and create these seven:

| Type | Data store | Key pattern | Scope |
|---|---|---|---|
| Standard Key | `Progress1` | `player_{UserId}` | `global` |
| Ordered Key | `BestMass1` | `{UserId}` | `global` |
| Ordered Key | `Cup1_1` | `{UserId}` | `global` |
| Ordered Key | `Cup1_2` | `{UserId}` | `global` |
| Ordered Key | `Cup1_3` | `{UserId}` | `global` |
| Ordered Key | `Cup1_4` | `{UserId}` | `global` |
| Ordered Key | `Cup1_5` | `{UserId}` | `global` |

`{UserId}` has to be written exactly like that. The window shows an example of what it would delete: compare it with a real key in the same manager, and if it does not accept a pattern without a prefix, tell whoever maintains the code. Roblox also sends a message for each request; check within 30 days that the data is gone.

## 5. Sounds

The game already sounds: until you upload the original sounds it uses similar ones that come with Roblox, and it has no music. The original ones are in `assets/sounds`. They were synthesized for this game by `scripts/make-sounds.py`, without recordings or samples of anybody.

1. In the Creator Dashboard, **Development Items > Audio > Upload Asset**, upload the 17 files. Or select all of them at once with **Import** in the *Asset Manager* of Studio. Use the same account or group that owns the game: then it does not need any permission.
2. They go through moderation. When they are approved, copy the number of each one (**Copy Asset ID**) and write it in `Original`, in `src/shared/Config/Sounds.luau`:

```lua
Eat = {
	Original = 1234567890,
```

3. Each sound can be changed on its own. The ones that stay at 0 keep the sound of Roblox.

The limits when this was written: less than 20 MB and 7 minutes per file, and 100 files each 30 days, or 2000 with a verified identity.

To change one of them, edit its function in `scripts/make-sounds.py`, which needs Python with NumPy and FFmpeg:

```bash
python3 scripts/make-sounds.py Eat Music
```

## 6. Icon and thumbnails

In **Configurations > Places**, the start place:

| File | Where | Shows |
|---|---|---|
| `assets/art/icon.png` (512 x 512) | **Icon** | The king and somebody in trouble |
| `assets/art/thumbnail-1.png` (1920 x 1080) | **Thumbnails** | The title |
| `assets/art/thumbnail-2.png` | **Thumbnails** | A whirlpool, crystals and a divided cell |
| `assets/art/thumbnail-3.png` | **Thumbnails** | Skins and hats |
| `assets/art/thumbnail-4.png` | **Thumbnails** | The four modes |

They have no text except the title, so they serve for every language. The `.svg` files are the same pictures, to edit them in Figma, Inkscape or Illustrator. When you have good screenshots of the real game, add one or two: up to ten are allowed.

New pictures also go through moderation before anybody sees them.

## 7. Description and languages

**English**

> Start as a tiny cell, eat the lights, grow and absorb everybody smaller than you. But somebody bigger is always around the corner.
>
> - Divide to jump on your prey, or throw mass to escape
> - Hide under the crystals while you are small: they shatter the big ones
> - Cross the whirlpools if you dare
> - Become the biggest and wear the crown. Everybody will come for you!
> - 4 modes: Classic, Teams, Last cell and Frenzy
> - Make a group with your friends and play in the same team
> - A cup every week, with prizes for the best ones and chests for everybody
> - More than 170 skins, hats, trails and effects, from chests, levels, missions and a new season each month. None of them gives any advantage
>
> COMPUTER: mouse to move, SPACE to divide, W to throw mass
> PHONE AND TABLET: drag a finger to move, buttons to divide and throw
> GAMEPAD: left stick to move, A to divide, X to throw mass

**Spanish**, in **Localization > Translate**, language *Spanish*, tab *Information*

> Empieza siendo una célula diminuta, come luces, crece y absorbe a todos los que sean más pequeños que tú. Pero siempre hay alguien más grande a la vuelta de la esquina.
>
> - Divídete para saltar sobre tu presa o lanza masa para escapar
> - Escóndete bajo los cristales mientras eres pequeño: a los grandes los rompen en pedazos
> - Cruza los remolinos si te atreves
> - Sé la célula más grande y lleva la corona. ¡Todos irán a por ti!
> - 4 modos: Clásico, Equipos, Última célula y Frenesí
> - Haz un grupo con tus amigos y jugad en el mismo equipo
> - Una copa cada semana, con premios para los mejores y cofres para todos
> - Más de 170 aspectos, gorros, estelas y efectos, en cofres, niveles, misiones y una temporada nueva cada mes. Ninguno da ventaja
>
> ORDENADOR: ratón para moverte, ESPACIO para dividirte, W para lanzar masa
> MÓVIL Y TABLET: arrastra un dedo para moverte, botones para dividirte y lanzar
> MANDO: palanca izquierda para moverte, A para dividirte, X para lanzar masa

**Portuguese**, in the same place

> Comece como uma célula minúscula, coma as luzes, cresça e absorva todos os que forem menores que você. Mas sempre há alguém maior por perto.
>
> - Divida-se para saltar sobre a sua presa ou lance massa para escapar
> - Esconda-se debaixo dos cristais enquanto é pequeno: eles despedaçam os grandes
> - Atravesse os redemoinhos, se tiver coragem
> - Seja a maior célula e use a coroa. Todos virão atrás de você!
> - 4 modos: Clássico, Times, Última célula e Frenesi
> - Monte um grupo com seus amigos e joguem no mesmo time
> - Uma copa por semana, com prêmios para os melhores e baús para todos
> - Mais de 170 skins, chapéus, rastros e efeitos, em baús, níveis, missões e uma temporada nova por mês. Nenhum dá vantagem
>
> COMPUTADOR: mouse para se mover, ESPAÇO para se dividir, W para lançar massa
> CELULAR E TABLET: arraste um dedo para se mover, botões para se dividir e lançar
> CONTROLE: alavanca esquerda para se mover, A para se dividir, X para lançar massa

The game itself is already in the three languages. In **Localization > Languages**, set the **Source Language** to *English*, which by default is the language of your account: there are players for whom Roblox translates every game by itself, and it has to know that what is not in their language is in English.

If you also want it in French, German, Japanese and others, Roblox [can translate it](https://create.roblox.com/docs/production/localization/automatic-translations): in **Localization > Settings**, *Capture text from experience UI while users play* and *Use Translated Content*, and then each language in **Languages**. It needs a few days to collect the texts and has a limit each month. It does not touch the names of the players nor what the game has already translated.

## 8. Purchases with Robux, if you want them

Nothing has to be bought to play, and the game is complete without this section. What it can sell are four things that say exactly what they contain: the premium pass of the month and three packs of cosmetics. While they do not have a product, nobody sees them.

1. In the Creator Dashboard, select the game and then **Monetization > Developer Products > Create developer product**. Each one needs a picture of up to 512 x 512, a name, a description and a price.
2. Copy its number: in the same list, the button with three dots of the product, **Copy Asset ID**.
3. Write it in the configuration, and publish:

| Product | Where its number goes | A price to start with |
|---|---|---|
| The premium pass | `Product`, in `src/shared/Config/Pass.luau` | 399 Robux |
| Neon pack, Fortune pack, Ninja pack | `Product` of each one, in `Packs`, in `src/shared/Config/Shop.luau` | 149 Robux |

The game asks Roblox for the price and shows that one, so it can be changed in the Dashboard at any time. In Studio, before having any product, the buttons say TRY IT and give the thing without paying.

A purchase is only finished when what was bought has been saved. If the server closes at that moment, Roblox tells it again the next time that the player comes.

**Do not sell sparks, chests nor turns of the gachapon.** Roblox has [rules for random items](https://create.roblox.com/docs/production/monetization/paid-random-items) that are paid with Robux, directly or through a currency, and in some countries they are not allowed at all. In this game what is random can only be obtained by playing, so those rules do not affect it. That is also why the packs never turn into sparks and why the premium track of the pass has no chests. The same goes for anything that makes sparks come faster in exchange for Robux.

## 9. Codes

They are in `src/server/Progress/Codes.luau`: `ARENA` and `GACHAPON` are examples that already work. To add one, with an end if you want it:

```lua
SUMMER = { Goods = { Goods.sparks(200), Goods.tickets(1) }, Until = 1819756800 },
```

`Until` is a date in seconds since 1970, which any converter of *Unix time* gives. Codes are typed in the shop, in any letter case, and each player can use each one once. New codes need an update of the game.

## 10. Try it with people

**File > Invite early testers** lets up to ten people play before the release. Look at these things, which no test in this repository can answer:

- How it runs on the oldest phone you can find, with ten cells or more on screen. In the menu of Roblox, *Settings > Performance Stats* shows the frames per second.
- How long somebody new takes to understand that they can divide, and whether they read the cards of the first lives.
- Whether two friends manage to be in the same group without being told how.
- A whole match with a gamepad, on a television if you can: everything has to be readable from the sofa.
- Whether being absorbed feels fair, and whether they press PLAY AGAIN.
- Which mode they go back to, and whether they find the chests without being told.

## 11. Release it

**File > Publish > Continue**. The game has no blood, no realistic violence, no gambling and no links to other places, which is what most of the questions are about; answer them yourself all the same, looking at the game that you are publishing. The ones that depend on what you have decided:

- *Can users buy digital goods?* Yes, as soon as one of the products of section 8 exists.
- *Does it sell random items?* Not with this configuration: chests and turns are only paid with what is earned by playing. If that changes one day, the answer changes too.

Who can play depends on the account and on the game:

- With an account older than two days and an age check, it can be released for players of 16 or older after a single question.
- To reach younger players, which are most of the audience of a game like this one, Roblox also asks for a verified account, two-step verification, the complete questionnaire of content and either a subscription of two months or a refundable fee of 1,000 Robux. Afterwards the game has to be played by 100 people of 16 or older who are active on Roblox, within 60 days, and pass a review. How it goes is in **Publish settings > Manage Audience**. The [conditions](https://create.roblox.com/docs/production/publishing/kids-and-select) have already changed several times.

Once it is public you can also allow private servers, in **Audience > Advanced Settings**. They are good for groups of friends and for whoever records videos; free, they bring more people than money. What is earned in them is saved as always, but it counts neither for the weekly cup nor for the records.

## 12. Look at the charts

In the Creator Dashboard, **Analytics**. Roblox already has the ones that matter most: how many players come back the next day and how long they stay. The game adds what Roblox cannot know:

| Page | What the game tells | If something is wrong |
|---|---|---|
| **Funnel** | How far new players get: *Arrived*, *Played*, *First life over*, *Played again*, *Third life over*, *Tenth life over* | Look for the step where most of them leave. After the first life, it is too easy to be absorbed (`Config/Bots`) or they do not know what to do (`Config/Guide`) |
| **Economy** | Where sparks come from and where they go, and how many each player keeps | If they keep more and more, there is nothing that they want: something new, or lower prices in `Config/Shop` |
| **Explore** | How long lives last (*LifeSeconds*) and how much they grow (*LifeMass*), in each mode, alone or in a group; how many get into a group (*GroupJoined*) and what the cup pays (*CupPlace*) | A mode where lives are very short, or where nobody goes: `Config/Modes` |

They need up to a day to appear after the first players, and what happens in Studio does not count. Change one thing at a time and wait some days: otherwise it is not possible to know what has worked.

## 13. Afterwards

The offers, the missions, the gifts and the season change by themselves, on the same date everywhere, and the weekly cup gives its prizes without anybody: there is nothing to do each day, each week nor each month. What makes players come back is that from time to time there is something new, and these things need no code:

- **A cosmetic**, in the file of its kind in `src/shared/Config`. With `CHEST` as its origin, it comes out of the chests and appears in the offers.
- **A season**, in `Config/Pass`, at the end of the list and with `Since`, a month that has not begun yet.
- **A code**, to announce an update.
- **A mode**, in `Config/Modes`, with other numbers. [ARCHITECTURE.md](ARCHITECTURE.md) says what each thing needs.

## 14. Updates

Change `Version` in `Config/Game` and run `./scripts/check.sh`. Open the published place in Studio, bring the new code to it with `rojo serve` and the Rojo plugin, and publish again. The servers that are already running keep the old version until they empty. To change all of them at once, in the Creator Dashboard, **Configurations > Server management**, select the place and press **Restart Servers**. Players who are in the arena at that moment do not lose what they have earned in that life: it is saved when the server closes.
