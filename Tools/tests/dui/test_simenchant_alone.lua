-- luacheck: ignore 111 112 113 121 122 131 142 143 (the game stand-in's globals, set and read here)
-- daylightui: none
-- geometry: real
-- test_simenchant.lua without Daylight UI, on GloweyLib's own look.
return assert(loadfile(ADDON_ROOT .. "/Tools/tests/dui/test_simenchant.lua"))()
