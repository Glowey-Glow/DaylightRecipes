-- What the market says of an item, read from Glowey's Recipes' one price pipeline (its API's
-- PriceInfo: the price in use now, its grade, the usual price (the 14-day median), the price at
-- Price Basis and how many days of the last 14 had a price). Profit keeps no price history of its own any more: Glowey's Recipes keeps one low a day
-- per item (its own scans, Daylight UI's daily lows, the picked addon's sightings) and, once, took
-- in the history this plugin kept before (DaylightRecipesProfitDB.market, read only by it, left
-- here untouched).
--   Signal    { days, need, now, usual, basis, basisHow, basisShort, trend, listed, grade, age } or nil
--   Takes     how many the market takes without the price giving way: a small guess, as sales
--             aren't known (a tenth of what's listed, 1 to 10; 1 when the count isn't known but a
--             price is (the owner's decision 2026-12-02, D4); 0 with no price)
-- Sales aren't in it: the game says nothing of them, and a count of listings that fell from one
-- scan to the next mixes sales with auctions that ran out or were taken down.
local _, ns = ...
if not ns.ok then return end

local Market = {}
ns.Market = Market
local R = ns.R

local floor, max, min = math.floor, math.max, math.min

-- Answers kept until prices or a setting change (R.Version).
local signals, signalsAt = {}, -1

function Market.Signal(itemID)
	local version = R.Version()
	if version ~= signalsAt then
		signals, signalsAt = {}, version
	end
	local kept = signals[itemID]
	if kept ~= nil then return kept or nil end
	local info = type(itemID) == "number" and R.PriceInfo(itemID) or nil
	if type(info) ~= "table" then
		signals[itemID] = false
		return nil
	end
	local out = { days = info.days or 0, window = info.window, need = info.need, now = info.price, usual = info.usual, basis = info.basis,
		basisHow = info.basisHow, basisShort = info.basisShort, listed = info.listed, grade = info.grade, age = info.age }
	if out.now and out.usual and out.usual > 0 then out.trend = (out.now - out.usual) / out.usual end
	signals[itemID] = out
	return out
end

local GUESS_SHARE, GUESS_MAX = 0.1, 10
function Market.Takes(itemID)
	local q = R.Listed(itemID)
	if type(q) == "number" and q > 0 then return max(1, min(GUESS_MAX, floor(q * GUESS_SHARE))) end
	-- (How many are up isn't known (DaylightMogul, a price addon that doesn't say): 1, while it has
	-- a price that may be shown.)
	if R.Price(itemID) then return 1 end
	return 0
end
