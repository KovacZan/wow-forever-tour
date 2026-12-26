-- The fifth tab: group, dungeons, keys, travel, and what shows on the screen.
local _, ns = ...
local U, W, P = ns.UI, ns.Words, ns.Planner

-- id, name, what it is for, item
local KEYS = {
  { "skeleton", "Skeleton Key", "Scholomance. A rogue works too.", 13704 },
  { "shadowforge", "Shadowforge Key", "Blackrock Depths. With neither key nor rogue, about 10 minutes longer.", 11000 },
  { "seal", "Seal of Ascension", "Upper Blackrock Spire.", 12344 },
  { "city", "Key to the City", "Only to enter Stratholme by the undead gate. A rogue works too.", 12382 },
  { "crescent", "Crescent Key", "Dire Maul West, North and the back door to East. A rogue works too.", 18249 },
  { "dawn", "Marduk and Vectus can be attacked", "Scholomance. In Classic they stay neutral without quest progress." },
  { "blood", "Blood of Innocents drops for us", "Summons Kirtonos in Scholomance.", 13523 },
  { "egg", "Egg of Hakkar", "Summons the Avatar in Sunken Temple.", 10465 },
}

local view

-- ------------------------------------------------------------------ choices

local function hubs(inn)
  local T, list = ns.Data.travel, {}
  for _, id in ipairs(T.hubOrder) do
    local h = T.hubs[id]
    if (h.f == ns.me.cfg.faction or h.f == "B") and (h.inn or not inn) then list[#list + 1] = { id, h.n } end
  end
  table.sort(list, function(a, b) return a[2] < b[2] end)
  return list
end
local function starts()
  local capital = P.CAPITAL[ns.me.cfg.faction]
  local list = { { "", W.Place(capital) }, { "door", "At the first dungeon" } }
  local inside = P.Inside(ns.me.cfg)
  if inside then list[#list + 1] = { ns.me.cfg.start, "Inside " .. ns.Wing(inside).short } end
  for _, q in ipairs(hubs()) do
    if q[1] ~= capital then list[#list + 1] = q end
  end
  return list
end
local function inns()
  local list = hubs(true)
  table.insert(list, 1, { "", "Best inn for the tour" })
  return list
end
local function weeklies()
  local list = { { "", "None" } }
  for _, q in ipairs(ns.Data.weekly) do list[#list + 1] = { q.id, q.n } end
  return list
end

-- ------------------------------------------------------------------ building

local function build(f)
  view = { f = f, all = {} }
  local at, y -- column and height

  local function add(widget) view.all[#view.all + 1] = widget end
  local function headline(text, gap)
    y = y + (gap or 0)
    U.Headline(f, text, 284):SetPoint("TOPLEFT", at, -y)
    y = y + 30
  end
  local function check(text, get, set, tip, step)
    local c = U.Check(f, text, get, set, tip)
    c:SetPoint("TOPLEFT", f, "TOPLEFT", at / 0.75, -y / 0.75)
    add(c)
    y = y + (step or 24)
    return c
  end
  local function field(text, widget, tip)
    local t = U.Text(f, "GameFontHighlight")
    t:SetPoint("TOPLEFT", at, -y - 7)
    t:SetText(text)
    widget:SetPoint("TOPRIGHT", f, "TOPLEFT", at + 284, -y)
    if tip then U.Tip(widget, text, tip) end
    add(widget)
    y = y + 29
  end
  local function minutes(key, most)
    local box = CreateFrame("Frame", nil, f)
    box:SetSize(70, 24)
    local unit = U.Text(box, "GameFontHighlight")
    unit:SetPoint("RIGHT")
    unit:SetText("min")
    local e = U.Number(box, 34, function(v) ns.Set(key, math.min(most, v or P.DEFAULTS[key])) end)
    e:SetPoint("RIGHT", unit, "LEFT", -5, 0)
    function box:Refresh() e:Refresh(ns.me.cfg[key]) end
    return box
  end
  local function plain(key)
    return function() return ns.me.cfg[key] end, function(v) ns.Set(key, v) end
  end

  -- Group, travel.
  at, y = 4, 36
  headline("Your group")
  view.group = ns.GroupButtons(f, 34, 8)
  view.group:SetPoint("TOPLEFT", at + 2, -y - 1)
  local take = U.Button(f, "Ask party", 76, function()
    if not ns.TakeParty() then ns.Print("The tour is planned for these classes already.") end
  end)
  take:SetPoint("TOPRIGHT", f, "TOPLEFT", at + 284, -y - 7)
  U.Tip(take, "Take the classes from your party", "Seats of people who are still missing keep what you planned for them.")
  add(view.group)
  y = y + 42
  check("Follow the party when it is full", function() return ns.me.party end, function(on)
    ns.me.party = on
    if on and #ns.PartyClasses() == 5 then ns.TakeParty() end
  end, "Five people in the party, and the tour is planned for their classes. Mounts stay as you set them.")
  field("How fast you clear", ns.PaceDropdown(f, 140))
  headline("Travel", 8)
  field("Start from", U.Dropdown(f, 178, starts, plain("start")))
  field("Hearthstone", U.Dropdown(f, 178, inns, plain("bind")))
  field("Start at", ns.StartDropdown(f, 140))
  field("Break between places", minutes("breather", 20))
  field("Filling the UBRS raid", minutes("regroup", 60))
  y = y + 2
  check("Leave the group to get home", function() return ns.me.cfg.leaveTrick end, function(on) ns.Set("leaveTrick", on) end,
    "Leaving inside an instance sent you to your inn in Classic. Nobody has confirmed it for Forever.")

  -- Dungeons, weekly.
  at, y = 310, 4
  headline("Dungeons")
  for _, w in ipairs(ns.Data.wings) do
    check(w.name, function() return not ns.me.cfg.off[w.id] end, function(on) ns.SetOff(w.id, not on) end,
      w.size == 10 and "For ten players." or w.zone .. ".", 23)
  end
  headline("Extras", 10)
  field("Weekly quest", U.Dropdown(f, 178, weeklies, plain("weekly")), "Pix Xizzix in Booty Bay gives it. What it asks for drops from the last bosses, so they are worth more gold in the plan.")
  y = y + 2
  check("Count one Real for the Seven", function() return ns.me.cfg.seven end, function(on) ns.Set("seven", on) end,
    "Blackrock Depths. Some players report it, no list confirms it.")

  -- Keys, screen.
  at, y = 616, 4
  headline("Keys and quest items")
  view.keys = {}
  for i, q in ipairs(KEYS) do
    local c = check(q[2], function() return ns.me.cfg.keys[q[1]] end, function(on)
      local keys = P.copy(ns.me.cfg.keys)
      keys[q[1]] = on
      ns.Set("keys", keys)
    end, q[3], 23)
    local have = U.Text(f, "GameFontGreenSmall")
    have:SetPoint("LEFT", c.label, "RIGHT", 6, 0)
    view.keys[i] = { item = q[4], text = have }
  end
  headline("On your screen", 10)
  check("Button at the minimap", function() return ns.db.button end, function(on)
    ns.db.button = on
    ns.Fire("settings")
  end, "Without it, /wft and the game's own list of addons at the minimap still open this window.")
  check("Start the tracker by itself", function() return ns.db.tracker end, function(on)
    ns.db.tracker = on
    ns.Fire("settings")
  end, "With the first boss you loot on a day. The tracker is a small list like the one for quests: the way to the next stop, and the bosses once you are inside.")
  check("Lock its place", function() return ns.db.lockTracker end, function(on)
    ns.db.lockTracker = on
    ns.Fire("settings")
  end)
  local note = U.Text(f, "GameFontDisableSmall", 284)
  note:SetPoint("TOPLEFT", at, -y - 14)
  note:SetSpacing(2)
  note:SetText(("Times and prices are from wowforevertour.com, checked on %s. Clear times are for an average group. Mob positions and drop rates come from Classic data, so treat them as a guide."):format(W.Day(ns.Data.checked)))
  local reset = U.Button(f, "Defaults", 100, ns.Defaults)
  reset:SetPoint("BOTTOMRIGHT", 0, 2)
  U.Tip(reset, "Back to the defaults", "Your group, prices and looted bosses stay.")
end

local function refresh()
  for _, w in ipairs(view.all) do w:Refresh() end
  for _, q in ipairs(view.keys) do
    q.text:SetText(q.item and C_Item.GetItemCount(q.item, true) > 0 and "you have it" or "")
  end
end

ns.AddTab({ id = "options", name = "Options", icon = "INV_Misc_Gear_01", build = build, refresh = refresh })
