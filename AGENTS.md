# Tackletron

A WoW Forever addon: one key to fish. Press it to cast Fishing; press it again when the bobber splashes to hook. Later the same key will also equip the pole and apply a lure, one change at a time, with nothing else on top. A module of Jig Boltgrip's Toolkit (first module: Recipe Vacuum).

Client: WoW Forever 1.60.1 (build 71037, Interface 16001). Blizzard's UI source for this client: [Gethe/wow-ui-source, `forever` branch](https://github.com/Gethe/wow-ui-source/tree/forever).

How every toolkit addon is written: the toolkit library's `docs/standards.md` (`seriouslysean/JigBoltgripToolkit`). This file adds only what is specific to Tackletron.

## Rules

- Extremely low friction. No journals, stats, HUDs or bars; sound only makes the splash easier to hear. The one frame is the key's own button above the cast bar, shown while a pole is equipped (owner 2026-11-23). Each addition answers one friction the owner found in game.
- Blizzard's own pieces: Keybindings, the Interact Key action, Settings initializers, global strings, enums. Copy a Blizzard value only when no API exposes it, and mark the copy.
- Identify things by ID or game data (item, spell, aura and skill line IDs, enums, global strings compared whole), never by matching words inside localized text (owner 2026-11-23). Data no API gives is seeded as an ID table from Blizzard's data tables for the build, with the query in a comment.
- Every cast and every hook is a player key press (protected actions). Never automate either.
- Patterns established addons use, cited in a short comment. DRY, KISS. Comments say why; what the client does goes in `docs/`; working notes and decision history stay out of the repository.
- Globals: only `TackletronDB`, `TackletronCharDB`, the buttons `TackletronButton`, `TackletronGuardButton` and `TackletronPutBackButton`, the `BINDING_NAME_*` string, and the toolkit's header and slash commands (see `.luacheckrc`).

- Shared library (`Libs/JigBoltgripToolkit`): identical to Recipe Vacuum's copy. Change it only with a MINOR bump, in step with Recipe Vacuum, until `seriouslysean/JigBoltgripToolkit` holds it; then `.pkgmeta` externals pinned to a tag (owner 2026-11-23). Ask the owner or the Recipe Vacuum session for library changes instead of editing this copy alone.

- One key setting: Tackletron's binding. Bound, it is always active and equips the pole; unbound, F fishes while a pole is equipped. No checkboxes for keys, no key capture of our own (owner delegated the call, 2026-11-23).

## Layout

| File | What it does |
|---|---|
| `Bindings.xml` | The key binding, under the toolkit's Keybindings header |
| `Core.lua` | Secure button; while the line is out, the key hooks only when the bobber is soft-targeted (inert before), with a temporary soft-interact CVar |
| `Voice.lua` | Every chat line; the library prints them (`lib:Say`) |
| `Gear.lua` | The next step: equip a pole, apply a lure where a fish got away, or cast; lure table copied from another addon (MIT); Fishing food table from Blizzard's data tables |
| `Zones.lua` | Catches and escapes per zone at the player's effective skill, kept as facts for the button tooltip; later shared |
| `UI.lua` | While a pole is equipped: the key's button above the cast bar (Fishing's icon, key text), squares for the best lure (highlighted when one is needed) and the best Fishing food in the bags, leave arrow beside it puts weapons back |
| `Sound.lua` | Music, ambience and dialog lowered while a pole is equipped (temporary CVars) |
| `Settings.lua` | Saved options; options page: Blizzard's key binding row (the one key setting), Quieter while fishing, commands |
| `Troubleshooting.lua` | `/tackletron status` |
| `Libs/JigBoltgripToolkit` | Shared toolkit page, commands, help and copy window |

## Docs

| File | What it holds |
|---|---|
| `docs/client-notes.md` | What the client does, as seen in game or read in Blizzard's source |
| `docs/data.md` | The lure and food tables, the queries behind them, and the open work to drop them |
| `docs/development.md` | Install, commands, temporary code, prior art |

## Checks

Run before every commit:

```sh
for f in $(git ls-files '*.lua' | grep -v '^Libs/LibStub'); do luac -p "$f" || exit 1; done
luacheck .
xmllint --noout Bindings.xml
luajit tests/behavior.lua .
```

`luacheck` comes from LuaRocks (`~/.luarocks/bin`), `luajit` from Homebrew. `tests/behavior.lua` runs the real addon files against a stand-in client and checks what the player would see: key routing, the next step, the leave arrow, CVars, sound, the first-time key tip. Protected actions (casting, equipping, hooking) only run in the client.
