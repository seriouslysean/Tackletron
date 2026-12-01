# Tackletron

A WoW Forever addon: one key to fish. Press it to cast Fishing; press it again when the bobber splashes to hook. The same key equips the pole and applies a lure. A module of Jig Boltgrip's Toolkit (first module: Recipe Vacuum).

Client: WoW Forever 1.60.1 (build 71139, Interface 16001). Blizzard's UI source for this client: [Gethe/wow-ui-source, `forever` branch](https://github.com/Gethe/wow-ui-source/tree/forever), read at d9c22e3 (build 71139).

How every toolkit addon is written: the toolkit library's `docs/standards.md` (`seriouslysean/JigBoltgripToolkit`). This file adds only what is specific to Tackletron.

## Toolkit

A module of Jig Boltgrip's Toolkit. Every module follows the toolkit's shared [standards](https://github.com/seriouslysean/JigBoltgripToolkit/blob/main/docs/standards.md) and meets its [quality bar](https://github.com/seriouslysean/JigBoltgripToolkit/blob/main/docs/quality-bar.md) before a release; this file adds only what is specific to this module. `Libs/JigBoltgripToolkit` is the toolkit's own file: change it in the toolkit repository, never here.

- `scripts/check` runs everything CI runs. Turn on the pre-push hook once per clone with `git config core.hooksPath .githooks`, and never skip it. A clone symlinked into the game's `AddOns` folder also sets `git config core.fileMode false`; a new script gets its execute bit with `git update-index --chmod=+x`.
- Find Blizzard's form for a job first, from its source; a departure needs a measured reason, the owner's approval and an entry in the module's `docs/client-notes.md`, "Departs from Blizzard".
- Mouse and keyboard and gamepad are both first-class: nothing releases until both are checked in game.
- Comments say why or a measurement, never history; decisions go in the toolkit's [docs/decisions](https://github.com/seriouslysean/JigBoltgripToolkit/tree/main/docs/decisions).
- Review each committed batch and each release or Deck copy with the toolkit's `module-review` skill (`~/Developer/JigBoltgripToolkit/.claude/skills/module-review/SKILL.md`).

## Rules

- Extremely low friction. No journals, stats, HUDs or bars; sound only makes the splash easier to hear. The one frame is the key's own row above the cast bar (its button, the leave arrow, the lure and food squares, the controller's hold ring), shown while a pole is equipped (2026-11-23). Each addition answers one friction found in game.
- Blizzard's own pieces: Keybindings, the Interact Key action, Settings initializers, global strings, enums. Copy a Blizzard value only when no API exposes it, and mark the copy.
- Identify things by ID or game data (item, spell, aura and skill line IDs, enums, global strings compared whole), never by matching words inside localized text (2026-11-23). Data no API gives is seeded as an ID table from Blizzard's data tables for the build, with the query in `docs/data.md`.
- Every cast and every hook is a player key press (protected actions). Never automate either.
- Patterns follow Blizzard's own code, which needs no citation; a copied value names its file once, with no line number; nothing names another addon as a source (toolkit decision 0086). DRY, KISS. Comments say why, or a measurement with its build and device; what the client does goes in `docs/`, pointed to at most once a function; working notes and decision history stay out of the repository.
- Write docs and comments imperatively in one voice: no third person, no attributions or quotes of who decided (toolkit decision 0081).
- Globals: only `TackletronDB`, `TackletronCharDB`, the buttons `TackletronButton`, `TackletronGuardButton`, `TackletronChoiceButton`, `TackletronPutBackButton`, `TackletronLureSquare` and `TackletronFoodSquare` and their template children, the `BINDING_NAME_*` string, and the toolkit's header and slash commands (see `.luacheckrc`).

- Shared library (`Libs/JigBoltgripToolkit`): the toolkit's files, identical in every module. Change it in `seriouslysean/JigBoltgripToolkit` with a MINOR bump, then copy them here; never edit these copies.

- One key setting: Tackletron's binding. Bound, it is always active and equips the pole; unbound, F fishes while a pole is equipped. No checkboxes for keys, no key capture of our own (2026-11-23).

## Layout

| File | What it does |
|---|---|
| `Bindings.xml` | The key binding, under the toolkit's Keybindings header |
| `Core.lua` | Secure button; on a pad, the held choice key that puts the lure and food squares on the D-pad; while the line is out, the key hooks only when the bobber is soft-targeted (inert before), with temporary soft-interact CVars |
| `Voice.lua` | Every chat line; the library prints them (`lib:Say`) |
| `Locales/enUS.lua` | Every player-facing string, English, through AceLocale-3.0 (toolkit standards, "Translations"); code looks text up as `L["English text"]` |
| `Gear.lua` | The next step: equip a pole, apply a lure where a fish got away, or cast; lure table from the client's tables; Fishing food table from Blizzard's data tables |
| `Zones.lua` | Catches and escapes per zone at the player's effective skill, kept as facts for the button tooltip; the zone alert |
| `Data/FishingLevels.lua` | Generated by `tools/fishing_levels.py`: the community's fishing base per zone (uiMapID) and per subzone (area ID); never edited by hand |
| `tools/fishing_levels.py` | The generator; inputs are downloaded by hand (see its docstring) and not committed |
| `Art.lua` | The row's art and sizes: the action button's on mouse and keyboard, the gamepad bars' on a controller, one table for both |
| `UI.lua` | While a pole is equipped: the key's button above the cast bar (Fishing's icon, key text), squares for the best lure (highlighted when one is needed) and the best Fishing food in the bags, lure left and food right of it at fixed places, then the leave button, which puts weapons back, and on a controller a held B does (hold ring); on a controller, the choice key's and the D-pad's pictures |
| `Sound.lua` | Music, ambience and dialog lowered while a pole is equipped (temporary CVars) |
| `Settings.lua` | Saved options; options page: Blizzard's key binding row (the one key setting), lures, chat alerts, weapon swap, sound, commands |
| `Troubleshooting.lua` | The log: the state line and the lines a tester build keeps; the working-build status, probe and taint commands |
| `Libs/JigBoltgripToolkit` | The toolkit's core (shared page, `/boltgrip`, copy window, log views) and `Work.lua`, which loads into this addon's namespace as `ns.toolkit` (commands, help, voice, options rows, the log's lines and the sharing transport) |

## Docs

| File | What it holds |
|---|---|
| `docs/client-notes.md` | What the client does, as seen in game or read in Blizzard's source |
| [Toolkit decisions](https://github.com/seriouslysean/JigBoltgripToolkit/blob/main/docs/decisions/README.md) | Why the code is the way it is: one file per decision, Tackletron's are 0048 to 0064 |
| `docs/using.md` | What a player does with it: the key, the lure and food squares, setup, commands |
| `docs/data.md` | The lure and food tables, the queries behind them, and the open work to drop them |
| `docs/development.md` | Install, checks, commands, working build, temporary code |

## Checks

`scripts/check` before every commit; the pre-push hook and CI run the same. It runs the toolkit's shared steps (Lua 5.1 syntax, ShellCheck and shfmt, well-formed XML, `Bindings.xml` included, file modes, luacheck, conformance, the release build, and the busted specs on the source and the release build). The checks run on PUC Lua 5.1, the client's and CI's; the toolkit's `tools/setup-lua.sh` builds it with CI's busted and luacheck (kit decision 0082).

`tests/behavior_spec.lua` loads the real addon files against a stand-in client and checks what the player would see: key routing, the next step, the leave arrow, CVars, sound, the chat lines. Protected actions (casting, equipping, hooking) only run in the client.
