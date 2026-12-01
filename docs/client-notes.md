# Client notes

What WoW Forever 1.60.1 does, as seen in the client or read in Blizzard's UI source ([Gethe/wow-ui-source, `forever`](https://github.com/Gethe/wow-ui-source/tree/forever), read at d9c22e3, build 71139). "Seen in game" means seen in the client; everything else is read from source or data and says so. A fact seen in game without a build beside it was seen on build 71037 or a later 1.60.1 build and is not measured again on 71139.

## Casting and hooking

- Fishing is spell 7620; casting by name uses the highest rank known. Each rank has its own spell ID, so the channel is recognized by comparing the channelled spell's name with the game's own name for 7620.
- A secure button with `type=macro` and `/cast <name>` casts Fishing. Seen in game.
- While the line is out, the bobber is a GameObject and becomes the soft interact target (`UnitGUID("softinteract")`, `PLAYER_SOFT_INTERACT_CHANGED`). The Interact Key action (`INTERACTTARGET`) on it hooks and loots. Seen in game.
- With nothing soft-targeted, `INTERACTTARGET` acts on the current target, so the key is pointed at an inert button until the bobber is the soft target.
- The Interact Key is unbound by default on Forever, and Enable Interact Key is off by default. Seen in game. Soft interact for keyboard and mouse is `SoftTargetInteract` with `Enum.SoftTargetEnableFlags.Kbm`.
- In controller mode the setting does not matter: Blizzard's gamepad targeting sets a temporary `SoftTargetInteract` of 1 on every target change and combat change, and 0 only in combat with an attackable target (`Blizzard_GamepadTargeting/TargetLogic.lua`, `UpdateSoftTargetInteract`). The Deck had Enable Interact Key off on 2026-11-27, which this covers.
- Interact's reach on mouse and keyboard is `SoftTargetInteractRange` 10 and `SoftTargetInteractArc` 0 (directly ahead) by default (Ketho/BlizzardInterfaceResources, `forever`). On a controller Blizzard sets temporary values of 20 and 1 (`Blizzard_Gamepad/Core.lua`, `SetupCVarsForInputMode`); Tackletron sets the same two on mouse and keyboard while the line is out. Not yet seen in game: a bobber past 10 yards soft-targeted with them.
- Nearby players count as soft interact targets. Routing F to `INTERACTTARGET` whenever something was in reach made F select people; with a pole equipped F now only fishes. Seen in game.
- No event or API reports the bobber's splash (no fishing or bobber entry in `Blizzard_APIDocumentationGenerated`).
- No API says whether water is in range before a cast.

## Secure buttons

- Template order matters: `ActionButtonTemplate, SecureActionButtonTemplate`. The other order lets `Flyout_OnClick` (`Blizzard_Flyout/Flyout.xml`) replace the secure click, and the button does nothing. Seen in game. Blizzard names the combination in `ActionButton.lua`.
- A button registered for `AnyUp` only needs `useOnKeyDown` false, or `SecureActionButton_OnClick` waits for a down click (Cast on Key Down is on by default). Seen in game.
- A protected frame cannot anchor to a texture ("Cannot anchor protected frames to regions"); anchor to the frame. Seen in game.
- Key bindings arrive as `LeftButton`, so a right-click on the button is never a key press.
- Key presses equip through `/equipslot` and `/use` in a secure macro. Seen in game. In the handler for `PLAYER_REGEN_DISABLED`, before combat lockdown begins, `C_Item.EquipItemByName("item:<id>", slot)` from addon code equipped weapons (seen 2026-11-25); later in combat it does not. A blocked action blamed on Tackletron (`OverrideActionBarButton3:SetAttribute`) was traced to the shared tips ("Tutorial tips"); sound changes in combat are cleared ("Sound in combat").
- Weapons can be swapped in combat through a secure button whose macro was set before combat. Seen in game.
- `PLAYER_REGEN_DISABLED` fires before lockdown starts, so `InCombatLockdown()` is still false inside it.

## Cast bar

- `PlayerCastingBarFrame` is a bottom managed frame: it has anchor points only while shown (`ManagedFrameSystem.lua`). Anything anchored to it is not drawn while it is hidden, and jumps when it hides. Seen in game. The button is pinned at the spot the bar shows at, read in an `OnShow` hook and saved.

## Temporary CVars

- `C_CVar.SetTempCVar` values are never saved. Undo with `C_CVar.RemoveTempCVar`, which brings back the saved value (`Blizzard_Gamepad/Core.lua`).
- A reload keeps temporary values. `PLAYER_LOGOUT` fires on a reload too, and Tackletron removes its values there, so nothing is left to drop at login. Sound across a reload: to be seen again in game after this change.
- `SetTempCVar` raises `CVAR_UPDATE`; `RemoveTempCVar` was not seen to raise it. Deck and Mac working logs, build 71139, 2026-11-27 and 28, two Tackletron frames listening, so each event counts twice: the pole on, three `SetTempCVar` calls, logged `CVAR_UPDATE count=6` nearly every time; the pole off, three `RemoveTempCVar` calls, logged none in 18 of 18 clean cases (15 Deck, 3 Mac). Two more pole-offs, in combat, logged one event each, consistent with Blizzard's own `SoftTargetInteract` write. Two others overlap a pole-on within 2 s.
- The temporary value is one, shared by every addon. Another addon's set of it raises `CVAR_UPDATE`, and a lowered volume or soft-target value is set again while still wanted (toolkit standards, "Game settings"). Another addon's `RemoveTempCVar` raises no event, so nothing is seen at that moment: soft interact is set again at the next `ApplyBindings`, a volume at the next main-hand change or fight's end.
- No setting singles out the splash; it is a sound effect. Music, ambience and dialog are lowered instead.

## Skills, lures and food

- `GetProfessions` returns a different order on Forever (`Camelot/Blizzard_ProfessionsFrame.lua`). Fishing is read with `C_SkillInfo.GetSkillLineInfoByID(356)`.
- That table's `modifier` is the live bonus Forever's Skills frame prints as "(+N)". It rose from 55 to 63 on eating Bristle Whisker Catfish. Seen in game.
- "Your fish got away!" (`ERR_FISH_ESCAPED`) arrives on Forever as `UI_INFO_MESSAGE` type 418 and marks a lure as needed. Seen in the working-build log, 2026-11-25 ("info 418"). The type is an index, so the module asks `GetGameMessageInfo(type)` for the message's string ID, as Blizzard does (`Blizzard_UIErrorsFrame/Mainline/UIErrorsFrame.lua`, `Blizzard_Channels/Mainline/VoiceUtils.lua`). Not yet seen in game: that it answers `ERR_FISH_ESCAPED` for an escape.
- "Skill not high enough" (`SPELL_FAILED_LOW_CASTLEVEL`) arrives as `UI_ERROR_MESSAGE` type 57, the game's one type for every failed cast: the same log shows 57 for "There are no nearby corpses to eat", "Can't do that while moving" and "You can't do that yet". So a refusal counts only within a second of a Fishing `UNIT_SPELLCAST_SENT`.
- `SPELL_FAILED_FISHING_TOO_LOW` ("Requires Fishing %d") is in Forever's strings ([Ketho/BlizzardInterfaceResources, `forever`](https://github.com/Ketho/BlizzardInterfaceResources/tree/forever)). Whether the game ever shows it is not yet seen.
- A lure on the pole: `C_PaperDollInfo.GetTemporaryEnchantmentInfo(INVSLOT_MAINHAND)`; its `remainingTimeMs` is the time left, and nothing gives the total length.
- Every Fishing food gives the same buff, Well Fed 1249521; while it is on, `C_UnitAuras.GetPlayerAuraBySpellID(1249521).points` holds the amount ({8} for the catfish). Seen in game.
- `C_Item.GetFirstTriggeredSpellForItem(4593, 1)` returns 1249508, the food's use spell, not the buff. Seen in game.
- No API maps an item or spell to its effects. See [data.md](data.md).

## Tutorial tips

- `HelpTip:Show` lends a frame from Blizzard's pool and writes the tip's `info` on it from the caller's code (`Blizzard_SharedXML/HelpTip.lua`, `Show`, `HelpTipTemplateMixin:Init`). The override bar's buttons walk every active tip on each slot change (`OverrideActionBar.lua`, `EvaluateTutorials`, `HelpTip:HideAll`), and the next button in that loop sets a protected attribute (`ActionButton.lua`, `pressAndHoldAction`). With an addon's tip showing in combat, that read taints the walk and the set is blocked: the likely cause of "ADDON_ACTION_BLOCKED Tackletron, OverrideActionBarButton3:SetAttribute()" (2026-11-25). Read in source; the Mac's `taint.log` would confirm it. Tackletron now shows no tips at all: a pad never shows them, so first-use guidance is a once-only chat line on every input (2026-11-27).

## Gamepad binding stack

- Hooking `GamepadSharedUtility.InputBindingManager`'s `AddBindingSet`, `RemoveSet` and `ClearBindings` with `hooksecurefunc` was followed by "Tackletron has been blocked" on `SetPreferredGamepadInteractTarget`, in `MainActionBarFrame.lua` `UpdateInteractIcons`, reached through `RemoveSet` when B closed the bags and `AddBindingSet` when a radial opened (Deck taint.log, 2026-11-27). Tackletron now waits for the bars' own `Gamepad.PreferredGamepadInteractTargetChanged`, which `UpdateInteractIcons` fires after that protected call. Whether the hooks were the cause is unconfirmed until the same steps run clean.

## The bobber

- The Fishing bobber is game object 35591 on Forever 1.60.1, seen on every cast in the Deck's working log (2026-11-27, `soft target, line out: GameObject 35591`). The hook waits for that ID, so a chest or herb in reach is never mistaken for it.
- Fishing beside an NPC with the pad's Interact button (Deck, 2026-11-27, seen and logged): with the line out, the soft target is the bobber, so Interact hooks and loots first; once the line is in, the NPC is the soft target and Interact talks to it. Tackletron lets go of the button whenever something is in reach ("interact busy true"), and holds it inert while the line is out and nothing is targeted.

## Sound in combat

- Changing the lowered volumes during combat lockdown blocks nothing. Mac, 2026-11-27: the pole on, a fight, F put the weapons back mid-fight (14:58:51), the music came back at once, and `taint.log` held no blocked action. The earlier lockdown guard rested on a suspicion that the shared-tips taint (now gone) explained.

## Controller buttons

- Blizzard's Interact button (gamepad bar slot 5) acts on release for a tap, and at 0.5 s for a hold (`Blizzard_GamepadActionBars/MainActionBarFrame.lua`, `SetupNonBindableInteractFunction`; `Blizzard_GamepadSharedUtility/InputHandlers/InputButtonUtility.lua`, `CreateHoldClickHandler`).
- Blizzard holds a button and picks with the D-pad: both shoulders page the action bars, a shoulder picks a party member (`Blizzard_Gamepad/UI/PersistentInputLegend/GamepadPersistentInputLegend.lua`, `MODIFIER_GROUP`, `FRIENDLY_TARGETING_GROUP`), and the radial's choice acts on the direction's release, ignoring a release it never saw pressed (`Blizzard_Gamepad/UI/Radials/GamepadRadial.lua`, `GamepadRadialContextMenuMixin:OnButton`). Tackletron holds Y, with left for the lure and right for the food, and takes a direction only while it is up.
- The Inspect button (slot 6) acts on release and opens the target's menu; with no target it does nothing (`SetupNonBindableInspect`). While a targeting modifier is held, its icon becomes the next raid marker.
- `GamepadMode.IsTargetingModifierDown()` is false while both shoulders are held, when `IsHUDBindingModifierDown()` is true (`Blizzard_Gamepad/Utility/Bindings/HoldBindings.lua`, `SetTargetModifier`). Asking either changes nothing, and Blizzard's registration calls in the same file announce the changes.
- On the default borrowed button the hook is Blizzard's own Interact: a tap hooks on release, a hold at 0.5 s. The player's own key is bound to `INTERACTTARGET` while the bobber is targeted, and hooks on the press.
- The fishing button always shows its pad button's picture, as Blizzard's class action button shows its prompt whenever it shows (`Blizzard_GamepadActionBars/ClassActionFlyout.lua`, `OnShow`). It is bright while the press fishes, casting or hooking the bobber, and greyed with the icon dimmed while it does nothing or something else.
- A pad bar draws its D-pad buttons square (40) and its face buttons round (38), with art set from code on each button (`ActionBarStyles.lua`; `ActionBarButton.lua`, `SetShapeToSquare`, `SetShapeToCircle`). The row wears the same art on its own frames (`Art.lua`). An empty D-pad slot shows its direction. The drawing on a controller is not yet seen in game.
- Which art the action button template has depends on files the client picks (`Blizzard_ActionBar.toc`, `ActionButtonOverrides.lua`), so the mouse and keyboard art is read back from the buttons, not copied.
- A button whose key is rebound while it is down stays drawn pressed (Deck capture 141759, 2026-12-01). Blizzard sets `SetButtonState("NORMAL")` on its own in the same case (`Blizzard_GamepadActionBars/ActionBar.lua`, `CollapseActionButtons`).
- The pad bars' buttons force `useOnKeyDown` true, so they act on the press whatever Cast on Key Down says (`ActionBarButton.lua`, `GamepadActionBarStandardButtonMixin:OnLoad`); so does the fishing button on a controller, in the fight's swap too.
- A secure button with `useOnKeyDown` false acts on the release, pad press included (`SecureTemplates.lua`, `SecureActionButton_OnClick`). The squares act on the release of the direction.
- An override click binding on a pad button delivers the release as well as the press: 25 taps of Interact, acting on release, gave 25 casts (Deck, 2026-12-01, commit 7eeeb7d). The bobber was in reach on all 25.
- `SetOverrideBinding` with no action clears one key (`Blizzard_RestrictedAddOnEnvironment/RestrictedFrames.lua`, `HANDLE:ClearBinding`), so the D-pad comes and goes under a held Y without rebinding it. A held pad key is not rebound while it stays Tackletron's, and one held from the game's own press is taken only once it is let go.
- Not yet seen in game: where a release goes when its binding changes while the button is down, such as Y let go before the direction.

## Departs from Blizzard

Read in source unless a measurement is named. Approval names the dated toolkit decision that holds the choice, or the date alone where this table is its only record, else "not yet approved".

| Blizzard | Tackletron | Measured | Approval | Returns when |
|---|---|---|---|---|
| A mouse click on an action button acts on release; only keys follow Cast on Key Down (`SecureTemplates.lua`, `isSecureMousePress`) | The fishing button takes both phases, so on mouse and keyboard with Cast on Key Down on a mouse click acts on press; the squares and the arrow act on release | Not measured. An addon cannot pass `isSecureAction` (same file) | Both phases: decision 0048, 2026-11-23. Mouse press: approved 2026-12-01 | Blizzard lets an addon's button mark a mouse click as secure |
| `NewActionTexture` marks a newly placed action and clears on hover (`ActionButton.lua`, `UpdateHighlightMark`); hover draws the same atlas | It marks a needed lure and stays on hover, so hovered and needed look alike | Not measured | Decision 0054, 2026-11-23 | Blizzard has a steady mark for a suggested action |
| A current action is checked, and a channel fills its button (`ActionButton.lua`) | The fishing button stays unmarked while the line is out; the cast bar shows it | Not measured | Decision 0054, 2026-11-23 | The decision is reopened |
| A hold is timed from button events (`InputButtonUtility.lua`; `PVPHelper.lua`) | The B hold reads `IsKeyDown` each frame, as `ClassActionFlyout.lua` does, since taking the button's events would block Blizzard's own press; the 0.5 s is Blizzard's | Not measured; the reason is read in source | Approved 2026-12-01 | A hold can be watched without taking the press |
| Interact's default reach on mouse and keyboard is `SoftTargetInteractRange` 10 and `SoftTargetInteractArc` 0; 20 and 1 are the controller's (`Blizzard_Gamepad/Core.lua`) | 20 and 1 on mouse and keyboard while the line is out; they stay until the fight ends if one starts with the line out | Not measured | Approved 2026-12-01 | Blizzard's mouse and keyboard reach covers a cast |
| An action button shows its tooltip when the cursor is on it (`ActionButton.lua`, `OnEnter`) | On a pad the lure and food squares show no tooltip: a held button and the D-pad use them with no cursor on them, and the pictures say what to press | Not measured | Approved 2026-12-01 | A pad route to the squares' tooltips is decided |
| The D-pad's buttons sit in a cross of four, the face buttons in another (`ActionBarStyles.lua`) | The lure sits left of the fishing button and the food right, with the leave button apart, in the same places on both devices | Not measured | Approved 2026-12-01 | The layout is reopened |
| The pad bars draw their buttons' pictures only with Edit Mode's button prompts on, off in the preset (`MainActionBarFrame.lua`, `SetShowButtonPrompts`) | The fishing button, the lure, the food and the leave button always draw theirs | Not measured | Approved 2026-12-01 | The row follows that setting |
| A pad bar's button is dimmed when its action is unusable (`ActionButton.lua`, `UpdateUsable`) | On a controller the row's icons also dim, under a greyed picture, while the press is the game's or does nothing | Not measured | Approved 2026-12-01 | The layout is reopened |
