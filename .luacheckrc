-- Lint for the client's Lua 5.1; embedded libraries are linted by their own authors.
-- `globals` lists the only globals the addon sets; add each game global it reads to `read_globals`.
std = "lua51"
exclude_files = { ".claude", "Libs/JigBoltgripToolkit", "Libs/AceLocale-3.0", "Libs/LibStub" }
globals = { "TackletronDB", "TackletronCharDB", "SlashCmdList", "SLASH_BOLTGRIP1", "BINDING_HEADER_JIGBOLTGRIPTOOLKIT" }
max_line_length = false
ignore = { "21./self", "212" }
read_globals = {
	"ALWAYS", "AUDIO_LABEL", "LOW", "QuestDifficultyColors", "strlower", "BUFF_DURATION_WARNING_TIME", "BUFF_WARNING_TIME", "DEFAULT_AURA_DURATION_FONT", "HIGHLIGHT_FONT_COLOR",
	"SecondsToTimeAbbrev", "BACKPACK_CONTAINER", "bit", "GetBottomManagedFrameContainer", "C_AddOns", "CVarCallbackRegistry",
	"C_Container", "C_CVar", "C_Item", "C_Map", "C_MapExplorationInfo",
	"C_GamePad", "C_PaperDollInfo", "C_PetInfo", "C_Secrets", "C_SkillInfo", "C_Spell", "C_SpellBook", "C_TooltipInfo",
	"C_UnitAuras", "ClearOverrideBindings", "COMBAT_LABEL", "CooldownFrame_Clear",
	"CooldownFrame_Set", "CreateAtlasMarkup", "CreateKeyChordStringUsingMetaKeyState", "CreateFrame", "CreateMinimalSliderFormatter", "Enum",
	"EventRegistry", "EventUtil", "FISHING", "FormatPercentage", "GamepadMainActionBarFrame", "GamepadMode",
	"GameTooltip", "GameTooltip_AddBlankLineToTooltip",
	"GameTooltip_AddHighlightLine",
	"GameTooltip_AddInstructionLine", "GameTooltip_AddNormalLine", "GameTooltip_Hide",
	"GameTooltip_SetDefaultAnchor", "GameTooltip_SetTitle", "GetBindingAction", "GetBindingKey", "GetBindingText", "GetBuildInfo", "GetCVar", "GetCVarBool",
	"GetCurrentKeyBoardFocus", "GetCursorInfo", "GetCVarDefault", "GetGameMessageInfo", "GetInventoryItemID", "GetNumLootItems", "GetSubZoneText", "GetTime", "HUD_EDIT_MODE_RESET_POSITION", "HUD_EDIT_MODE_REVERT_CHANGES", "HUD_EDIT_MODE_SETTING_ACTION_BAR_ICON_SIZE", "InCombatLockdown", "InputIconTextureSetUtility", "IsBindingForGamePad",
	"INVSLOT_MAINHAND", "INVSLOT_OFFHAND", "IsFishingLoot", "IsKeyDown", "IsMounted", "IsPlayerMoving", "IsSwimming",
	"Item", "LibStub", "MinimalSliderWithSteppersMixin", "NEVER", "NORMAL_FONT_COLOR", "NUM_BAG_SLOTS",
	"PET_DISMISS", "PlayerCastingBarFrame", "RegisterStateDriver", "SecureHandlerWrapScript",
	"SetOverrideBinding", "SetOverrideBindingClick", "SetUnitCursorTexture", "SettingsPanel", "SHOW", "SLASH_CAST1",
	"SLASH_EQUIP_TO_SLOT1", "SpellIsTargeting", "SpellStopCasting", "SLASH_STOPCASTING1", "SLASH_USE1", "Spell", "SPELL_FAILED_LOW_CASTLEVEL",
	"tCompare", "tContains", "tostringall", "UIParent", "UnitCanAttack", "UnitCastingInfo", "UnitChannelInfo", "UnitExists", "UnitGUID",
	"UnitHasLootInteraction", "UnitIsGameObject", "UnitIsInInteractRange", "UnitIsInteractable", "UnitIsUnit",
	"UnitLevel", "UnitOnTaxi",
}
-- The offline tests stand in for the client, so they set and read its globals on purpose.
files["tests"] = { std = "+busted", ignore = { "111", "112", "113", "121", "122" } }
