-- The route's rank stop for Fishing (Ranks.ForRoute through RouteData and RouteGuide): a Horde fisher
-- held at 225 is sent to Katoom the Angler, a trainer; an Alliance one to Nat Pagle's quest.
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")

T.case("Horde at 225: the cap rank is Katoom the Angler's; Alliance: Nat Pagle's quest", function()
	local w = RW.World{ side = "H", line = 356, skill = 225, max = 225 }
	local guide = w.RD.Build(356)
	T.ok(guide, "a Fishing guide")
	local rank = w.Guide.CapRank(guide, 225, 225)
	T.ok(rank, "held at 225: a rank lifts it")
	T.eq(rank and rank.kind, "trainer", "a trainer")
	T.eq(rank and rank.npcs and rank.npcs[1], 14740, "Katoom the Angler")
	T.eq(rank and rank.skill, 200, "learnable from 200")
	local a = RW.World{ side = "A", line = 356, skill = 225, max = 225 }
	local arank = a.Guide.CapRank(a.RD.Build(356), 225, 225)
	T.eq(arank and arank.kind, "quest", "Alliance: a quest")
	T.eq(arank and arank.quest, 6607, "Nat Pagle, Angler Extreme")
end)

return T.done()
