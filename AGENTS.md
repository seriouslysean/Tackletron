# Tackletron

Hate "fishing" for your gear instead of just enjoying yourself? Tackletron keeps your pole, your best lure and your food handy, so you can focus on relaxing. A WoW Forever addon.

- Client: WoW Forever 1.60.1 (Interface 16001).
- Blizzard's UI source: [Gethe/wow-ui-source, `forever`](https://github.com/Gethe/wow-ui-source/tree/forever), read at 733304d (build 71346).

## Toolkit

This is a module of Jig Boltgrip's Toolkit.

- Follow the toolkit's [rules](https://github.com/seriouslysean/JigBoltgripToolkit/blob/main/docs/rules.md).
- Meet its [quality bar](https://github.com/seriouslysean/JigBoltgripToolkit/blob/main/docs/rules.md#part-4-quality-bar) before a release.
- Add only this module's own rules below.
- Never change `Libs/JigBoltgripToolkit` here, and change it in the toolkit repository.

Check.

- Run only the specs that cover your change while you work.
- Leave `scripts/check`, which runs everything CI runs, to the push, whose hook runs it once.
- Never skip the hook.
- Run `scripts/check` by hand only where no hook runs it.
- Copy a build into the game with `scripts/deploy-deck` or `scripts/deploy-mac`, never a link.
- Give a new script its bit with `git update-index --chmod=+x`.

Build.

- Find Blizzard's form for a job first, from its source.
- Get a measured reason and the maintainer's approval before a departure, and record it in `docs/design.md`, "Departs from Blizzard".
- Check mouse and keyboard and gamepad in game before a release.
- Read saved data and the game's data before stating a game fact or asking for one.
- Put decisions in the toolkit's [docs/decisions](https://github.com/seriouslysean/JigBoltgripToolkit/tree/main/docs/decisions).

Write.

- Write short imperative lines with one idea each in plain, everyday words.
- State the fact and cut filler, history and inline reasons.
- Never join clauses with a colon or semicolon.
- Keep exact names and numbers.
- Write only what was asked.
- Say why or a measurement in a comment, never history.

Answer.

- Restate a missed point in one line and wait for a yes.
- Answer why, or what something means, with the effect seen in game and one example.
- Write the rule the first time a correction costs a round.

Test in game.

- Write steps for one module at a time.
- Give each step one named action.
- Use buttons and menu actions only.
- Never ask to press every one of something.
- Ask for no Reload UI or settings change unless it is the test.

Skills are in the toolkit repository, cloned beside the module, at `.claude/skills/<name>/SKILL.md`.

- Load `module-build` before building or changing a feature or a pattern.
- Load `module-review` after every committed batch, and before every release and Deck copy.
- Load `module-profile` to debug, profile or measure in game.
  - Read the module's records and logs first.
  - Ask only what no file, log or test can answer.
  - Ask one question per run.
- Load `client-audit` on every client update, and when Gethe's `forever` branch moves.

## Rules

- Keep friction extremely low: no journals, stats, HUDs or bars. Sound only makes the splash easier to hear.
- Show one frame, the key's row above the cast bar, or above the pad bars on a controller, while a pole is equipped (button, dismiss square, lure and food squares, controller's hold ring). With no pole on, show only Gamepad Quick Equip's pole, while Back is held, and the row while Edit Mode is open. A row dragged or sized there stays as the player left it.
- Add only what answers one friction found in game.
- Use Blizzard's own pieces: Keybindings, the Interact Key action, Settings initializers, global strings, enums. Copy a value only when no API exposes it, and mark the copy.
- Identify things by ID or game data (item, spell, aura and skill line IDs, enums, global strings compared whole), never by words inside localized text.
- Seed data no API gives as an ID table from Blizzard's data tables for the build, with the query in `docs/design.md`.
- Cast and hook only on a player key press (protected actions). Never automate either.
- Follow Blizzard's own code, which needs no citation. A copied value names its file once, no line number.
- Name no other addon as a source (toolkit decision 0086).
- Keep it DRY and KISS.
- Comment only why, or a measurement with its build and device. Put what the client does in `docs/`, pointed to at most once a function.
- Keep working notes and decision history out of the repository.
- Write docs and comments imperatively in one voice: no third person, no attributions or quotes of who decided (toolkit decision 0081).
- Globals: only those `.luacheckrc` lists, `TackletronButton`, `TackletronGuardButton`, `TackletronDismissButton`, `TackletronLureSquare`, `TackletronFoodSquare`, their template children, and the `BINDING_NAME_*` string.
- Change `Libs/JigBoltgripToolkit` in the toolkit with a MINOR bump, then copy it here; never edit these copies.
- One key setting, Tackletron's binding: bound, it is always active and equips the pole; unbound, the Interact key fishes while a pole is equipped (F when Interact has none; the Interact button on a controller). No checkboxes for keys, no key capture of Tackletron's own. One exception, Gamepad Quick Equip, off by default: idle with no pole on, Back held past Blizzard's visual delay takes up, and up equips the pole once the 0.5 s ring is full. Holding Back with the pole on puts the weapons back, so one button does both, and Y stays the game's with no pole on.

## Layout

- `Bindings.xml`: The key binding, under the toolkit's Keybindings header
- `Core.lua`: The secure button; the hook on the soft-targeted bobber and its temporary CVars
- `Voice.lua`: Every chat line; the library prints them (`lib:Say`)
- `Locales/enUS.lua`: Every player-facing string, English, through AceLocale-3.0; code reads `L["English text"]`
- `Gear.lua`: The next step: equip a pole, apply a lure or cast; the lure and Fishing food tables; weapons back
- `Clams.lua`: Open Clams: one clam opened after a catch
- `Zones.lua`: Catches and escapes per zone at the player's effective skill, the estimate, the zone alert
- `CastLog.lua`: The log's lines for each cast, in a beta and a working build
- `Data/FishingLevels.lua`: Generated by `tools/fishing_levels.py`: the fishing base per zone (uiMapID) and subzone (area ID); never edited by hand
- `tools/fishing_levels.py`: The generator; its inputs are downloaded by hand and not committed
- `Art.lua`: The row's art and sizes on each device, one table for both
- `Art/Icon.tga`: The TOC's `IconTexture`, for the AddOns list and the addon menu
- `EditMode.lua`: Drags and sizes a frame of Tackletron's own in Edit Mode, with its box, its settings window, and its saved spot and size
- `UI.lua`: The row: button, lure and food squares, dismiss square, hold ring, pad pictures, tooltips
- `Sound.lua`: Music, ambience and dialog lowered while a pole is equipped (temporary CVars)
- `Settings.lua`: Saved options and their migrations; the options page; what the log's state line says
- `Troubleshooting.lua`: A working build's alone: status and probe commands, its log handlers and questions, Test Icon, Test Dungeon
- `Libs/JigBoltgripToolkit`: The toolkit's core and `Work.lua`, which loads into this addon's namespace as `ns.toolkit`; its `tests` folder is the shared checks
- `Libs/AceLocale-3.0`, `Libs/LibStub`: The libraries the toolkit and the locale load on
- `tests/behavior_spec.lua`: Loads the real files against a stand-in client and checks what the player would see: keys, next step, row, CVars, sound, chat lines

## Docs

- `README.md`: The player page; its short line is also the TOC Notes and the CurseForge summary
- `docs/design.md`: Tackletron's rules and choices with their evidence, taint, open checks, departures from Blizzard
- `docs/data.md`: What is saved, and privacy
- `docs/voice.md`: The chat lines and when they are said
- `docs/dev.md`: Setup, checks, commands, working build, fishing levels
- [Toolkit decisions](https://github.com/seriouslysean/JigBoltgripToolkit/blob/main/docs/decisions/README.md): Why, one file per decision; Tackletron's start at 0048

## Checks

- The push runs `scripts/check` once, through the pre-push hook, and CI runs the same.
- Steps: Lua 5.1 syntax, ShellCheck and shfmt, well-formed XML, file modes, luacheck, conformance as a working build, a beta and a release, and the specs.
- Lua is PUC 5.1, the client's and CI's; the toolkit's `tools/setup-lua.sh` builds it with CI's busted and luacheck (toolkit decision 0082).
- Protected actions (casting, equipping, hooking) run only in the client.
