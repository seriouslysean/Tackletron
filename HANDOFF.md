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

## Copied or custom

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

## Known gaps

- If the channel starts in combat, the override is not set (protected), so a second press recasts instead of hooking.
- Whether `C_CVar.SetTempCVar` on `SoftTargetInteract` is allowed in combat is untested.

## Next

Owner's friction list, one item at a time (equip pole, apply lure come later). Repo, license already GPL-3.0; remote and CurseForge only on the owner's go.
