-- Lint for the client's Lua 5.1; embedded libraries are linted by their own authors.
-- `globals` lists the only globals the addon sets; add each game global it reads to `read_globals`.
std = "lua51"
exclude_files = { "Libs/JigBoltgripToolkit", "Libs/AceLocale-3.0", "Libs/LibStub" }
globals = { "TackletronDB", "TackletronCharDB", "SlashCmdList", "SLASH_BOLTGRIP1", "BINDING_HEADER_JIGBOLTGRIPTOOLKIT",
	"Tackletron_OnAddonCompartmentClick", "Tackletron_OnAddonCompartmentEnter", "Tackletron_OnAddonCompartmentLeave" }
max_line_length = false
ignore = { "21./self", "212" }
read_globals = {
	"ALWAYS", "AUDIO_LABEL", "BACKPACK_CONTAINER", "BANK_TAB_TOOLTIP_CLICK_INSTRUCTION", "bit", "BottomManagedFrameContainer", "C_AddOns",
	"C_Container", "C_CVar", "C_InputInterfaceStyle", "C_Item", "C_Map", "C_MapExplorationInfo",
	"C_PaperDollInfo", "C_PetInfo", "C_SkillInfo", "C_Spell", "C_SpellBook", "C_TooltipInfo",
	"C_UnitAuras", "ClearOverrideBindings", "CLOSE", "COMBAT_LABEL", "CooldownFrame_Clear",
	"CooldownFrame_Set", "CreateFrame", "debugprofilestop", "Enum",
	"EventRegistry", "EventUtil", "FISHING", "GamepadMainActionBarFrame", "GamepadMode",
	"GamepadSharedUtility", "GameTooltip", "GameTooltip_AddBlankLineToTooltip",
	"GameTooltip_AddColoredLine", "GameTooltip_AddErrorLine", "GameTooltip_AddHighlightLine",
	"GameTooltip_AddInstructionLine", "GameTooltip_AddNormalLine", "GameTooltip_Hide",
	"GameTooltip_SetDefaultAnchor", "GameTooltip_SetTitle", "GetBindingKey", "GetBindingText", "GetBuildInfo", "GetCVar", "GetCVarBool",
	"GetCVarDefault", "GetGameMessageInfo", "GetInventoryItemID", "GetSubZoneText", "GetTime", "GREEN_FONT_COLOR",
	"hooksecurefunc", "InCombatLockdown", "InputIconTextureSetUtility", "IsBindingForGamePad",
	"INVSLOT_MAINHAND", "INVSLOT_OFFHAND", "IsFishingLoot", "IsKeyDown", "IsMounted",
	"issecurevariable", "Item", "ItemLocation", "LibStub", "NEVER", "NORMAL_FONT_COLOR", "NUM_BAG_SLOTS",
	"PlayerCastingBarFrame", "RED_FONT_COLOR", "RegisterStateDriver", "SecureHandlerWrapScript",
	"SetOverrideBinding", "SetOverrideBindingClick", "SETTINGS_KEYBINDINGS_LABEL", "SHOW", "SLASH_CAST1",
	"SLASH_EQUIP_TO_SLOT1", "SLASH_STOPCASTING1", "SLASH_USE1", "Spell", "SPELL_FAILED_LOW_CASTLEVEL",
	"tCompare", "tostringall", "UIParent", "UnitCanAttack", "UnitChannelInfo", "UnitExists", "UnitGUID",
	"UnitHasLootInteraction", "UnitIsGameObject", "UnitIsInInteractRange", "UnitIsInteractable",
	"UnitLevel",
}
-- The offline tests stand in for the client, so they set and read its globals on purpose.
files["tests"] = { std = "+busted", ignore = { "111", "112", "113", "121", "122" } }
