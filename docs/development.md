# Development

## Install

The addon folder is linked into the client: `_forever_/Interface/AddOns/Tackletron`. `/reload` picks up a change.

## Checks

See `AGENTS.md`. The offline specs (`tests/behavior_spec.lua`, run by `scripts/check`) load the addon's real files against a stand-in client. They cannot see the client's own rules: protected actions, anchoring rules for protected frames, how a frame looks. Work not yet seen in the client is reported as untested in game.

## Commands

Each also works as `/boltgrip tackletron <command>`.

- `/tackletron` opens the options.

Working builds only, also as buttons in the Working Build section at the end of Tackletron's options page:

- `/tackletron status` shows the key, pole, lure, next press, CVars and the cast counter in a window to copy from. A beta or release writes the same facts in its log's state line instead.
- `/tackletron probe` (temporary) lists what the client reports for each usable consumable in the bags. See [data.md](data.md).
- `/tackletron taint` (temporary) writes what changed the action bars' tables to the log.

## Working build

Code between `--@debug@` and `--@end-debug@` runs in a checkout, and in every beta and release, which the toolkit's release workflow builds as a tester build (toolkit `docs/standards.md`, "Tester build"): its log keeps only the lines the kit and the module list, and numbers characters instead of naming them. In a checkout, the block in `Troubleshooting.lua` starts the kit's log (`lib:StartLog`), which also turns on the game's Lua error display and taint log as temporary values and a chat line naming any action the game blocks. The log records from the start and nothing turns it off, including each line out, line in, loot, error and info message, combat start and end, and main-hand change, with zone, subzone area ID, skill rank and modifier, lure, pole and combat; `/boltgrip log` shows it, with every toolkit addon's log.

## Temporary code

- The cast counter (`ns.casts` in `Core.lua`): casts this session and casts whose bobber never became the soft target, to see whether Interact's raised reach covers every cast. Remove once measured.
- The probe command. Remove once lures and food are recognized without a list.
- The taint command. Remove with the question entries it answers.
- The log lines `Troubleshooting.lua` names as `-- question <event>:`. Remove each once its question is answered.
