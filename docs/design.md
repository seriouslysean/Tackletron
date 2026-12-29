# Design

Rules and choices, each with its test or measurement.

- What the game does for any addon: the toolkit's [docs](https://github.com/seriouslysean/JigBoltgripToolkit/tree/main/docs).
- "Seen" means seen in game on a 1.60.1 build. "Source" means read in [Blizzard's UI source](https://github.com/Gethe/wow-ui-source/tree/forever) at 733304d, build 71346, or in game data. The files named here are unchanged at 2b3f09328, build 71619.

## Departs from Blizzard

Evidence: source, seen (dated), or a look approved in game (no failure of Blizzard's form claimed). "Unmeasured" waits on a check under "Not seen or measured".

| Blizzard | Tackletron | Why | Approved | Returns when |
|---|---|---|---|---|
| Soft interact follows Enable Interact Key on mouse and keyboard (`Controls.lua`); pad code holds it temporarily (`TargetLogic.lua`, `Blizzard_Gamepad/Core.lua`) | `SoftTargetInteract` raised temporarily while a pole is on | Seen, 2026-11-23: off by default, Forever binds no Interact key, F reached nothing. Source: `InteractUnit` is restricted (`PlayerInteractionManagerDocumentation.lua`) | 0050, 2026-11-23 | Soft interact defaults on for mouse and keyboard |
| Interface switch via `InputUtil.RegisterInterfaceTransitionCallback` (`InputUtil.lua`) | Core.lua listens for `INPUT_DEVICE_INTERFACE_TRANSITION` | Source: it sits in the array part `next` walks first, so runs before Blizzard removes the shared `SoftTargetInteract`. Seen, Deck, 2026-12-03: mouse and keyboard read 3 (Tackletron's), controller 1 | 2026-12-03 | Callbacks run in a fixed order after Blizzard's |
| Managed container places a bottom frame (`ManagedFrameSystem.lua`) | Row at the cast bar's saved spot, from the bottom centre | Seen, 2026-11-23: anchored to the bar, the row vanished and jumped (hidden bar has no points). Source: container misses a moved bar (`PlayerFrame.lua`) | 0060, 2026-11-23 | A frame follows the bar through a hide without a saved spot |
| Mouse click acts on release; only keys follow Cast on Key Down (`SecureTemplates.lua`) | Fishing button takes both phases: click acts on press with Cast on Key Down on; squares act on release | Source: an addon's button never gets `isSecureAction`, so a click counts as a key. `AnyUp` alone makes keys act on release against the setting | 0048, 2026-11-23; mouse press 2026-12-01 | An addon's button can mark a click secure |
| `NewActionTexture` marks a new action, clears on hover (`ActionButton.lua`) | Marks a needed lure and stays; hovered and needed look alike | Look approved: spell alert glow too strong | 0054, 2026-11-23 | Blizzard has a steady suggestion mark |
| A current action is checked; a channel fills its button (`ActionButton.lua`) | Fishing button unmarked while the line is out | Look approved: checked border rejected | 0054, 2026-11-23 | Decision reopened |
| Hold timed from button events (`InputButtonUtility.lua`, `PVPHelper.lua`) | B hold reads `IsKeyDown` each frame, as `ClassActionFlyout.lua` does; 0.5 s is Blizzard's | Source: taking button events blocks Blizzard's press. Unmeasured on the Deck for B | 2026-12-01 | A hold is watchable without taking the press |
| Interact reach 10 and 0 on mouse and keyboard, 20 and 1 on controller (`Blizzard_Gamepad/Core.lua`) | 20 and 1 on mouse and keyboard while the line is out, or until the fight ends if one starts | Unmeasured: the need on mouse and keyboard; Deck capture was controller mode | 2026-12-01 | Blizzard's reach covers a cast |
| Tooltip under the cursor (`ActionButton.lua`) | Pad squares show none | Source: Smart Navigation reaches UI panels only; a held button and the D-pad use squares with no cursor | 2026-12-01 | A pad route to tooltips is decided |
| D-pad and face buttons each sit in a cross (`ActionBarStyles.lua`) | Lure left of fishing, food right, dismiss beside food, both devices | Look approved | 2026-12-01; dismiss 2026-12-02 | Layout reopened |
| Pad bars draw button pictures only with Edit Mode prompts on, off in the preset (`MainActionBarFrame.lua`) | Fishing, lure, food and dismiss squares always draw theirs | Source: no cursor, no tooltip, so the picture is the only cue | 2026-12-01 | The row follows that setting |
| A temporary CVar leaves the saved value as it was (`C_CVar.RemoveTempCVar`) | Pole off writes the remembered volume back if the saved one moved | Seen, 2026-12-04: Audio slider saves a lowered volume snapped to 5% (`Blizzard_SettingsPanel.lua`, `Blizzard_SettingControls.lua`): 0.9, 0.2, 0.05, 0 | 2026-12-04 | Options panel stops saving a temporary value |
| An action button shows no text over it (`ActionButton.lua`) | "low" (`LOW`, lowercased) over the Fishing button while a cast is refused or some fish get away, in a quest's difficulty colors (`QuestDifficultyColors`) | Picked in game: a one-word readout of the zone line on the device, over a mark on the button | 2026-12-19 | Blizzard marks a risky action on its button |
| Edit Mode moves only its own registered frames, saves on Save and resets in the selected frame's dialog (`EditModeManager.lua`, `EditModeSystemTemplates.lua`) | The row has a box and a settings window of its own in Edit Mode, both in the game's look, and saves each change at once. Revert Changes goes back to how the row was as Edit Mode opened. Escape and the arrow keys do nothing to them | Source: registering puts addon code in the game's secure loops over its frames | 2026-12-29 | Edit Mode takes an addon's frame |
| Pad bar button dims when its action is unusable (`ActionButton.lua`) | Controller icons also dim, under a greyed picture, while the press is the game's or does nothing | Look approved | 2026-12-01 | Layout reopened |

`[equipped:<weapon type>]` in the fight's state driver takes the game's localized subtype name (`GetItemSubClassInfo`). Blizzard's form, not a departure: the conditional takes only a name, and the restricted environment has no equipment call.

## Casting and hooking

- Cast with a secure macro: `/cast` and the name of spell 7620; the game uses the highest rank known (seen).
- Match the channel by spell ID, never by name: each rank has its own, listed in `ns.FISHING_RANKS` (source).
- Hook with `INTERACTTARGET` on the soft-targeted bobber; it hooks and loots (seen).
- Point the key at an inert button until the bobber is targeted: with nothing soft-targeted, `INTERACTTARGET` acts on the current target (source).
- With a pole on, a mob that only passes under the reticle or the cursor leaves the Interact button fishing. A targeted mob takes it.
- With the pole on, let F only fish: F on Interact selected nearby players (seen).
- Fish with F when Interact has no key; Forever binds none (seen).
- Leave the splash to the player: no event or API reports it (source, `Blizzard_APIDocumentationGenerated`).
- Log each cast in a beta (`CastLog.lua`), so a friend's log can say why a fish was missed:
  - `line key`: a fishing key pressed with the line out, what it was bound to, and whether the bobber was picked.
  - `line in`: `result` is `catch`, `escape`, `not_hooked`, or `none` when the line came in with no answer within a second.
  - `by` is `key` when a key that hooks was pressed in the 2 seconds before, `click` when none was seen, and `-` with no result. A tap shorter than a frame and a key on the mouse wheel are never seen, so they read `click`.
  - Not seen in game: that `ERR_FISH_NOT_HOOKED` comes for a press at the wrong moment.
- Cast without a water check: no API says whether water is in range.

## Macros

- Fish from Tackletron's key; leave a player's own bar keys, clicks and macros alone.
- Do not take over bar keys and clicks (built in 183afa5, dropped in 507c86c):
  - A click can never hook (no secure action interacts), so keys and clicks on one slot would differ.
  - A click needs a secure wrap on Blizzard's bar buttons; taint unmeasured.
  - It cost about 180 lines of code and 135 of specs for one player's macro, while Tackletron's key or button already does the loop in one press, and a click casting again is normal fishing.
  - Seen, Mac, 2026-12-03: keys cast and hooked, followed a bar page and a druid form, and returned to the macro in a fight and with the pole off; no blocked action.
- A macro cannot hook: no Interact slash command (source, `SlashCommands.lua`), no secure button action interacts (source, `SecureTemplates.lua`).
- A macro cannot `/click` Tackletron's button, which runs macro text (seen, Mac, 2026-12-03).
- The pole's subtype is `Fishing Pole` on Forever, so `[equipped:Fishing Poles]` never matches (seen, Mac, 2026-12-03).

## The bobber

- Hook only game object 35591, the soft target on every cast (Deck, 2026-11-27). Where its ID can be read, a chest or herb in reach is never taken for it.
- Where the client hides its GUID (`SecretWhenUnitIdentityRestricted`), hook the game object targeted while the line is out: `UnitIsGameObject` is never hidden (source, `UnitDocumentation.lua`).
  - Leave one whose cursor is another kind's (`SetUnitCursorTexture`), such as a herb's, an ore's or a mailbox's. The bobber's was `Crosshair_Interact` on all 344 reads, and hidden objects gave theirs (Deck logs to 2026-12-27).
  - Take one whose cursor can't be read. A chest or a door has the bobber's cursor, so such a place can't tell them apart.
- Read the channel again after a loading screen, as Blizzard's cast bar does (source, `CastingBarFrame.lua`).
- On a controller, let go of Interact while anything is in reach and the line is in. With the line out, hold it inert until the bobber is targeted.
  - Known gap: Blizzard's Interact picks its object as the button is let go, or after half a second held (source, `MainActionBarFrame.lua`). Pressed on the bobber and turned to a herb before that, it gathers the herb. A binding can't change under a held button.
- Hold the pad's Interact inert only where it is free: a gamepad menu, a held bar trigger, a held shoulder, or a pet or stance bar in the top bar's place leaves it to the game. The pad's buttons act on the active bar (source, `PageUnit.lua`).
- Beside an NPC, Interact hooks while the line is out and talks to the NPC once it is in (Deck, 2026-11-27).

## Interact's reach

- Mouse and keyboard: set `SoftTargetInteractRange` 20 and `SoftTargetInteractArc` 1 while the line is out. These are the controller's values (source). The defaults are 10 and 0 ([Ketho/BlizzardInterfaceResources, `forever`](https://github.com/Ketho/BlizzardInterfaceResources/tree/forever)).
- Hold the arc at exactly 1, with both of the toolkit's bounds: a wider one, another addon's or the player's own, could give the key a person beside the player. It comes back when the line is in. Not seen in game.
- Hold `SoftTargetMatchLocked` at 0 while the line is out. At 1, the default, the pick follows the selected target ([Ketho/BlizzardInterfaceResources, `forever`](https://github.com/Ketho/BlizzardInterfaceResources/tree/forever): "Match appropriate soft target to locked target"). Seen, Mac, build 71619, 2026-12-23: with an NPC selected and standing beside the player, the pick was no game object for a whole cast, and the key stayed inert. Not seen in game: the bobber picked at 0, and the key hooking it, since `INTERACTTARGET` acts on `anyinteract`, the target or the pick (`Bindings_Camelot.xml`).
- Controller: set nothing. Blizzard's targeting sets `SoftTargetInteract` (source). Seen: it covered a Deck with Enable Interact Key off (2026-11-27).

## Temporary CVars

- Hold the soft-target values through the toolkit, which shares them with its other addons (toolkit decision 0127): it waits out a fight, keeps a claim through a reload, and holds none on a controller. Not seen in game.
- Keep the volumes in `Sound.lua`: the toolkit holds no value on a controller and waits out a fight, and the volumes do neither.
- Another addon's removal was not seen to raise `CVAR_UPDATE`: ask for soft interact again at the next `ApplyBindings`, a volume at the next main-hand change or fight's end.
- `CVAR_UPDATE` counts (Deck and Mac, build 71139, 2026-11-27 and 28, two frames listening):
  - Pole on, three sets: 6 nearly every time.
  - Pole off, three removals: none in 18 of 18 clean cases (15 Deck, 3 Mac).
  - Two pole-offs in combat: one each, consistent with Blizzard's own `SoftTargetInteract` write. Two others overlap a pole-on within 2 s.

## Sound

- Lower music, ambience and dialog to a fifth: the splash is a sound effect and no setting singles it out.
- Lower one volume a frame, from the frame after the pole goes on. All three at once took 4.9 to 5.8 ms of a 9.4 to 10.2 ms frame. Split, that frame took 5.2 ms and each volume 2.5 ms at most (Deck, build 71619, 2026-12-25).
- Restore them during combat lockdown. Seen: music returned at once, no blocked action in `taint.log` (Mac, 2026-11-27, pole on, F mid-fight).
- Remember the player's volume once, when first lowering it: another addon's value set over Tackletron's is never saved as theirs.
- Drop another addon's temporary volume before reading the player's own: no API says whether a value is temporary (a spec covers it, not seen in game).
- Remember the player's volume when lowering it; put it back after removing the temporary value if the saved one moved. The options panel sets its Audio slider on `CVAR_UPDATE` (`SettingsPanelMixin:OnCVarChanged`); once opened, the slider snaps to 5% and saves (`SettingsSliderControlMixin:OnSliderValueChanged`). Seen, Mac, build 71139, 2026-12-04: Music 0.9 lowered to 0.18 saved as 0.2, 0.05, 0. With the put-back (8cf7783), eight pole and options cycles (Defaults, Escape, Close) each restored the last-set volumes; nothing in `taint.log`. A crash keeps nothing: the game writes volumes to `WTF/Config.wtf` only at logout or reload, after the put-back. Seen, Mac, 2026-12-04: with the slider's save in memory, a force-quit left the file at 0.9, 0.7, 0.6.
- Give the player's volumes back while the options panel is open; lower them again from what was set on close (`SettingsPanel` shown, `EventRegistry` "SettingsPanel.OnHide", `Blizzard_SettingsPanel.lua`). Seen, Mac, 2026-12-04: Defaults raised a Lua error in `GetVADSensitivity` (`Blizzard_SettingsDefinitions_Shared/Audio.lua`) with the pole on, none with weapons on.

## Weapons

- Put weapons back from the `PLAYER_REGEN_DISABLED` handler, before lockdown: `C_Item.EquipItemByName("item:<id>", slot)` equips there, not later in combat (seen, 2026-11-25).
- In combat, swap through a secure button whose macro was set before the fight (seen).
- On a controller, swap with X in a fight; holding B swaps only out of combat. A hold is read each frame, which can't equip in combat, and binding B for the fight would make its tap swap too.
- Holding B with the line out stops the cast with `SpellStopCasting`, then swaps once the channel's stop event arrives; the hold runs out of combat only. Blizzard's own insecure code calls it: the pad's Back (`Blizzard_GamepadActionBars/MainActionBarFrame.lua`, `SetupNonBindableBack`), the Escape handler (`Blizzard_Game/Shared/Game.lua`) and `/stopcasting` (`Blizzard_ChatFrameBase/Shared/SlashCommands.lua`). The API documentation lists it with no restriction.
- Run the fishing button's macro on the left button only (`type1`, as `SecureButton_GetModifiedAttribute` reads it, `SecureTemplates.lua`): a key arrives as a left click, a right-click opens the options out of combat and does nothing in a fight.
- Arm the fight's swap key from the keys that would fish, pole or not: the state driver binds them once a pole is on, so a pole put on mid-fight is covered. Out of combat nothing more is borrowed.
- In a fight the button's picture follows what the key was armed with, not the option: the options open in a fight (seen, Deck, 2026-12-13), and nothing can rearm the key there.
- Equip the pole and weapons through `/equipslot` in a secure macro (seen).

## Taint

- Show no tutorial tip.
  - `HelpTip:Show` writes `info` on a pooled Blizzard frame from addon code (source, `HelpTip.lua`).
  - The override bar walks every tip on each slot change (source, `OverrideActionBar.lua`); the read taints the walk, so combat blocks the next button's `pressAndHoldAction` set (source, `ActionButton.lua`).
  - Likely cause of "ADDON_ACTION_BLOCKED Tackletron, OverrideActionBarButton3:SetAttribute()" (2026-11-25).
  - Give first-use guidance as a once-only chat line. A controller never shows a tip.
- Never hook `GamepadSharedUtility.InputBindingManager`. Hooks on `AddBindingSet`, `RemoveSet` and `ClearBindings` brought "Tackletron has been blocked" on `SetPreferredGamepadInteractTarget` from `MainActionBarFrame.lua`, `UpdateInteractIcons` (via `RemoveSet` when B closed the bags, via `AddBindingSet` when a radial opened; Deck `taint.log`, 2026-11-27).
  - Wait for `Gamepad.PreferredGamepadInteractTargetChanged`, which fires after that protected call. Seen: `taint.log` stays free of it (Deck, 2026-12-03).
  - Listen to `EditMode.Enter` and `EditMode.Exit` too. Edit Mode counts as an open menu, and that event does not fire for it (source, `MainActionBarFrame.lua`, `EditModeManager.lua`). It does fire for the action bar editor.
  - Ask the toolkit's `GamepadMenuOpen()` whether a menu is open. 1.60.2 removes this table (toolkit `docs/game.md`).
- Hear of the pad's active bar through its own `RegisterActiveActionBarUpdatedCallback`, never a hook on `SetActiveActionBar`: Blizzard's code goes on after it, to `UpdateInteractIcons` too (source, `MainActionBarFrame.lua`), as it did under the hooks above.
- Open options only through the toolkit's `OpenOptions`: under the Gamepad UI, where selecting a page is blocked, it says where the page is (toolkit `docs/game.md`, D14).
- Keep `UpdateTooltip` on the lure square: `GameTooltip_OnUpdate` then runs Tackletron's and never `RefreshData`, so added lines stay (source, `GameTooltip.lua`).

- Never register a frame with Edit Mode, and never call or write `EditModeManagerFrame`.
  - Make the box from `EditModeSystemSelectionTemplate`, whose code writes only to itself (source, `EditModeSystemTemplates.lua`). Replace its `OnMouseDown`, which calls the manager.
  - Parent the box to a frame of Tackletron's, since the template writes `Selection` on its parent (source, `EditModeSystemTemplates.xml`).
  - Keep the box at the bottom of the `HIGH` strata. The game's boxes are all `MEDIUM` and rise over each other as they are pressed, and the Edit Mode window and its dialogs are `DIALOG` (source, `EditModeSystemTemplates.xml`, `EditModeManager.xml`, `EditModeDialogs.xml`).
  - Build the settings window from `ResizeLayoutFrame`, `DialogBorderTranslucentTemplate` and `MinimalSliderWithSteppersTemplate`. Never use `EditModeBaseDialogTemplate` or `EditModeSettingSliderTemplate`, whose code calls the manager and the game's own settings (source, `EditModeDialogs.lua`, `EditModeTemplates.lua`).
  - Replace the `OnClick` of its `UIPanelCloseButton`, which hides through the game's panels (source, `SharedUIPanelTemplates.lua`).
  - End a drag at `PLAYER_REGEN_DISABLED`, before the lockdown blocks `StopMovingOrSizing`.

## Addon menu

- The toolkit's three functions serve the TOC's addon menu lines. A press opens the options page out of combat, or under the Gamepad UI says where the page is. Hover shows the title.

## Row

- Show a skill too low for the water as Blizzard shows an unusable action: the icon shaded 0.4, no reason line (source, `ActionBarActionButtonMixin:UpdateUsable`, `ActionButton.lua`). Blizzard's form wins over the kit's "color is never the only signal" where Blizzard's own buttons use colour alone.
- Pin the row where the cast bar shows: read it in an `OnShow` hook and save it. Anchored to the bar, it vanished and jumped (seen). On a controller, pin it above the pad bars' page markers. Once dragged in Edit Mode, pin it to its own spot on that device.
- Scale the whole row with its prompts, 50% to 200% in steps of 10% as an action bar's icons (source, `EditModeSettingDisplayInfo.lua`), and keep its center in place. In the default place, raise it only where it would reach the cast bar or the page markers. Offsets, centers and clamp insets are in the row's own scale.
- Read the mouse and keyboard art back from the buttons: the template's art depends on files the client picks (source, `Blizzard_ActionBar.toc`, `ActionButtonOverrides.lua`).
- On a controller, draw the fishing and dismiss buttons round (38) and the lure and food squares square (40) with the pad bars' art (source, `ActionBarStyles.lua`, `ActionBarButton.lua`). An empty square shows its direction.
- Always show the fishing button's pad picture, as Blizzard's class action button does (source, `ClassActionFlyout.lua`): bright while the press fishes, greyed with the icon dimmed while not.
- Set the button state to normal when a held key is rebound, or it stays drawn pressed (seen, Deck, 2026-12-01; Blizzard does the same, source, `GamepadActionBars/ActionBar.lua`, `CollapseActionButtons`).

## Controller buttons

- Act on the press whatever Cast on Key Down says, in the fight's swap too (source, `ActionBarButton.lua`).
- Use a square on the release of its direction: a secure button with `useOnKeyDown` false acts on release, a pad press included (source, `SecureTemplates.lua`).
- Hook a borrowed Interact on Blizzard's timing: release for a tap, 0.5 s for a hold (source, `MainActionBarFrame.lua`, `InputButtonUtility.lua`). Hook the player's own key on the press.
- Read the keys again when Keybindings changes Tackletron's own or Interact's: compare `GetBindingKey` and, for a key an override may hide, `GetBindingAction` (source, `Blizzard_Keybindings.lua`). An override write raises no `UPDATE_BINDINGS`: 623 key changes logged, no event (Deck, 2026-12-14 to 20).
- Count the player's own key only on its device: a keyboard key leaves X to fish, a pad button leaves F (toolkit decision 0106). Seen: a keyboard own key took X, which then said there was no target (Deck, 2026-12-02, build 04eccd1).
- Hold Y (Inspect, slot 6), then press left for the lure or right for the food. The toolkit holds Y for its addons and passes a tap on to the game, so Y works with someone selected too (`SetPadChoice`, toolkit decision 0152).
- Show Y with Blizzard's hold ring under each square. Holding Y fills the ring for 0.5 s, the dismiss hold's time, then the direction shows without it (source, `InputIconTexture.lua`, `BeginHold`, and `PromptedBinding.lua`).
- Blizzard also holds a button and picks with the D-pad (source, `GamepadPersistentInputLegend.lua`, `GamepadRadial.lua`).
- Offer a direction only while its square has something to use and the line is in. With nothing offered, Y is the game's.
- From Y's press until it is let go, a direction that is offered does nothing on the action bars, also while the ring fills: the toolkit holds it, so one pressed early or late runs no action (`SetPadChoice`). A direction with no offer stays the game's, so with a lure and no food, right still presses the bar.
- Draw a direction only while the toolkit gave it: another addon may have it, a hold keeps to the offers of its press, and it does one thing.
- Never rebind a held Tackletron key. Take a key held from the game's own press only once it is let go.
- An override click binding delivers the release as well as the press. Seen: 25 taps of Interact, acting on release, gave 25 casts with the bobber in reach (Deck, 2026-12-01, commit 7eeeb7d).
- Ask `IsHUDBindingModifierDown` as well as `IsTargetingModifierDown`, which is false while both shoulders are held (source, `HoldBindings.lua`).
- Gamepad Quick Equip: with no pole on, hold Back 0.5 s, then press up (slot 2, `Blizzard_GamepadActionBars/Bindings.xml`), which clicks the Fishing button and so equips the pole. Back acts on its press and does nothing with no target, cast or taxi (source, `MainActionBarFrame.lua`, `SetupNonBindableBack`), so the hold is read, never taken.
- Hold Back, not Y: the same button puts the weapons back, and Y stays the game's with no pole on.
  - Known cost: Back's press clears a target, and that press offers nothing. The player has to stand still.
- Offer it only while idle: still, no target, cast or targeting cursor, not mounted, swimming or on a taxi, no gamepad menu, shoulder modifier or other bar in the top bar's place. A held shoulder turns up into a target-group key (`GamepadPersistentInputLegend.lua`). No zone check: no API says where water is, and a zone missing from the data would block the pole.
- Count the hold from when the player stands still with Back down, so Back pressed while coasting to a stop still offers the pole (seen, Deck, 2026-12-25). A press that clears a target, stops a cast or closes a menu offers nothing, however long it is held.
- One press of Back does one thing: the press that put the pole on never takes it off, nor the other way round.
- Watch Back only while the option is on, out of combat, with no pole on and one in the bags. Show nothing until `GamepadTargetingModifierVisualDelay` passes, Blizzard's wait before a held modifier's legend shows (`HoldBindings.lua`). Then show the pole with Back's hold ring (`InputIconTexture.lua`, `BeginHold`) for 0.5 s, the dismiss hold's time, then with up. No API says the player faces water.
- Take up as soon as the ring shows, to the inert guard button, so the bar's up never runs during the hold. Keep up as it is until it is let go: its release would run another target.
- Read up's key while no override of Tackletron's is on it, as one hides it from `GetBindingKey`.
- See the player's own key on Y or a direction through `GetBindingAction`: the toolkit's override hides it from `GetBindingKey`, and an override write raises no event.

## Fishing skill and messages

- Read Fishing from `C_SkillInfo.GetSkillLineInfoByID(356)`. Its `modifier` is the bonus the Skills frame prints: 55 to 63 on eating Bristle Whisker Catfish (seen).
- A lure shows in `modifier`: 27+0 before, 27+25 after a Shiny Bauble (2026-11-25, level 6). The basic pole adds nothing there.
- Count an escape by string ID: `GetGameMessageInfo(type)`, as Blizzard does, against `ERR_FISH_ESCAPED`. The type is an index (418 in the 2026-11-25 log).
- Count "Skill not high enough" (`SPELL_FAILED_LOW_CASTLEVEL`) only within a second of a Fishing `UNIT_SPELLCAST_SENT`, with no other spell sent since. Type 57 is every failed cast's (same log).
- Ranks 1 to 4 are spells 7620, 7731, 7732 and 18248: the `SpellEffect` rows with `Effect` 118 and skill line 356 (wago.tools, build 1.60.1.71091).

## Lures

- Keep the list in `Gear.lua` by ID: no API maps an item or spell to its effects, and item class and subclass do not separate lures or food.
- Source, builds 1.60.1.71139, 71346 and 71619: `ItemSparse` `RequiredSkill` 356 and `RequiredSkillRank` (50 or 100; none for Shiny Bauble and "Secret" Bait). The use spell's enchant gives the bonus.
- Use spells (8087, 8088, 8089, 8090, 8532, 9092, 1331725) need a Fishing Pole: `SpellEquippedItems` class 2, subclass mask 1048576. Effect 54 applies enchant 263 to 266 ("Fishing Lure +25" to "+100") or 8773.
- "Secret" Bait (268880) shares use spell 8087 and enchant 263: +25 for 10 minutes.
- Camper's Lure (291005): 1331725 applies 8773 (`EffectPointsMin` 60) and buff 1331727 (`EffectAura` 30, skill 356): +60 for 5 minutes.
- Leave out Wide-Brimmed Fishing Hat (259846): enchant 263, but worn.
- Show a lure's or Well Fed's time left on its square as the action bar's cooldown, in its own child Cooldown over the item count as a bag's is (`ActionButtonTemplate.xml`, `ContainerFrame.xml`). Time Left Style's Buff Durations shows it as the buff frame shows a weapon enchant instead, as text above the square (`BuffFrame.lua`).
- Read the pole's lure from `C_PaperDollInfo.GetTemporaryEnchantmentInfo(INVSLOT_MAINHAND)`, only while a pole is in that hand (a weapon's poison or stone is no lure): it gives `remainingTimeMs` and no total, so the sweep starts when first seen.
- On Auto, put a lure on after a fish gets away, or where the cast is refused and the best lure is known to make it land. A refused cast lets no fish get away, so an escape never comes there.
  - Put none on where no fish can get away at the skill, though one did in other water on the same map or before the skill rose.
  - Put none on where a refused cast may still be refused with it. The lure square still does.
  - Known gap: in water with no known level, an escape followed by a refusal at a lower skill and then food can leave open whether casts land, and the escape still puts a lure on.
- A dungeon has no map, so an escape in one counts for all of them until the next lure.

## Poles

- Find a pole by item class 2, subclass 20 (`Enum.ItemWeaponSubclass.Fishingpole`), and take the one with the most Fishing the character can use. Item level does not follow the bonus: Arcanite is level 20 with +35, Nat Pagle's 50 with +25, Big Iron 30 with +20.
- Keep each pole's bonus and needs in `Gear.lua` by ID: no API says what an item needs, and the client refuses to equip a pole short of its level or Fishing.
- Source, builds 1.60.1.71542 and 71619 (wago.tools, product `wowf`): `Item` rows with `ClassID` 2 and `SubclassID` 20, then `ItemSparse` `RequiredLevel`, `RequiredSkill` 356 and `RequiredSkillRank`. Six of the nine have an `ItemSparse` row. Fishing Pole 6256 needs nothing.
- The bonus is stat 117 in `ItemSparse` (`StatModifier_bonusStat_0`), its `StatPercentEditor_0` times the `RandPropPoints` budget for the item level: +3 Blump, +5 Strong, +20 Big Iron, +25 Nat Pagle's, +35 Arcanite.
- Check a lure, a food and a pole against the same needs: level and Fishing rank, without its bonus.

## Fishing food

- Keep the list in `Gear.lua` by ID, from build 1.60.1.71037, unchanged in 71139, 71346 and 71619 (wago.tools, product `wowf`, `https://wago.tools/db2/<Table>/csv?build=1.60.1.71037`):
  1. Buffs: `SpellEffect` rows with `EffectAura` 30 and `EffectMiscValue_0` 356.
  2. Use spells: those whose `EffectTriggerSpell` is one of those buffs.
  3. Items: `ItemEffect.SpellID` and `ItemXItemEffect`; level from `ItemSparse.RequiredLevel`.
- Six items share one buff, Well Fed 1249521. The client printed the same six amounts.
- The buff's amount is `C_UnitAuras.GetPlayerAuraBySpellID(1249521).points`: {8} for the catfish (seen).
- `C_Item.GetFirstTriggeredSpellForItem(4593, 1)` returns 1249508, the use spell, not the buff (seen).
- Left out: item 286732 (use spell 1321320, buff 1321323, +30). It has no `ItemSparse` row in the build.

## Clams

- Open one clam after a catch, once its loot window closes, with no key press. Off by default.
- Open clams alone: 5523, 5524 and 7973 take a slot each and never stack, while their meat and pearls stack to 20 (item table, build 71619). A crate or chest can hold more kinds than the slot it frees.
- The game lets an addon open one out of a fight. Seen: 4 of 4 opened in a dungeon with the Gamepad UI on, no blocked action, their loot in the bags 0.6 s later with Auto Loot on (Deck, build 71619, 2026-12-28).
- A clam's loot is not fishing loot (`IsFishingLoot` false, seen the same day), so it counts as no catch and opens no other clam.
- Leave Auto Loot as the player set it. With it off, the clam's loot window waits for the player.
- Do nothing in a fight, during a cast, with something on the cursor, or with fewer than two free slots in ordinary bags.
- Do nothing with a merchant, bank, mail, trade or auction window open: using an item there sells, stores or sends it. Ask each frame whether it is shown, as `ContainerFrame.lua` does: a trade registers no player interaction (source).
- Give a catch 2 seconds for its fish to reach the bags. Without an end, a clam looted long after a catch opened by itself.

## Zone levels

- Keep facts, never a guessed level: the client has no table of them, and the server checks a subzone before its zone (toolkit decision 0061).
- Catch chance is skill - base + 5 percent, as the Classic-era emulators rebuilt it (vmangos `GameObject.cpp`, `GAMEOBJECT_TYPE_FISHINGNODE`).
- A bobber in the water bounds the minimum from above, at the skill the cast was sent with, before any catch. A cast that misses the water gives an error and no channel. Seen (Deck, build 71542, 2026-12-18). An escape bounds the no-escape level from below.
- Start no record for a subzone from a cast that worked, unless it has its own base or a fish followed: with the zone's built-in level it would answer in place of what the zone's record knows.
- A refused cast puts the minimum above that skill. Forever refuses with `SPELL_FAILED_LOW_CASTLEVEL` and no number (Dustwallow Marsh, 1445, at 28+25); the emulators let it land and every fish escape.
- Escapes: Darkshore (1439) at 27, Wetlands (1437) at 28+25 (2026-11-25).
- Count a catch on `LOOT_READY` or `LOOT_OPENED` with `IsFishingLoot` true, once per cast: auto loot can raise `LOOT_READY` alone (toolkit `docs/game.md`, "Names, loot and places"); Blizzard's loot frame reads fishing loot on `LOOT_OPENED` only (`LootFrame.lua`). Seen: three catches each counted once, each from `LOOT_READY` with no `LOOT_OPENED` (Mac, 2026-12-04, auto loot on).
- Keep a fact under the zone and the subzone, except in a subzone with its own base, whose facts say nothing of the zone: a cast refused on Jaguero Isle (base 205) would raise Stranglethorn's minimum above its own 130.
- Fall back to the zone's facts while the subzone's settle nothing: one catch in a new subzone says less than its zone's record.
- Read an own-base subzone's facts alone, never falling back to its zone's; say the zone line once for it as well as once for its zone, and look again on `ZONE_CHANGED`.
- Keep nothing while the map is a continent or larger (`mapType` below Zone): just after login it can still be the continent, and a fact kept there belongs to no zone. The zone line waits the same way.
- Keep hooks under the zone when the area ID is nil: `GetExploredAreaIDsAtPosition` often gives none at the shore or on a dock.

## The estimate

- Pick one Classic tier: base -70, -20, 55, 130, 205 or 330, built in `Data/FishingLevels.lua` (toolkit decision 0063).
- The client gives no fishing level. Seen (Deck and Mac, 2026-12-18 to 24): `C_Map.GetMapLevels` 0 to 0, no `maxDifficulty` from `C_TradeSkillUI.GetGatheringOperationInfo` and the skill line's `minLevel` 0, the same in Teldrassil, Darkshore, Stormwind, Riverglades and Tanaris.
- Casts land from base - 4. Seen (2026-11-25): every refused cast below it, every cast that worked at or above, Wetlands at 53 against base 55 among them. One worked below it since, on Jaguero Isle (below).
- No escapes from base + 95.
- Use a subzone's own base for the five that differ, by area ID, never by name.
- Keep only tiers that fit what was seen: a cast that worked and a refused cast that contradict each other keep only the newer. Seen: Jaguero Isle (base 205) refused 155 three times, then a cast worked at 155 close by (Mac, 2026-12-15). Assumed, not proven: that bobber lay in Stranglethorn's water (base 130).
- With 10 or more hooks in buckets holding both catches and escapes, let the escape rate place the base at the nearest fitting tier.
- A one-sided bucket only bounds it: ten catches at 300 in a base -70 zone would read as base 207.
- Without a base, every fitting tier must agree, or the level is unknown.
- Show the state on the Fishing button: nothing when easy or unknown, dimmed when a cast is refused. Show "low" over it while that holds: red (`impossible`) where a cast is refused, orange (`verydifficult`) where some fish get away. The skill counts food and the lure on the pole.
- Riverglades (130) and Mount Hyjal (330) take warcrafttavern.com/forever/guides/fishing-leveling (read 2026-12-16) until play measures them (`tools/fishing_levels.py`, `EXTRA`).
- Zephras Isle (-70) takes the catches recorded under fishing:2521 in github.com/JIVESCORP/eg-link-output-wowf (CC BY 4.0, builds 70205 to 71427): only the starter fish of Elwynn Forest and Mulgore.
- Forever's client data holds no zone fishing level (AreaTable at 71427 has no such column). Shen'dralas has fish but no level anywhere: learn it from play. Skip instances (no uiMap).

## Known gaps

Each gap matters when a player reports it.

- With the Gamepad UI on, putting a lure on freezes the game for 87 to 161 ms (Deck, 2026-12-12 to 24, every freeze with at most 3.6 ms of Tackletron's own work). It matters if Blizzard changes how its bags open.
  - The game opens all bags while an item waits for its target and closes them after (source, `CURRENT_SPELL_CAST_CHANGED` in `ContainerFrame.lua`, registered in `InitializeGamepad`). Seen: another addon's log had the bags open and close in the second of the lure.
  - No macro was found that avoids it. The square's macro names the pole on its next line, and the bags still opened (seen). Assumed: the event runs inside the item's use, as `SynchronousEvent` in `SpellBookDocumentation.lua` suggests.
  - A lure on Blizzard's own bar should cost the same, since the wait for a target is the game's. Not timed.
  - With a bag already open the game opens no others (source, `OpenAllBags`). Opening one first, or stopping the bag frame from hearing the event, changes the player's bags.
  - Mouse and keyboard never register the event (source).
- The gamepad bars were blocked once in a dungeon fight, blamed on Tackletron (Deck, 2026-12-13, 453 refused calls). The cause was never found. It matters if a log shows a refused action or a mark in the gamepad bindings that names Tackletron.
  - Opening the options, stepping onto the key binding row, holding B and switching device in a fight did not bring it back.
  - From 2026-12-14 to 24 no Deck log names Tackletron in a refused action, and no scan of the gamepad bindings found its mark.
- A lure or food missing from the fixed list is never offered. `/tackletron probe` reads what an unlisted item says.
- Shen'dralas starts with no level.
- Unexplored spots in the five own-base subzones (Jaguero Isle, Bay of Storms, Jademir Lake, Hetaera's Clutch, Scalebeard's Cave) use the zone's base: only explored spots give an area ID (`C_MapExplorationInfo.GetExploredAreaIDsAtPosition`), and Blizzard's data has rectangles for two (`WorldMapOverlay`, builds 71139 and 71346). Catches and escapes still correct it.
- Another addon's or a console command's volume change while lowered is replaced by the remembered volume when the pole comes off.
- On a controller the row stays shown and anchored to the pad bars' page markers through a fight, so the fishing button can swap weapons. It takes another addon tainting the caller; it matters on a blocked action in `taint.log` naming `PageTracker` or the row.

## Not seen or measured

Each line: what to do in game, and what it settles. Remove a line once seen.

### Mouse and keyboard

- Remove the bobber icon value (`/run C_CVar.RemoveTempCVar("SoftTargetIconGameObject")`) with the line out: is the bobber still marked? If so, the icon value goes.
- Play a while with Interact unbound and the pole on: does Blizzard's "no Interact key" tip ever show?
- Cast with the bobber over 10 yards away: is it soft-targeted with reach 20 and arc 1?
- Reload with the pole on and music at 0.4: does music read 0.08 after the reload, and return when the pole comes off?
- Cast, enlarge the window or UI scale, reload: does the row still sit over the cast bar?
- Wear two of the same one-handed weapon, put the pole on, press the dismiss square: are both hands filled?
- Fight with the line out, reload mid-fight, then take the pole off: does `/dump GetCVar("SoftTargetInteractRange")` return its pre-pole value?

### Addon menu

- Press Tackletron's addon menu entry, by mouse and under the Gamepad UI: does the options page open, with its icon and no blocked-action line?

### Controller

- Open Edit Mode, drag the row with the trackpad, close it and put the pole on: is the row where it was dropped, with no blocked action in `taint.log`?
- In Edit Mode, press the gamepad bar's box first, then drag the row's box with the trackpad: does the row alone move, and does the gamepad bar's box still answer around it?
- Press the row's box with the gamepad bar's settings open: do the row's settings come up over them, all of it on the screen?
- Set Icon Size to 200% and to 50%, close Edit Mode, put the pole on and hold B with it off: are the row, its prompts and the pole's square that size, clear of the bars, with no blocked action in `taint.log`?
- With the pole on, open and close Edit Mode, then the action bar editor, and cast after each: does the button fish again at once?
- With the pole on, hold and let go of each bar trigger, then change the bar's page: does the button cast after each, with no blocked action in `taint.log`?
- As a class with a pet, put the pole on and change to the pet bar's page: does Interact do the pet's action, and fish again on the first page?
- With ConsolePort on and the pole on, press its bound buttons: does it fish, with no Tackletron binding in the way?

### Fishing

- Press the fishing key while a clam's loot window is open: does the line go out, and is the clam's loot kept?
- Catch a clam with none in the bags and Open Clams on: does that same clam open?
- In a dungeon with water, cast and wait for the bobber's icon, then `/dump issecretvalue(UnitGUID("softinteract")), UnitIsGameObject("softinteract"), issecretvalue((select(8, UnitChannelInfo("player"))))`: is the bobber hidden there, and can the key still tell the line is out?
- Cast from a boat's deck just before it changes continent: does the key cast after the loading screen?
- Fish with a pole that gives a bonus: does `modifier` show it?
- Cast with your highest Fishing rank: does the line out still arm the key to hook (the channel's spell ID is in `ns.FISHING_RANKS`)?
- Let a fish get away: does `GetGameMessageInfo` answer `ERR_FISH_ESCAPED`?
- Cast in water far above your skill: does the game ever say "Requires Fishing %d" (`SPELL_FAILED_FISHING_TOO_LOW`)?
- Cast at exactly base - 4: does it land?

- Hold B with the line out: does the cast stop and the weapons go back, with no blocked action in `taint.log`?

- Right-click the fishing button in a fight with the pole on: nothing happens, and the weapons stay as they are?

### Taint

- Change action bar slots in combat after a session with the row shown: does `taint.log` stay free of a blocked `OverrideActionBarButton`?

