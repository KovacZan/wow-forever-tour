-- Words and numbers.
local _, ns = ...

ns.CLASS_NAME = {
  warrior = "Warrior", paladin = "Paladin", hunter = "Hunter", rogue = "Rogue", priest = "Priest",
  shaman = "Shaman", mage = "Mage", warlock = "Warlock", druid = "Druid",
}

local W = {}
ns.Words = W

function W.Upper(s) return s:sub(1, 1):upper() .. s:sub(2) end
function W.Lower(s) return s:sub(1, 1):lower() .. s:sub(2) end

--- { "a", "b", "c" } gives "a, b and c"
function W.List(a)
  if #a < 2 then return a[1] or "" end
  return table.concat(a, ", ", 1, #a - 1) .. " and " .. a[#a]
end

function W.Reals(n) return n .. (n == 1 and " Real" or " Reals") end

local function round(x) return math.floor(x + 0.5) end
W.Round = round

--- 4380 gives "1 h 13 min"
function W.Dur(sec)
  if sec < 55 then return round(sec) .. " s" end
  local m = round(sec / 60)
  if m < 60 then return m .. " min" end
  if m % 60 == 0 then return math.floor(m / 60) .. " h" end
  return ("%d h %d min"):format(math.floor(m / 60), m % 60)
end

--- 73 gives "1:13"
function W.Exact(sec)
  sec = round(sec)
  return ("%d:%02d"):format(math.floor(sec / 60), sec % 60)
end

--- 13.96 gives "14.0 g"
function W.Gold(x, digits)
  if x >= 100 then return round(x) .. " g" end
  return ("%." .. (digits or 1) .. "f g"):format(x)
end

--- How many of something a run drops on average: "about 6", or the chance for less than one.
function W.Often(n)
  if n >= 1.5 then return "about " .. round(n) end
  if n >= 0.75 then return "about 1" end
  return round(n * 100) .. "%"
end

--- "2026-12-16" gives "December 16"
local MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }
function W.Day(iso)
  local _, m, d = iso:match("(%d+)-(%d+)-(%d+)")
  return MONTHS[tonumber(m)] .. " " .. tonumber(d)
end

function W.Place(id)
  local T = ns.Data.travel
  local q = T.hubs[id] or T.doors[id]
  return q and q.n or id
end

-- ------------------------------------------------------------------ dungeons

local wings, places = {}, {}
for _, w in ipairs(ns.Data.wings) do wings[w.id] = w end
for _, p in ipairs(ns.Data.places) do places[p.id] = p end
function ns.Wing(id) return wings[id] end
function ns.PlaceOf(id) return places[id] end

--- What players call a wing once the place is clear.
local SIDE = { dme = "East", dmw = "West", dmn = "North", live = "Live side", ud = "Undead side" }
function W.Side(w) return SIDE[w.id] or w.short end

--- "warrior", or "mage 2" when there are several.
function W.Member(group, i)
  local cls, same, nth = group[i].cls, 0, 0
  for j, m in ipairs(group) do
    if m.cls == cls then
      same = same + 1
      if j <= i then nth = nth + 1 end
    end
  end
  local name = ns.CLASS_NAME[cls]:lower()
  return same > 1 and name .. " " .. nth or name
end
function W.Members(group, who)
  local names = {}
  for i, at in ipairs(who) do names[i] = W.Member(group, at) end
  return W.List(names)
end

--- What somebody is good for on this tour, in one line. `v` = { cls, sec = seconds saved, lost = Reals only this class brings }
function W.Saves(v)
  if v.lost > 0 then return ("Good for %s on this tour"):format(W.Reals(v.lost)) end
  if v.sec > 30 and v.sec < math.huge then return ("Saves %s on this tour"):format(W.Dur(v.sec)) end
  return "Saves no time on this tour"
end
--- And why.
function W.Job(v, p)
  local helps = v.lost > 0 or v.sec > 30
  if v.cls == "mage" then
    return helps and "Portals from inside a dungeon, with no cooldown." or "Portals don't beat your hearthstones on this route."
  elseif v.cls == "warlock" then
    return helps and "Three go ahead, the others get summoned."
      or "Summons save nothing when all five travel at the same speed. They buy breaks: two players can sit out any trip for 24 seconds."
  elseif v.cls == "shaman" then
    return helps and "Always has a way home ready, so can always help with the summons."
      or "Astral Recall moves only the shaman. The other four need their hearthstones, and these dungeons are long enough to recharge them."
  elseif v.cls == "priest" then
    if helps then return "Levitate for the jump in Blackmaw Hold." end
    for _, s in ipairs(p.stops) do
      if s.stop.loc == "bmh" then return "Levitate works for the jump in Blackmaw Hold, but someone else covers that too." end
    end
  elseif v.cls == "rogue" then
    return helps and "Opens the doors you have no key for." or "You have every key, so no door needs picking."
  elseif v.cls == "druid" then
    return helps and "Teleport: Moonglade puts a summon helper in place." or "Teleport: Moonglade is never the fastest way on this tour."
  elseif v.cls == "hunter" then
    return "No travel skill the group can use. Kites Drakkisath."
  end
  return "No travel skill the group can use."
end

local WHY = {
  off = "You left it out",
  seal = "Nobody has the Seal of Ascension",
  skeleton = "Nobody can open the Skeleton Key door",
  done = "Everything here is done for today",
  door = "No way in with the keys you have",
}
function W.Why(code) return WHY[code] or "It did not fit into your time" end

-- ------------------------------------------------------------------ travel

--- One piece of a journey in words.
function W.Say(q)
  local to = q.b and q.b ~= "" and W.Place(q.b) or ""
  if q.k == "walk" then return "walk out" end
  if q.k == "hearth" then return "hearth to " .. to end
  if q.k == "recall" then return "Astral Recall to " .. to end
  if q.k == "leave" then return "leave the group and land in " .. to end
  if q.k == "portal" then return "portal to " .. to end
  if q.k == "moonglade" then return "teleport to Moonglade" end
  if q.k == "fly" then return "fly to " .. to end
  if q.k == "ride" then return "ride to " .. to end
  if q.k == "bind" then return "set the hearthstone in " .. to end
  return q.k .. " to " .. to
end

--- Lines that need showing. Astral Recall is only a detail when the others use their hearthstones.
function W.Lines(t)
  local out = {}
  for _, l in ipairs(t.lines) do
    if l.k ~= "recall" or #t.lines == 1 then out[#out + 1] = l end
  end
  return out
end

--- A leg in one sentence: "Hearth to Kargath, ride to Blackrock Mountain"
function W.Leg(t, plan)
  if t.kind == "there" then return "" end
  local group = plan.cfg.group
  local function chain(segs)
    local parts = {}
    for _, q in ipairs(segs) do
      if q.k ~= "walk" or #segs == 1 then parts[#parts + 1] = W.Say(q) end
    end
    return table.concat(parts, ", ")
  end
  local lines = W.Lines(t)
  if t.kind == "trio" then
    local ahead = {}
    for _, l in ipairs(lines) do
      for _, i in ipairs(l.who) do ahead[#ahead + 1] = i end
    end
    table.sort(ahead)
    return ("%s go ahead: %s. Then summon the %s"):format(W.Upper(W.Members(group, ahead)), chain(lines[1].segs), W.Members(group, t.summoned))
  end
  if #lines == 1 then return W.Upper(chain(lines[1].segs)) end
  local out = {}
  for i, l in ipairs(lines) do out[i] = W.Upper(W.Members(group, l.who)) .. ": " .. chain(l.segs) end
  return table.concat(out, ". ")
end
