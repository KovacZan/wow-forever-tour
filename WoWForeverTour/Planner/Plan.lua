-- The tour planner.
--
-- 1. Every wing has route variants (Data/Routes.lua): the full route, and routes that leave out bosses that
--    cost a lot of time. Variants the group can't do are dropped (Options.lua).
-- 2. Wings at the same place are combined into options: time, Reals, gold (Options.lua).
-- 3. A search over (places visited, last place, where the hearthstones point, every cooldown) finds the
--    fastest order and the fastest way to travel each leg (Router.lua).
-- 4. With a time limit, a knapsack over the options picks what to run, and step 3 checks it exactly.
--
-- The website uses the same data and the same rules. tests/planner.lua compares the results.
local _, ns = ...
local P = ns.Planner

local GRID = 30 -- seconds per knapsack cell
local HOUR = 3600
local huge, floor, ceil, max, min = math.huge, math.floor, math.ceil, math.max, math.min

local function round(x) return floor(x + 0.5) end

--- Everything that follows from the settings, apart from goal and time limit.
local function context(cfg)
  local D = ns.Data
  local ctx = { cfg = cfg, grp = P.GroupOf(cfg), runs = {}, places = {}, tabs = {} }
  for _, w in ipairs(D.wings) do ctx.runs[w.id] = P.WingRuns(w, cfg, ctx.grp) end
  local open = {}
  for _, place in ipairs(D.places) do
    local opts = P.PlaceOptions(place, cfg, ctx.grp, ctx.runs)
    if opts[1] then
      table.insert(ctx.places, { id = place.id, opts = opts })
      for _, o in ipairs(opts) do
        for _, q in ipairs(o.parts) do open[q.run.id] = true end
      end
    end
  end
  for _, w in ipairs(D.wings) do
    local r = ctx.runs[w.id]
    if not r.why and not open[w.id] then r.why = "door" end
  end
  ctx.road = P.Router(cfg, ctx.grp)
  return ctx
end

-- A stop that only pays in loot counts for a thousandth of a Real: enough to fill spare time.
local SPARE = 0.001
local METRIC = {
  gold = function(o) return o.value end,
  reals = function(o) return o.reals + o.extra * SPARE end,
}

--- Best value for every set of places and every clear time, on a 30 second grid.
--- Places with few options come first: they are looked at most often.
local function tables(ctx, goal)
  local key = METRIC[goal]
  local list = {}
  for i, p in ipairs(ctx.places) do list[i] = { opts = P.Prune(p.opts, key), place = i } end
  table.sort(list, function(a, b)
    if #a.opts ~= #b.opts then return #a.opts < #b.opts end
    return a.place < b.place
  end)
  local n = #list
  local size = round(P.MAX_HOURS * HOUR / GRID)
  local val, from = { [0] = {} }, { [0] = {} }
  local cost = { [0] = {} }
  for i = 0, size do val[0][i], from[0][i], cost[0][i] = 0, 0, 0 end
  local lowest, rest = {}, {}
  for mask = 1, 2 ^ n - 1 do
    local b, m = 1, mask
    while m % 2 == 0 do b, m = b + 1, m / 2 end
    lowest[mask], rest[mask] = b, mask - 2 ^ (b - 1)
  end
  for mask = 1, 2 ^ n - 1 do
    local prev = val[rest[mask]]
    local v, f = {}, {}
    for i = 0, size do v[i], f[i] = -huge, 0 end
    local opts = list[lowest[mask]].opts
    if goal == "reals" then
      -- Many ways pay the same number of Reals: take the fastest, and of two that are equally fast the richer one.
      local was, w = cost[rest[mask]], {}
      for i = 0, size do w[i] = huge end
      for oi, o in ipairs(opts) do
        local t, k, c = round(o.sec / GRID), key(o), o.sec - o.gold * 0.5
        for i = t, size do
          local x = prev[i - t] + k
          if x > v[i] - 1e-9 then
            local y = was[i - t] + c
            if x > v[i] + 1e-9 or y < w[i] then v[i], f[i], w[i] = x, oi, y end
          end
        end
        P.Breathe()
      end
      cost[mask] = w
    else
      for oi, o in ipairs(opts) do
        local t, k = round(o.sec / GRID), key(o)
        for i = t, size do
          local x = prev[i - t] + k
          if x > v[i] + 1e-9 then v[i], f[i] = x, oi end
        end
        P.Breathe()
      end
    end
    val[mask], from[mask] = v, f
  end
  local tab = { val = val, n = n, size = size, place = {} }
  for b, q in ipairs(list) do tab.place[b] = q.place end
  --- The options behind a value.
  function tab.read(mask, cell)
    local out = {}
    while mask > 0 do
      local b = lowest[mask]
      local o = list[b].opts[from[mask][cell]]
      -- In the order of the places, like everywhere else.
      out[#out + 1] = { place = list[b].place, o = o }
      cell = cell - round(o.sec / GRID)
      mask = rest[mask]
    end
    table.sort(out, function(a, b) return a.place < b.place end)
    for i, q in ipairs(out) do out[i] = q.o end
    return out
  end
  return tab
end

--- Least time on the road for every set of places: best doors, shortest way out, hearthstones always ready.
--- A real tour through the same places can't travel less than this.
local function roadTimes(ctx)
  local modes = {}
  for i, p in ipairs(ctx.places) do
    local seen = {}
    for _, o in ipairs(p.opts) do
      local k = o.entry .. ">" .. o.exit
      if seen[k] then seen[k].out = min(seen[k].out, o.out) else
        seen[k] = { entry = o.entry, exit = o.exit, out = o.out, bit = i - 1 }
        table.insert(modes, seen[k])
      end
    end
  end
  return ctx.road.RoadTimes(modes, #ctx.places)
end

local last
--- Everything that stays the same for every goal and time limit. Kept for the next plan: the slider asks for
--- many limits in a row.
local function prepare(cfg)
  local plain = P.copy(cfg)
  plain.goal, plain.hours = "", 0
  local key = P.Key(plain)
  if not last or last.key ~= key then
    local ctx = context(cfg)
    ctx.key = key
    last = ctx
  end
  return last
end
P.Forget = function() last = nil end

--- Tables for a goal, and the least travel in the same order of places.
local function bounds(ctx, goal)
  ctx.tau = ctx.tau or roadTimes(ctx)
  local tab = ctx.tabs[goal]
  if not tab then
    tab = tables(ctx, goal)
    ctx.tabs[goal] = tab
    tab.tau, tab.bits = {}, {}
    for mask = 0, 2 ^ tab.n - 1 do
      local m, mine, bits = mask, 0, 0
      for b = 1, tab.n do
        if m % 2 == 1 then
          mine = mine + 2 ^ (tab.place[b] - 1)
          bits = bits + 1
        end
        m = floor(m / 2)
      end
      tab.tau[mask], tab.bits[mask] = ctx.tau[mine], bits
    end
  end
  return tab
end

--- Best plan inside a time limit. The tables give an upper bound for every set of places: go through the
--- sets from the best bound down, check each one exactly, and stop when no bound can win.
local function within(ctx, goal, hours)
  local limit = min(hours, P.MAX_HOURS) * HOUR
  local tab = bounds(ctx, goal)
  local tau, bits = tab.tau, tab.bits
  local gain = goal == "gold" and 0.05 or 0 -- not worth another look for less than 5 silver
  local cand = {}
  for mask = 1, 2 ^ tab.n - 1 do
    if tau[mask] <= limit then
      local cell = min(tab.size, floor((limit - tau[mask]) / GRID) + ceil(bits[mask] / 2))
      local v = tab.val[mask][cell]
      if v > 0 then table.insert(cand, { mask = mask, v = v, cell = cell }) end
    end
  end
  table.sort(cand, function(a, b)
    if a.v ~= b.v then return a.v > b.v end
    if tau[a.mask] ~= tau[b.mask] then return tau[a.mask] < tau[b.mask] end
    return a.mask < b.mask
  end)
  local best
  local function worse(v)
    return best and (v < best.v - 1e-9 or (goal == "gold" and v < best.v + gain))
  end
  for _, c in ipairs(cand) do
    if worse(c.v) then break end
    local col = tab.val[c.mask]
    local tried, tries = {}, 0
    local cell = c.cell
    while cell >= 0 and col[cell] > 0 and not worse(col[cell]) and tries < 60 do
      local v = col[cell]
      while cell > 0 and col[cell - 1] >= v - 1e-9 do cell = cell - 1 end -- the fastest way to get this value
      local stops = tab.read(c.mask, cell)
      local sig = {}
      for _, o in ipairs(stops) do
        for _, q in ipairs(o.parts) do sig[#sig + 1] = q.run.id .. q.run.v end
      end
      sig = table.concat(sig, ",")
      if not tried[sig] then
        tried[sig] = true
        tries = tries + 1
        local cap = best and math.abs(v - best.v) < 1e-9 and min(limit, best.L.T) or limit
        local L = ctx.road.Solve(stops, cap + 0.5)
        if L then
          if not best or v > best.v + 1e-9 or L.T < best.L.T - 1e-6 then best = { v = v, L = L, stops = stops } end
          break
        end
      end
      cell = cell - 1
      P.Breathe()
    end
  end
  return best
end

local function fullest(ctx)
  local stops = {}
  for i, p in ipairs(ctx.places) do stops[i] = P.Fullest(p.opts) end
  return stops
end

--- Plan a tour. The result:
---   stops    { stop = option, from, arrive, leave (seconds from the start), travel }
---   sec, travel, reals, gold, value, perHour
---   bind     where everyone's hearthstone should point before the start
---   start    town where the tour starts, "@brd" = inside that wing, "" = at the first dungeon
---   runs     for every wing the run on the tour, or the best one this group could do
---   skipped  wings that can't be run, with the reason: off, seal, skeleton, done or door
---   left     wings that could be run but did not fit
---   empty    "nothing" or "short" when there is no tour
function P.Plan(input)
  local cfg = P.Settings(input)
  local ctx = prepare(cfg)
  local p = { cfg = cfg, runs = {}, skipped = {}, left = {}, stops = {}, sec = 0, travel = 0, reals = 0, gold = 0, value = 0, perHour = 0, bind = "", start = ctx.road.start or "" }
  for _, w in ipairs(ns.Data.wings) do
    local r = ctx.runs[w.id]
    p.skipped[w.id] = r.why
    p.runs[w.id] = r.list[1] and P.Richest(r.list, function(v) return v.sec end) or P.PlainRun(w, cfg, ctx.grp)
  end
  if not ctx.places[1] then
    p.empty = "nothing"
    return p
  end
  local stops, L
  if cfg.goal == "all" then
    stops = fullest(ctx)
    L = ctx.road.Solve(stops)
  else
    local found = within(ctx, cfg.goal, cfg.hours)
    if found then stops, L = found.stops, found.L end
  end
  if not L then
    p.empty = "short"
    return p
  end
  local used, inThere = {}, 0
  for _, o in ipairs(stops) do
    p.reals = p.reals + o.reals
    p.gold = p.gold + o.gold
    inThere = inThere + o.sec
    for _, q in ipairs(o.parts) do
      used[q.run.id] = true
      p.runs[q.run.id] = q.run
    end
  end
  p.stops = ctx.road.Trace(L, stops)
  p.sec = L.T
  p.travel = L.T - inThere
  p.value = p.reals * cfg.realGold + p.gold
  p.perHour = p.value / L.T * HOUR
  p.bind = ctx.road.Inn(L.firstHome)
  for _, w in ipairs(ns.Data.wings) do
    if not used[w.id] and not p.skipped[w.id] then table.insert(p.left, w.id) end
  end
  return p
end

--- Where the hearthstones point while the group is in this wing.
function P.HomeAt(p, id)
  local home = p.bind
  for _, s in ipairs(p.stops) do
    if s.travel.bind ~= "" then home = s.travel.bind end
    for _, q in ipairs(s.stop.parts) do
      if q.run.id == id then return home end
    end
  end
  return p.bind
end

--- Every boss of every wing at your pace, whatever is switched off or done.
function P.FullRuns(input)
  local cfg = P.Settings(input)
  local grp = P.GroupOf(cfg)
  local out = {}
  for _, w in ipairs(ns.Data.wings) do out[w.id] = P.PlainRun(w, cfg, grp) end
  return out
end

--- The best value for every session length, in quarter hours: { { h = hours, v = value }, ... }
function P.Curve(input, goal)
  local ctx = prepare(P.Settings(input))
  local out = {}
  if not ctx.places[1] then return out end
  local full = ctx.road.Solve(fullest(ctx))
  local tab = bounds(ctx, goal)
  local stop = min(P.MAX_HOURS * HOUR, ceil((full and full.T or 0) / 900) * 900)
  for t = 1800, stop, 900 do
    local v = 0
    for mask = 1, 2 ^ tab.n - 1 do
      local c = tab.tau[mask] < huge and floor((t - tab.tau[mask]) / GRID) or -1
      if c >= 0 then v = max(v, tab.val[mask][min(c, tab.size)]) end
    end
    out[#out + 1] = { h = t / HOUR, v = goal == "reals" and round(v) or v }
    P.Breathe()
  end
  return out
end

--- Same stops and bosses with a different group: how long does it take then, and how many Reals are lost?
function P.Rerun(p, group)
  local cfg = P.copy(p.cfg)
  cfg.group = P.copy(group)
  local ctx = context(cfg)
  local stops, lost = {}, 0
  for _, s in ipairs(p.stops) do
    local stop = s.stop
    local best
    for _, q in ipairs(ctx.places) do
      if q.id == stop.loc then
        for _, o in ipairs(q.opts) do
          local alike = #o.parts == #stop.parts and o.reals >= stop.reals and o.extra >= stop.extra
          for i, part in ipairs(o.parts) do alike = alike and part.run.id == stop.parts[i].run.id end
          if alike and (not best or o.sec + o.out * 0.2 < best.sec + best.out * 0.2) then best = o end
        end
      end
    end
    if best then table.insert(stops, best) else lost = lost + stop.reals end
  end
  local L = stops[1] and ctx.road.Solve(stops)
  return L and L.T or huge, lost
end

--- Seconds each member saves on this tour compared with a class that has no travel or door skills.
function P.Worth(p)
  local seen, out = {}, {}
  for i, m in ipairs(p.cfg.group) do
    local group, key = {}, {}
    for j, g in ipairs(p.cfg.group) do
      group[j] = { cls = i == j and "warrior" or g.cls, mount = g.mount }
      key[j] = group[j].cls .. g.mount
    end
    table.sort(key)
    key = table.concat(key, ",")
    if not seen[key] then
      local sec, lost = P.Rerun(p, group)
      seen[key] = { sec = sec, lost = lost }
    end
    out[i] = { i = i, cls = m.cls, sec = seen[key].sec - p.sec, lost = seen[key].lost }
  end
  return out
end

local CORE = { warrior = true, paladin = true, druid = true, priest = true } -- tanks and healers
--- Classes that would save time in the seat of somebody who saves none: { { i = seat, cls = class, sec = seconds }, ... }
function P.Swaps(p, worth)
  local has, seat, spare, out = {}, nil, nil, {}
  for i = #worth, 1, -1 do
    local v = worth[i]
    has[v.cls] = true
    if v.sec < 30 and v.lost == 0 then
      spare = spare or i
      if not CORE[v.cls] then seat = seat or i end
    end
  end
  seat = seat or spare
  if not seat then return out end
  for _, cls in ipairs({ "mage", "priest", "rogue", "warlock" }) do
    if not has[cls] then
      local group = P.copy(p.cfg.group)
      group[seat].cls = cls
      local saved = p.sec - P.Rerun(p, group)
      if saved > 45 then out[#out + 1] = { i = seat, cls = cls, sec = saved } end
    end
  end
  return out
end
