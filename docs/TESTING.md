# BLOOD//RUSH — Testing Strategy

Four layers. Each milestone report states which layers were actually run and where (dev container vs Roblox Studio). **Code inspection is never reported as a test.**

| Layer | Tool | Where | Runs |
|---|---|---|---|
| 1. Static | StyLua, selene, Rojo build | any machine, CI | every commit (`scripts/check.sh`) |
| 2. Unit | TestEZ | Roblox Studio, test place | every change to shared logic |
| 3. Integration playtest | Studio Play (with network simulation) | Roblox Studio | every milestone, every combat change |
| 4. Feel / balance playtest | Movement Lab, arenas, checklist | Roblox Studio, then live private server | every milestone |

---

## 1. Static checks

```bash
./scripts/check.sh
```

Runs `stylua --check`, `selene` (Roblox + TestEZ std), and builds both `default.project.json` and `test.project.json`. Luau **type checking** is done in the editor by luau-lsp (VS Code extension, strict mode via `.luaurc`); it is not yet part of CI.

## 2. Unit tests (TestEZ)

```bash
wally install
rojo build test.project.json -o BloodRush-Tests.rbxlx
```

Open `BloodRush-Tests.rbxlx` in Studio and press **Run** (F8, server only — no player needed). `TestRunner` prints a TestEZ report and ends with `all N test(s) passed` or errors out.

Rules:
- Pure logic lives in modules that take their inputs as parameters (`ConfigValidator.validate*`, `RateLimiter` with an injected clock, `MovementCore.step` with a fake environment) so it is testable without the 3D world.
- Spec files are `*.spec.luau` under `tests/specs`; helpers without the `.spec` suffix are not run.
- Some specs intentionally raise errors inside handlers (to prove isolation); those error lines in the output are expected.

Current suites (M1): `Signal`, `Cleanup`, `RateLimiter`, `Freeze` (+ shipping configs frozen), `Loader`, `ConfigValidator` (shipping config is valid + one broken-config case per rule family).

## 3. Integration playtests

- **Studio → Test → Play** (one client). Check the output for the boot sequence (see ROADMAP M1 criteria) and zero errors.
- **Latency:** Studio settings → Network → *Incoming Replication Lag* at 0.1 s for every combat feature (hit registration, parry, telegraph sync).
- **Frame rate:** Roblox settings → *Maximum Frame Rate* at 30, 60 and 240 for movement features.

## 4. Movement test plan (Milestone 2)

Movement must be satisfying *without* enemies, so it gets its own lab, telemetry and measurable targets.

### 4.1 Automated (TestEZ, `MovementCore`)
`MovementCore.step(state, input, environment, dt)` is a pure function. Tests feed scripted inputs and fake geometry:

| Test | Assertion |
|---|---|
| Ground acceleration | Reaches `Ground.MaxSpeed` from rest within `MaxSpeed / Acceleration` (+1 frame); never exceeds it from input alone. |
| Friction | With no input, speed decays to 0; above `MaxSpeed` (e.g. after a dash) decays toward `MaxSpeed` exponentially. |
| Air momentum | Entering the air at 40 studs/s with forward input keeps ≥ 40 studs/s after 0.5 s (minus drag); air input cannot raise speed past `Air.MaxControlSpeed` along the wish direction. |
| Jump apex | Apex height equals `v² / (2g)` within 2%. |
| Coyote time | Jump pressed `CoyoteTime − ε` after leaving ground → jumps; `CoyoteTime + ε` → uses the air jump instead. |
| Jump buffer | Jump pressed `BufferTime − ε` before landing → jumps on the landing frame. |
| Double jump | Exactly `AirJumps` air jumps; refilled on landing only (a wall jump does not refill it, which keeps vertical climbing bounded by `WallJump.MaxPerAirtime`). |
| Slide | Entry speed ≥ `Slide.EntrySpeed`; ends below `MinSustainSpeed`; slide-jump preserves horizontal speed. |
| Dash | Distance ≈ `Speed × Duration`; consumes one charge; charges regenerate per `RechargeTime`; vertical velocity zeroed while dashing. |
| Wall jump | Only with a wall normal satisfying `MinWallNormalDot`; capped at `MaxPerAirtime`; pushes away from the wall. |
| Frame-rate independence | Every test above repeated at dt = 1/30, 1/60, 1/144, 1/240; results within 3% of each other. |

### 4.2 Telemetry overlay
`DebugOverlayController` (toggle F3) shows: horizontal/vertical speed, movement state, grounded + ground normal angle, coyote timer, buffered jump, air jumps left, dash charges, wall contact, FPS, ping. It also plots horizontal speed over the last 3 s, which makes momentum loss visible immediately.

### 4.3 Movement Lab (graybox level, generated from code in M2)
| Station | Measures | Target (initial) |
|---|---|---|
| 100-stud sprint lane | run speed, acceleration | 100 studs in ≈ 4.6 s from rest |
| Gap series (8 / 14 / 20 / 28 studs) | jump, double jump, dash + double jump reach | each gap clears only with the intended tool |
| Wall-jump shaft (12 studs wide, 40 high) | wall-jump chaining | top reachable with ≤ 3 wall jumps + double jump |
| Slide tunnel (2.5 studs high) | slide height, sustain | passable only while sliding |
| Ramp set (15°, 30°, 45°, 55°) | slope handling | walkable ≤ 50°, slide accelerates downhill, 55° acts as a wall |
| Step set (0.5 / 1 / 1.5 studs) | snag check | no snagging on 0.5 and 1 |
| Flow loop | everything chained | lap time recorded per build as the "golden time" regression metric |

### 4.4 Feel checklist (scored 1–5 by each tester per build)
Responsiveness of first step · stopping precision · jump arc readability · air control · slide speed sensation · dash snap · wall-jump reliability · camera comfort (no nausea after 10 minutes) · chaining fluidity. Any score ≤ 2 blocks the milestone.

### 4.5 Server sanity check
- Legitimate: run the whole flow loop 5× — zero corrections logged.
- Illegitimate: a Studio command-bar teleport of 200 studs — corrected within `Validation.CheckInterval`.
