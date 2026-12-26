-- Every way to run one wing, and every way to run the wings of one place together.
local _, ns = ...
local P = ns.Planner

local RUN_SPEED = 7 -- yards per second on foot

local function has(list, x)
  for _, v in ipairs(list) do
    if v == x then return true end
  end
  return false
end

local good
--- Price of a good: from `own`, or the one of the website.
function P.PriceOf(id, own)
  if not good then
    good = {}
    for _, g in ipairs(ns.Data.goods) do good[g.id] = g.price end
  end
  return own[id] or good[id]
end

--- What a pile of goods brings the whole group. `x` is { id, count, id, count, ... }.
function P.Sales(x, own)
  local sum = 0
  if x then
    for i = 1, #x, 2 do sum = sum + x[i + 1] * P.PriceOf(x[i], own) end
  end
  return sum * ns.Data.afterCut
end

local steps = {}
--- Steps of a wing by their id.
function P.StepsOf(wing)
  if not steps[wing.id] then
    local t = {}
    for _, s in ipairs(wing.steps) do t[s.i] = s end
    steps[wing.id] = t
  end
  return steps[wing.id]
end

--- Someone can open the Crescent Key doors of Dire Maul. Pusillin drops a key too.
local function crescent(cfg, grp)
  return cfg.keys.crescent or grp.pick or cfg.done["dme:pusillin"] or false
end

local function blocked(wing, cfg, grp)
  if cfg.off[wing.id] then return "off" end
  if P.Inside(cfg) == wing.id then return nil end
  if wing.id == "ubrs" and not cfg.keys.seal then return "seal" end
  if wing.id == "scholo" and not cfg.keys.skeleton and not grp.pick then return "skeleton" end
end

--- The variant with every boss, the way this group would run it: into Dire Maul North through the library
--- of West, and with the jump in Blackmaw Hold.
local function fullVariant(route, grp)
  local full, best
  for i, v in ipairs(route.variants) do
    if #v.d == 0 then full = full or i end
    if #v.d == 1 and (v.d[1] == "library" or (v.d[1] == "slowfall" and grp.fall)) then best = math.max(best or 0, i) end
  end
  return best or full
end

--- Gold each player makes on a leg: coin, vendor loot and what sells at the auction house.
local function legGold(leg, wing, cfg)
  return leg.g + P.Sales(leg.x, cfg.market) / wing.size
end

--- All ways to run a wing, or the reason why there is none.
function P.WingRuns(wing, cfg, grp)
  local why = blocked(wing, cfg, grp)
  if why then return { why = why, list = {} } end
  local route = ns.Data.routes[wing.id]
  local info = P.StepsOf(wing)
  local mine = cfg.mine[wing.id] or 0
  local scale = mine > 0 and mine / route.variants[fullVariant(route, grp)].m or cfg.pace
  local weekly = P.WeeklyGold(cfg)
  local here = P.Inside(cfg) == wing.id

  local groups, must = {}, {}
  for _, s in ipairs(wing.steps) do
    if s.group and not groups[s.group] then
      groups[s.group] = true
      if cfg.no[wing.id .. ":" .. s.group] then table.insert(must, s.group) end
    end
  end
  if wing.id == "scholo" and not cfg.keys.blood then table.insert(must, "kirtonos") end
  if wing.id == "st" and not cfg.keys.egg then table.insert(must, "hakkar") end

  local function fits(v, drop)
    for _, g in ipairs(must) do
      if not has(drop, g) then return false end
    end
    if has(v.d, "slowfall") and not grp.fall then return false end
    return not (wing.id == "dme" and has(drop, "pusillin") and not here and not crescent(cfg, grp))
  end

  local list = {}
  for vi, v in ipairs(route.variants) do
    local drop = {}
    for _, d in ipairs(v.d) do
      if groups[d] then table.insert(drop, d) end
    end
    if fits(v, drop) then
      local run = { id = wing.id, v = vi, sec = 0, reals = 0, gold = 0, extra = 0, steps = {}, drop = drop, library = has(v.d, "library"), x = v.x or 0 }
      -- Already inside: everything up to the last boss that is down lies behind the group.
      local behind = 0
      if here then
        for at, li in ipairs(v.l) do
          if cfg.done[wing.id .. ":" .. route.legs[li].s] then behind = at end
        end
      end
      for at, li in ipairs(v.l) do
        local leg = route.legs[li]
        local s = info[leg.s]
        local key = wing.id .. ":" .. leg.s
        local done = cfg.done[key] or false
        local shut = s.dawn and not cfg.keys.dawn or false
        local pass = s.group and has(drop, s.group) or false
        local sec = leg.m * 60 * scale
        local reals = pass and 0 or s.r
        local gold = legGold(leg, wing, cfg) + (weekly[key] or 0)
        if done or shut then
          -- Only the way through is left.
          sec = at <= behind and 0 or math.min(sec, route.sketch and leg.m * 60 * 0.15 or leg.y / RUN_SPEED)
          reals, gold = 0, 0
        end
        if s.maybe and cfg.seven and not done then reals = reals + 1 end
        if s.bonus and not pass and not done and not shut then run.extra = run.extra + 1 end
        run.sec = run.sec + sec
        run.reals = run.reals + reals
        run.gold = run.gold + gold
        run.steps[at] = { id = leg.s, leg = li, sec = sec, reals = reals, gold = gold, done = done, shut = shut, pass = pass }
      end
      if wing.id == "brd" and not cfg.keys.shadowforge and not grp.pick and behind == 0 then run.sec = run.sec + 600 end
      if run.reals > 0 then table.insert(list, run) end
    end
  end
  return { why = not list[1] and "done" or nil, list = list }
end

--- The full route with every boss alive, at your pace or in your own time.
function P.PlainRun(wing, cfg, grp)
  local route = ns.Data.routes[wing.id]
  local vi = fullVariant(route, grp)
  local v = route.variants[vi]
  local mine = cfg.mine[wing.id] or 0
  local scale = mine > 0 and mine / v.m or cfg.pace
  local info = P.StepsOf(wing)
  local run = { id = wing.id, v = vi, sec = 0, reals = 0, gold = 0, extra = 0, steps = {}, drop = {}, library = v.d[1] == "library", x = v.x or 0 }
  for at, li in ipairs(v.l) do
    local leg = route.legs[li]
    local s = info[leg.s]
    local q = { id = leg.s, leg = li, sec = leg.m * 60 * scale, reals = s.r, gold = legGold(leg, wing, cfg), done = false, shut = false, pass = false }
    run.steps[at] = q
    run.sec = run.sec + q.sec
    run.reals = run.reals + q.reals
    run.gold = run.gold + q.gold
    if s.bonus then run.extra = run.extra + 1 end
  end
  return run
end

--- Combine the wings of one place, in their fixed order. From inside one of them, that one comes first.
function P.PlaceOptions(place, cfg, grp, runs)
  local T = ns.Data.travel
  local speed = grp.slow == 60 and T.speed.slow or T.speed.fast
  local all = place.wings
  local spot = P.Inside(cfg)
  local here = spot and has(all, spot) and spot or nil
  local orders = { all }
  if here then
    -- Straight on in the usual order, or the rest of the place from its start.
    local first, round = { here }, {}
    local k
    for i, w in ipairs(all) do
      if w == here then k = i else table.insert(first, w) end
    end
    for i = 0, #all - 1 do round[i + 1] = all[(k - 1 + i) % #all + 1] end
    orders = { first, round }
  end

  -- Where a run begins. Without Pusillin, Dire Maul East is entered by the back door.
  local back = { door = "dmback", ["in"] = 10 }
  local function gate(r)
    return r.id == "dme" and has(r.drop, "pusillin") and back or T.wings[r.id]
  end
  -- Seconds from the last boss of one wing to the first pull of the next.
  local function walk(a, b)
    local known = T.switches[a .. ">" .. b.id]
    if known then return known end
    local from, to = T.wings[a], gate(b)
    local ride = 0
    for _, r in ipairs(T.roads) do
      if (r[1] == from.door and r[2] == to.door) or (r[1] == to.door and r[2] == from.door) then
        ride = r[3] / speed
        break
      end
    end
    return from.out + ride + to["in"]
  end

  local opens = crescent(cfg, grp) or here == "dmw" or here == "dmn"
  local out = {}

  local function add(c)
    local first, last = c[1], c[#c]
    local pusillin, inner = false, false
    for _, r in ipairs(c) do
      if r.id ~= "dme" then inner = true elseif not has(r.drop, "pusillin") then pusillin = true end
    end
    if place.id == "dm" and inner and not opens and not pusillin then return end
    if not here and first.id == "ud" and not (cfg.keys.city or grp.pick) then return end
    local o = {
      loc = place.id, parts = {}, sec = here and 0 or gate(first)["in"], reals = 0, gold = 0, extra = 0, value = 0,
      entry = here and "@" .. here or gate(first).door,
      exit = T.wings[last.id].door,
      out = last.x > 0 and last.x or T.wings[last.id].out,
    }
    for i, run in ipairs(c) do
      local prev = i > 1 and c[i - 1].id or here
      local fresh = prev ~= run.id
      local gap = (prev and fresh and walk(prev, run) or 0) + (run.id == "ubrs" and fresh and cfg.regroup * 60 or 0)
      o.sec = o.sec + gap
      -- gap = seconds before this wing starts, at = seconds from arrival until its first pull.
      o.parts[i] = { run = run, gap = gap, at = o.sec }
      o.sec = o.sec + run.sec
      o.reals = o.reals + run.reals
      o.gold = o.gold + run.gold
      o.extra = o.extra + run.extra
    end
    o.value = o.reals * cfg.realGold + o.gold
    table.insert(out, o)
  end

  for _, order in ipairs(orders) do
    local combos = { {} }
    for _, w in ipairs(order) do
      local more = {}
      for _, c in ipairs(combos) do
        table.insert(more, c)
        local prev = c[#c] and c[#c].id or here
        for _, r in ipairs(runs[w].list) do
          -- Dire Maul North is entered through the library when West comes right before it.
          if w ~= "dmn" or prev == "dmn" or r.library == (prev == "dmw") then
            local d = {}
            for i, x in ipairs(c) do d[i] = x end
            d[#d + 1] = r
            table.insert(more, d)
          end
        end
      end
      combos = more
      P.Breathe()
    end
    for _, c in ipairs(combos) do
      if c[1] then add(c) end
      P.Breathe()
    end
  end
  return out
end

--- Most Reals first, then the stops that pay in loot, then the shortest time.
function P.Richest(list, time)
  local b = list[1]
  for i = 2, #list do
    local o = list[i]
    local d = o.reals - b.reals
    if d == 0 then d = o.extra - b.extra end
    if d == 0 then d = time(b) - time(o) end
    if d > 0 then b = o end
  end
  return b
end

--- The option with everything worth having at a place, in the shortest time.
function P.Fullest(opts)
  return P.Richest(opts, function(o) return o.sec + o.out * 0.2 end)
end

--- Options worth considering: nothing faster pays as much.
function P.Prune(opts, key)
  local list = {}
  for i, o in ipairs(opts) do list[i] = { o = o, k = key(o), i = i } end
  table.sort(list, function(a, b)
    if a.o.sec ~= b.o.sec then return a.o.sec < b.o.sec end
    if a.k ~= b.k then return a.k > b.k end
    return a.i < b.i
  end)
  local out, best = {}, -math.huge
  for _, q in ipairs(list) do
    if q.k > best + 1e-9 then
      table.insert(out, q.o)
      best = q.k
    end
  end
  return out
end
