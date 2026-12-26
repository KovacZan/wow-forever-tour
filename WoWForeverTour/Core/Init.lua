-- The start: events, saved settings, and the plan everything else shows.
local ADDON, ns = ...
local P = ns.Planner

ns.NAME = "WoW Forever Tour" -- as in the TOC file

-- ------------------------------------------------------------------ messages between the files

local listeners = {}
--- Call `fn` whenever `name` is fired: "ready", "plan", "curves", "roles", "loot", "settings", "reals", "party".
function ns.On(name, fn)
  listeners[name] = listeners[name] or {}
  table.insert(listeners[name], fn)
end
function ns.Fire(name, ...)
  for _, fn in ipairs(listeners[name] or {}) do fn(...) end
end

-- ------------------------------------------------------------------ events of the game

local frame = CreateFrame("Frame")
local handlers = {}
--- Call `fn` for an event of the game.
function ns.Game(event, fn)
  if not handlers[event] then
    handlers[event] = {}
    frame:RegisterEvent(event)
  end
  table.insert(handlers[event], fn)
end
frame:SetScript("OnEvent", function(_, event, ...)
  for _, fn in ipairs(handlers[event]) do fn(...) end
end)

--- Values of units can be secret in Forever: addons may show them, but not look at them.
function ns.Readable(...)
  if not issecretvalue then return true end
  for i = 1, select("#", ...) do
    if issecretvalue((select(i, ...))) then return false end
  end
  return true
end

function ns.Print(text) print(("|cffffd100%s:|r %s"):format(ns.NAME, text)) end

-- ------------------------------------------------------------------ settings

local ACCOUNT = {
  market = {}, -- your auction prices by goods id
  shop = {}, -- your prices for what Pix Xizzix sells
  mine = {}, -- your minutes per wing
  realGold = P.DEFAULTS.realGold,
  farm = 80, -- gold per hour you make alone
  tracker = true,
  lockTracker = false,
  button = true, -- at the minimap
}
local CHARACTER = {
  cfg = {},
  looted = {}, -- "wing:step"
  last = "", -- wing of the last boss
  party = true, -- take the classes from the party
  resetAt = 0,
}
-- And what may be missing: where things are on your screen, the inn of your hearthstone, and everything about today.
local KIND = {
  place = "table", trackerPlace = "table", angle = "number", folded = "boolean", inn = "table",
  clock = "number", began = "number", morning = "table", track = "boolean", shy = "boolean", met = "boolean",
}

--- Saved settings, with the defaults for everything that is missing or of the wrong kind.
local function fill(saved, from)
  local into = type(saved) == "table" and saved or {}
  for k, v in pairs(from) do
    if type(into[k]) ~= type(v) then into[k] = P.copy(v) end
  end
  for k, kind in pairs(KIND) do
    if type(into[k]) ~= kind then into[k] = nil end
  end
  return into
end

--- Settings as the planner wants them.
function ns.Config()
  local cfg = P.Settings(ns.me.cfg)
  cfg.market, cfg.mine, cfg.realGold = P.copy(ns.db.market), P.copy(ns.db.mine), ns.db.realGold
  return cfg
end

local function known(list, x)
  for _, v in ipairs(list) do
    if v == x then return true end
  end
  return false
end

--- Settings from an older version, or edited by hand, must not stop the planner.
local function clean(cfg)
  local D = P.DEFAULTS
  local T = ns.Data.travel
  for k in pairs(cfg) do
    if D[k] == nil then cfg[k] = nil end
  end
  fill(cfg, D)
  for i = 1, 5 do
    local m = cfg.group[i]
    if type(m) ~= "table" or not known(P.CLASSES, m.cls) then cfg.group[i] = P.copy(D.group[i]) end
    cfg.group[i].mount = cfg.group[i].mount == 60 and 60 or 100
  end
  cfg.group[6] = nil
  if not known({ "all", "reals", "gold" }, cfg.goal) then cfg.goal = D.goal end
  cfg.hours = math.min(13, math.max(1, cfg.hours))
  cfg.pace = math.min(2, math.max(0.3, cfg.pace))
  local function open(id) return T.hubs[id] and (T.hubs[id].f == cfg.faction or T.hubs[id].f == "B") end
  local inside = cfg.start:sub(1, 1) == "@" and T.wings[cfg.start:sub(2)]
  if cfg.start ~= "" and cfg.start ~= "door" and not inside and not open(cfg.start) then cfg.start = "" end
  if cfg.bind ~= "" and not (open(cfg.bind) and T.hubs[cfg.bind].inn) then cfg.bind = "" end
  return cfg
end

--- Some option or price changed: show it and plan again.
function ns.Changed()
  ns.Fire("settings")
  ns.Replan()
end
function ns.Set(key, value)
  ns.me.cfg[key] = value
  ns.Changed()
end

--- All options back to the defaults. Looted bosses and prices stay.
function ns.Defaults()
  local side = ns.me.cfg.faction
  ns.me.cfg = P.Settings({ faction = side, group = ns.me.cfg.group })
  ns.me.morning = nil
  ns.Changed()
end

-- ------------------------------------------------------------------ the plan

local job = 0
--- Ask the planner. "plan" is fired as soon as the answer is there.
function ns.Replan()
  job = job + 1
  local mine = job
  ns.busy = true
  ns.Work(function() return P.Plan(ns.Config()) end, function(plan)
    if mine ~= job then return end
    ns.plan, ns.busy = plan, false
    ns.Fire("plan")
  end, "plan")
end
--- The planner needs a moment, so it only starts when somebody looks.
function ns.NeedPlan()
  if not ns.plan and not ns.busy then ns.Replan() end
end

local asked
--- Best gold and most Reals for every length of a session, in ns.curves. Takes a moment, "curves" is fired when it is there.
function ns.NeedCurves()
  local cfg = ns.Config()
  cfg.goal, cfg.hours = "all", 4 -- the curves are the same for all of them
  local key = P.Key(cfg)
  if asked == key then return end
  asked = key
  ns.Work(function() return { gold = P.Curve(cfg, "gold"), reals = P.Curve(cfg, "reals") } end, function(curves)
    ns.curves = curves
    ns.Fire("curves")
  end, "curves")
end

local wanted
--- What each of the five brings to this tour, once it is worked out. Until then nil, and "roles" is fired when it is there.
function ns.NeedRoles()
  local p = ns.plan
  if not p or not p.stops[1] then return nil end
  if p.roles or wanted == p then return p.roles end
  wanted = p
  ns.Work(function()
    local worth = P.Worth(p)
    return { worth = worth, swaps = P.Swaps(p, worth) }
  end, function(roles)
    p.roles = roles
    if ns.plan == p then ns.Fire("roles") end
  end, "roles")
end

-- ------------------------------------------------------------------ start

ns.Game("ADDON_LOADED", function(name)
  if name ~= ADDON then return end
  WoWForeverTourDB = fill(WoWForeverTourDB, ACCOUNT)
  WoWForeverTourCharDB = fill(WoWForeverTourCharDB, CHARACTER)
  ns.db, ns.me = WoWForeverTourDB, WoWForeverTourCharDB
  for _, prices in ipairs({ ns.db.market, ns.db.shop, ns.db.mine }) do
    for k, v in pairs(prices) do
      if type(v) ~= "number" then prices[k] = nil end
    end
  end
end)

ns.Game("PLAYER_LOGIN", function()
  local cfg = fill(ns.me.cfg, P.DEFAULTS)
  cfg.faction = UnitFactionGroup("player") == "Alliance" and "A" or "H"
  -- These two live in the account settings.
  cfg.market, cfg.mine, cfg.realGold = nil, nil, nil
  ns.me.cfg = clean(cfg)
  if not ns.me.met then
    -- First time on this character: it is one of the five.
    ns.me.met = true
    ns.Seat(1)
  end
  ns.Fire("ready")
end)
