# BLOOD//RUSH — Asset Manifest

**Policy:** every asset is original or properly licensed for use in this experience. No assets, sounds, music, voice lines or likenesses from other games. Temporary placeholders are allowed during development and are tracked here until replaced.

**Status after M1:** no art or audio assets exist yet. The game runs without them: audio entries with `AssetId = ""` are skipped and counted in the server's startup log (`N audio asset(s) still use placeholders`).

## How to add an audio asset
1. Produce/export the sound (OGG or MP3), normalised, trimmed, mono for spatial sounds.
2. Upload through Creator Hub (or Studio's Asset Manager) under the account/group that owns the experience; wait for moderation.
3. Paste `rbxassetid://<id>` into the matching entry of `src/shared/Config/AudioConfig.luau`. `ConfigValidator` rejects malformed ids.
4. Tick the entry below.

---

## Audio — sound effects (`AudioConfig.Sfx`)

| Key | Description | Status |
|---|---|---|
| Rift6Fire | Sharp, metallic revolver crack with a short ringing tail | ☐ |
| Rift6AltFire | Charged release: rising whine into a heavy piercing boom | ☐ |
| Rift6Reload | Cylinder swing-out, six casings, snap shut | ☐ |
| Rift6Equip | Hammer cock + leather/metal draw | ☐ |
| Breach12Fire | Deep kinetic shotgun blast with pneumatic hiss | ☐ |
| Breach12AltFire | Two-shell shockwave: compressed air thump | ☐ |
| Breach12Reload | Single shell insert (played per round) | ☐ |
| Breach12Equip | Pump rack | ☐ |
| GravemakerFire | Hollow launch thunk with rocket ignition | ☐ |
| GravemakerDetonate | Remote trigger click + beep | ☐ |
| GravemakerReload | Breech open, shell slide, lock | ☐ |
| GravemakerEquip | Heavy mechanical shoulder | ☐ |
| WeaponEmpty | Dry click | ☐ |
| Explosion | Industrial explosion, short low-end, debris | ☐ |
| Footstep | Boots on steel grating (several variations recommended) | ☐ |
| Jump / AirJump | Exertion-less mechanical thrust; air jump brighter | ☐ |
| Land / LandHard | Light landing / heavy impact | ☐ |
| SlideLoop | Seamless loop of metal scrape + sparks | ☐ |
| Dash | Fast air burst | ☐ |
| WallJump | Boot kick on metal wall | ☐ |
| ParrySuccess | Bright metallic clang with reverse swell (must cut through everything) | ☐ |
| ParryWhiff | Soft air swipe | ☐ |
| HitMarker / WeakpointHit / Kill | UI ticks; weakpoint higher, kill heavier | ☐ |
| PlayerHurt | Muffled impact + distortion | ☐ |
| BloodHeal | Short wet pulse | ☐ |
| StyleRankUp | Rising distorted stab | ☐ |
| ScrapperWindup | Grinding servo + hiss (telegraph, distinct from all others) | ☐ |
| SentryCharge | Rising electronic charge tone (telegraph) | ☐ |
| JuggernautSwipeWarn | Hydraulic wind-up (telegraph, parryable) | ☐ |
| JuggernautSlamWarn | Deep horn + pressure build (telegraph, NOT parryable — must sound different) | ☐ |
| WardenWarn / WardenSlamWarn / WardenBeamCharge | Boss telegraphs: siren chirp / alarm klaxon / furnace roar build-up | ☐ |
| UIClick / UIHover | Menu sounds | ☐ |

**Readability rule:** parryable telegraphs share a recognisable "bright" family; unparryable ones share a "low horn" family.

## Audio — music (`AudioConfig.Music`)
Industrial, electronic, dark, aggressive. All five stems: same tempo, same key, identical length, loop-seamless.

| Stem | Role | Status |
|---|---|---|
| Foundation | Drone/pad, plays in every state | ☐ |
| Percussion | Machine percussion (from Detection) | ☐ |
| Bass | Distorted bass (from Combat) | ☐ |
| Lead | Aggressive synth lead (from High Style) | ☐ |
| Frenzy | Top layer: noise/choir/arps (Critical) | ☐ |
| RedWarden phase 1–3 | Full boss mixes, escalating | ☐ ☐ ☐ |

## Audio — voices (`AudioConfig.Voice`)
Scripts (subtitles) are already in `AudioConfig.luau`; recordings are needed for each line. Processing targets:
- **Scrapper:** aggressive, short, distorted, bit-crushed; metallic movement foley.
- **Sentry:** cold, flat synthetic; clean with ring-modulation.
- **Juggernaut:** deep, slow; pitched down with metallic resonance and breathing foley.
- **The Red Warden:** authoritative industrial AI; layered, PA-system reverb.

Total lines: Scrapper 10, Sentry 6, Juggernaut 6, Red Warden 9.

## Visual (M3–M8)
| Asset | Notes | Status |
|---|---|---|
| Pixel-art texture set (concrete, rusted steel, grating, hazard stripes, blood) | 32–64 px source, **upscaled 8× with nearest-neighbour before upload** (3D texture filtering is bilinear) | ☐ |
| Dither overlay | Tileable 4×4/8×8 Bayer pattern for subtle UI-space overlay (`ResampleMode = Pixelated`) | ☐ |
| Weapon viewmodels ×3 | Low-poly, angular, original silhouettes | ☐ |
| Enemy models ×3 + boss | Low-poly, readable silhouettes, glowing weakpoints | ☐ |
| Chapter 01 kit | Modular brutalist/industrial pieces (walls, ramps, catwalks, machinery) | ☐ |
| HUD | Dirty-white UI elements, style rank letters D–SSS, crosshair set | ☐ |
| Font | A Roblox built-in font with an industrial look (chosen in M3) | ☐ |
| VFX textures | Muzzle flash, sparks, blood spray, explosion flipbooks | ☐ |
