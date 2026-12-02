# Development

## Setup

- Link the repository into the client as `_forever_/Interface/AddOns/Tackletron`; `/reload` picks up a change.
- Turn the hook on: `git config core.hooksPath .githooks`.

## Checks

- `scripts/check` runs every check; `AGENTS.md` lists them.
- The specs load the addon's real files against a stand-in client.
- They cannot see protected actions, anchoring of protected frames or how a frame looks. Call work not seen in the client untested in game.

## Steam Deck

- `scripts/deploy-deck` copies the working build to the Deck (toolkit `docs/rules.md`, "Working build").

## Commands

Each also works as `/boltgrip tackletron <command>`.

- `/tackletron`: options.
- `/tackletron help`: every command.

## Development commands

- `/tackletron help` lists them in a checkout, and the options page's Working Build section shows them as buttons. A beta or release has none.
- A beta or release writes what `/tackletron status` shows in its log's state line.
- `/boltgrip log` shows each addon's run.

## Working build

- Code between `--@debug@` and `--@end-debug@` runs in a checkout and in every beta and release, which are tester builds (toolkit `docs/rules.md`, "Tester build").
- A tester build's log keeps only the lines the kit and `Troubleshooting.lua` list, and numbers characters.
- In a checkout, `lib:StartLog` also turns on the game's Lua errors and taint log as temporary values, and a chat line naming any blocked action.
- The log starts by itself and nothing turns it off; `/boltgrip log` shows it, with every toolkit addon's.
- A checkout logs each line out and in, loot, error and info message, combat start and end, and main-hand change.
  - Each with zone, subzone area ID, skill rank and modifier, lure, pole and combat.

## Fishing levels

Regenerate `Data/FishingLevels.lua` with `tools/fishing_levels.py`; never edit it by hand.

1. Download the three inputs its docstring names; never commit them. Current ones: cmangos classic-db commit 13e9337, and wago.tools `AreaTable` and `UiMapAssignment`, product `wowf`, build 1.60.1.71037 (unchanged in 71139).
2. Run `tools/fishing_levels.py <classicdb.sql.gz> <AreaTable.csv> <UiMapAssignment.csv>`.
3. It refuses to drop or change an entry: check it, then add `--allow-changes`.
