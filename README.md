# BLOOD//RUSH

A fast, movement-driven boomer shooter for Roblox. Retro industrial horror, style-ranked combat, a soundtrack that reacts to how well you fight, and enemies you learn to recognise by their voices.

**Status:** Milestone 1 — Foundation (project structure, tooling, configuration, documentation). Not yet playable beyond spawning on a graybox floor.

## Pillars
- **Movement and frenzy** — momentum, slide, dash, double jump, wall jump, coyote time; movement is fun before any enemy exists.
- **Dynamic music** — the IntensityDirector layers stems across five states, from exploration to boss fights.
- **Retro brutalist visuals** — black, charcoal, industrial red, dirty-white UI, low-poly machinery, pixel textures.
- **Enemy voices** — Scrapper, Sentry, Juggernaut and The Red Warden each have a distinct audio identity.

## Quick start

```bash
rokit install
```

```bash
selene generate-roblox-std
```

```bash
wally install
```

```bash
rojo serve
```

Then connect with the Rojo plugin in Roblox Studio and press Play. Full instructions: [docs/WORKFLOW.md](docs/WORKFLOW.md).

Before committing:

```bash
./scripts/check.sh
```

## Layout
| Path | Purpose |
|---|---|
| `src/shared` | Config, types, utilities, network registry (ReplicatedStorage.Shared) |
| `src/server` | Server bootstrap + services (ServerScriptService.Server) |
| `src/client` | Client bootstrap + controllers (StarterPlayerScripts.Client) |
| `tests` | TestEZ specs and runner (test place only) |
| `docs` | Design and technical documentation |

## Documentation
- [Architecture](docs/ARCHITECTURE.md)
- [Technical risks](docs/TECHNICAL_RISKS.md)
- [Roadmap & acceptance criteria](docs/ROADMAP.md)
- [Workflow (Rojo + Git)](docs/WORKFLOW.md)
- [Testing strategy & movement test plan](docs/TESTING.md)
- [Decision log](docs/DECISIONS.md)
- [Asset manifest](docs/ASSETS.md)

## Originality
All characters, weapons, enemies, levels, music and voice lines are original to BLOOD//RUSH. Only original or properly licensed assets are used.
