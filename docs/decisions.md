# Design decisions

Why the code is the way it is, with the owner's words and the dates they were given. Moved out of code comments, which keep only the reason. Each heading names where the comment sat at commit 55ea658.

## Core.lua:16-24
Secure button the binding presses. "AnyDown", "AnyUp" lets SecureActionButton follow the player's
Cast on Key Down setting (ActionButtonUseKeyDown, SecureTemplates.lua). Every step is a macro:
another addon notes the spell attribute may not cast Fishing on this client, and Forever blocks
equipping from addon code (another addon Gear.lua), so equip and lure go through /equipslot and /use.
It is also the visible button above the cast bar (UI.lua), so it carries Blizzard's action button
look; a CheckButton because ActionButtonTemplate is one. SecureActionButtonTemplate comes last:
templates apply in order, and ActionButtonTemplate's FlyoutButtonTemplate sets its own OnClick
(Flyout.xml), which would replace the secure click and make the button do nothing. Blizzard names
this "barebones combo of ActionButtonTemplate + SecureActionButtonTemplate" (ActionButton.lua:1668).
## Core.lua:66-67
Owns the hook override. Combat clears it in the restricted environment, where insecure code cannot
(another addon's double-click owner does the same).
## Core.lua:69-72
Combat with the pole in hand: the fishing button's next press puts the weapons back, from the default
key too, then every key has its usual job again (owner 2026-11-25, option B, with a setting). The
macro and keys are left on the owner out of combat (ApplyBindings), as only restricted code can
change the button once combat starts.
## Core.lua:76-78
States: "armed" in combat with a pole equipped (from the start of the fight, or put on during it),
"combat" in combat without one, "peace" otherwise. Equipping a pole mid-fight arms the swap too
(owner 2026-11-25: "I attacked a mob, equipped my pole and was stuck in a weird inbetween").
## Core.lua:115-117
The row can't be hidden by insecure code in combat; without this it stays until the fight ends
(owner 2026-11-25: "the fishing panel also stayed until combat was over"). Shown again after
combat if the pole is on (ns.RefreshButton).
## Core.lua:142-147
Temporary CVars, never saved (C_CVar.SetTempCVar), undone with RemoveTempCVar as Blizzard's gamepad
code does (Blizzard_Gamepad/Core.lua), so players need not change a setting:
while a pole is equipped, soft interact for keyboard and mouse, so the Interact Key action reaches the
bobber (Enable Interact Key is off by default, Controls.lua);
while the line is out, Blizzard's interact icon for game objects (Accessibility's Interact Key Icons),
which marks the bobber.
## Core.lua:185-186
With no Tackletron key of their own, players fish with this key while a pole is equipped, as
another addon does with F (owner chose F, 2026-11-23).
## Core.lua:189-192
The keys that fish: Tackletron's own binding, which is always active; with none bound, the default
key while a pole is equipped. One setting, the binding, as Blizzard's Interact Key and Extra Action
Button have (owner 2026-11-23: "Use f when a rod is equipped and supercede the key"). Read with
Tackletron's overrides cleared, since an override hides a key from GetBindingKey's action.
## Core.lua:202-207
Points every fishing key at the right action, out of combat:
line out: the Interact Key action when the bobber is targeted, otherwise the inert guard;
otherwise the default key presses Tackletron's button, whatever is in reach (owner 2026-11-23, after
F targeted nearby players: "With a pole we need it to only fish"). Own keys are bound to the button
already.
In combat the secure owner has dropped every override, so the default key has its usual job.
## Core.lua:242-243
Measurement for the range question (owner: "Measure first"): casts this session, and casts whose
bobber never became the soft target, i.e. landed out of Interact Key range.
## Core.lua:324-324
After combat, the secure owner has dropped the overrides; put them back.
## Voice.lua:4-7
Every chat line Tackletron says, as a noise and a report: the library prints "Boltgrip's Tackletron
<noise>. <report>" (lib:Say). Read the toolkit's docs/standards.md, "Voice", before adding one. The
noise has no end mark; each beat of the report ends in "!". Owner 2026-11-25: "Boltgrip's Tackletron
starts whirring and beeping. Hostile contact detected! Pole retraction functionality engaged."
## Gear.lua:16-20
Zones (uiMapID) where a fish got away since the last lure went on. One lure answers it: the mark is
cleared when a lure lands on the pole, so after it wears off nothing is suggested until a fish gets
away again (owner 2026-11-23: "add one once when we see the error and wait for the trigger again").
A fish that gets away with a lure on marks the zone again, so the next lure is suggested when this
one wears off. Kept for the session only.
## Gear.lua:84-90
Food that raises Fishing, best first: bonus = Fishing gained, level = level needed to eat it. No API
says what a food's buff gives, and its use text can't be matched across languages (owner 2026-11-23:
"That doesn't work for locales, we need to use game data"), so the list comes from Blizzard's data
tables for build 1.60.1.71037 (wago.tools DB2): SpellEffect rows with the skill aura (30) on Fishing
(356) give the Well Fed buff 1249521; the use spells that trigger it, through ItemEffect and
ItemXItemEffect, give the items; levels from ItemSparse. Amounts are the ones the owner's client
printed for the same six items.
## Gear.lua:149-151
Remember the weapons in hand whenever no pole is, so the leave arrow can put them back however the
pole went on, by the key or by hand (another addon re-equips either way; owner: "open a frame and
on close will the gear again").
## Gear.lua:172-178
Combat with the pole on: put the weapons back with no key press, in the moment before combat lockdown
starts, when the game still allows an addon to equip weapons ("Combat lockdown begins after the
PLAYER_REGEN_DISABLED event fires", warcraft.wiki.gg API_InCombatLockdown). Classic Fishing
Companion, another addon Utilities and fishingkit-reworked do the same; the "item:ID" form is the
one fishingkit-reworked found to work in combat. Not while the line is out, where the swap would cut
the cast; the fishing key still swaps then (Core.lua). Owner 2026-11-25: "Auto swap, key as fallback".
Returns true when it asked for the swap.
## Gear.lua:252-254
Forever refuses the cast below a zone's minimum with the game's "Skill not high enough"
(SPELL_FAILED_LOW_CASTLEVEL, no number in it; seen 2026-11-25 at Theramore Isle, skill 28+25),
where the emulators let the cast land. With the pole on, that is the fishing cast.
## Gear.lua:263-264
Said once, when the mark is new, and only where the next press changes: the setting is
When a Fish Gets Away and a lure is in the bags (owner 2026-11-25).
## Zones.lua:4-13
What Tackletron has seen of each zone's fishing level, learned from hooks (owner 2026-11-25: "Learn
first, share later"). The game keeps zone levels on the server; the client has no table of them.
On Classic-era rules as rebuilt by the emulators (vmangos GameObject.cpp, case
GAMEOBJECT_TYPE_FISHINGNODE), a catch at effective skill s means the zone's minimum is at most s, and
an escape means its no-escape level is above s. Kept as facts, never guessed into a level:
TackletronDB.zoneFishing[uiMapID] = { minCatch, minLanded, maxEscape, maxRefused, hooks = { [bucket] = { catches, escapes } } },
skill in 5-point buckets so the counts can later be pooled between players. The server looks a
subzone's own level up first, then the zone's (same emulator code), so each hook is kept twice: under
the zone's uiMapID and under the subzone's area ID, read by position as Recipe Vacuum does
(C_MapExplorationInfo.GetExploredAreaIDsAtPosition), in TackletronDB.areaFishing.
## Zones.lua:122-130
The fishing levels the player sees, by the "Fishing Sources" cards (owner 2026-11-25: "One setting,
like Recipe Vacuum", default "Include Community Data"): only what this player has seen, or that plus
the community's table (Data/FishingLevels.lua, generated), always marked as expected and replaced by
what is seen. Shared data from other players is the next step and will sit between the two.
The toolkit's source levels and cards (lib.SOURCE_LEVEL, lib:SourceCards), shared with Recipe Vacuum's
"Recipe Sources" (owner 2026-11-25: "We need to follow the card style and how vacuum does it"). Friends
(shared fishing levels) has no text until sharing is built, so its card is left out. Worded as
Recipe Vacuum's cards are (its Core.lua ns.levelText): "Tracks only what you see for yourself.",
"Also tracks ...".
## Zones.lua:136 (trailing)
openings = false, -- owner 2026-11-25: "Game terms, no range opening"
## Zones.lua:142-144
Forever refuses the cast below base - 4, the first skill with a catch chance above zero (WCLBox's
Forever fishing page lists "From 51 / 126 / 201 / 326"; it fits every refusal and landed cast seen
2026-11-25). Unverified at the edge.
## Zones.lua:163-165
Where the base sits by the escape rate: catch chance is skill - base + 5 percent (emulator rule), so
many escapes mean the skill is close to the minimum (owner 2026-11-25: "If fish get away, it's also a
good signal we're close to the lower bound").
## Sound.lua:1-4
While a pole is equipped, music, ambience and dialog play lower, so the bobber's splash stands out.
The splash is a sound effect, which no setting can single out; lowering the rest is what Forever
Fishing, another addon and another addon do. Temporary CVars are never saved (C_CVar.SetTempCVar), so a
crash or disconnect can't leave saved volumes lowered.
## Sound.lua:7-7
Share of each volume kept while fishing (owner: "Lower, not mute").
## Sound.lua:46-47
Not during combat lockdown: CVar changes from addon code then are a likely source of taint for
Blizzard's action bars (standards review 2026-11-25); they wait for the fight to end.
## UI.lua:3-6
icon and the key on it, the way action buttons show theirs (ActionButton.lua UpdateHotkeys). It sits
where the cast bar appears, so it follows wherever Edit Mode puts the bar. The leave arrow beside it puts the remembered weapons back.
The button and leave arrow are secure, so showing and hiding waits until combat ends. A first-time
tip names the key.
## UI.lua:17-24
In its default spot the cast bar is one of Blizzard's bottom managed frames: the container places it
only while it shows and lets it go when it hides (ManagedFrameSystem.lua AddManagedFrame and
RemoveManagedFrame), so anchoring to it made the button jump after every cast. Instead the button is
pinned where the bar appears: read each time the bar shows, after Blizzard's layout (HookScript runs
after the bar's own OnShow), and saved so the next login starts there. Until the first cast ever,
it sits on top of the container the bar shows in (its layoutParent): a hidden managed bar has no
points, so anything anchored to it isn't drawn (owner: "On reload with the pole equipped the frame
is gone").
## UI.lua:110-112
Blizzard's leave button, the red arrow that leaves a vehicle or taxi (VehicleLeaveButton.xml: same
size, textures and highlight), beside the fishing button; secure so its click can equip (owner
2026-11-23: "The x is weird in the icon", chose "Leave-vehicle arrow").
## UI.lua:115-117
Centered on the button: lining up the bottoms left the smaller arrow sitting low (owner's
screenshot, "It's not aligned"). Anchored to the button itself, a frame: a protected frame cannot
anchor to a texture such as the button's icon ("Cannot anchor protected frames to regions").
## UI.lua:139-140
In combat the row is hidden by the secure owner once the arrow is clicked (Core.lua), as insecure code
can't hide it until the fight ends.
## UI.lua:162-166
Small action buttons left of the fishing button for the best lure and the best Fishing food in the
bags, each with its count, shown when there is one (owner 2026-11-23: "show the highest bait in s
square if you have some, snd the food"). Clicking uses the item, whether or not it is needed; the
key never eats, since eating means sitting for ten seconds. Anchored frame to frame: a protected
frame cannot anchor to a texture.
## UI.lua:194-197
Right-click the lure steps through when the key uses it: always, when fish get away, never. Shown
the way the pet bar shows autocast (PetActionBar.lua, the template's own AutoCastOverlay): corner
marks while the key may use it, circling lights for always. The change is said in chat (Voice.lua).
Left-click still uses the lure.
## UI.lua:228-235
Out of combat only: the squares are secure. Macros are kept filled in, so they still work in combat.
Each shown square sits left of the one before it, the lure nearest the fishing button.
The lure square also stays while a lure is on the pole and none is left in the bags, so its time left
and the lure setting stay in reach (owner 2026-11-25: "The bauble used my last one, so I don't see a
timeout"). It is then dimmed with a count of 0, as an action button shows an item you have run out of
(ActionButton.lua, icon vertex color 0.4). Its icon is the enchantment's own, as the buff frame shows
it (owner 2026-11-25: "the icon shows as a buff, and can be matched to the pole"); a stand-in lure's
icon if the client gives none.
## UI.lua:274-277
A lure on the pole or Well Fed from Fishing food shows on its square as the time left: the action
button's own cooldown sweep and countdown (owner 2026-11-23: "We should probably show the buff is
applied somehow? Same with the lure"). The client gives a lure's time left but not its length, so the
sweep starts from when the lure is first seen.
## UI.lua:305-308
The first time a pole is in hand: one Blizzard tutorial tip on the button, naming the key that
fishes, so F is never taken over unannounced. Shown until the player closes it or opens the options
by right-clicking. A plain white sentence, worded like Blizzard's own tips ("Right-click to favorite a
toy. Favorite toys are pinned to the first page.", the Toy Box's).
## UI.lua:321-322
A frame later: shown during login, the tip measured its text before the font was ready and
cut off the last line (owner's screenshot).
## UI.lua:338-341
Combat with the pole still in hand: one tip on the leave arrow, which still works in combat (owner
2026-11-23, in game: "Swapping in combat works, we need to notify though, maybe with the tip on
exit?"). Shown while combat lasts and the pole is on; gone when either ends. HelpTip frames are not
protected, so they may show and hide in combat.
## UI.lua:354-355
Once the weapons have gone back mid-fight, by key or arrow, the player knows how; the tip stops
for good, as the game's tutorial tips do (owner 2026-11-25: "Until you've used it").
## UI.lua:359-360
Said once per combat; the tip can come back in the same fight if the pole goes on again (owner
2026-11-25: "should we also have the bot alert in chat ... only once per combat").
## UI.lua:382-383
Always Fishing's icon, unmarked: the line being out shows only on the cast bar below (owner chose
"Nothing").
## UI.lua:390-394
A needed lure is marked on its own square, with the template's steady NewActionTexture frame, which
Blizzard shows on a newly added action (ActionButton.lua UpdateHighlightMark); not the animated
spell alert (owner 2026-11-23: "The glow is pretty annoying though, can it just be highlighted",
then "we need the bauble to glow when it's needed, and then auto apply based on the setting").
Marked whether or not the key applies lures; the setting only decides that.
## UI.lua:412-414
An automatic swap lands after combat lockdown starts, when the row can no longer be hidden; hide
it now, while it still can be (owner 2026-11-25: "it left the fishing window open still"). It
comes back after the fight if the pole is still on.
## Settings.lua:76-79
The page is built by the toolkit from this table, so every toolkit addon's page looks the same
(toolkit docs/standards.md, "Options"), in the toolkit's order: sources, the addon's own features,
then Blizzard-named sections in Blizzard's order (owner 2026-11-25: "Sources first"). The key binding row is Blizzard's own, as the Controls page
shows the Interact Key.
## Troubleshooting.lua:41-43
Temporary research aid (owner 2026-11-23: "we need to research a way to get it"): what the client
reports for each usable consumable in the bags, to find game data that marks a lure or a Fishing
food without a list. Remove once detection is settled.
