# Tackletron handoff

Local repository, no remote (created 2026-11-23). Installed in the game by symlink: `_forever_/Interface/AddOns/Tackletron -> ~/Developer/Tackletron`.

## Resume here

Run the in-game checks below. Nothing has run in the client yet.

## Owner decisions (2026-11-23)

- Fishing is the toolkit's second module ("I think taking fishing first, none of these do exactly what i want").
- Name Tackletron ("Tackletron", then "Lock it, build"). Earlier ideas, all free on CurseForge at the time: Angler Detangler, Angler Wrangler, Tackle Dispenser, Fish Combobulator, another addon (reads like a bot), Astra's Tackle Ratchet, Docktopus, Jig Rig.
- Scope: base only, cast and hook on one key ("Base only, I have a list of friction to test one at a time").
- Roadmap: "Eventually it'll equip, lure, and fish but i don't want all the garbage".

## How it works

- `Bindings.xml` binds `CLICK TackletronButton:LeftButton` under the toolkit header (`BINDING_HEADER_JIGBOLTGRIPTOOLKIT`, set in the toolkit library, MINOR 7).
- The button is a `SecureActionButtonTemplate` with `type=macro`, `macrotext=/cast <Fishing>` (name from spell 7620). Registered for `AnyDown`, `AnyUp`, so it follows Cast on Key Down.
- On `UNIT_SPELLCAST_CHANNEL_START` for Fishing, every key bound to the button is overridden to `INTERACTTARGET`; on stop the override is cleared. A `SecureHandlerStateTemplate` owner clears it on entering combat; `PLAYER_REGEN_ENABLED` reapplies it if the line is still out.
- If `SoftTargetInteract` lacks the keyboard-and-mouse flag (`Enum.SoftTargetEnableFlags.Kbm`), it is raised with `C_CVar.SetTempCVar` for the channel and restored after (Blizzard's gamepad targeting uses `SetTempCVar` the same way, `Blizzard_GamepadTargeting/TargetLogic.lua:104`).

## Prior art

| Addon | Mechanism | Source |
|---|---|---|
| another addon 1.2.1 | secure button `type=spell`; override to `INTERACTTARGET` during channel; key set by `/fok bind` + `SetBindingClick`; needs Enable Interact Key | MIT, another addon |
| another addon 0.9.224 | `/cast` macro on a secure button (Core.lua:702: spell attribute "may not cast" Fishing); override owners cleared by a combat state driver (DoubleClick.lua:126-135); raises `SoftTargetInteractRange`/`Arc` | ARR (read locally, not copied) |
| another addon 1.11.40 | `CLICK` binding in `Bindings.xml`, `BINDING_NAME_CLICK ...` global | MIT, another addon |
| another addon Forever, another addon, another addon | one key; extras (gear, lures, sound, logs) | see session handoff |

## Gear, lure, sound, guard (built 2026-11-23)

- `PreClick` (out of combat) sets the macro for the next step (`Gear.lua` `ns.NextStep`): `/equipslot 16 <bag> <slot>` for the highest item-level pole in the bags when none is equipped; `/use item:<lure>` + `/use 16` when the zone needs a lure and none is on; otherwise `/cast Fishing`.
- A zone (`C_Map.GetBestMapForUnit`) wants one lure after `ERR_FISH_ESCAPED` there; the mark clears when a lure lands on the pole, so a worn-off lure is replaced only after a fish gets away again (owner 2026-11-23: "how do we know when you don't need one? Could we just add one once when we see the error and wait for the trigger again?"). A fish getting away with a lure on marks the zone again. Best lure: first in the table the character's rank allows and the bags hold.
- While the line is out, the key points at `INTERACTTARGET` only when `UnitGUID("softinteract")` is a GameObject (`PLAYER_SOFT_INTERACT_CHANGED`), otherwise at an inert `TackletronGuardButton`.
- While a pole is equipped and "Quieter while fishing" is on (default), music, ambience and dialog drop to 20% through `C_CVar.SetTempCVar`; restored on unequip unless the player moved the slider meanwhile. Sound effects are untouched.

## Frame above the cast bar (built 2026-11-23)

Owner chose "Pole on: next step + close" and "Yes, while fishing" for the bobber icon.

- Blizzard frames on Forever: `PlayerCastingBarFrame` (an Edit Mode system), `ExtraActionBarFrame` (Camelot overrides; not touched, game-owned and secure), Accessibility "Interact Key Icons" (`SoftTargetIconGameObject` etc., `Accessibility.lua:173-215`). Zone Ability loads on mainline only.
- `TackletronButton` is now a `CheckButton` with `SecureActionButtonTemplate, ActionButtonTemplate`, inside a holder anchored above `PlayerCastingBarFrame`. Shown while a pole is equipped, out of combat. Icon: next step (lure item or Fishing); key text via `GetBindingText(key, 1)` as `ActionButton.lua:501`. Clicking it runs the same step as the key; while the line is out a click does nothing.
- Close button (`UIPanelCloseButtonNoScripts` + secure): `/stopcasting` if the line is out, then `/equipslot` the weapons last held without a pole (per character, item IDs, read a frame after each hand change). Works whether the key or the player equipped the pole, as another addon does (owner 2026-11-23). With none remembered, it hides the button until the pole comes off.
- While the line is out, `SoftTargetIconGameObject` is raised to 1 with a temporary CVar, so Blizzard's interact icon marks the bobber.

## Range and stopping (owner 2026-11-23)

- No API tells an addon whether water is under the cursor or in range before a cast. After it: `SPELL_FAILED_NOT_FISHABLE` / `SPELL_FAILED_TOO_SHALLOW` (Blizzard already shows them; another addon Core.lua:3451 watches them), and whether the bobber becomes the soft target. Modern Fishing (ARR, no source) cues "IN RANGE / TOO FAR" "based on the game's available interaction information".
- Owner: "Measure first". `/tackletron status` counts casts this session and casts whose bobber never became the soft target. Options after measuring: red key text (Blizzard's out-of-range look), and/or a temporary longer `SoftTargetInteractRange`.
- Stop on the main button: owner "Tbd". The close button stops the cast and puts weapons back.

## Getting a key (owner 2026-11-23: "E, tip A as fallback")

- Options weighed: Blizzard `HelpTip` (Forever `Blizzard_SharedXML/HelpTip.lua`), Quick Keybind Mode (`Blizzard_QuickKeybind`, loads on Forever), click-then-key capture, chat line; borrow the Interact Key while a pole is equipped, or an own key active only with the pole.
- Built: **Fish with my Interact Key** (default on). While a pole is equipped and the line is in, every key bound to `INTERACTTARGET` is overridden to click the button when nothing is soft-targeted; with an NPC or object in reach it keeps its job. While the line is out, own and borrowed keys follow the bobber/guard rule. In combat the secure owner drops all overrides, so the Interact Key works as usual. No existing addon found that hands a key between interacting and casting this way; another addon and another addon only switch a key to Interact while the line is out.
- Fallback: when a pole is in hand and there is no own key and no Interact Key to borrow, a `HelpTip` on the button (Close button; once, `keyTipDone`) says to click the button and press a key. That click listens for one key (`IsKeyPressIgnoredForBinding`, `CreateKeyChordStringUsingMetaKeyState` from `BindingUtil.lua`), binds it with `SetBindingClick` and `SaveBindings`, as another addon's `/fok bind`.

## Default key F (owner 2026-11-23)

- Measured by the owner: Forever leaves the Interact Key unbound by default, so borrowing it does nothing for a new player.
- Prior art: another addon defaults to F while a pole is equipped and out of combat; another addon to Space (overriding Jump, Shift+Space jumps); another addon, another addon and another addon offer double right-click; another addon and another addon make the player bind.
- Owner chose F. **Fish with F** (default on): while a pole is equipped, out of combat, and no Tackletron key is bound, F is overridden: Interact Key action with something in reach, the button with nothing in reach, the bobber/guard rule while the line is out. Pole off or a Tackletron key bound: F is untouched. F cannot equip the pole (it is only taken while one is equipped); the first equip is by hand or with an own key.
- First pole always gets the tip (owner: "We can default but should prompt probably, right?"): "Press F to fish while your pole is on. To use another key, right-click this button, then press it." (or the bound key's name; or "needs a key" when there is none). Once: closed or a key picked. Right-click picks a key at any time; key bindings arrive as LeftButton, so pressing the key always fishes. With no key at all, any click picks one.

## In-game results

- 2026-11-23, owner on a level 6 character (Fishing 7): "F didn't work". The pole equip was seen (`TackletronCharDB.weapons` saved: 727 main, 6176 off). Cause: templates were `SecureActionButtonTemplate, ActionButtonTemplate`; templates apply in order and `FlyoutButtonTemplate` (inherited by `ActionButtonTemplate`) sets `OnClick = Flyout_OnClick` (`Blizzard_Flyout/Flyout.xml:30`), replacing `SecureActionButton_OnClick`, so every press clicked a button that did nothing. Fixed by ordering `ActionButtonTemplate, SecureActionButtonTemplate` (Blizzard's own comment, `ActionButton.lua:1668`). The offline test's stand-in client does not apply templates, so it could not catch this.

- 2026-11-23, after the template fix: F cast and hooked (owner screenshots: skill 14, Raw Longjaw Mud Snapper; first-pole tip named F). Owner: "The panel we add persists but jumps when the fishing bar disappears". Cause: `PlayerCastingBarFrame` inherits `BottomManagedFrameTemplate`; the bottom container places it only while shown (`ManagedFrameSystem.lua` AddManagedFrame/RemoveManagedFrame). Fixed: the button is pinned at the spot the bar shows at (read in an `OnShow` hook, after Blizzard's layout), saved as `castBarSpot`; before the first cast ever it anchors to the bar.
- Owner: "Put weapons back doesn't work on tap, and the label looks bad". Cause: the close button registered `AnyUp` only, while `SecureActionButton_OnClick` acts on the down half when Cast on Key Down is on (the default) unless `useOnKeyDown` is false. Fixed with `useOnKeyDown` false (another addon's setup). The tooltip is gone: Blizzard's close buttons have none. The tip text was clipped in the owner's screenshot; shortened to "Press F to fish while your pole is on. Right-click here to change the key."
- Owner: "On reload with the pole equipped the frame is gone". Saved data at that point had no `castBarSpot`, so the button anchored to the cast bar, which as a hidden managed frame has no points, so the button wasn't drawn. Fixed: until a spot is saved, the button sits on the bar's container (`layoutParent`, else `BottomManagedFrameContainer`).
- Owner: "Our tooltip also looks weird to me ... Can we simplify the words?" Tips now: "Press F to fish. Right-click to change the key.", "Click, then press a key to fish with.", "Press a key to fish with. Escape cancels."
- Owner: "The fishing button should change to interact while the fishing bar channels". While the line is out the icon is `Interface\Cursor\Interact` (Blizzard's gamepad action buttons use it for interact, `Blizzard_GamepadActionBars/ActionBarButton.xml:7`); tooltip: the Interact with Target binding name.
- Owner: "The tooltip design still looks weird, like it's not rendered properly. The text doesn't follow wow style written text either". Blizzard's own Interact Key tip (`INTERACT_KEY_TUTORIAL`, `Blizzard_Tutorials_Frame_Tutorials.lua`; text from the retail enUS GlobalStrings mirror github.com/Ketho/BlizzardInterfaceResources `live`, assumed the same on Forever): gold title line, white text, the key in gold: "Interact Key / Press F to Interact with nearby NPCs and objects". Tips now follow it with `NORMAL_FONT_COLOR:WrapTextInColorCode`: "Tackletron / Press F to fish. Right-click this button to change the key." The clipped last line: the tip was shown during login and `HelpTip:Layout` measured the text early; it now shows a frame later (assumed cause; check in game).
- Owner: "This doesn't match their tooltips", then a screenshot of the bags' tip ("Click on this icon to review new filters and bag combining options."): one plain white sentence, no title or colors. Tips now: "Press F to fish. Right-click this icon to change the key.", "Click on this icon, then press a key to fish with.", "Press a key to fish with, or Escape to cancel." The gold-title style came from the Interact Key tutorial, which is the exception.
- Owner on equipping (2026-11-23): "I think we use manual equip, and if you set a keying for fishing it'll equip if not equipped to start? Think about it. I usually use ctrl ' or something personally". That is how it works: a Tackletron key (always active) equips the pole when none is in hand, then lures or casts, then hooks; F works only while a pole is equipped and only when no Tackletron key is bound. Found while checking: a press in combat repeated the last macro (could re-equip the pole mid-fight); the macro is now emptied after every press.
- Prior-art summary given to the owner (2026-11-23): three patterns, borrow a key in a mode (another addon Space, another addon F), a Blizzard binding (another addon, another addon, another addon), double right-click (another addon, another addon). Proposed: one key setting like Interact Key / Extra Action Button; nothing bound means F while a pole is equipped; drop both checkboxes and Interact Key borrowing. Owner: "So maybe, we have some stuff to figure out still. 1. I like the simple method better. Use f when a rod is equipped and supercede the key. This poses 2 problems: tbd". Not built yet; waiting on the owner's two problems.
- Owner (2026-11-23): never-bound players get lures through F (yes, same button) and maybe food (deferred: needs a food list, eating sits the player; check whether food shows in the skill modifier first); bound players get auto-equip, unequip stays manual; "What if tou forget to unequip your rod? Can we detect it at all to remind?"
- Skill research: Blizzard string `SPELL_FAILED_FISHING_TOO_LOW` = "Requires Fishing %d" (retail enUS GlobalStrings mirror, github.com/Ketho/BlizzardInterfaceResources `live`); also `SPELL_FAILED_NOT_FISHABLE` "Your cast didn't land in fishable water", `SPELL_FAILED_NO_FISH` "There aren't any fish here", `ERR_FISH_NOT_HOOKED` "No fish are hooked.". Whether Forever shows "Requires Fishing" is untested (owner check: `/dump SPELL_FAILED_FISHING_TOO_LOW`, cast in a higher zone). No API gives water distance.
- Forgot rod: owner "Can't equip in combat, what other options do we reasonably have? Research, or we can duck type". another addon reminds on `PLAYER_REGEN_DISABLED` ("Still holding the pole. Press %s for your weapons.") and after an idle timeout, and keeps its pole button's macro rebuilt out of combat for use in combat. Built: the close button's macro stays filled in (so it can work in combat if Forever allows weapon swaps then). Owner test pending: in a fight with the pole on, click the close button. Reminder options offered: combat start, targeting something attackable, mount, zone change, idle minutes.
- Fable antagonist review (owner asked, 2026-11-23, HEAD 039728c), verified and fixed:
  - Lure step read the wrong profession: `GetProfessions` on Forever returns prim1, prim2, sec1..sec5 (`Blizzard_Professions/Camelot/Blizzard_ProfessionsFrame.lua:4`). Now `C_SkillInfo.GetSkillLineInfoByID(356).rank` (another addon's first choice).
  - Temp CVars were "restored" with another temp value. Now `C_CVar.RemoveTempCVar` (Blizzard's undo, `Blizzard_Gamepad/Core.lua:4-6`), on unequip, on `PLAYER_LOGOUT`, and at login (a reload keeps temp values; volumes no longer compound to 20% of 20%). The slider-tracking code is gone: removing the temp value brings back the saved one.
  - "F interacts when something is in reach" never fired by default: soft interact for keyboard and mouse was only on during the channel and Enable Interact Key is off by default. Now raised while a pole is equipped.
  - Changing the key added a key and silently took the new one: now the old Tackletron key is cleared and the lost action is reported with `KEY_UNBOUND_ERROR`, as Blizzard's Keybindings page does.
  - A key bound in Keybindings was picked up only on the next soft-target or equipment event: `UPDATE_BINDINGS` now reapplies when Tackletron's own keys changed.
  - Tests now model saved vs temporary CVars, reload, the skill line, key replacement and rebinding; reload and key-replace tests mutation-checked.
  - Still open: delete the range counter once measured; `Place()` fallback. (Key capture and both checkboxes were removed with the one-binding decision.) Known gap: removing a temp CVar also drops a temp value Blizzard's gamepad mode set (gamepad players only).
- Key design decided (owner 2026-11-23: "The settings i think you have enough info to make a call? You have my goals and direction aligned"). Built: one setting, Blizzard's binding row. Bound key: always active, equips, lures, casts, hooks; F untouched. Unbound: F while a pole is equipped (interacts when something is in reach). Removed: the "Fish with F" and "Fish with my Interact Key" checkboxes, Interact Key borrowing, and the click-then-key capture (it duplicated Blizzard's binding row; the Fable review flagged it). Right-click on the button now opens the options page and retires the tip. This replaces the earlier "E, tip A as fallback" and "Fish with F" option decisions. Reversible: commit before this is 40fea95.
- Lures (owner 2026-11-23): "The lure needs to be an option, and we need s good way to suggest it and know if it's needed. A logical default is when a fish got away because a lure will absolutely help. Fishing not high enough is an unknown to me". Built: "Use a lure when fish get away" (default on). Suggestion: when the next press is a lure, the button shows the lure's icon and Blizzard's action-button glow (`ActionButtonSpellAlertManager:ShowAlert`). "Requires Fishing" is not used (unverified on Forever).
- Owner on settings: "Fish with f is an extremely weird setting, you're barking up the wrong tree". Proposed instead: one normal Tackletron binding that reads F out of the box, no F or Interact Key checkboxes. Awaiting the owner's answer.

## Toolkit decisions applied (2026-11-23)

Relayed by the Recipe Vacuum session; the owner's words are in Recipe Vacuum `HANDOFF.md` (Toolkit, License lines):
- Library copied unchanged at MINOR 8 (`lib:Dispatch`, idempotent `RegisterModule` and help entry, handlers refreshed on upgrade, binding header). Change only with a MINOR bump in step with Recipe Vacuum; release pulls it from `seriouslysean/JigBoltgripToolkit` via `.pkgmeta` externals pinned to a tag (not wired yet: the library repo is empty).
- Repo would be `seriouslysean/Tackletron` (addon name, no prefix); not created, needs the owner's go. Settings to use: public, squash only, wiki and projects off, machine account write, topics lua, world-of-warcraft, wow-addon, jig-boltgrip-toolkit, description "A World of Warcraft Forever addon for <what>."
- Grouping: TOC Category (present), shared settings page (present), GitHub topic (with the repo), README line (present).
- Conventions already met: GPL-3.0, AGENTS.md + one-line CLAUDE.md, `.pkgmeta` ignores repo-only files, luacheck reports global writes, troubleshooting commands in chat help only.

## Copied or custom

- Lure table (6 lures: ID, bonus, required skill) from another addon `Data.lua`, MIT; notice in `THIRD-PARTY-NOTICES.md`.
- `CAST_BAR_GAP` 12 px and close button size 24: by eye, tune in game.
- `QUIET_SHARE` 0.2: the owner's "Lower, not mute"; tune by ear.
- Spell ID 7620 (Fishing on Forever), from another addon's table. No API names the Fishing spell; another addon also falls back to 7620.
- TOC icon `Interface\Icons\Trade_Fishing`: not in the UI source; verify it shows in the AddOns list.

## In-game checks (build 71037)

1. AddOns list shows Tackletron under Jig Boltgrip's Toolkit with its icon; no Lua errors on login (`/console scriptErrors 1`).
2. Settings → AddOns → Jig Boltgrip's Toolkit → Tackletron shows the Key row; binding a key there also shows under Keybindings → Jig Boltgrip's Toolkit as "Tackletron: cast and hook".
3. With a pole equipped, press the key: Fishing casts. If not, the `/cast` macro path failed; try `type=spell`.
4. With Enable Interact Key **off** in Controls, press the key at the splash: the catch is hooked and looted. Controls still shows it off afterwards, and after `/reload`.
5. With Enable Interact Key **on**: same result; still on afterwards.
6. Bobber at the far edge of cast range: does the key hook it? `/tackletron status` shows `SoftTargetInteractRange`; if the bobber is out of range, that is the first friction item (another addon raises it to 30).
7. Cast, then get attacked: the key stops hooking in combat (expected); after combat with the line still out, it hooks again.
8. Cast on Key Down on and off (`ActionButtonUseKeyDown`): one press gives one cast, never two.
9. Run another addon or another addon alongside: note any binding clash.
10. No pole equipped, pole in bags: first press equips it (`/equipslot` with bag and slot); second press casts. Two poles: the higher item level is chosen.
11. Press right after casting, before the bobber lands: nothing happens (guard), even with an NPC or mob targeted.
12. After "Your fish got away!": `/tackletron status` shows a lure is wanted; the next press applies the best usable lure, the one after casts. In another zone, no lure. When the lure wears off: no glow until a fish gets away again.
13. Equip the pole: music, ambience and dialog drop; unequip: they come back. Move the music slider while fishing, then unequip: your new value stays. `/reload` while fishing, then check the Sound page shows your original volumes.
14. Eat a fishing food: does `GetProfessionInfo`'s modifier rise? (`/dump GetProfessionInfo(select(4, GetProfessions()))`). Not used yet; answers the food question.
15. If the game shows a "skill not high enough" style message while fishing, copy its exact text (owner remembers one).
16. Equip a pole: the button appears above the cast bar showing Fishing and your key; move the cast bar in Edit Mode and the button follows; with "lock to player frame" too. Hover: Fishing tooltip.
17. Cast: Blizzard's interact icon shows over the bobber once targeted; after the cast, Accessibility → Interact Key Icons shows your original choice.
18. Close button after the key equipped the pole: your weapons (and off hand) come back; the button hides. Close with the pole put on by hand: button hides until the pole comes off.
19. Click the button with the mouse while the line is out: nothing happens.
20. Equip the pole by hand from the bags, then press the close button: your weapons come back. Same with a one-hander plus off hand.
21. Close button while the line is out: the cast stops, then weapons come back.
22. Fish 20+ casts at the default interact range, casting at varied distances; read the out-of-range count in `/tackletron status`.
23. No Tackletron key: pole on, F casts with nothing in reach, talks to an NPC in reach, hooks with the line out; pole off, F is untouched; in combat with the pole on, F has its usual job.
25. After "Your fish got away!" with a lure in your bags: the button shows the lure and glows; one press applies it, the glow stops, the next press casts. With "Use a lure when fish get away" off: no glow, the key just casts.
24. First pole: the tip names F. Right-click the button: the options page opens on Tackletron and the tip never returns. Bind a key in the Key row: the button shows it, it equips the pole with none in hand, and F is left alone.

## Known gaps

- If the channel starts in combat, the override is not set (protected); a second press does nothing (the macro is emptied after each press), so hook with the mouse or an Interact Key.
- Whether `C_CVar.SetTempCVar` on `SoftTargetInteract` or sound CVars is allowed in combat, and whether temp values really stay out of the saved config, is untested.
- Any soft-targeted GameObject (an herb or chest near the water) counts as the bobber; the bobber's object ID on Forever is unmeasured.
- Lure-needed zones last for the session only; after a reload one more fish gets away first.
- Lure table covers six Classic lures; Forever-only lures, if any, are not in it.
- Swap back: the close button covers it; "modifier magic" on the key not built. Two copies of one weapon may equip the wrong copy (item IDs).
- Holder hidden or shown only out of combat; equipping a pole in combat shows the button after combat.

## Owner decisions on gear, lure, sound (2026-11-23)

- Gear: "Pole only to start, not everyone will use equipment manager".
- Swap back: open. "Needed to think about it, but we might open a frame and on close will the gear again. I reed to think on it. Feels like modifier magic can do it".
- Lure need: "There's also a skill level isn't high enough message we could use. We're need to be rough skill, like adding 50 lure, is it enough?" Neither another addon nor another addon watches a skill-too-low message; both watch `ERR_FISH_ESCAPED` (and another addon `ERR_FISH_NOT_HOOKED`, a timing miss). Built on `ERR_FISH_ESCAPED` until the owner's message is captured in game.
- Sound: "Lower, not mute".

## Research: gear, lure, sound, key (2026-11-23)

Owner's asks: easy keybinding; hooking into other events; one tap cast, one tap catch; sound with only the splash; lures only when needed; food buffs. Owner's priorities: "easy swap for gear, lure only if needed and sound".

Sources: Forever UI source (Gethe `forever`, commit 734f065); another addon (MIT, another addon, commit 5c5ad64); another addon 0.9.224 (ARR, read locally, not copied); another addon (MIT).

| Topic | Finding |
|---|---|
| Smart key | One secure button can do the next needed step: in `PreClick` (out of combat) set `type=macro` and the macrotext to equip, lure or cast (another addon Cast.lua:30-50). |
| Gear | Blizzard's Equipment Manager exists on Forever (`Camelot/PaperDollFrame.lua:101`, `EquipmentManagerPane`); `C_EquipmentSet` API present; `/equipset` is a secure macro command. another addon reads sets (Systems.lua:1169). another addon instead equips the best pole by a copied bonus table and `/equipslot 16 item:<id>`, saving weapons to swap back. Poles are detectable without data: `Enum.ItemWeaponSubclass.Fishingpole` = 20. |
| Lure state | `C_PaperDollInfo.GetTemporaryEnchantmentInfo(INVSLOT_MAINHAND)` or `GetWeaponEnchantInfo()` (another addon Core.lua:75-85). Apply: macro `/use item:<lure>` then `/use 16` (another addon Gear.lua:82; another addon Systems.lua:607). |
| Lure "needed" | Two ways. Zone table: another addon ships Classic zone skill values by enUS zone name, Forever zones estimated (Data.lua:35-64). Event: `ERR_FISH_ESCAPED` ("Your fish got away") arrives as a UI error or info message (another addon Stats.lua:83-85; another addon Core.lua:2450 also watches `ERR_FISH_NOT_HOOKED`). Lures: no API lists them; another addon keeps an ID/bonus table (Data.lua:14-21). |
| Food buffs | Fishing skill reads as rank plus modifier (`C_SkillInfo.GetSkillLineInfoByID(356)` or `GetProfessionInfo`); food should show in the modifier (unverified). With escape-based lure timing, food needs no handling. |
| Sound | Splash is a sound effect; CVars cannot single it out. Prior art: SFX on and full, music, ambience and dialog down while fishing (another addon Core.lua:1674-1700; another addon, another addon). another addon saves originals in saved variables and restores at login after a crash (CVars.lua). `MuteSoundFile` is not in Forever's source or API docs (untested). |
| Key safety | `INTERACTTARGET` runs `C_PlayerInteractionManager.InteractUnit("anyinteract")` (Bindings_Camelot.xml:1140). Pressed before the bobber is soft-targeted, it can act on the current target (another addon Cast.lua:108-112 warns about this). `PLAYER_SOFT_INTERACT_CHANGED` gives the soft target's GUID; a GameObject GUID means the bobber (another addon Cast.lua:101-105). another addon routes early presses to an inert guard button. |
| Range | another addon sets `SoftTargetInteractRange` 60 and `Arc` 2; another addon raises range to 30 (Core.lua:1411-1414). Default on Forever unmeasured; `/tackletron status` shows it. |

## Next

Owner's friction list, one item at a time (equip pole, apply lure come later). Repo, license already GPL-3.0; remote and CurseForge only on the owner's go.
