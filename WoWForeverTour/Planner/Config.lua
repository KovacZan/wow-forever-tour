-- What a tour is planned for: side, group, goal, keys. Same rules and defaults as on wowforevertour.com.
local _, ns = ...

local P = {}
ns.Planner = P

P.CLASSES = { "warrior", "paladin", "hunter", "rogue", "priest", "shaman", "mage", "warlock", "druid" }
P.KEYS = { "skeleton", "shadowforge", "seal", "city", "crescent", "dawn", "blood", "egg" }
-- Where a tour starts when you don't say otherwise.
P.CAPITAL = { H = "orgrimmar", A = "stormwind" }
P.MAX_HOURS = 16

-- faction   H or A
-- group     five players: class and mount speed (100 or 60)
-- goal      all = every Real, reals = most Reals, gold = most gold
-- hours     time limit, not used for "all"
-- pace      multiplies the clear times, 1 = average group
-- realGold  what one Real is worth to you, in gold
-- market    auction prices by goods id, the website's for what is missing
-- start     town id, "" = capital, "door" = at the first dungeon, "@brd" = inside that wing
-- bind      town id with an inn, "" = let the planner choose
-- breather  minutes to sell, repair and drink between places
-- regroup   minutes to fill the UBRS raid
-- leaveTrick  leaving the group inside a dungeon sends you to your inn (not confirmed for Forever)
-- off       wings left out
-- no        bosses left out, as "wing:group"
-- mine      own minutes for a full run of a wing
-- done      looted today, as "wing:step"
-- seven     count one Real for the Seven in Blackrock Depths (not confirmed)
P.DEFAULTS = {
  faction = "H",
  group = {
    { cls = "warrior", mount = 100 },
    { cls = "priest", mount = 100 },
    { cls = "shaman", mount = 100 },
    { cls = "mage", mount = 100 },
    { cls = "warlock", mount = 100 },
  },
  goal = "all",
  hours = 4,
  pace = 1,
  realGold = 1.06,
  market = {},
  start = "",
  bind = "",
  breather = 2,
  regroup = 10,
  leaveTrick = false,
  keys = { skeleton = true, shadowforge = true, seal = true, city = true, crescent = true, dawn = true, blood = true, egg = true },
  off = {},
  no = {},
  mine = {},
  done = {},
  weekly = "",
  seven = false,
}

local function copy(v)
  if type(v) ~= "table" then return v end
  local t = {}
  for k, x in pairs(v) do t[k] = copy(x) end
  return t
end
P.copy = copy

--- Fill in the defaults for everything that is missing. Never shares a table with the input.
function P.Settings(input)
  local cfg = copy(P.DEFAULTS)
  for k, v in pairs(input or {}) do
    if k == "keys" then
      for id, has in pairs(v) do cfg.keys[id] = has end
    else
      cfg[k] = copy(v)
    end
  end
  return cfg
end

--- What the group can do together.
function P.GroupOf(cfg)
  local grp = { members = {}, has = {}, slow = 100, fast = 60, mounts = {}, locks = {} }
  for i, m in ipairs(cfg.group) do
    local mount = tonumber(m.mount) == 60 and 60 or 100
    grp.members[i] = { cls = m.cls, mount = mount }
    grp.has[m.cls] = true
    grp.slow = math.min(grp.slow, mount)
    grp.fast = math.max(grp.fast, mount)
    grp.mounts[mount] = true
    if m.cls == "warlock" then table.insert(grp.locks, i) end
  end
  -- Someone can pick dungeon doors. Someone has Slow Fall or Levitate.
  grp.pick = grp.has.rogue or false
  grp.fall = grp.has.mage or grp.has.priest or false
  return grp
end

-- One satchel from a weekly quest is worth about 31 gold.
local SATCHEL_GOLD = 31

--- Expected gold per boss for the chosen weekly quest, by "wing:step".
function P.WeeklyGold(cfg)
  local out = {}
  for _, w in ipairs(ns.Data.weekly) do
    if w.id == cfg.weekly then
      local each = SATCHEL_GOLD * (1 - (1 - w.p) ^ #w.at) / #w.at
      for _, key in ipairs(w.at) do out[key] = each end
    end
  end
  return out
end

--- The wing the group is standing in, when the tour is planned from inside a dungeon.
function P.Inside(cfg)
  if cfg.start:sub(1, 1) == "@" then return cfg.start:sub(2) end
end

local function write(v, out)
  if type(v) ~= "table" then
    out[#out + 1] = type(v) == "number" and ("%.6g"):format(v) or tostring(v)
    return
  end
  local keys = {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  out[#out + 1] = "{"
  for _, k in ipairs(keys) do
    out[#out + 1] = tostring(k) .. "="
    write(v[k], out)
    out[#out + 1] = ","
  end
  out[#out + 1] = "}"
end

--- Same settings, same text.
function P.Key(cfg)
  local out = {}
  write(cfg, out)
  return table.concat(out)
end

--- Long calculations call this again and again, so that they can pause between two frames. See Core/Work.lua.
P.Breathe = function() end
