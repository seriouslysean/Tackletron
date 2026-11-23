# Tackletron

A WoW Forever addon: one key to fish. Press it to cast Fishing; press it again when the bobber splashes to hook. Later the same key will also equip the pole and apply a lure, one change at a time, with nothing else on top. A module of Jig Boltgrip's Toolkit (first module: Recipe Vacuum).

Client: WoW Forever 1.60.1 (build 71037, Interface 16001). Blizzard's UI source for this client: [Gethe/wow-ui-source, `forever` branch](https://github.com/Gethe/wow-ui-source/tree/forever).

## Rules

- Extremely low friction. No journals, stats, HUDs or bars; sound only makes the splash easier to hear. Each addition answers one friction the owner found in game.
- Blizzard's own pieces: Keybindings, the Interact Key action, Settings initializers, global strings, enums. Copy a Blizzard value only when no API exposes it, and mark the copy.
- Every cast and every hook is a player key press (protected actions). Never automate either.
- Patterns established addons use, cited in a short comment. DRY, KISS. Comments say why; decision history goes in `HANDOFF.md`.
- Globals: only `TackletronDB`, the buttons `TackletronButton` and `TackletronGuardButton`, the `BINDING_NAME_*` string, and the toolkit's header and slash commands (see `.luacheckrc`).

## Layout

| File | What it does |
|---|---|
| `Bindings.xml` | The key binding, under the toolkit's Keybindings header |
| `Core.lua` | Secure button; while the line is out, the key hooks only when the bobber is soft-targeted (inert before), with a temporary soft-interact CVar |
| `Gear.lua` | The next step: equip a pole, apply a lure where a fish got away, or cast; lure table copied from another addon (MIT) |
| `Sound.lua` | Music, ambience and dialog lowered while a pole is equipped (temporary CVars) |
| `Settings.lua` | Saved options; options page: Blizzard's key binding row, Quieter while fishing, commands |
| `Troubleshooting.lua` | `/tackletron status` |
| `Libs/JigBoltgripToolkit` | Shared toolkit page, commands, help and copy window |

## Checks

Run before every commit:

```sh
for f in $(git ls-files '*.lua' | grep -v '^Libs/LibStub'); do luac -p "$f" || exit 1; done
luacheck .
xmllint --noout Bindings.xml
```

`luacheck` comes from LuaRocks (`~/.luarocks/bin`). Behavior is checked in game; see `HANDOFF.md`.
