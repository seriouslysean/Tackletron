# Development

## Setup

- Copy a build into the client with `scripts/deploy-mac` or `scripts/deploy-deck`, never a link. `/reload` picks up a change, a new file needs a restart.
- Turn on the pre-push hook once per clone with `git config core.hooksPath .githooks`, unless the machine's own pre-push hook already runs `scripts/check`.

## Checks

- `scripts/check` runs every check; `AGENTS.md` lists them.
- The specs load the real files against a stand-in client. They cannot see protected actions, protected-frame anchoring or how a frame looks: call such work untested in game.

## Steam Deck

- `scripts/deploy-deck` copies the working build to the Deck (toolkit `docs/rules.md`, "Working build").

## Commands

Each also works as `/boltgrip tackletron <command>`.

- `/tackletron`: options.
- `/tackletron help`: every command.

## Development commands

- `/tackletron help` lists them in a checkout. Type them in chat. A beta or release has none.
- A beta or release writes most of what `/tackletron status` shows into its log's state line.
- `/boltgrip log` shows each addon's run.

## Working build

- The version names the log level: a checkout or test copy is a working build (toolkit `docs/rules.md`, "Working build").
- Every build loads the same Lua. `Troubleshooting.lua` alone is a working build's, in the TOC's debug block.
- A beta keeps `line key`, `line in`, `refused`, `zone alert`, `swap`, `swap skipped`, `swap landed` and `sound`: a missed fish, a wrong fishing level, a weapon left off or a volume left low is found from them.
- In a working build, `lib:StartLog` also turns on the game's Lua errors and taint log as temporary values, and a chat line naming any blocked action.
- The log starts by itself and cannot be turned off. `/boltgrip log` shows it with every toolkit addon's.

## Fishing levels

Regenerate `Data/FishingLevels.lua` with `tools/fishing_levels.py`; never edit it by hand.

1. Download the three inputs its docstring names; never commit them. Current ones: cmangos classic-db commit 13e9337, and wago.tools `AreaTable` and `UiMapAssignment`, product `wowf`, build 1.60.1.71139 (byte-identical to 71037 and 71346).
2. Run `tools/fishing_levels.py <classicdb.sql.gz> <AreaTable.csv> <UiMapAssignment.csv>`.
3. It refuses to drop or change an entry: check it, then add `--allow-changes`.
4. It refuses, naming both area IDs, when two areas with different bases map to one uiMap.
