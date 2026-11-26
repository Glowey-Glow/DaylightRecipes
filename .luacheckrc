-- luacheck config: run `luacheck .` from this folder.
std = "lua51"
max_line_length = false
exclude_files = { ".release/", "Tools/" }
ignore = { "212/_.*", "213/_.*" }

globals = { "DaylightRecipesProfitDB" }

read_globals = {
	"DaylightRecipes", "CreateFrame", "C_Timer", "time", "wipe", "geterrorhandler", "debugprofilestop",
}
