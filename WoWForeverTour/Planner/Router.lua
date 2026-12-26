-- Finds the fastest order for a set of stops and the fastest way to travel each leg.
--
-- A partial tour is a "label": when it is, who has which cooldown running and where the hearthstones point.
-- The search always goes on with the label that can finish first. How soon a label can finish is worked out
-- beforehand for a group whose hearthstones never need to recharge: no real group is faster than that.
local _, ns = ...
local P = ns.Planner

local HEARTH_COOLDOWN = 3600
local RECALL_COOLDOWN = 900
local MOONGLADE = 45 -- cast and walk to the flight master
local EPS = 1e-6
local huge, max, min, sort = math.huge, math.max, math.min, table.sort

-- What the search needs to know about a stop:
-- entry  door, or "@" and a wing when the group is already in there: then it can only come first
-- exit   door, out = seconds from the last boss to that door, sec = seconds inside
function P.Router(cfg, grp)
  local net = P.Network(cfg)
  local T = ns.Data.travel
  local hubs, wings, cast = T.hubs, T.wings, T.cast
  local M = grp.members
  local N = #M
  local mage = grp.has.mage
  local breather = cfg.breather * 60
  local inns = net.inns
  local innOf = {}
  for i, id in ipairs(inns) do innOf[id] = i end

  local start
  if cfg.start ~= "door" then
    start = net.has(cfg.start) and hubs[cfg.start] and cfg.start or P.CAPITAL[cfg.faction]
  end
  local spot = P.Inside(cfg)
  local inside = spot and wings[spot]
  local START = inside and { exit = inside.door, out = inside.out, first = true } or { exit = start, out = 0, first = true }
  local homes = {}
  if innOf[cfg.bind] then homes[1] = innOf[cfg.bind] else
    for i = 1, #inns do homes[i] = i end
  end

  local function inn(h) return hubs[h].inn or 0 end
  local function port(h, i) return hubs[h].port[i] end
  local function bySec(a, b)
    if a.sec ~= b.sec then return a.sec < b.sec end
    return a.i < b.i
  end

  -- ---------------------------------------------------------------- single legs

  -- Ways from one stop to the next that use no cooldown, with and without setting a new home on the way.
  local openMemo = {}
  local function open(X, entry)
    local key = X.exit .. "|" .. X.out .. "|" .. entry
    local known = openMemo[key]
    if known then return known end
    local exit = X.exit
    local own = {}
    for m in pairs(grp.mounts) do
      local best = { sec = X.out + net.dist(m, exit, entry), k = "direct" }
      if mage then
        for _, c in ipairs(net.capitals) do
          local sec = cast.portal + port(c, 1) + net.dist(m, c, entry)
          if sec < best.sec then best = { sec = sec, k = "portal", cap = c } end
        end
      end
      own[m] = best
    end
    local m = grp.slow
    local all = {}
    for i, h in ipairs(inns) do
      local tail = 2 * inn(h) + cast.bind + net.dist(m, h, entry)
      local best = { i = i, h = h, sec = X.out + net.dist(m, exit, h) + tail, k = "direct" }
      if mage then
        for _, c in ipairs(net.capitals) do
          local sec = c == h and cast.portal + port(c, 2) + cast.bind + inn(c) + net.dist(m, c, entry)
            or cast.portal + port(c, 1) + net.dist(m, c, h) + tail
          if sec < best.sec then best = { i = i, h = h, sec = sec, k = "portal", cap = c } end
        end
      end
      all[i] = best
    end
    sort(all, bySec)
    local rebind = {}
    for i = 1, min(6, #all) do
      if all[i].sec < own[m].sec + 600 then rebind[#rebind + 1] = all[i] end
    end
    local w = { own = own, rebind = rebind }
    openMemo[key] = w
    P.Breathe()
    return w
  end

  -- Ways that start at the inn of the hearthstones.
  local homeMemo = {}
  local function fromHome(b, entry)
    local key = b .. ">" .. entry
    local known = homeMemo[key]
    if known then return known end
    local id = inns[b]
    local own, moon = {}, {}
    for m in pairs(grp.mounts) do
      own[m] = inn(id) + net.dist(m, id, entry)
      moon[m] = MOONGLADE + net.dist(m, "moonglade", entry)
    end
    local m = grp.slow
    local all = {}
    for i, h in ipairs(inns) do
      if i ~= b then
        all[#all + 1] = { i = i, h = h, k = "direct", sec = inn(id) + net.dist(m, id, h) + 2 * inn(h) + cast.bind + net.dist(m, h, entry) }
      end
    end
    sort(all, bySec)
    local rebind = {}
    for i = 1, min(4, #all) do
      if all[i].sec < own[m] + 600 then rebind[#rebind + 1] = all[i] end
    end
    local w = { own = own, moon = moon, rebind = rebind }
    homeMemo[key] = w
    P.Breathe()
    return w
  end

  --- The least a leg can take when every cooldown is ready: seconds with the same home, and a list of
  --- { new home, seconds, new home, seconds, ... }.
  local leastMemo = {}
  local NONE = {}
  local function least(X, entry, b)
    if entry:sub(1, 1) == "@" then return X.first and 0 or huge, NONE end
    local t0 = X.first and 0 or breather
    if not X.exit then return t0, NONE end
    local key = X.exit .. "|" .. X.out .. "|" .. entry .. "|" .. b .. (X.first and "|1" or "")
    local known = leastMemo[key]
    if known then return known.stay, known.rebind end
    local w, home = open(X, entry), fromHome(b, entry)
    local back = cfg.leaveTrick and not X.first and min(cast.hearth, cast.leave) or cast.hearth
    local own, best = {}, {}
    local stay = 0
    for i = 1, N do
      local m = M[i]
      own[i] = w.own[m.mount].sec
      best[i] = min(own[i], back + home.own[m.mount])
      if m.cls == "druid" then best[i] = min(best[i], home.moon[m.mount]) end
      stay = max(stay, best[i])
    end
    -- Three go ahead and summon the rest. Someone who is a little behind may still arrive on their own.
    for _, lock in ipairs(grp.locks) do
      for i = 1, N do
        for j = i + 1, N do
          if i ~= lock and j ~= lock then
            local there = max(best[lock], best[i], best[j])
            for c = 0, N do
              local wait = c == 0 and there or own[c]
              if wait >= there then
                local late = 0
                for k = 1, N do
                  if k ~= lock and k ~= i and k ~= j and own[k] > wait then late = late + 1 end
                end
                stay = min(stay, max(wait, X.out) + late * cast.summon)
              end
            end
          end
        end
      end
    end
    local sec = {}
    for _, r in ipairs(w.rebind) do sec[r.i] = min(sec[r.i] or huge, t0 + r.sec) end
    local go = cfg.leaveTrick and not X.first and cast.leave or cast.hearth
    for _, r in ipairs(home.rebind) do sec[r.i] = min(sec[r.i] or huge, t0 + go + r.sec) end
    local rebind = {}
    for i = 1, #inns do
      if sec[i] then
        rebind[#rebind + 1] = i
        rebind[#rebind + 1] = sec[i]
      end
    end
    leastMemo[key] = { stay = t0 + stay, rebind = rebind }
    P.Breathe()
    return t0 + stay, rebind
  end

  -- ---------------------------------------------------------------- the time a set of stops needs at least

  local function bitsOf(n)
    local on = {}
    for mask = 0, 2 ^ n - 1 do
      local t, m = {}, mask
      for i = 1, n do
        t[i] = m % 2 == 1
        m = math.floor(m / 2)
      end
      on[mask] = t
    end
    return on
  end
  local bitMemo = {}
  local function members(n)
    bitMemo[n] = bitMemo[n] or bitsOf(n)
    return bitMemo[n]
  end

  --- Travel that is still to come, at least, by [mask of visited stops][last stop][home]. [0][0] is the start.
  local restMemo = {}
  local function travelLeft(stops)
    local n = #stops
    local sig = {}
    for i, s in ipairs(stops) do sig[i] = s.entry .. ">" .. s.exit .. ">" .. s.out end
    sig = table.concat(sig, " ")
    if restMemo[sig] then return restMemo[sig] end
    local H = #inns
    local on = members(n)
    local stay, rebind = {}, {}
    for x = 0, n do
      local X = x == 0 and START or stops[x]
      stay[x], rebind[x] = {}, {}
      for y = 1, n do
        if x ~= y then
          local s, r = {}, {}
          for h = 1, H do s[h], r[h] = least(X, stops[y].entry, h) end
          stay[x][y], rebind[x][y] = s, r
        end
      end
    end
    local full = 2 ^ n - 1
    local left = { [full] = {} }
    local zero = {}
    for h = 1, H do zero[h] = 0 end
    for x = 1, n do left[full][x] = zero end
    for mask = full - 1, 0, -1 do
      local here = {}
      left[mask] = here
      local visited = on[mask]
      for x = mask == 0 and 0 or 1, mask == 0 and 0 or n do
        if x == 0 or visited[x] then
          local out = {}
          here[x] = out
          for h = 1, H do
            local best = huge
            for y = 1, n do
              if not visited[y] then
                local go = left[mask + 2 ^ (y - 1)][y]
                local c = stay[x][y][h] + go[h]
                if c < best then best = c end
                local r = rebind[x][y][h]
                for k = 1, #r, 2 do
                  c = r[k + 1] + go[r[k]]
                  if c < best then best = c end
                end
              end
            end
            out[h] = best
          end
        end
      end
      P.Breathe()
    end
    restMemo[sig] = left
    return left
  end

  --- Least time on the road for every set of places, by mask. `modes` are doors, `bit` tells the place (from 0).
  local function roadTimes(modes, places)
    local H = #inns
    local on = members(places)
    local size = 2 ^ places
    local best, cells = {}, {}
    for mask = 0, size - 1 do best[mask] = mask == 0 and 0 or huge end
    local function put(mask, y, h, sec)
      local cell = cells[mask]
      if not cell then
        cell = {}
        cells[mask] = cell
      end
      local row = cell[y]
      if not row then
        row = {}
        cell[y] = row
      end
      if sec < (row[h] or huge) then row[h] = sec end
      if sec < best[mask] then best[mask] = sec end
    end
    for y, m in ipairs(modes) do
      for _, h in ipairs(homes) do
        local stay, r = least(START, m.entry, h)
        if stay < huge then put(2 ^ m.bit, y, h, stay) end
        for k = 1, #r, 2 do put(2 ^ m.bit, y, r[k], r[k + 1]) end
      end
    end
    for mask = 1, size - 1 do
      for x, row in pairs(cells[mask] or NONE) do
        for y, m in ipairs(modes) do
          if not on[mask][m.bit + 1] then
            local to = mask + 2 ^ m.bit
            for h = 1, H do
              local t = row[h]
              if t then
                local stay, r = least(modes[x], m.entry, h)
                if stay < huge then put(to, y, h, t + stay) end
                for k = 1, #r, 2 do put(to, y, r[k], t + r[k + 1]) end
              end
            end
          end
        end
        P.Breathe()
      end
    end
    return best
  end

  -- ---------------------------------------------------------------- the search

  -- Players who travel alike can swap places: only shamans, druids and warlocks are special.
  local kind = {}
  for i, m in ipairs(M) do
    kind[i] = m.mount .. ((m.cls == "shaman" or m.cls == "druid" or m.cls == "warlock") and m.cls or "")
  end
  local order = {}
  for i = 1, N do order[i] = i end
  sort(order, function(a, b)
    if kind[a] ~= kind[b] then return kind[a] < kind[b] end
    return a < b
  end)

  --- Cooldowns of a label in a fixed order, so that two labels can be compared player by player.
  local function ranked(L)
    local s = {}
    local i = 1
    while i <= N do
      local j = i
      while j < N and kind[order[j + 1]] == kind[order[i]] do j = j + 1 end
      for k = i, j do
        local p = order[k]
        local a, b = max(L.hearth[p], L.T), L.recall[p] == huge and huge or max(L.recall[p], L.T)
        local q = k
        while q > i and (s[q * 2 - 3] > a or (s[q * 2 - 3] == a and s[q * 2 - 2] > b)) do
          s[q * 2 - 1], s[q * 2] = s[q * 2 - 3], s[q * 2 - 2]
          q = q - 1
        end
        s[q * 2 - 1], s[q * 2] = a, b
      end
      i = j + 1
    end
    return s
  end
  --- a is at least as good as b: earlier, and nobody's cooldown is worse from then on.
  local function covers(a, b)
    if a.T > b.T + EPS then return false end
    local p, q = a.rank, b.rank
    for i = 1, N * 2 do
      if p[i] > q[i] + EPS and p[i] ~= huge then return false end
    end
    return true
  end

  local OPEN = {}
  for i = 1, N do OPEN[i] = "open" end

  --- Fastest tour through all stops, or nil if none fits the limit (in seconds).
  local function solve(stops, limit)
    local n = #stops
    local full = 2 ^ n - 1
    local on = members(n)
    local left = travelLeft(stops)
    local inThere = {} -- seconds inside the stops that are still to come
    for mask = 0, full do
      local sum = 0
      for i = 1, n do
        if not on[mask][i] then sum = sum + stops[i].sec end
      end
      inThere[mask] = sum
    end
    local cap = (limit or huge) + 1e-9

    -- A heap with the label that can finish first on top.
    local heap, size, count = {}, 0, 0
    local function before(a, b)
      if a.f ~= b.f then return a.f < b.f end
      if a.depth ~= b.depth then return a.depth > b.depth end
      return a.id < b.id
    end
    local function insert(L)
      size = size + 1
      local i = size
      while i > 1 do
        local up = math.floor(i / 2)
        if before(heap[up], L) then break end
        heap[i] = heap[up]
        i = up
      end
      heap[i] = L
    end
    local function pop()
      local top, L = heap[1], heap[size]
      heap[size] = nil
      size = size - 1
      if size > 0 then
        local i = 1
        while true do
          local c = i * 2
          if c > size then break end
          if c < size and before(heap[c + 1], heap[c]) then c = c + 1 end
          if before(L, heap[c]) then break end
          heap[i] = heap[c]
          i = c
        end
        heap[i] = L
      end
      return top
    end

    local from, to, mask, depth, sec -- the leg that is looked at
    --- When the whole tour can be over if the group gets there at `at`, or nil if that is too late.
    local function hope(at, home)
      local f = at + sec + inThere[mask] + left[mask][to][home]
      if f <= cap then return f end
    end
    local function add(f, at, hearth, recall, home, how)
      count = count + 1
      if mask == full then cap = min(cap, f) end
      insert({ id = count, f = f, T = at + sec, at = at, hearth = hearth, recall = recall, home = home, firstHome = from.firstHome, prev = from, how = how, y = to, mask = mask, depth = depth })
    end

    --- Every sensible way to take one leg.
    local own, best, moon, recallAt, hearthAt, leaveAt = {}, {}, {}, {}, {}, {}
    local same = {}
    local function expand(L, X, entry)
      if entry:sub(1, 1) == "@" then
        if X.first then
          local f = hope(0, L.home)
          if f then add(f, 0, L.hearth, L.recall, L.home, { k = "there" }) end
        end
        return
      end
      local t0 = L.T + (X.first and 0 or breather)
      if not X.exit then
        local f = hope(t0, L.home)
        if f then add(f, t0, L.hearth, L.recall, L.home, { k = "there" }) end
        return
      end
      local w = open(X, entry)
      local home = fromHome(L.home, entry)
      local trick = cfg.leaveTrick and not X.first
      local direct, by = 0, 0
      for i = 1, N do
        local m = M[i]
        own[i] = t0 + w.own[m.mount].sec
        best[i] = own[i]
        if m.cls == "druid" then
          moon[i] = t0 + home.moon[m.mount]
          best[i] = min(best[i], moon[i])
        end
        if m.cls == "shaman" then
          recallAt[i] = max(t0, L.recall[i]) + cast.hearth + home.own[m.mount]
          best[i] = min(best[i], recallAt[i])
        end
        if trick then
          leaveAt[i] = t0 + cast.leave + home.own[m.mount]
          best[i] = min(best[i], leaveAt[i])
        end
        hearthAt[i] = max(t0, L.hearth[i]) + cast.hearth + home.own[m.mount]
        best[i] = min(best[i], hearthAt[i])
        direct = max(direct, own[i])
        by = max(by, best[i])
      end
      local f = hope(direct, L.home)
      if f then add(f, direct, L.hearth, L.recall, L.home, { k = "open" }) end
      for _, r in ipairs(w.rebind) do
        f = hope(t0 + r.sec, r.i)
        if f then add(f, t0 + r.sec, L.hearth, L.recall, r.i, { k = "open", rebind = r }) end
      end

      -- Give everyone in the list the cheapest way that is there in time: first what uses no cooldown,
      -- then Astral Recall, then the hearthstone.
      local function settle(when, a, b, c)
        local hearth, recall, use = {}, {}, {}
        for i = 1, N do hearth[i], recall[i], use[i] = L.hearth[i], L.recall[i], "open" end
        for i = 1, N do
          if (not a or i == a or i == b or i == c) and own[i] > when + EPS then
            local cls = M[i].cls
            if cls == "druid" and moon[i] <= when + EPS then use[i] = "moonglade"
            elseif cls == "shaman" and recallAt[i] <= when + EPS then
              use[i] = "recall"
              recall[i] = max(t0, L.recall[i]) + RECALL_COOLDOWN
            elseif trick and leaveAt[i] <= when + EPS then use[i] = "leave"
            elseif hearthAt[i] <= when + EPS then
              use[i] = "hearth"
              hearth[i] = max(t0, L.hearth[i]) + HEARTH_COOLDOWN
            end
          end
        end
        return hearth, recall, use
      end
      if by < direct - EPS then
        f = hope(by, L.home)
        if f then
          local hearth, recall, use = settle(by)
          add(f, by, hearth, recall, L.home, { k = "mix", use = use })
        end
      end

      -- Everyone home, then on to a new home on the way.
      local ready = t0
      if trick then ready = t0 + cast.leave - cast.hearth else
        for i = 1, N do
          local at = max(t0, L.hearth[i])
          if M[i].cls == "shaman" then at = min(at, max(t0, L.recall[i])) end
          ready = max(ready, at)
        end
      end
      for _, r in ipairs(home.rebind) do
        local at = ready + cast.hearth + r.sec
        f = hope(at, r.i)
        if f then
          local hearth, recall, use = {}, {}, {}
          for i = 1, N do
            hearth[i], recall[i] = L.hearth[i], L.recall[i]
            local h = max(t0, L.hearth[i])
            if trick then use[i] = "leave"
            elseif M[i].cls == "shaman" and max(t0, L.recall[i]) <= h then
              use[i] = "recall"
              recall[i] = max(t0, L.recall[i]) + RECALL_COOLDOWN
            else
              use[i] = "hearth"
              hearth[i] = h + HEARTH_COOLDOWN
            end
          end
          add(f, at, hearth, recall, r.i, { k = "mix", use = use, rebind = r })
        end
      end

      -- A warlock and two helpers go ahead and summon the rest.
      if not grp.locks[1] then return end
      for i = 1, N do
        same[i] = i
        for j = 1, i - 1 do
          if kind[i] == kind[j] and max(t0, L.hearth[i]) == max(t0, L.hearth[j]) and (L.recall[i] == L.recall[j] or max(t0, L.recall[i]) == max(t0, L.recall[j])) then
            same[i] = same[j]
            break
          end
        end
      end
      local seen = {}
      for _, lock in ipairs(grp.locks) do
        for i = 1, N do
          for j = i + 1, N do
            if i ~= lock and j ~= lock then
              local a, b = min(same[i], same[j]), max(same[i], same[j])
              local trio = (same[lock] * 8 + a) * 8 + b
              if not seen[trio] then
                seen[trio] = true
                local there = max(best[lock], best[i], best[j])
                local late = 0
                for k = 1, N do
                  if k ~= lock and k ~= i and k ~= j and own[k] > there + EPS then late = late + 1 end
                end
                if late > 0 then
                  local at = max(there, t0 + X.out) + late * cast.summon
                  f = hope(at, L.home)
                  if f then
                    local hearth, recall, use = settle(there, lock, i, j)
                    for k = 1, N do
                      if k ~= lock and k ~= i and k ~= j and own[k] > there + EPS then use[k] = "summoned" end
                    end
                    add(f, at, hearth, recall, L.home, { k = "trio", use = use })
                  end
                end
              end
            end
          end
        end
      end
    end

    local function grow(L)
      local X = L.y == 0 and START or stops[L.y]
      from, depth = L, L.depth + 1
      for y = 1, n do
        if not on[L.mask][y] then
          to, mask, sec = y, L.mask + 2 ^ (y - 1), stops[y].sec
          expand(L, X, stops[y].entry)
        end
      end
    end

    local ready, recall = {}, {}
    for i = 1, N do ready[i], recall[i] = 0, M[i].cls == "shaman" and 0 or huge end
    for _, home in ipairs(homes) do
      if left[0][0][home] + inThere[0] <= cap then
        grow({ T = 0, at = 0, hearth = ready, recall = recall, home = home, firstHome = home, how = { k = "there" }, y = 0, mask = 0, depth = 0 })
        P.Breathe()
      end
    end
    local closed = {}
    while size > 0 do
      local L = pop()
      if L.f > cap then return nil end
      if L.mask == full then
        L.stops = n
        return L
      end
      L.rank = ranked(L)
      local key = (L.mask * 16 + L.y) * 64 + L.home
      local list = closed[key]
      if not list then
        list = {}
        closed[key] = list
      end
      local covered = false
      for i = 1, #list do
        if covers(list[i], L) then
          covered = true
          break
        end
      end
      if not covered then
        list[#list + 1] = L
        grow(L)
      end
      P.Breathe()
    end
    return nil
  end

  -- ---------------------------------------------------------------- the result in pieces

  local function describe(L, prev, X, Y)
    local how = L.how
    local r = how.rebind
    local home = inns[prev.home]
    -- sec = the whole leg, pause = seconds of that spent selling and repairing first
    -- kind = there, open, mix or trio, bind = new home set on the way
    local info = { sec = L.at - prev.T, pause = X.first and 0 or breather, kind = how.k, lines = {}, summoned = {}, bind = r and r.h or "" }
    if how.k == "there" or not X.exit then return info end
    local entry = Y.entry

    local function join(list, more)
      for _, q in ipairs(more) do list[#list + 1] = q end
      return list
    end
    local function segments(k, m)
      if k == "moonglade" then return join({ { k = k, b = "moonglade", s = MOONGLADE } }, net.path(m, "moonglade", entry)) end
      if k ~= "open" then
        local go = { { k = k, b = home, s = (k == "leave" and cast.leave or cast.hearth) + inn(home) } }
        if not r then return join(go, net.path(m, home, entry)) end
        join(go, net.path(m, home, r.h))
        go[#go + 1] = { k = "bind", b = r.h, s = 2 * inn(r.h) + cast.bind }
        return join(go, net.path(m, r.h, entry))
      end
      local walk = X.out > 0 and { { k = "walk", s = X.out } } or {}
      if r then
        local portal = r.k == "portal"
        local straight = portal and r.cap == r.h
        local go = portal and { { k = "portal", b = r.cap, s = cast.portal + port(r.cap, straight and 2 or 1) } } or walk
        if not straight then join(go, net.path(m, portal and r.cap or X.exit, r.h)) end
        go[#go + 1] = { k = "bind", b = r.h, s = (straight and 1 or 2) * inn(r.h) + cast.bind }
        return join(go, net.path(m, r.h, entry))
      end
      local w = open(X, entry).own[m]
      if w.k == "portal" then return join({ { k = "portal", b = w.cap, s = cast.portal + port(w.cap, 1) } }, net.path(m, w.cap, entry)) end
      return join(walk, net.path(m, X.exit, entry))
    end

    for i, k in ipairs(how.use or OPEN) do
      if k == "summoned" then table.insert(info.summoned, i) else
        local line
        for _, l in ipairs(info.lines) do
          if l.k == k then line = l end
        end
        if not line then
          table.insert(info.lines, { who = { i }, k = k, mount = M[i].mount, segs = segments(k, M[i].mount) })
        else
          table.insert(line.who, i)
          -- People who move together arrive with the slowest of them.
          if M[i].mount < line.mount then line.mount, line.segs = M[i].mount, segments(k, M[i].mount) end
        end
      end
    end
    return info
  end

  --- The stops in order: when the group leaves the last place, gets here and is done here, and how it travels.
  local function trace(L, stops)
    local chain = {}
    local q = L
    while q.prev do
      table.insert(chain, 1, q)
      q = q.prev
    end
    local out = {}
    for i, l in ipairs(chain) do
      local prev = l.prev
      local X = prev.prev and stops[prev.y] or START
      out[i] = { stop = stops[l.y], from = prev.T, arrive = l.at, leave = l.T, travel = describe(l, prev, X, stops[l.y]) }
    end
    return out
  end

  return {
    Solve = solve,
    RoadTimes = roadTimes,
    Trace = trace,
    Inn = function(i) return inns[i] end,
    start = spot and cfg.start or start,
  }
end
