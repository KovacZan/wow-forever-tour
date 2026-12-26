-- What drops sell for: the price you typed, or the one Auctionator saw at your auction house, or the one of the website.
local _, ns = ...

local seen, age = {}, {} -- from Auctionator, by goods id: gold, and days since it saw the price

--- Ask a function of Auctionator. It raises an error for everything it doesn't like, and that must not stop a plan.
local function ask(name, ...)
  local api = Auctionator and Auctionator.API and Auctionator.API.v1
  if not api or not api[name] then return nil end
  local ok, v = pcall(api[name], ns.NAME, ...)
  if ok and type(v) == "number" then return v end
end

--- Auction prices by goods id, for the planner. What is missing has the price of the website.
function ns.Market()
  local out = {}
  for _, g in ipairs(ns.Data.goods) do out[g.id] = ns.db.market[g.id] or seen[g.id] end
  return out
end

--- Price of a good without yours, where it is from ("auctionator" or "website"), and how many days ago Auctionator saw it.
function ns.Offer(good)
  if seen[good.id] then return seen[good.id], "auctionator", age[good.id] end
  return good.price, "website"
end

--- Auctionator has a price for at least one of the goods.
function ns.HasAuctions() return next(seen) ~= nil end

--- Look at Auctionator's prices again, and plan again if one of them is new.
local function read()
  local changed = false
  for _, g in ipairs(ns.Data.goods) do
    local copper = ask("GetAuctionPriceByItemID", g.item)
    -- In whole silver, but never for nothing.
    local gold = copper and copper > 0 and math.max(1, math.floor(copper / 100 + 0.5)) / 100 or nil
    if gold ~= seen[g.id] then seen[g.id], changed = gold, true end
    age[g.id] = gold and ask("GetAuctionAgeByItemID", g.item)
  end
  if not changed then return end
  ns.Fire("settings")
  -- Nobody looked at a plan yet: the first one will have the new prices.
  if ns.plan or ns.busy then ns.Replan() end
end

ns.On("ready", function()
  read()
  -- After every scan of the auction house.
  ask("RegisterForDBUpdate", read)
end)
-- Auctionator may open its prices later than this addon starts.
ns.Game("PLAYER_ENTERING_WORLD", read)
