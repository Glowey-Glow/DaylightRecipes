-- What the market says of an item, read from Glowey's Recipes' one price pipeline (its API's
-- PriceInfo: the price in use now, its grade, the usual price and how many days the last week had a
-- price). Profit keeps no price history of its own any more: Glowey's Recipes keeps one low a day
-- per item (its own scans, Daylight UI's daily lows, the picked addon's sightings) and, once, took
-- in the history this plugin kept before (DaylightRecipesProfitDB.market, read only by it, left
-- here untouched).
--   Signal    { days, now, usual, trend, listed, grade, age } or nil
--   SellPrice the lower of the price now and the usual price (the sale Glowey's Recipes' Worth uses)
--   Takes     how many the market takes without the price giving way: a small guess, as sales
--             aren't known (a tenth of what's listed, 10 at most, 0 when nothing says)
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
	local out = { days = info.days or 0, now = info.price, usual = info.usual, listed = info.listed,
		grade = info.grade, age = info.age }
	if out.now and out.usual and out.usual > 0 then out.trend = (out.now - out.usual) / out.usual end
	signals[itemID] = out
	return out
end

-- The lower of the price now and the usual one; the price now while there's no usual price. nil
-- with no price that may be shown.
function Market.SellPrice(itemID)
	local s = Market.Signal(itemID)
	if not (s and s.now) then return nil, s end
	if s.usual then return min(s.now, s.usual), s end
	return s.now, s
end

local GUESS_SHARE, GUESS_MAX = 0.1, 10
function Market.Takes(itemID)
	local q = R.Listed(itemID)
	if type(q) == "number" and q > 0 then return max(1, min(GUESS_MAX, floor(q * GUESS_SHARE))) end
	return 0
end
