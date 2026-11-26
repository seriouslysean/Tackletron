# Development

## Install

The addon folder is linked into the client: `_forever_/Interface/AddOns/Tackletron`. `/reload` picks up a change.

## Checks

See `AGENTS.md`. The offline specs (`tests/behavior_spec.lua`, run by `scripts/check`) load the addon's real files against a stand-in client. They cannot see the client's own rules: protected actions, anchoring rules for protected frames, how a frame looks. Work not yet seen in the client is reported as untested in game.

## Commands

Each also works as `/boltgrip tackletron <command>`.

- `/tackletron` opens the options.
- `/tackletron status` shows the key, pole, lure, next press, CVars and the cast counter in a window to copy from.
- `/tackletron probe` (temporary) lists what the client reports for each usable consumable in the bags. See [data.md](data.md).

## Working build

Code between `--@debug@` and `--@end-debug@` runs in a checkout and is stripped from released builds by the packager. The one such block, at the top of `Troubleshooting.lua`, calls the toolkit's `lib:EnableWorkingBuild()`: the game's Lua error display (`scriptErrors`) and a chat line naming any action the game blocks, as every toolkit addon's working build does. It also starts the kit's log: the working build records from the start (`/boltgrip watch off` pauses it), including each line out, line in, loot, error and info message, combat start and end, and main-hand change, with zone, subzone area ID, skill rank and modifier, lure, pole and combat; `/boltgrip log` shows it, with every toolkit addon's log. The setting stays on in the client after the addon is removed; `/console scriptErrors 0` turns it off.

## Temporary code

- The cast counter (`ns.casts` in `Core.lua`): casts this session and casts whose bobber never became the soft target, to decide whether interact range needs raising. Remove once measured.
- The probe command. Remove once lures and food are recognized without a list.

## Prior art read

| Addon | What was taken from it |
|---|---|
| another addon (MIT) | lure table; `/equipslot` and `/use` macros; pole button kept ready for combat; skill line 356 |
| another addon (MIT) | spell 7620; override to `INTERACTTARGET` while the line is out |
| another addon (all rights reserved, read only) | `/cast` macro over the spell attribute; combat state driver clearing overrides; guarding the early press; re-equipping weapons on close |
| another addon | F as the default key while a pole is equipped |
| another addon (MIT) | `CLICK` binding in `Bindings.xml` with a `BINDING_NAME_` global |
