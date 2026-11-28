-- Lint on the client's Lua (5.1); vendored LibStub and AceLocale are not ours. Reading WoW's API globals is not
-- reported (113); writing a global is. The only globals Tackletron sets are its saved options, its
-- buttons, its binding name and the toolkit's binding header and slash commands.
std = "lua51"
exclude_files = { "Libs/LibStub", "Libs/AceLocale-3.0", "Libs/JigBoltgripToolkit" }
globals = { "TackletronDB", "TackletronCharDB", "SlashCmdList", "SLASH_BOLTGRIP1", "BINDING_HEADER_JIGBOLTGRIPTOOLKIT" }
max_line_length = false
ignore = { "113", "21./self", "212" }

-- The offline tests stand in for the client, so they define its globals on purpose.
files["tests"] = { std = "+busted", ignore = { "111", "112", "121", "122", "211", "212", "213", "542" } }
