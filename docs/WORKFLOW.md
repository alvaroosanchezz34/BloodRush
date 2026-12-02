# BLOOD//RUSH — Development Workflow (Rojo + Git)

## Principles
1. **Git is the source of truth for all code and configuration.** Never edit scripts inside Studio; Rojo sync would overwrite them and the change would be lost.
2. Studio is used for playtesting and for authoring content Rojo cannot represent well (meshes, animations, terrain). That content is exported to `assets/` as `.rbxm`, never left only in a place file.
3. Every commit passes `scripts/check.sh`.

## One-time setup (Windows or macOS with Roblox Studio)

1. Install [Rokit](https://github.com/rojo-rbx/rokit), then from the repository root:

```bash
rokit install
```

   This installs the exact versions in `rokit.toml` (Rojo 7.7.1, selene 0.29.0, StyLua 2.1.0, Wally 0.3.2, Lune 0.11.2).

2. Generate the selene Roblox standard library (writes `roblox.yml`, git-ignored):

```bash
selene generate-roblox-std
```

3. Install dev packages (TestEZ, used only by the test place):

```bash
wally install
```

4. In Roblox Studio install the **Rojo** plugin matching 7.7.x (Rojo → *Install Roblox Studio plugin* from the VS Code extension, or `rojo plugin install`).
5. In VS Code, accept the recommended extensions (`.vscode/extensions.json`): luau-lsp, StyLua, selene, Rojo.
6. In the Roblox experience settings (Creator Hub): **Max players per server = 1**, and enable *Studio Access to API Services* for DataStore testing (needed from M7).

## Daily loop

```bash
rojo serve
```

In Studio open the development place (first time: create an empty Baseplate place and save it as `BloodRush-dev.rbxl` outside the repo or let git ignore it), open the Rojo plugin, **Connect**. Edit code in VS Code; changes sync live. Press **Play** to test.

Alternatively build a fresh place from scratch:

```bash
rojo build default.project.json -o BloodRush.rbxlx
```

Before committing:

```bash
./scripts/check.sh
```

## Unit tests

```bash
rojo build test.project.json -o BloodRush-Tests.rbxlx
```

Open it in Studio and press **Run**. See `docs/TESTING.md`.

## Git

- `main` is always playable and passes CI. Direct pushes to `main` are avoided; work lands through pull requests.
- Branch names: `m<N>/<topic>` for milestone work (e.g. `m2/movement-core`), `fix/<topic>`, `docs/<topic>`.
- Commit messages: imperative, prefixed with the area — `movement: add coyote time`, `config: tune slide friction`, `docs: update risk R1`.
- One logical change per commit; configuration retuning is committed separately from logic so balance history is easy to read.
- Generated files (`*.rbxl(x)`, `roblox.yml`, `sourcemap.json`, `DevPackages/`, `wally.lock`) are git-ignored.
- Releases are tagged `vMAJOR.MINOR.PATCH`; `GameConfig.Version` is bumped in the same commit.

## Continuous integration
`.github/workflows/ci.yml` installs the pinned tools and runs `scripts/check.sh` (format, lint, builds and the offline Lune unit tests) on every push and pull request. Specs that need the live DataModel run in the Studio test place (see TESTING.md).

## Publishing
1. `rojo build default.project.json -o BloodRush.rbxlx`
2. Open in Studio → *File → Publish to Roblox* (or publish over the existing place).
3. Tag the commit and note the place version in the release notes.
