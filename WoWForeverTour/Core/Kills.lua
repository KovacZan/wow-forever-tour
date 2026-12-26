-- What you looted today: ticks bosses by itself, forgets them at the daily reset, and counts the Reals you hold.
local _, ns = ...

ns.REAL = 3469 -- currency: Tarnished Undermine Real

local byEncounter, byNpc = {}, {}
local steps = {} -- "wing:step" to the step
for _, w in ipairs(ns.Data.wings) do
  for _, s in ipairs(w.steps) do
    local q = { wing = w, step = s, key = w.id .. ":" .. s.i, need = s.all and #(s.npc or {}) or 1 }
    steps[q.key] = q
    for _, id in ipairs(s.enc or {}) do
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

local seen = {} -- for steps with several mobs: which of them are dead
local function down(q, npc)
  if q.need > 1 and npc then
    seen[q.key] = seen[q.key] or {}
    seen[q.key][npc] = true
    local n = 0
    for _ in pairs(seen[q.key]) do n = n + 1 end
    if n < q.need then return end
  end
  seen[q.key] = nil
  ns.SetLooted(q.wing.id, q.step.i, true)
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
  if q then down(q) end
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
  if q then down(q, npc) end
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
ns.Game("CURRENCY_DISPLAY_UPDATE", function(id)
  if id == ns.REAL then ns.Fire("reals") end
end)

ns.On("ready", newDay)
