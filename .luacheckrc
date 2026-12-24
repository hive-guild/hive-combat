std = "lua51"
max_line_length = 180
self = false
files["HIVECombat"] = {
    globals = { "HIVECombatDB", "SLASH_HIVECOMBAT1", "SLASH_HIVECOMBAT2", "SlashCmdList",
        "HIVECombat_OnAddonCompartmentClick", "HIVECombat_OnAddonCompartmentEnter", "HIVECombat_OnAddonCompartmentLeave", "GameTooltip" },
    read_globals = {
        "CreateFrame", "UIParent", "GetTime", "C_Timer", "C_NamePlate", "C_Spell", "C_UnitAuras", "C_CombatText", "C_Item", "C_CombatLog", "IsInInstance", "C_CVar", "ReloadUI",
        "Enum", "IsInGroup", "IsInRaid", "GetNumGroupMembers", "UnitClass", "UnitAffectingCombat", "BreakUpLargeNumbers", "GameFontNormalLarge", "issecretvalue", "CreateColor",
        "GetLocale", "GetPhysicalScreenSize", "C_AddOns", "C_StringUtil", "C_Secrets", "C_Texture", "CustomAuraContainerAuraProcessingPolicy", "PlaySound", "PlaySoundFile", "UISpecialFrames", "InCombatLockdown", "hooksecurefunc", "Settings", "SettingsPanel", "HideUIPanel",
    },
}
files["tests"] = { max_line_length = false, globals = { "arg" }, read_globals = { "setfenv", "loadfile", "unpack" } }
files["HIVECombat/Locale.lua"] = { max_line_length = false }
