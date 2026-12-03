# BLOOD//RUSH — Technical Architecture

Status: **Milestone 2 (graybox movement) implemented**; M1 verified in Studio. Sections marked *(planned)* describe systems that later milestones build; the contracts are fixed here so each milestone slots in without rework.

---

## 1. Runtime topology

| Decision | Value | Why |
|---|---|---|
| Players per server | **1** (set in Creator Hub → Experience settings → Places → Max players) | Campaign and Blood Pit are single-player. One player per server removes fairness arbitration, makes the server a cheap authority, and keeps per-player budgets predictable. All server state is still keyed by `Player`, so co-op stays possible later. |
| Authority | **Server-authoritative gameplay, client-owned movement** | Movement must respond in the same frame as input (Pillar A). Everything that decides an outcome — damage, health, deaths, score, waves, saves — is computed on the server. |
| Scripts | **One `Script` + one `LocalScript`** | `Bootstrap.server.luau` and `Bootstrap.client.luau` are the only entry points. Every other file is a `ModuleScript`, which gives deterministic start-up order and one place to read the boot sequence. |
| Streaming | `Workspace.StreamingEnabled = false` | Arenas are small and fully known; streaming would add "part not loaded yet" edge cases to hit detection and AI without a memory benefit. Revisit if a map exceeds the memory budget (§10). |

```
            CLIENT (LocalScript)                               SERVER (Script)
 ┌──────────────────────────────────────┐        ┌──────────────────────────────────────┐
 │ InputController  → action states      │        │ CombatService   validates fire/parry │
 │ MovementController (predicts, owns)   │ intent │ EnemyService    AI, health, attacks  │
 │ CameraController  FOV/tilt/recoil     │ ─────► │ ScoreService    Style Rank + score   │
 │ WeaponController  local VFX/SFX now   │        │ WaveService     Blood Pit waves      │
 │ HUDController     health/ammo/style   │ ◄───── │ LevelService    campaign flow        │
 │ AudioController   IntensityDirector,  │ results│ EnemyVoiceService line scheduling    │
 │                   voice playback      │        │ DataService     records, settings    │
 └──────────────────────────────────────┘        └──────────────────────────────────────┘
           ReplicatedStorage.Shared: Config, Types, Util, Remotes (both sides)
```

## 2. Repository layout

Files marked ✅ exist after Milestone 1. Everything else is created by the milestone in brackets.

```
BloodRush/
├─ default.project.json          ✅ Rojo: game place
├─ test.project.json             ✅ Rojo: test place (TestEZ)
├─ rokit.toml                    ✅ pinned toolchain (rojo, selene, stylua, wally)
├─ wally.toml                    ✅ dev-only dependency: TestEZ
├─ selene.toml / testez.yml      ✅ lint config (Roblox + TestEZ globals)
├─ stylua.toml / .luaurc         ✅ formatting, strict type mode
├─ scripts/check.sh              ✅ format + lint + build + offline tests gate
├─ tools/lune/run-tests.luau     ✅ offline TestEZ-compatible runner (Lune) for pure specs
├─ .github/workflows/ci.yml      ✅ runs the same gate on every push/PR
├─ docs/                         ✅ architecture, risks, roadmap, workflow, testing, decisions, assets
├─ assets/                       [M3+] exported .rbxm models, source art/audio manifests
├─ src/
│  ├─ shared/                    → ReplicatedStorage.Shared
│  │  ├─ Config/                 ✅ GameConfig, MovementConfig, CombatConfig, WeaponConfig,
│  │  │                             EnemyConfig, StyleConfig, AudioConfig, InputConfig, ConfigValidator
│  │  ├─ Types/Types.luau        ✅ shared type definitions
│  │  ├─ Remotes/Remotes.luau    ✅ network endpoint registry
│  │  ├─ Util/                   ✅ Log, Signal, Cleanup, RateLimiter, Loader, Freeze
│  │  └─ Movement/MovementCore   ✅ pure movement simulation step (M2)
│  ├─ server/                    → ServerScriptService.Server
│  │  ├─ Bootstrap.server.luau   ✅
│  │  ├─ Levels/MovementLab      ✅ code-generated graybox test level (M2)
│  │  └─ Services/               ✅ LevelService, PlayerService (M2); later:
│  │       CombatService [M3], EnemyService [M3],
│  │       ScoreService [M4], EnemyVoiceService [M5], LevelService [M6],
│  │       WaveService [M7], DataService [M7]
│  └─ client/                    → StarterPlayer.StarterPlayerScripts.Client
│     ├─ Bootstrap.client.luau   ✅
│     └─ Controllers/            ✅ InputController, MovementController, CameraController,
│          DebugOverlayController (M2); later: WeaponController [M3], HUDController [M3],
│          AudioController [M5] (contains IntensityDirector)
├─ src/character/Animate        ✅ empty override of Roblox's default Animate script
└─ tests/                        → ServerScriptService.Tests (test place only)
   ├─ TestRunner.server.luau     ✅
   └─ specs/*.spec.luau          ✅ unit tests
```

## 3. DataModel mapping (Rojo)

| Path in Studio | Source | Notes |
|---|---|---|
| `ReplicatedStorage.Shared` | `src/shared` | Readable by both sides. Never put secrets or server-only logic here. |
| `ReplicatedStorage.Remotes` | created at runtime by `Remotes.createAll()` | Not in source control. |
| `ServerScriptService.Server` | `src/server` | Invisible to clients. |
| `StarterPlayer.StarterPlayerScripts.Client` | `src/client` | Copied into each player's `PlayerScripts`. |
| `Workspace.Level` | built at runtime by `LevelService` | M2: the Movement Lab. |
| `StarterPlayer.StarterCharacter` | built at runtime by `PlayerService` | Hovering body from `MovementConfig.Character`. |
| `StarterCharacterScripts.Animate` | `src/character` | Empty: disables the default animation script. |
| `Players.CharacterAutoLoads` | project file | `false`: characters spawn only after `ClientReady`. |
| `Lighting` | project file | `LightingStyle = Realistic` (the old `Technology` property is deprecated), dark ambient, colour grade + bloom. |
| `SoundService.Master/{Music,SFX,Voice,UI}` | project file | Nested `SoundGroup`s. Every `Sound` gets assigned to one; player volume settings scale the groups. |

## 4. Module lifecycle

`Util/Loader.luau` requires every `ModuleScript` directly inside `Services/` (server) or `Controllers/` (client), sorts them by `Priority` (default 100) and name, then:

1. calls `Init(self)` on each, **synchronously**, in order. Init creates state and connects internal signals. It must not yield.
2. calls `Start(self)` on each successfully initialised module in its own thread. Start may yield and may call other modules.

Modules reference each other with plain `require` (Roblox caches module results), so dependencies are explicit and statically analysable. A module whose `Init` throws is reported and skipped; the rest of the game still boots. This is a development convenience — the server still aborts on **configuration** errors (`GameConfig.StrictConfigValidation`).

Boot sequence (server): validate config → report placeholder assets → create remotes → load + run services → answer `ClientReady` with a `ServerNotice` handshake.
Boot sequence (client): wait for `game.Loaded` → validate config (report only) → load + run controllers → fire `ClientReady`.

## 5. Authority model

| Concern | Owner | Server validation |
|---|---|---|
| Character movement & position | Client (Roblox gives the client network ownership of its character) | Periodic sanity check: displacement vs `MovementConfig.Validation` bounds; violators are snapped back to the last valid position. Bounds are generous so legitimate movement tech never trips them. |
| Camera, viewmodel, HUD, music, VFX | Client | — (presentation only) |
| Weapon fire | Server | Fire interval (with `FireIntervalTolerance`), ammo, equipped weapon, shot origin within `MaxShotOriginDeviation` of the server's head position, aim direction is a unit vector. |
| Hit detection & damage | Server | Server re-casts the shot (spread is derived from a server-known seed, never sent by the client) against hurtboxes rewound to the client's shot time (bounded lag compensation, §7.3). |
| Health, Blood Engine healing | Server | Heal amount computed from server positions and `CombatConfig.Blood`, capped by `MaxHealPerSecond`. |
| Parry | Server | Must have an attack targeting the player whose active frame falls inside `Parry.Window` + measured latency (capped at `MaxLatencyCompensation`). |
| Enemy AI, deaths | Server | — (server-only code) |
| Style Rank, score | Server | Client sends nothing score-related. |
| Waves, level progression | Server | Triggers are server-side `Touched`/region checks, not client claims. |
| Records & settings persistence | Server | Settings are clamped to valid ranges before saving; records are only written from server-computed results. |

**Rule:** remotes carry *intent* ("fire pressed, aiming here, at this time") never *results* ("dealt 30 damage", "score is 5000"). Every handler: type-check every argument → rate-limit (`RateLimiter`) → validate against server state → act.

## 6. Configuration

* One module per domain under `Shared/Config`, deep-frozen with `Freeze.deep` — any runtime write throws.
* `ConfigValidator.validateAll()` checks ranges and cross-references (weapon/enemy sound keys exist, parryable windups ≥ parry window, boss phases reference their own attacks, music states 0–4 exist, no key bound to two actions, anti-cheat bounds exceed legitimate speeds, …).
* Gameplay code never hard-codes tuning numbers. Changing balance is a data edit plus a passing validator.
* Audio asset ids are `""` until real assets exist; the server logs how many placeholders remain (`ConfigValidator.listMissingAssets`).

## 7. Systems

### 7.1 Movement ✅ (M2)
Split into two layers so the feel can be unit-tested without Roblox physics:

* **`Shared/Movement/MovementCore`** — `step(state, input, environment, dt)` mutates the state and returns `DisplacementVelocity` (the *average* velocity over the step, which makes arcs frame-rate independent) plus events (`Jump`, `AirJump`, `WallJump`, `Dash`, `SlideStart`, `SlideEnd`, `Land`, `LandHard`). Ground: velocity moves toward the input target at `Acceleration`; speed above `MaxSpeed` bleeds exponentially (`Friction`). Air: input only adds speed along the wish direction up to `MaxControlSpeed`; momentum above it is kept and bled by `Drag`. Jump with coyote time and buffer, double jump (refilled on landing only), slide (entry boost, low friction, steering without speed gain, downhill acceleration up to `MaxSlopeSpeed`, slide-jump keeps momentum), dash charges with exact end-of-dash timing, wall jump (tangential momentum kept, only on surfaces whose normal is horizontal enough), crouch under low ceilings. 31 unit tests, including 30/60/144/240 FPS equivalence.
* **Character body** — `PlayerService` builds `StarterCharacter`: a `HumanoidRootPart` cube, an `UpperCollider` (disabled while crouched/sliding) and an invisible `Head`, welded, frictionless, with `Humanoid.EvaluateStateMachine = false` so the Humanoid applies no locomotion. The body **hovers** `StepHeight` above the ground, so steps up to that height pass under the collider and never snag.
* **`MovementController`** (client) — each `RunService.PreSimulation`: adopt collision changes (compares the velocity it wrote last step with what physics produced), build input from `InputController` in camera-yaw space, probe the world (`Spherecast` down for ground, 8 `Raycast`s for walls while airborne, `GetPartBoundsInBox` for standing room), run `MovementCore.step`, write `AssemblyLinearVelocity` (grounded: vertical = hover correction toward the step height). A `VectorForce` cancels `Workspace.Gravity` (MovementCore owns gravity) and a rigid `AlignOrientation` keeps the body upright facing the camera yaw. The default PlayerModule controls are disabled through its API.
* **Server** — `PlayerService` spawns the character after `ClientReady` (`LoadCharacterAsync`), handles restart and falls (teleport to spawn + `CharacterReset`), and runs the displacement sanity check with a grace period after every server teleport.

### 7.2 Camera & input ✅ (M2)
* `InputController` maps `InputConfig.Actions`/`MoveKeys` to action states with `UserInputService` (keyboard, mouse buttons, gamepad buttons and both thumbsticks with deadzone and response curve). `ConsumePress` gives exactly one press per physical press; held states are cleared when the window loses focus. Look angles accumulate in a render-step at `RenderPriority.Input`. (`ContextActionService` is unnecessary because the default controls are disabled.)
* `CameraController` (`RenderPriority.Camera`, `CameraType = Scriptable`, `MouseBehavior = LockCenter`): speed-based FOV, slide roll, roll away from walls in the air, landing dip scaled by impact, smoothed eye height for crouch and step-ups. No head bob and no movement shake.
* `DebugOverlayController` (F3): telemetry, 3-second speed graph and course timers from Movement Lab gates.

### 7.3 Weapons & damage *(M3)*
1. Client presses Fire → `WeaponController` immediately plays muzzle flash, sound, tracer, camera recoil and self-knockback (movement recoil is client-side, so it feels instant).
2. Client sends `FireWeapon(weaponId, origin, direction, shotTime, shotIndex)`.
3. Server `CombatService` validates (§5), derives pellet spread from `(player seed, shotIndex)`, re-casts against hurtboxes rewound to `shotTime` (position history, max 200 ms), applies falloff/weakpoint/armor multipliers from config, and calls `EnemyService:ApplyDamage`.
4. Server replies with `HitConfirm` (hit markers, kill confirms, heal amounts). Rejected shots are simply not confirmed — the client never shows damage numbers it predicted itself.
* GRAVEMAKER projectiles are simulated **on the server** with per-step raycasts. The client spawns a visual-only copy from `ProjectileSpawned(id, origin, velocity, serverTime)` and advances it deterministically, so nothing is replicated per frame. Detonations come back as an event.

### 7.4 Blood Engine *(M3)*
On every damage instance the server measures the distance between the player's root and the enemy, picks `CloseHealFraction` / `MidHealFraction` / `FarHealFraction`, multiplies by the enemy's `BloodMultiplier`, clamps to max health and to the per-second heal cap. Close-range kills add `CloseKillBonusHeal`. Parries heal `HealOnParry`.

### 7.5 Parry *(M4)*
* Every enemy attack has a `Windup` (telegraph) then an `ActiveTime`. When an attack starts, the server broadcasts `EnemyTelegraph(enemyId, attackId, startServerTime)`; the client plays the telegraph sound/visual synced with `workspace:GetServerTimeNow()`.
* The client sends `Parry(clientTime)` when the action is pressed and plays an instant "parry swing" (not success). The server accepts if a parryable attack targeting the player becomes active within `Window` (+ latency compensation, capped) and the enemy/projectile is within reach and inside the view cone. Success: projectile is reflected with `RedirectDamageMultiplier`, interruptible enemies are staggered, player heals, style event `Parry` fires, client gets `ParryResult` and plays hitstop + flash.
* Whiffs trigger `WhiffCooldown` to stop parry spam.

### 7.6 Style Rank & score *(M4)*
`ScoreService` keeps a meter per player. Actions emit named events (`StyleConfig.Events`); repetition of the same event within `Repetition.Window` applies diminishing multipliers; damage taken subtracts; the meter decays at the current rank's rate; `RankDropGrace` prevents flicker. Score = points × rank multiplier. The client receives `StyleUpdate(meter, rank, recentEvents)` at most ~10 Hz plus immediate events for kills/rank changes.

### 7.7 Enemies & AI *(M3, M6)*
* Enemy models are tagged with `CollectionService` (`Enemy`, plus `Hurtbox`/`Weakpoint` tags on parts). Each has an `EnemyId` attribute.
* Physics: enemy assemblies are unanchored, **server-owned** (`SetNetworkOwner(nil)`) and driven by `LinearVelocity` + `AlignOrientation`, so Roblox's physics replication interpolates them smoothly on the client. No `Humanoid` on enemies (cost).
* AI is a reusable state machine: `Idle → Alert → Chase → Windup → Attack → Recover`, with `Staggered` and `Dead` reachable from any state. Archetype modules only supply decision functions (which attack, preferred range) and read all numbers from `EnemyConfig`. Pathing uses direct steering in open arenas and `PathfindingService` when line of sight is blocked.
* The Red Warden adds a phase controller (`EnemyConfig.RedWarden.Phases`) with vulnerability windows after each transition.

### 7.8 Adaptive music — IntensityDirector *(M5)*
Client-side (music is presentation). Inputs replicated from the server: number of enemies aware of the player, time since last combat event, boss phase; local input: style rank. Output: target state 0–4 (`AudioConfig.Music.States`). All stems share tempo/length, start together, loop, and are mixed by tweening each layer's volume over `CrossfadeTime`. Stems are resynchronised if their `TimePosition` drifts beyond `ResyncThreshold`. States step up immediately and step down only after `DownshiftDelay`. Boss encounters swap to the boss track set.

### 7.9 Enemy voices — EnemyVoiceService *(M5)*
Server-side scheduler (it knows AI events). It enforces per-speaker cooldowns, `MaxConcurrent` voices, `GlobalMinGap`, and priority (a higher-priority line can pre-empt a lower one; equal or lower is dropped). Chosen lines are sent as `VoiceLine(enemyId, profile, event, variantIndex)`; the client plays them as spatial `Sound`s parented to the enemy (roll-off from config) in the `Voice` group and shows the subtitle. Variant selection avoids repeating the last line.

### 7.10 Campaign & Blood Pit *(M6, M7)*
* `LevelService` drives Chapter 01 as a sequence of encounters (tutorial → arena → movement challenge → ranged encounter → mixed arena → boss → results). Doors/arena locks are server-controlled.
* `WaveService` builds waves from a budget that grows per wave, spending `EnemyConfig.*.SpawnCost` under composition rules (e.g. Juggernaut only from wave 5, max N Sentries). A hard cap on simultaneously alive enemies and projectiles keeps the server within budget; extra spawns queue.

### 7.11 Persistence *(M7)*
`DataService` uses `DataStoreService` with `UpdateAsync` (never `SetAsync` on shared keys), exponential backoff retries, a session lock field, saving on leave and in `game:BindToClose`. Schema is versioned:

```lua
{
	Version = 1,
	Settings = { MouseSensitivity, InvertY, Fov, Volumes = { Master, Music, SFX, Voice, UI }, Subtitles },
	Campaign = { Chapter01 = { Completed, BestTime, BestRank, BestScore } },
	BloodPit = { BestWave, BestScore, TotalKills },
}
```

## 8. Network contract

Endpoints marked ✅ exist. The rest is the planned contract; each is added to `Remotes.luau` by the milestone that implements it.

| Remote | Kind | Dir | Payload | Limit / validation |
|---|---|---|---|---|
| `ClientReady` ✅ | RemoteEvent | C→S | — | once per session |
| `ServerNotice` ✅ | RemoteEvent | S→C | build info table | — |
| `RequestRestart` ✅ | RemoteEvent | C→S | — | rate limit 2/s, burst 3 |
| `CharacterReset` ✅ | RemoteEvent | S→C | reason (`Spawn`, `Restart`, `Fell`, `Correction`) | — |
| `FireWeapon` ✅ | RemoteEvent | C→S | weaponId, origin, direction, shotTime, shotIndex | rate limit + equip time + fire interval + ammo + increasing shot index + origin deviation |
| `AltFire` ✅ | RemoteEvent | C→S | weaponId, origin, direction, shotTime, shotIndex | cooldown + ammo + charge time since last shot |
| `ReloadWeapon` / `EquipWeapon` ✅ | RemoteEvent | C→S | — / weaponId | rate limit + state machine |
| `Parry` ✅ | RemoteEvent | C→S | facing | rate limit + whiff cooldown + timing (ping-compensated, capped) + reach + cone |
| `HitConfirm` ✅ | RemoteEvent | S→C | { Hits, Weakpoints, Kills, Heal, Damage } | — |
| `ProjectileEvent` ✅ | RemoteEvent | S→C | "Spawn", origin, velocity, ownerUserId / "Detonate", position, radius | — |
| `EnemyTelegraph` | RemoteEvent | S→C | enemyId, attackId, startServerTime | — |
| `ParryResult` ✅ | RemoteEvent | S→C | success, heal | — |
| `PlayerState` ✅ | RemoteEvent | S→C | { Health, MaxHealth, Equipped, Ammo, Seed, Dead, Reloading } | on change |
| `StyleUpdate` | UnreliableRemoteEvent | S→C | meter, rank | ≤ 10 Hz (latest wins, loss is harmless) |
| `StyleEvent` | RemoteEvent | S→C | label, points | on event |
| `MusicContext` | UnreliableRemoteEvent | S→C | awareCount, combatAge, bossPhase | ≤ 4 Hz |
| `VoiceLine` | RemoteEvent | S→C | enemyId, profile, event, variant | — |
| `SaveSettings` | RemoteEvent | C→S | settings table | clamped, rate-limited |

## 9. Conventions

* Files: `PascalCase.luau`; one module per file; `--!strict` in all source files (specs may be non-strict because TestEZ globals are untyped).
* Formatting: StyLua (tabs, 120 columns). Lint: selene. Both enforced by `scripts/check.sh` and CI.
* Logging: `Log.new("Scope")`; no bare `print` in gameplay code.
* Every per-character / per-encounter resource goes into a `Cleanup`.
* Tags (`CollectionService`): `Enemy`, `Hurtbox`, `Weakpoint`, `LevelTrigger`, `ArenaDoor`, `Pickup`. Attributes: `EnemyId`, `Archetype`, `WeakpointMultiplier`.
* Timing: server time is `workspace:GetServerTimeNow()`; local frame timing uses `os.clock()`.

## 10. Performance budgets

| Budget | Target |
|---|---|
| Client frame rate | 60 FPS on a mid-range PC at graphics level 6 in the busiest Blood Pit wave |
| Server step | < 8 ms average per Heartbeat at the Blood Pit enemy cap |
| Alive enemies (Blood Pit) | ≤ 24 (configurable) |
| Live projectiles | ≤ 64 server-side |
| Network | < 30 KB/s server→client sustained (no per-frame replication of anything we can simulate deterministically) |
| Simultaneous sounds | voices ≤ 2, total SFX instances pooled |
| Particles | pooled emitters, `:Emit(n)` bursts, no per-shot instance creation where avoidable |
