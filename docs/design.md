# Design

Rules and choices, each with its test or measurement.

- What the game does for any addon: the toolkit's [docs](https://github.com/seriouslysean/JigBoltgripToolkit/tree/main/docs).
- "Seen" means seen in game on a 1.60.1 build. "Source" means read in [Blizzard's UI source](https://github.com/Gethe/wow-ui-source/tree/forever) at d9c22e3, build 71139, or in game data.

## Departs from Blizzard

Each row says why, and the kind of evidence: source (a Blizzard file), seen in game (dated), or the owner's look, where no failure of Blizzard's form is claimed. A row marked unmeasured waits on its check under "Not seen or measured".

| Blizzard | Tackletron | Why | Approved | Returns when |
|---|---|---|---|---|
| Soft interact for mouse and keyboard follows the player's Enable Interact Key (`Controls.lua`); Blizzard's pad code holds the same CVar as a temporary value (`TargetLogic.lua`, `Blizzard_Gamepad/Core.lua`) | `SoftTargetInteract` raised with the mouse-and-keyboard flag as a temporary value while a pole is on | Seen in game, 2026-11-23: the setting is off by default and Forever binds no Interact key, so F reached nothing. Source: the saved setting is the player's, and `InteractUnit` is restricted (`PlayerInteractionManagerDocumentation.lua`) | 0050, 2026-11-23 | The game turns soft interact on for mouse and keyboard by default |
| Blizzard's code follows an interface switch through `InputUtil.RegisterInterfaceTransitionCallback` (`InputUtil.lua`) | Core.lua listens for `INPUT_DEVICE_INTERFACE_TRANSITION` itself | Source: a callback registered that way sits in the table's array part, which `next` walks before Blizzard's gamepad subscriber, so it would run before Blizzard removes the shared `SoftTargetInteract` and lose Tackletron's value. Seen on the Deck, 2026-12-03: after a switch to mouse and keyboard the value read 3, Tackletron's, and back on the controller 1, Blizzard's | 2026-12-03 | Blizzard's callbacks run in a fixed order after its own |
| A bottom frame is placed by the managed container (`ManagedFrameSystem.lua`) | The row sits at the cast bar's spot saved when it shows, from the bottom centre | Seen in game, 2026-11-23: anchored to the bar, the row vanished and jumped, as the hidden bar has no points. Source: the container is not the bar's place when the bar sits under the player frame or is moved in Edit Mode (`PlayerFrame.lua`) | 0060, 2026-11-23 | A frame can follow the bar through a hide without a saved spot |
| A mouse click on an action button acts on release; only keys follow Cast on Key Down (`SecureTemplates.lua`, `isSecureMousePress`) | The fishing button takes both phases, so with Cast on Key Down on a mouse click acts on press; the squares act on release | Source: an addon's button never receives `isSecureAction`, so its mouse click counts as a key press; `AnyUp` alone would make keys act on release against the player's setting (`SecureTemplates.lua`) | Both phases: 0048, 2026-11-23. Mouse press: 2026-12-01 | An addon's button can mark a mouse click secure |
| `NewActionTexture` marks a new action and clears on hover; hover draws the same atlas (`ActionButton.lua`) | Marks a needed lure and stays, so hovered and needed look alike | Owner's look: the spell alert glow was tried in game and rejected as too strong | 0054, 2026-11-23 | Blizzard has a steady mark for a suggested action |
| A current action is checked, and a channel fills its button (`ActionButton.lua`) | The fishing button stays unmarked while the line is out; the cast bar shows it | Owner's look: the checked border was tried in game and rejected | 0054, 2026-11-23 | The decision is reopened |
| A hold is timed from button events (`InputButtonUtility.lua`, `PVPHelper.lua`) | The B hold reads `IsKeyDown` each frame, as `ClassActionFlyout.lua` does; 0.5 s is Blizzard's | Source: taking the button's events would block Blizzard's own press. Unmeasured on the Deck for B | 2026-12-01 | A hold can be watched without taking the press |
| Interact reaches 10 and 0 on mouse and keyboard, 20 and 1 on a controller (`Blizzard_Gamepad/Core.lua`) | 20 and 1 on mouse and keyboard while the line is out, until the fight ends if one starts | Unmeasured: the need on mouse and keyboard was not measured; the Deck capture was in controller mode | 2026-12-01 | Blizzard's reach covers a cast |
| An action button shows its tooltip under the cursor (`ActionButton.lua`) | On a pad the squares show none | Source: Smart Navigation reaches UI panels only, so a held button and the D-pad use the squares with no cursor; the pictures say what to press | 2026-12-01 | A pad route to the tooltips is decided |
| The D-pad's and the face buttons each sit in a cross (`ActionBarStyles.lua`) | Lure left of the fishing button, food right; then the dismiss square beside the food, the same on both devices | Owner's look | 2026-12-01; dismiss square, 2026-12-02 | The layout is reopened |
| The pad bars draw button pictures only with Edit Mode's prompts on, off in the preset (`MainActionBarFrame.lua`) | The fishing, lure and food squares and the dismiss square always draw theirs | Source: with no cursor and no tooltip, the picture is the only cue | 2026-12-01 | The row follows that setting |
| A temporary CVar leaves the saved value as it was (`C_CVar.RemoveTempCVar`) | When the pole comes off, the player's remembered volume is written back if the saved one moved | Seen in game, 2026-12-04: Blizzard's Audio slider saves a lowered volume it is shown, snapped to 5% (`Blizzard_SettingsPanel.lua`, `Blizzard_SettingControls.lua`), so volumes fell 0.9, 0.2, 0.05, 0 | 2026-12-04 | The options panel stops saving a temporary value |
| A pad bar's button dims when its action is unusable (`ActionButton.lua`) | On a controller the icons also dim, under a greyed picture, while the press is the game's or does nothing | Owner's look | 2026-12-01 | The layout is reopened |

`[equipped:<weapon type>]` in the fight's state driver takes the game's own localized subtype name (`GetItemSubClassInfo`). It is Blizzard's form, not a departure: the macro conditional takes only a name, and the restricted environment has no equipment call.

## Casting and hooking

- Cast with a secure macro: `/cast` and the name of spell 7620. The game uses the highest rank known (seen).
- Match the channel by that name, since each rank has its own spell ID (source).
- Hook with `INTERACTTARGET` on the soft-targeted bobber. It hooks and loots (seen).
- Point the key at an inert button until the bobber is targeted. With nothing soft-targeted, `INTERACTTARGET` acts on the current target (source).
- With the pole on, let F only fish. Players nearby are soft interact targets, so F on Interact selected them (seen).
- Fish with F when Interact has no key. Forever binds none (seen).
- Leave the splash to the player. No event or API reports it (source, `Blizzard_APIDocumentationGenerated`).
- Cast without a water check. No API says whether water is in range.

## Macros

- Fish from Tackletron's key; leave a player's own bar keys, clicks and macros as they are. No other fishing addon takes them over, and a click on a Fishing slot casting again is normal fishing.
- Taking them over was built and tested, then dropped: 183afa5, reverted in 507c86c.
  - Built: while a pole was on, a key on a bar button whose action cast Fishing (a spell, or a macro resolving to it, read with `GetActionInfo`) became Tackletron's key: lure, cast, hook. A left click on that button ran the next step through Blizzard's secure wrap and a relay, and did nothing while the line was out.
  - Seen on the Mac, 2026-12-03: the keys cast and hooked, followed a bar page and a druid form, and went back to the macro in a fight and with the pole off; two Fishing keys both worked; no blocked action.
  - Dropped because a click can never hook (no secure action interacts), so keys and clicks on the same slot behave differently; the click needs a secure wrap on Blizzard's own bar buttons, unmeasured for taint; and it cost about 180 lines of code and 135 of specs for one player's macro, where Tackletron's key or button already does the whole loop in one press.
- A macro cannot hook: there is no Interact slash command (source, `SlashCommands.lua`), and no secure button action interacts (source, `SecureTemplates.lua`).
- A macro cannot `/click` Tackletron's button, which runs macro text (seen, Mac, 2026-12-03).
- On Forever the pole's subtype is `Fishing Pole`, so a macro's `[equipped:Fishing Poles]` never matches (seen, Mac, 2026-12-03).

## The bobber

- Hook only game object 35591. It was the soft target on every cast (Deck, 2026-11-27). A chest or herb in reach is never taken for it.
- On a controller, let go of Interact while anything is in reach. Hold it inert while the line is out and nothing is targeted.
- Hold the pad's Interact button inert only where it is free: a gamepad menu, a held bar trigger or a held shoulder leaves it to the game, line out or not.
- Beside an NPC, Interact hooks while the line is out and talks to the NPC once it is in (Deck, 2026-11-27).

## Interact's reach

- Mouse and keyboard: set `SoftTargetInteractRange` 20 and `SoftTargetInteractArc` 1 while the line is out. These are the controller's own values (source). The defaults are 10 and 0, straight ahead ([Ketho/BlizzardInterfaceResources, `forever`](https://github.com/Ketho/BlizzardInterfaceResources/tree/forever)).
- Controller: set nothing. Blizzard's targeting sets `SoftTargetInteract` (source). That covered a Deck with Enable Interact Key off (2026-11-27).

## Temporary CVars

- Remove them on `PLAYER_LOGOUT`. A reload keeps temporary values and fires that event too (source).
- Save the names still held at `PLAYER_LOGOUT`, and take them back after a reload (`PLAYER_ENTERING_WORLD`, `isReloadingUi`). In combat the removal of a secure CVar may be refused, and no API says whether a temporary value is set.
- Hold none on a controller. Blizzard's gamepad code sets its own soft-target values on the switch and removes them on leaving (`Blizzard_Gamepad/Core.lua`). The value is one, shared, so removing ours would remove the pad's.
- Set a value again on `CVAR_UPDATE` while it is still wanted. The temporary value is one, shared by every addon.
- A removal by other code was not seen to raise `CVAR_UPDATE`. So set soft interact again at the next `ApplyBindings`, and a volume at the next main-hand change or fight's end.
- `CVAR_UPDATE` counts (Deck and Mac, build 71139, 2026-11-27 and 28, two frames listening):
  - Pole on, three sets: 6 nearly every time.
  - Pole off, three removals: none in 18 of 18 clean cases, 15 Deck and 3 Mac.
  - Two more pole-offs in combat: one each, consistent with Blizzard's own `SoftTargetInteract` write. Two others overlap a pole-on within 2 s.

## Sound

- Lower music, ambience and dialog to a fifth. The splash is a sound effect, and no setting singles it out.
- Restore them during combat lockdown. The music came back at once, and `taint.log` held no blocked action (Mac, 2026-11-27, pole on, F mid-fight).
- Remember the player's own volume when lowering it, and put it back after removing the temporary value if the saved one moved. Blizzard's options panel answers the temporary value's `CVAR_UPDATE` by setting its Audio slider (`SettingsPanelMixin:OnCVarChanged`), and once that page has been opened in the session the slider snaps the value to 5% and saves it (`SettingsSliderControlMixin:OnSliderValueChanged`). Traced on the Mac, 2026-12-04, build 71139: Music 0.9 lowered to 0.18 was saved as 0.2, then 0.05, then 0. With the put-back (8cf7783), eight pole and options cycles mixing Defaults, Escape and Close, with the Audio page opened, each restore gave back the volumes last set, lowered once each, and nothing in `taint.log` (Mac, 2026-12-04).
- Give the player's own volumes back while Blizzard's options panel is open, and lower them again from what was set when it closes (`SettingsPanel` shown, `EventRegistry` "SettingsPanel.OnHide", `Blizzard_SettingsPanel.lua`), so its sliders show and change the player's own levels. Defaults raised a Lua error in Blizzard's voice settings (`Blizzard_SettingsDefinitions_Shared/Audio.lua`, `GetVADSensitivity`) with the pole on, and none with weapons on (Mac, 2026-12-04).

## Weapons

- Put weapons back from the `PLAYER_REGEN_DISABLED` handler, before lockdown. `C_Item.EquipItemByName("item:<id>", slot)` equipped there and did not later in combat (seen, 2026-11-25).
- In combat, swap through a secure button whose macro was set before the fight (seen).
- Arm the fight's swap key from the keys that would fish, with or without a pole yet: the state driver binds them only once a pole is on, so one put on mid-fight is covered. Out of combat nothing more is borrowed.
- Equip the pole and weapons through `/equipslot` and `/use` in a secure macro (seen).

## Taint

- Show no tutorial tip.
  - `HelpTip:Show` writes `info` on a pooled Blizzard frame from our code (source, `HelpTip.lua`).
  - The override bar walks every tip on each slot change (source, `OverrideActionBar.lua`). The read taints the walk, so the next button's `pressAndHoldAction` set is blocked in combat (source, `ActionButton.lua`).
  - This is the likely cause of "ADDON_ACTION_BLOCKED Tackletron, OverrideActionBarButton3:SetAttribute()" (2026-11-25).
  - Give first-use guidance as a once-only chat line instead. A controller never shows a tip.
- Never hook `GamepadSharedUtility.InputBindingManager`.
  - Hooks on `AddBindingSet`, `RemoveSet` and `ClearBindings` were followed by "Tackletron has been blocked" on `SetPreferredGamepadInteractTarget`.
  - It came from `MainActionBarFrame.lua`, `UpdateInteractIcons`: through `RemoveSet` when B closed the bags, and through `AddBindingSet` when a radial opened (Deck `taint.log`, 2026-11-27).
  - Wait for `Gamepad.PreferredGamepadInteractTargetChanged` instead. It fires after that protected call.
  - Since then, B closing the bags and a radial opening leave `taint.log` free of `SetPreferredGamepadInteractTarget` (Deck, 2026-12-03).
- Open options only through the toolkit's `OpenOptions`. Under the Gamepad UI, where selecting a page is blocked, it says where the page is (toolkit `docs/game.md`, D14).
- Keep `UpdateTooltip` on the lure square. With it, `GameTooltip_OnUpdate` runs ours and never `RefreshData`, so added lines stay (source, `GameTooltip.lua`).

## Addon menu

- A press opens the options page out of combat. Hover shows the title (source, `AddonCompartment.lua`).
- The game runs the three functions after `forceinsecure()`, so touch nothing of Blizzard's in them.

## Row

- Pin the row where the cast bar shows, read in an `OnShow` hook and saved. Anchored to the bar, it vanished and jumped with it (seen).
- Read the mouse and keyboard art back from the buttons. Which art the template has depends on files the client picks (source, `Blizzard_ActionBar.toc`, `ActionButtonOverrides.lua`).
- On a controller, draw the fishing button round (38) and the squares square (40), with the pad bars' art (source, `ActionBarStyles.lua`, `ActionBarButton.lua`). An empty square shows its direction.
- Always show the fishing button's pad picture, as Blizzard's class action button does (source, `ClassActionFlyout.lua`). It is bright while the press fishes, and greyed with the icon dimmed while it does not.
- Set the button state to normal when a held key is rebound, or it stays drawn pressed (Deck, 2026-12-01). Blizzard does the same (source, `GamepadActionBars/ActionBar.lua`, `CollapseActionButtons`).

## Controller buttons

- Act on the press whatever Cast on Key Down says, in the fight's swap too. Blizzard's pad buttons do (source, `ActionBarButton.lua`).
- Use a square on the release of its direction. A secure button with `useOnKeyDown` false acts on release, a pad press included (source, `SecureTemplates.lua`).
- Borrowed Interact hooks on Blizzard's own timing: on release for a tap, at 0.5 s for a hold (source, `MainActionBarFrame.lua`, `InputButtonUtility.lua`). The player's own key hooks on the press.
- Count the player's own key only on its device. A keyboard key leaves X to fish, and a pad button leaves F (toolkit decision 0106). A keyboard own key took X, which then said there was no target (Deck, 2026-12-02, build 04eccd1).
- Hold Y (Inspect, slot 6), then press left for the lure or right for the food. Inspect does nothing without a target (source, `SetupNonBindableInspect`).
- Blizzard also holds a button and picks with the D-pad (source, `GamepadPersistentInputLegend.lua`, `GamepadRadial.lua`).
- Take a direction only while it is up. `SetOverrideBinding` with no action clears one key, so the D-pad comes and goes under a held Y (source, `RestrictedFrames.lua`).
- Never rebind a held key of ours. Take a key held from the game's own press only once it is let go.
- An override click binding delivers the release as well as the press. 25 taps of Interact, acting on release, gave 25 casts, with the bobber in reach every time (Deck, 2026-12-01, commit 7eeeb7d).
- Ask `IsHUDBindingModifierDown` as well as `IsTargetingModifierDown`. The second is false while both shoulders are held (source, `HoldBindings.lua`).

## Fishing skill and messages

- Read Fishing from `C_SkillInfo.GetSkillLineInfoByID(356)`. Its `modifier` is the bonus the Skills frame prints: 55 to 63 on eating Bristle Whisker Catfish (seen).
- A lure shows in `modifier`: 27+0 before, 27+25 after a Shiny Bauble (2026-11-25, level 6). The basic pole adds nothing there.
- Count an escape by string ID, `GetGameMessageInfo(type)` as Blizzard does, against `ERR_FISH_ESCAPED`. The type is an index (418 in the 2026-11-25 log).
- Count "Skill not high enough" (`SPELL_FAILED_LOW_CASTLEVEL`) only within a second of a Fishing `UNIT_SPELLCAST_SENT`, with no other spell sent since. Type 57 is every failed cast's (same log).
- Ranks 1 to 4 are spells 7620, 7731, 7732 and 18248: the `SpellEffect` rows with `Effect` 118 and skill line 356 (wago.tools, build 1.60.1.71091).

## Lures

- Keep the list in `Gear.lua` by ID. No API maps an item or spell to its effects, and item class and subclass do not separate lures or food.
- Source, build 1.60.1.71139: `ItemSparse` `RequiredSkill` 356 and `RequiredSkillRank` (50 or 100; none for Shiny Bauble and "Secret" Bait). The use spell's enchant gives the bonus.
- A lure's use spell (8087, 8088, 8089, 8090, 8532, 9092, 1331725) needs a Fishing Pole: `SpellEquippedItems` class 2, subclass mask 1048576.
- Its effect 54 applies enchant 263 to 266, "Fishing Lure +25" to "+100", or 8773.
- "Secret" Bait (268880) shares use spell 8087 and enchant 263: +25 for 10 minutes.
- Camper's Lure (291005): 1331725 applies 8773 (`EffectPointsMin` 60) and buff 1331727 (`EffectAura` 30, skill 356): +60 for 5 minutes.
- Leave out Wide-Brimmed Fishing Hat (259846): enchant 263, but worn.
- Read the lure on the pole from `C_PaperDollInfo.GetTemporaryEnchantmentInfo(INVSLOT_MAINHAND)`. It gives `remainingTimeMs` and no total, so the sweep starts when first seen.

## Fishing food

- Keep the list in `Gear.lua` by ID, from build 1.60.1.71037, unchanged in 71139 (wago.tools, product `wowf`, `https://wago.tools/db2/<Table>/csv?build=1.60.1.71037`):
  1. Buffs: `SpellEffect` rows with `EffectAura` 30 and `EffectMiscValue_0` 356.
  2. Use spells: those whose `EffectTriggerSpell` is one of those buffs.
  3. Items: `ItemEffect.SpellID` and `ItemXItemEffect`; level from `ItemSparse.RequiredLevel`.
- Six items share one buff, Well Fed 1249521. The client printed the same six amounts.
- The buff's amount is `C_UnitAuras.GetPlayerAuraBySpellID(1249521).points`: {8} for the catfish (seen).
- `C_Item.GetFirstTriggeredSpellForItem(4593, 1)` returns 1249508, the use spell, not the buff (seen).
- Left out: item 286732 (use spell 1321320, buff 1321323, +30). It has no `ItemSparse` row in the build.

## Zone levels

- Keep facts, never a guessed level. The client has no table of them, and the server checks a subzone before its zone (toolkit decision 0061).
- Catch chance is skill - base + 5 percent, as the Classic-era emulators rebuilt it (vmangos `GameObject.cpp`, `GAMEOBJECT_TYPE_FISHINGNODE`).
- A catch bounds the minimum from above. An escape bounds the no-escape level from below.
- A refused cast puts the minimum above that skill. Forever refuses with `SPELL_FAILED_LOW_CASTLEVEL` and no number (Dustwallow Marsh, 1445, at 28+25). The emulators let it land and every fish escape.
- Escapes: Darkshore (1439) at 27, Wetlands (1437) at 28+25 (2026-11-25).
- Count a catch on `LOOT_READY` or `LOOT_OPENED` with `IsFishingLoot` true, once per loot window: auto loot can raise `LOOT_READY` alone (toolkit `docs/game.md`, "Names, loot and places").
- Keep a fact under the zone and the subzone, except in a subzone with a base of its own: its facts say nothing of the zone. A refusal on Jaguero Isle (base 205) would raise Stranglethorn's minimum above its own 130.
- Keep hooks under the zone when the area ID is nil. `GetExploredAreaIDsAtPosition` often gives none at the shore or on a dock.

## The estimate

- Pick one Classic tier: base -70, -20, 55, 130, 205 or 330. The expected base is built in, in `Data/FishingLevels.lua` (toolkit decision 0063).
- Casts land from base - 4. Every refusal of 2026-11-25 is below it and every landed cast at or above, Wetlands at 53 against base 55 among them.
- No escapes from base + 95.
- Use a subzone's own base for the five that differ, by area ID. Never match a subzone by its name.
- Keep only tiers that fit what was seen. A landed cast at or below a refused skill drops that refusal.
- With 10 or more hooks in buckets holding both catches and escapes, let the escape rate place the base at the nearest fitting tier.
- A one-sided bucket only bounds it. Ten catches at 300 in a base -70 zone would read as base 207.
- Without a base, every fitting tier must agree, or the level is unknown.
- Riverglades and Zephras Isle have no data anywhere, so learn them from play. Skip instances, which have no uiMap.

## Known gaps

Each gap: what is missing, who meets it, and what would make it matter.

- Each lure put on took one frame of 89 to 124 ms that `C_AddOnProfiler` charged to Tackletron, by mouse and by pad, with 0.7 ms of it timed (Deck, 2026-12-02, build 41c38d3). The rest is probably the game using the item through the square's macro. Every player who uses a lure meets it, about once every 10 minutes. It matters if a lure from a Blizzard action bar costs less.
- Lures and food come from a fixed list, so a new one the list lacks is never offered. Every player can meet it, and it matters when a build adds one. `/tackletron probe` reads what an unlisted item says.
- Riverglades and Zephras Isle start with no level. Players who fish there meet it, and it matters on a report of a wrong zone line.
- An unexplored spot in one of the five subzones with their own base (Jaguero Isle, Bay of Storms, Jademir Lake, Hetaera's Clutch, Scalebeard's Cave) uses its zone's base. Only explored spots give an area ID (`C_MapExplorationInfo.GetExploredAreaIDsAtPosition`). No call gives one for an unexplored spot, and Blizzard's data has rectangles for only two of the five: the world map's hover boxes (`WorldMapOverlay`, build 71139). Players fishing there before exploring meet it, and catches and escapes still correct the pick. It matters on a report of a wrong zone line there.
- A volume changed by another addon or a console command while it is lowered is replaced by the remembered one when the pole comes off. Only the player's own setup reaches it; it matters on a report of a volume lost that way.
- A crash with the sound lowered after Blizzard's slider saved a lowered value leaves it saved: the remembered volume lives until logout. Every player who opens Audio options and then crashes while fishing can meet it; it matters on such a report.
- On a controller the row stays shown and anchored to the pad bars' page markers through a fight, so the fishing button can swap weapons. Only the player's own session reaches it, and only once another addon has tainted the caller. It matters on a blocked action in `taint.log` that names `PageTracker` or Tackletron's row.

## Not seen or measured

Each line: what to do in game, and what it settles. Remove a line once it is seen.

### Mouse and keyboard

- Take off the bobber icon value (`/run C_CVar.RemoveTempCVar("SoftTargetIconGameObject")`) with the line out: is the bobber still marked? If so, the icon value goes.
- With Interact unbound and the pole on, play a while: does Blizzard's "no Interact key" tip ever show?
- Cast with the bobber more than 10 yards away: does it get soft-targeted with reach 20 and arc 1?
- Reload with the pole on and music at 0.4: does music read 0.08 after the reload, and come back when the pole comes off?
- Cast, then make the window or UI scale bigger and reload: does the row still sit over the cast bar?
- With two of the same one-handed weapon, put the pole on, then press the dismiss square: are both hands filled?
- Fight with the line out and reload mid-fight; after the fight, take the pole off: does `/dump GetCVar("SoftTargetInteractRange")` give back the value it had before the pole?

### Addon menu

- Press Tackletron's entry in the addon menu, with the mouse and under the Gamepad UI: does the options page open, with its icon shown and no blocked-action line?

### Controller

- With ConsolePort on, press its bound buttons with the pole on: does it fish, with no Tackletron binding in the way?

### Fishing

- Fish with a pole that gives a bonus: does `modifier` show it?
- Cast with your highest Fishing rank: does the line out still arm the key to hook (the channel's spell ID is one of `ns.FISHING_RANKS`)?
- Let a fish get away: does `GetGameMessageInfo` answer `ERR_FISH_ESCAPED`?
- Cast in water far above your skill: does the game ever say "Requires Fishing %d" (`SPELL_FAILED_FISHING_TOO_LOW`)?
- Cast at exactly base - 4: does it land?
- Catch a fish with auto loot on: does the catch record through `LOOT_READY` with `IsFishingLoot` true, once, whether or not `LOOT_OPENED` follows? Blizzard's own loot frame reads fishing loot on `LOOT_OPENED` (`LootFrame.lua`).

### Taint

- Change action bar slots in combat after a session with the row shown: does `taint.log` stay free of a blocked `OverrideActionBarButton`?
