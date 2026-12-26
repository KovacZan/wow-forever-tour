-- The tour for others: party chat, waypoints, and a new plan from where you stand.
local _, ns = ...
local W = ns.Words

-- ------------------------------------------------------------------ time of day

local function now()
  if C_CVar.GetCVarBool("timeMgrUseLocalTime") then
    local t = date("*t")
    return t.hour * 60 + t.min
  end
  local h, m = GetGameTime()
  return h * 60 + m
end

--- Minutes after midnight when the tour starts: the time you set, or now. It stands still after the first boss.
function ns.StartClock() return ns.me.began or ns.me.clock or now() end

--- A boss is about to be ticked. If he is at the stop that is next, the tour moves in time so that he is due right now,
--- and the times of the later stops are right again.
function ns.KeepTime(wing, step)
  local i = ns.NextStop()
  local s = i and ns.plan.stops[i]
  for _, q in ipairs(s and s.stop.parts or {}) do
    local at = s.arrive + q.at
    for _, x in ipairs(q.run.id == wing and q.run.steps or {}) do
      at = at + x.sec
      if x.id == step then
        ns.me.began = now() - at / 60
        return
      end
    end
  end
  ns.me.began = ns.me.began or ns.StartClock()
end

--- 1150 gives "7:10 pm", or "19:10" if the clock at the minimap shows 24 hours.
function ns.DayTime(minutes)
  local t = W.Round(minutes) % 1440
  local h, m = math.floor(t / 60), t % 60
  if C_CVar.GetCVarBool("timeMgrUseMilitaryTime") then return ("%02d:%02d"):format(h, m) end
  return ("%d:%02d %s"):format((h + 11) % 12 + 1, m, h < 12 and "am" or "pm")
end
--- Time of day, `sec` seconds after the start.
function ns.Clock(sec) return ns.DayTime(ns.StartClock() + (sec or 0) / 60) end

-- ------------------------------------------------------------------ party chat

--- The tour in lines that fit into chat.
function ns.ChatLines(p)
  local lines = { ("World Tour: %s, about %s. Hearthstones in %s."):format(W.Reals(p.reals), W.Dur(p.sec), W.Place(p.bind)) }
  local cur = ""
  for i, s in ipairs(p.stops) do
    local wings = ""
    if #s.stop.parts > 1 then
      local names = {}
      for k, q in ipairs(s.stop.parts) do names[k] = ns.Wing(q.run.id).short:gsub("^DM ", ""):gsub("^Strat ", "") end
      wings = " " .. table.concat(names, "+")
    end
    local x = ("%d) %s %s%s (%d)"):format(i, ns.Clock(s.arrive), ns.PlaceOf(s.stop.loc).name, wings, s.stop.reals)
    -- Chat cuts messages off at 255 characters.
    if #cur + #x + 1 > 240 then
      lines[#lines + 1] = cur
      cur = x
    else
      cur = cur == "" and x or cur .. " " .. x
    end
  end
  if cur ~= "" then lines[#lines + 1] = cur end
  return lines
end

--- Send the tour to the group, or show it to you when you are alone.
function ns.Share()
  if not ns.plan or not ns.plan.stops[1] then return end
  local kind = IsInRaid() and "RAID" or IsInGroup() and "PARTY"
  if kind and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
    ns.Print("The game doesn't let addons write to chat right now. Try again after the fight.")
    return
  end
  for _, line in ipairs(ns.ChatLines(ns.plan)) do
    if kind then C_ChatInfo.SendChatMessage(line, kind) else ns.Print(line) end
  end
  if not kind then ns.Print("You are not in a group, so only you can see this.") end
end

-- ------------------------------------------------------------------ waypoints

--- Put a pin at a place on the map, and the game's marker on the screen that points to it. Uses TomTom if you have it.
function ns.Waypoint(way, name)
  local x, y = way.x / 100, way.y / 100
  if TomTom and TomTom.AddWaypoint then
    TomTom:AddWaypoint(way.map, x, y, { title = name, from = "WoW Forever Tour" })
  elseif C_Map.CanSetUserWaypointOnMap(way.map) and C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(way.map, x, y)) then
    C_SuperTrack.SetSuperTrackedUserWaypoint(true) -- without this it is only a pin on the map
  else
    ns.Print(("%s: %s %.1f, %.1f"):format(name, ns.MapName(way.map), way.x, way.y))
    return
  end
  PlaySound(SOUNDKIT.UI_MAP_WAYPOINT_CLICK_TO_PLACE)
  ns.Print(("Waypoint set: %s, %s %.1f, %.1f."):format(name, ns.MapName(way.map), way.x, way.y))
end
function ns.MapName(map)
  local info = C_Map.GetMapInfo(map)
  return info and info.name or ""
end

--- The next stop that still has something to loot.
function ns.NextStop()
  for i, s in ipairs(ns.plan and ns.plan.stops or {}) do
    for k, q in ipairs(s.stop.parts) do
      local got, all = ns.Progress(ns.Wing(q.run.id))
      if got < all then
        for _, step in ipairs(q.run.steps) do
          if step.reals > 0 and not ns.Looted(q.run.id, step.id) then return i, k end
        end
      end
    end
  end
end

--- Point to the next dungeon of the tour.
function ns.WaypointNext()
  local i, k = ns.NextStop()
  if not i then return ns.Print(ns.plan and "Every stop of this tour is done." or "There is no tour yet. Open the window first.") end
  local w = ns.Wing(ns.plan.stops[i].stop.parts[k].run.id)
  ns.Waypoint(w.way, w.name)
end

--- The seller of everything: Pix Xizzix in Booty Bay.
ns.PIX = { map = 1434, x = 28.4, y = 75.8 }

-- ------------------------------------------------------------------ plan from here

-- Maps of the big cities. A place in there can be far from the flight master.
local CITY = {
  [1453] = "stormwind", [1455] = "ironforge", [1457] = "darnassus",
  [1454] = "orgrimmar", [1456] = "thunderbluff", [1458] = "undercity",
}

--- A town for your side?
local function open(id)
  local h = ns.Data.travel.hubs[id]
  return h and (h.f == ns.me.cfg.faction or h.f == "B")
end

--- Town of your side that is closest to you, if you are outside. With `reach` it has to have an inn, and to be within that many yards.
local function nearest(reach)
  local map = C_Map.GetBestMapForUnit("player")
  if map and open(CITY[map]) then return CITY[map] end
  local at = map and C_Map.GetPlayerMapPosition(map, "player")
  if not at then return nil end
  local continent, pos = C_Map.GetWorldPosFromMapPos(map, at)
  if not pos then return nil end
  local best, dist
  for _, id in ipairs(ns.Data.travel.hubOrder) do
    local h = ns.Data.travel.hubs[id]
    if h.c == continent and open(id) and (h.inn or not reach) then
      local d = (h.x - pos.x) ^ 2 + (h.y - pos.y) ^ 2
      if d < (dist or (reach or math.huge) ^ 2) then best, dist = id, d end
    end
  end
  return best
end

--- Inn your hearthstone points to, if the tour knows it. The game only gives the name of the place around the inn, like
--- "Valley of Strength", in its own language. So the town counts that you were in when you set it, and before that the name.
function ns.MyInn()
  local name, inn = GetBindLocation(), ns.me.inn
  if inn and inn.name == name and open(inn.id) then return inn.id end
  for _, id in ipairs(ns.Data.travel.hubOrder) do
    local h = ns.Data.travel.hubs[id]
    if h.inn and open(id) and name:sub(1, #h.n) == h.n then return id end -- "Stormwind City" is Stormwind
  end
end
ns.Game("HEARTHSTONE_BOUND", function()
  local id = nearest(400)
  -- A moment later the new name is there for sure.
  C_Timer.After(0.5, function()
    ns.me.inn = id and { name = GetBindLocation(), id = id } or nil
    ns.Fire("settings")
  end)
end)

--- Plan what is left of the day, from the dungeon or town you are in.
function ns.FromHere()
  local cfg = ns.me.cfg
  ns.me.morning = ns.me.morning or { start = cfg.start, bind = cfg.bind, clock = ns.me.clock }
  local wing = ns.HereWing()
  cfg.bind = ns.MyInn() or (ns.plan and ns.me.last ~= "" and ns.Planner.HomeAt(ns.plan, ns.me.last)) or cfg.bind
  cfg.start = wing and "@" .. wing.id or nearest() or cfg.start
  cfg.done = ns.Planner.copy(ns.me.looted)
  -- On the road already: the rest starts now.
  if next(ns.me.looted) then ns.me.clock = nil end
  ns.me.began = nil
  ns.Changed()
end
