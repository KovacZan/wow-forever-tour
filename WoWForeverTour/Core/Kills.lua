-- What you looted today: ticks a boss once his Real is in your purse, forgets them at the daily reset, and counts the Reals you hold.
local _, ns = ...

ns.REAL = 3469 -- currency: Tarnished Undermine Real

local byEncounter, byNpc = {}, {}
local steps = {} -- "wing:step" to the step
local waiting = {} -- dead bosses whose Real is still in the corpse, the latest one last
for _, w in ipairs(ns.Data.wings) do
  for _, s in ipairs(w.steps) do
    local q = { wing = w, step = s, key = w.id .. ":" .. s.i, need = s.all and #(s.npc or {}) or 1 }
    steps[q.key] = q
    for i, id in ipairs(s.enc or {}) do
      -- A pair has its encounters one after the other: all of the first, then all of the second.
      q.part = q.part or {}
      q.part[id] = math.ceil(i * q.need / #s.enc)
      byEncounter[id] = byEncounter[id] or {}
      table.insert(byEncounter[id], q)
    end
    for _, id in ipairs(s.npc or {}) do
      byNpc[id] = byNpc[id] or {}
      table.insert(byNpc[id], q)
    end
  end
end

-- ------------------------------------------------------------------ one day

--- Bosses are open again after the daily reset.
local function newDay()
  local left = C_DateAndTime.GetSecondsUntilDailyReset() or 0
  -- Right after the login the game may not know it yet.
  if left <= 0 then return C_Timer.After(5, newDay) end
  local now = GetServerTime()
  if now >= ns.me.resetAt then
    local had = next(ns.me.looted) ~= nil
    ns.me.looted, ns.me.last, ns.me.began = {}, "", nil
    ns.me.resetAt = now + left
    if had then ns.FreshStart() end
  end
  C_Timer.After(left + 3, newDay)
end

--- Back to the morning: every boss alive, start and hearthstone as you set them.
function ns.FreshStart()
  local was = ns.me.morning
  if was then ns.me.cfg.start, ns.me.cfg.bind, ns.me.clock = was.start, was.bind, was.clock end
  ns.me.looted, ns.me.last, ns.me.began, ns.me.morning = {}, "", nil, nil
  ns.me.cfg.done = {}
  wipe(waiting)
  ns.Fire("settings")
  ns.Fire("loot")
  if ns.plan then ns.Replan() end
end

-- ------------------------------------------------------------------ bosses

function ns.Looted(wing, step) return ns.me.looted[wing .. ":" .. step] or false end

--- Tick or untick a boss.
function ns.SetLooted(wing, step, on)
  local key = wing .. ":" .. step
  if (ns.me.looted[key] or false) == (on or false) then return end
  if on then
    ns.KeepTime(wing, step)
    ns.me.last = wing
  end
  ns.me.looted[key] = on or nil
  ns.Fire("loot", wing, step, on)
end

--- Bosses of a wing that pay: how many are down, how many there are.
function ns.Progress(w)
  local got, all = 0, 0
  for _, s in ipairs(w.steps) do
    if s.r > 0 then
      all = all + 1
      if ns.Looted(w.id, s.i) then got = got + 1 end
    end
  end
  return got, all
end

--- Reals looted today, out of the ones that can be looted in a day.
function ns.Today()
  local got, all = 0, 0
  for key, q in pairs(steps) do
    all = all + q.step.r
    if ns.me.looted[key] then got = got + q.step.r end
  end
  return got, all
end

--- Tick a boss when he is dead and has paid.
local function settle(e)
  if not e.dead or not e.paid then return end
  tDeleteItem(waiting, e)
  ns.SetLooted(e.q.wing.id, e.q.step.i, true)
end

local early -- Reals that came before the game said who died: how many, and when

--- Somebody died or gets looted. `kind` is "enc" or "npc", `part` tells which one of a pair.
local function down(q, kind, part)
  if ns.Looted(q.wing.id, q.step.i) then return end
  local e
  for i, x in ipairs(waiting) do
    if x.q == q then e = table.remove(waiting, i) break end
  end
  e = e or { q = q, enc = {}, npc = {} }
  waiting[#waiting + 1] = e -- the latest one: his Real comes next
  -- Encounters and mobs are counted apart, so that one dragon is never taken for two.
  e[kind][part] = true
  local n = 0
  for _ in pairs(e[kind]) do n = n + 1 end
  e.dead = e.dead or n >= q.need
  -- No Real to wait for: he has none, or the purse is full.
  local most, sure = ns.Cap()
  if q.step.r == 0 or sure and ns.Held() >= most then e.paid = true end
  if not e.paid and early and GetTime() - early.at < 5 then
    e.paid = true
    early.n = early.n - q.step.r
    if early.n <= 0 then early = nil end
  end
  settle(e)
end

--- The same encounter or mob can belong to two wings. Take the one the group stands in.
local function here(list)
  local id = select(8, GetInstanceInfo())
  for _, q in ipairs(list) do
    if q.wing.instance == id then return q end
  end
end

local function encounter(id)
  local q = byEncounter[id] and here(byEncounter[id])
  if q then down(q, "enc", q.part[id]) end
end
ns.Game("BOSS_KILL", encounter)
ns.Game("ENCOUNTER_END", function(id, _, _, _, success)
  if success == 1 then encounter(id) end
end)

--- Bosses without an encounter: by the mob that died. The game may keep the mob secret, then you tick it yourself.
local function died(guid)
  if not guid or not ns.Readable(guid) then return end
  local kind, _, _, _, _, npc = strsplit("-", guid)
  npc = (kind == "Creature" or kind == "Vehicle") and tonumber(npc)
  local q = npc and byNpc[npc] and here(byNpc[npc])
  if q then down(q, "npc", q.need > 1 and npc or 1) end
end
ns.Game("UNIT_DIED", died)
ns.Game("PARTY_KILL", function(_, guid) died(guid) end)
ns.Game("LOOT_OPENED", function()
  for slot = 1, GetNumLootItems() do
    -- Who had it in the bags, and how many: several mobs when all of them are looted at once.
    local from = { GetLootSourceInfo(slot) }
    for i = 1, #from, 2 do died(from[i]) end
  end
end)

-- ------------------------------------------------------------------ where you are

--- Wing you are standing in. Two wings can share a map: then the one that is next on your tour.
function ns.HereWing()
  local _, kind, _, _, _, _, _, id = GetInstanceInfo()
  if kind ~= "party" and kind ~= "raid" then return nil end
  local first, open
  local function look(w)
    if w.instance ~= id then return end
    first = first or w
    local got, all = ns.Progress(w)
    if not open and got < all then open = w end
  end
  if ns.plan then
    for _, s in ipairs(ns.plan.stops) do
      for _, q in ipairs(s.stop.parts) do look(ns.Wing(q.run.id)) end
    end
  end
  -- The last boss tells the wing best, as long as there is something left in it.
  local last = ns.me.last ~= "" and ns.Wing(ns.me.last)
  if last and last.instance == id then
    local got, all = ns.Progress(last)
    if got < all then return last end
  end
  if not open then
    for _, w in ipairs(ns.Data.wings) do look(w) end
  end
  return open or first
end

-- ------------------------------------------------------------------ the purse

function ns.Held()
  local info = C_CurrencyInfo.GetCurrencyInfo(ns.REAL)
  return info and info.quantity or 0
end
--- The most Reals you can hold, and true if the game says so. Guides give 165 or 250: without the game the lower one counts.
function ns.Cap()
  local info = C_CurrencyInfo.GetCurrencyInfo(ns.REAL)
  local most = info and not info.useTotalEarnedForMaxQty and info.maxQuantity or 0
  if most > 0 then return most, true end
  return 165, false
end

--- `n` Reals arrived. They belong to the boss who died or was looted last, and to the ones before him if there are more.
local function paid(n)
  local _, kind, _, _, _, _, _, id = GetInstanceInfo()
  if kind ~= "party" and kind ~= "raid" then return end
  local latest
  local got = {}
  for i = #waiting, 1, -1 do
    local e = waiting[i]
    if e.q.wing.instance == id and not e.paid then
      latest = latest or e
      if e.q.step.r <= n then
        n = n - e.q.step.r
        got[#got + 1] = e
      end
    end
  end
  -- Fewer than he pays: the purse is full now.
  if not got[1] then got[1] = latest end
  if not got[1] then early = { n = n, at = GetTime() } end
  for _, e in ipairs(got) do
    e.paid = true
    settle(e)
  end
end

local purse = 0
ns.Game("CURRENCY_DISPLAY_UPDATE", function(id)
  if id ~= ns.REAL then return end
  local held = ns.Held()
  local more = held - purse
  purse = held
  if more > 0 then paid(more) end
  ns.Fire("reals")
end)

ns.On("ready", function()
  purse = ns.Held()
  newDay()
end)
