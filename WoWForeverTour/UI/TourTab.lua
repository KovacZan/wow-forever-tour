-- The first tab: your group and goal on top, the way on the map, and the stops as a list.
local _, ns = ...
local U, W, P = ns.UI, ns.Words, ns.Planner

local GOALS = { { "all", "Every Real" }, { "reals", "Most Reals" }, { "gold", "Most gold" } }
local PACES = { { 1, "Average" }, { 0.8, "Solid" }, { 0.65, "Fast" } }
local LIST = 306 -- width of the rows

local view -- the parts of the tab, once it is built

-- ------------------------------------------------------------------ tooltips that other parts use too

local function pair(tip, left, right)
  GameTooltip_AddColoredDoubleLine(tip, left, right, NORMAL_FONT_COLOR, HIGHLIGHT_FONT_COLOR, false)
end

--- One stop of the tour.
function ns.StopTip(tip, i)
  local s = ns.plan.stops[i]
  if not s then return false end
  GameTooltip_SetTitle(tip, ("%d. %s"):format(i, ns.PlaceOf(s.stop.loc).name))
  for _, q in ipairs(s.stop.parts) do
    local w = ns.Wing(q.run.id)
    pair(tip, #s.stop.parts > 1 and W.Side(w) or w.zone, ("%s, %s"):format(ns.Clock(s.arrive + q.at), W.Dur(q.run.sec)))
    local names = {}
    for _, step in ipairs(q.run.steps) do
      if step.reals > 0 then
        for _, x in ipairs(w.steps) do
          if x.i == step.id then names[#names + 1] = x.n .. (x.r > 1 and " x" .. x.r or "") end
        end
      end
    end
    GameTooltip_AddHighlightLine(tip, table.concat(names, ", "))
  end
  pair(tip, "Pays", ("%d %s and about %s"):format(s.stop.reals, U.COIN, W.Gold(s.stop.gold)))
end

--- The way to a stop, step by step.
function ns.LegTip(tip, i)
  local p = ns.plan
  local s = p.stops[i]
  if not s or s.travel.kind == "there" then return false end
  local t, group = s.travel, p.cfg.group
  GameTooltip_SetTitle(tip, "To " .. ns.PlaceOf(s.stop.loc).name)
  if t.pause > 0 then pair(tip, "Sell, repair, drink", W.Exact(t.pause)) end
  for _, l in ipairs(t.lines) do
    if #t.lines > 1 or t.kind == "trio" then GameTooltip_AddHighlightLine(tip, W.Upper(W.Members(group, l.who))) end
    for _, q in ipairs(l.segs) do
      local over = {}
      for k, id in ipairs(q.via or {}) do over[k] = W.Place(id) end
      pair(tip, W.Upper(W.Say(q)) .. (over[1] and " over " .. table.concat(over, ", ") or ""), W.Exact(q.s))
    end
  end
  local summon = ns.Data.travel.cast.summon
  if #t.summoned > 0 then pair(tip, "Summon the " .. W.Members(group, t.summoned), W.Exact(#t.summoned * summon)) end
  local lock
  for k, m in ipairs(group) do
    if m.cls == "warlock" then lock = lock or k end
  end
  for _, l in ipairs(t.lines) do
    if l.k == "recall" and #t.lines > 1 then
      GameTooltip_AddHighlightLine(tip, ("The %s can use Astral Recall and keep the hearthstone for later."):format(W.Members(group, l.who)))
    end
  end
  if lock and t.kind ~= "trio" and t.sec > 240 then
    GameTooltip_AddHighlightLine(tip, ("Two players can take a break and get summoned by the %s. That costs %d seconds."):format(W.Member(group, lock), 2 * summon))
  end
end

-- ------------------------------------------------------------------ menus

--- Right click on a dungeon.
function ns.WingMenu(owner, id)
  local w = ns.Wing(id)
  U.Menu(owner, function(root)
    root:CreateTitle(w.name)
    root:CreateButton("Show the route", function() ns.OpenWing(id) end)
    root:CreateButton("Set a waypoint", function() ns.Waypoint(w.way, w.name) end)
    root:CreateDivider()
    root:CreateCheckbox("Everything looted today", function()
      local got, all = ns.Progress(w)
      return got == all
    end, function()
      local got, all = ns.Progress(w)
      for _, s in ipairs(w.steps) do
        if s.r > 0 then ns.SetLooted(id, s.i, got < all) end
      end
    end)
    root:CreateCheckbox("Leave it out of the tour", function() return ns.me.cfg.off[id] end, function() ns.SetOff(id, not ns.me.cfg.off[id]) end)
  end)
end
--- Take a dungeon out of the tour, or put it back.
function ns.SetOff(id, off)
  local all = P.copy(ns.me.cfg.off)
  all[id] = off or nil
  ns.Set("off", all)
end

--- Click on one of the five: class and mount.
function ns.PlayerMenu(owner, i)
  U.Menu(owner, function(root)
    local function change(key, value)
      local group = P.copy(ns.me.cfg.group)
      group[i][key] = value
      ns.Set("group", group)
    end
    root:CreateTitle("Player " .. i)
    for _, cls in ipairs(P.CLASSES) do
      root:CreateRadio(U.ClassColor(cls):WrapTextInColorCode(ns.CLASS_NAME[cls]), function() return ns.me.cfg.group[i].cls == cls end,
        function() change("cls", cls) end)
    end
    root:CreateDivider()
    root:CreateCheckbox("100% mount", function() return ns.me.cfg.group[i].mount == 100 end,
      function() change("mount", ns.me.cfg.group[i].mount == 100 and 60 or 100) end)
  end)
end

--- Five class icons in a row, for this tab and for the options.
function ns.GroupButtons(parent, size, gap)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(5 * size + 4 * gap, size)
  local all = {}
  for i = 1, 5 do
    local b = CreateFrame("Button", nil, f)
    b:SetSize(size, size)
    b:SetPoint("LEFT", (i - 1) * (size + gap), 0)
    b.edge = U.Fill(b, "BACKGROUND", 0, 0, 0)
    b.edge:SetPoint("TOPLEFT", -1.5, 1.5)
    b.edge:SetPoint("BOTTOMRIGHT", 1.5, -1.5)
    b.art = b:CreateTexture(nil, "ARTWORK")
    b.art:SetAllPoints()
    b.slow = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.slow:SetPoint("BOTTOMRIGHT", 1, 1)
    local shine = b:CreateTexture(nil, "HIGHLIGHT")
    shine:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    shine:SetBlendMode("ADD")
    shine:SetAllPoints()
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self)
      U.Click()
      ns.PlayerMenu(self, i)
    end)
    local again = U.Tip(b, function(tip)
      local m = ns.me.cfg.group[i]
      GameTooltip_SetTitle(tip, ns.CLASS_NAME[m.cls], U.ClassColor(m.cls))
      GameTooltip_AddNormalLine(tip, (i == 1 and "That's you" or "Player " .. i) .. (", %d%% mount"):format(m.mount))
      local roles = ns.NeedRoles()
      if roles then
        local v = roles.worth[i]
        GameTooltip_AddHighlightLine(tip, W.Saves(v))
        GameTooltip_AddNormalLine(tip, W.Job(v, ns.plan))
        for _, s in ipairs(roles.swaps) do
          if s.i == i then GameTooltip_AddNormalLine(tip, ("A %s here would save %s."):format(ns.CLASS_NAME[s.cls]:lower(), W.Dur(s.sec))) end
        end
      end
      GameTooltip_AddInstructionLine(tip, "Click to change")
    end)
    ns.On("roles", function()
      if GameTooltip:IsShown() and GameTooltip:IsOwned(b) then again(b) end
    end)
    all[i] = b
  end
  function f:Refresh()
    for i, b in ipairs(all) do
      local m = ns.me.cfg.group[i]
      U.SetClass(b.art, m.cls)
      b.edge:SetColorTexture(U.ClassColor(m.cls):GetRGB())
      b.slow:SetText(m.mount == 60 and "60%" or "")
    end
  end
  return f
end

-- ------------------------------------------------------------------ choices on top

function ns.GoalDropdown(parent, width)
  return U.Dropdown(parent, width, function() return GOALS end, function() return ns.me.cfg.goal end, function(v) ns.Set("goal", v) end)
end
function ns.PaceDropdown(parent, width)
  return U.Dropdown(parent, width, function() return PACES end, function() return ns.me.cfg.pace end, function(v) ns.Set("pace", v) end)
end
--- "Now" or a time of day. The planner doesn't care, so there is no new plan.
function ns.StartDropdown(parent, width)
  return U.Dropdown(parent, width, function()
    local all = { { -1, "Now" } }
    for half = 0, 47 do
      local t = (half * 30 + 720) % 1440 -- noon first
      all[#all + 1] = { t, ns.DayTime(t) }
    end
    return all
  end, function() return ns.me.clock or -1 end, function(v)
    ns.me.clock = v >= 0 and v or nil
    ns.me.began = nil
    ns.Fire("loot")
  end)
end

local function build(f)
  view = { f = f }

  local function label(text, x)
    local t = U.Text(f, "GameFontNormalSmall")
    t:SetPoint("TOPLEFT", x, 0)
    t:SetText(text)
  end
  label("Your group", 60)
  view.group = ns.GroupButtons(f, 28, 6)
  view.group:SetPoint("TOPLEFT", 60, -15)
  label("Goal", 244)
  view.goal = ns.GoalDropdown(f, 126)
  view.goal:SetPoint("TOPLEFT", 242, -14)
  label("Time", 390)
  view.hours = U.Slider(f, 184, 1, 13, 0.5, function(v) return W.Dur(v * 3600) end, function(v) ns.Set("hours", v) end)
  view.hours:SetPoint("TOPLEFT", 386, -7)
  view.long = U.Text(f, "GameFontDisableSmall")
  view.long:SetPoint("TOPLEFT", 390, -22)
  view.long:SetText("As long as it takes for all of them")
  label("How fast you clear", 646)
  view.pace = ns.PaceDropdown(f, 112)
  view.pace:SetPoint("TOPLEFT", 644, -14)
  label("Start", 776)
  view.start = ns.StartDropdown(f, 118)
  view.start:SetPoint("TOPLEFT", 774, -14)

  -- The map.
  view.map = ns.TourMap(f, 556, function(i, button)
    local first = ns.plan.stops[i].stop.parts[1].run.id
    if button == "RightButton" then ns.WingMenu(view.map, first) else ns.OpenWing(first) end
  end, function(i) view.map:Focus(i) end)
  view.map:SetPoint("TOPLEFT", 0, -48)
  view.wait = view.map.edge:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  view.wait:SetPoint("CENTER")

  -- Four figures.
  view.figures = {}
  for i = 1, 4 do
    local q = CreateFrame("Frame", nil, f)
    q:SetSize(136, 34)
    q:SetPoint("TOPLEFT", view.map, "BOTTOMLEFT", 6 + (i - 1) * 140, -5)
    q.n = U.Text(q, "GameFontHighlightLarge")
    q.n:SetPoint("TOPLEFT")
    q.t = U.Text(q, "GameFontNormalSmall")
    q.t:SetPoint("TOPLEFT", q.n, "BOTTOMLEFT", 0, -2)
    view.figures[i] = q
  end
  view.notes = U.Text(f, "GameFontHighlightSmall", 550)
  view.notes:SetPoint("TOPLEFT", view.map, "BOTTOMLEFT", 6, -45)
  view.notes:SetSpacing(2)
  view.notes:SetMaxLines(5)
  local hover = CreateFrame("Frame", nil, f)
  hover:SetAllPoints(view.notes)
  hover:EnableMouse(true)
  U.Tip(hover, function(tip)
    if not view.notes:IsTruncated() then return false end
    GameTooltip_SetTitle(tip, "Notes")
    for _, text in ipairs(view.said) do GameTooltip_AddNormalLine(tip, text) end
  end)

  -- The stops.
  view.panel = U.Panel(f, 334, 472)
  view.panel:SetPoint("TOPRIGHT", 0, -48)
  view.scroll = U.Scroll(view.panel, LIST, 460)
  view.scroll:SetPoint("TOPLEFT", 5, -6)
  local list = view.scroll.child

  view.legs = U.Pool(function()
    local b = CreateFrame("Button", nil, list)
    b.icon = U.Icon(b, 18)
    b.icon:SetPoint("TOPLEFT", 6, -4)
    b.text = U.Text(b, "GameFontHighlightSmall", LIST - 84)
    b.text:SetPoint("TOPLEFT", 31, -5)
    b.time = U.Text(b, "GameFontDisableSmall")
    b.time:SetPoint("TOPRIGHT", -6, -5)
    U.Tip(b, function(tip, self) return ns.LegTip(tip, self.stop) end)
    b:HookScript("OnEnter", function(self) view.map:Focus(self.stop) end)
    b:HookScript("OnLeave", function() view.map:Focus(nil) end)
    return b
  end)
  view.heads = U.Pool(function()
    local b = CreateFrame("Frame", nil, list)
    b:SetSize(LIST, 24)
    b.name = U.Text(b, "GameFontNormal")
    b.name:SetPoint("LEFT", 32, 0)
    b.pay = U.Text(b, "GameFontHighlight")
    b.pay:SetPoint("RIGHT", -8, 0)
    return b
  end)
  view.numbers = U.Pool(function()
    local n = CreateFrame("Frame", nil, list)
    n:SetSize(24, 24)
    n:SetFrameLevel(list:GetFrameLevel() + 5)
    n.art = n:CreateTexture(nil, "ARTWORK")
    n.art:SetSize(38, 38)
    n.art:SetPoint("CENTER")
    n.no = n:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    n.no:SetPoint("CENTER")
    return n
  end)
  view.wings = U.Pool(function()
    local b = U.Row(list, LIST, 44)
    b.pic = U.Picture(b, 63, 34)
    b.pic.edge:SetPoint("LEFT", 6, 0)
    b.name = U.Text(b, "GameFontNormal")
    b.name:SetPoint("TOPLEFT", 78, -8)
    b.name:SetWidth(LIST - 134)
    b.info = U.Text(b, "GameFontHighlightSmall")
    b.info:SetPoint("BOTTOMLEFT", 78, 8)
    b.pay = U.Text(b, "GameFontHighlight")
    b.pay:SetPoint("RIGHT", -10, 0)
    b.tick = b:CreateTexture(nil, "OVERLAY")
    b.tick:SetAtlas("ui-questtracker-tracker-check")
    b.tick:SetSize(18, 18)
    b.tick:SetPoint("CENTER", b.pic)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, button)
      if button == "RightButton" then return ns.WingMenu(self, self.wing) end
      U.Click()
      ns.OpenWing(self.wing)
    end)
    U.Tip(b, function(tip, self)
      ns.StopTip(tip, self.stop)
      GameTooltip_AddInstructionLine(tip, "Click for the route, right click for more")
    end)
    b:HookScript("OnEnter", function(self) view.map:Focus(self.stop) end)
    b:HookScript("OnLeave", function() view.map:Focus(nil) end)
    return b
  end)
  view.last = U.Text(list, "GameFontHighlightSmall", LIST - 16)
  view.rest = U.Text(list, "GameFontNormalSmall")
  view.rest:SetText("Not on this tour")
  view.outs = U.Pool(function()
    local b = CreateFrame("Button", nil, list)
    b:SetSize(LIST, 30)
    b.name = U.Text(b, "GameFontHighlightSmall", LIST - 90)
    b.name:SetPoint("TOPLEFT", 8, -2)
    b.why = U.Text(b, "GameFontDisableSmall", LIST - 90)
    b.why:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -1)
    b.back = U.Link(b, "GameFontNormalSmall", function() ns.SetOff(b.wing, false) end)
    b.back:Set("Put back")
    b.back:SetPoint("RIGHT", -8, 0)
    b:SetScript("OnClick", function(self)
      U.Click()
      ns.OpenWing(self.wing)
    end)
    return b
  end)

  -- Buttons below the list.
  local row = {
    { "Share", "Send the tour to your group", "Writes the stops into party chat. Without a group only you see them.", ns.Share },
    { "Track", "Keep the tour on your screen", "A small list like the quest tracker: the way to the next stop, and the bosses once you are inside.",
      function() ns.Track(not ns.me.track) end },
    { "Waypoint", "Point to the next dungeon", "Sets a waypoint at the entrance of the next stop, with a marker on your screen that points there. Uses TomTom if you have it.", ns.WaypointNext },
    { "Replan", "Plan the rest from here", "Leaves out what you looted today, and starts from the dungeon or town you are in, with your hearthstone as it is now.", ns.FromHere },
  }
  for i, q in ipairs(row) do
    local b = U.Button(f, q[1], 81, q[4])
    b:SetPoint("TOPLEFT", view.panel, "BOTTOMLEFT", (i - 1) * 84.3, -7)
    U.Tip(b, q[2], q[3])
    if i == 2 then view.track = b end
  end
end

-- ------------------------------------------------------------------ what to say

--- Everything worth a sentence below the map.
local function notes(p)
  local out = {}
  local home = W.Place(p.bind)
  if p.start:sub(1, 1) == "@" then
    out[1] = ("Planned from inside %s. It counts on hearthstones that are ready and point to %s."):format(ns.Wing(p.start:sub(2)).name, home)
  else
    out[1] = p.cfg.bind ~= "" and ("Your hearthstones stay in %s."):format(home) or ("Before you start, everyone sets the hearthstone in |cffffd100%s|r."):format(home)
    if p.start ~= "" then out[1] = out[1] .. (" Meet in |cffffd100%s|r."):format(W.Place(p.start)) end
  end
  local purse = ns.Held()
  local cap, sure = ns.Cap()
  for _, s in ipairs(p.stops) do
    -- What you looted here today is in the purse already.
    for _, q in ipairs(s.stop.parts) do
      for _, step in ipairs(q.run.steps) do
        if not ns.Looted(q.run.id, step.id) then purse = purse + step.reals end
      end
    end
    if purse > cap then
      out[#out + 1] = ("You pass %d Reals at %s. %s, so spend some first."):format(cap, ns.PlaceOf(s.stop.loc).name, sure and "You can't hold more" or "Some guides give that as the limit")
      break
    end
  end
  local cut, extra = {}, {}
  for _, s in ipairs(p.stops) do
    for _, q in ipairs(s.stop.parts) do
      local w = ns.Wing(q.run.id)
      for _, step in ipairs(w.steps) do
        for _, d in ipairs(q.run.drop) do
          if step.group == d and (step.r > 0 or step.bonus) then cut[#cut + 1] = step.n end
        end
        for _, on in ipairs(q.run.steps) do
          if step.bonus and on.id == step.i and not on.pass and not on.done then extra[#extra + 1] = step.n .. " in " .. w.short end
        end
      end
    end
  end
  if cut[1] then out[#out + 1] = "Left alive to save time: " .. W.List(cut) .. "." end
  if extra[1] then out[#out + 1] = W.List(extra) .. " pays no Real, but in loot: ten potions every time, and sometimes the Iron Oven blueprint." end
  return out
end

-- ------------------------------------------------------------------ show it

local function put(row, y)
  row:ClearAllPoints()
  row:SetPoint("TOPLEFT", 0, -y)
  row:SetPoint("TOPRIGHT", 0, -y)
  return y + row:GetHeight()
end

local function drawList(p)
  local list = view.scroll.child
  for _, pool in ipairs({ view.legs, view.heads, view.numbers, view.wings, view.outs }) do pool:Begin() end
  local next = ns.NextStop()
  local y = 2
  local function number(i, x, at)
    local n = view.numbers:Next()
    U.SetPin(n.art, n.no, i, i == next)
    n:ClearAllPoints()
    n:SetPoint("CENTER", list, "TOPLEFT", x, -at)
  end
  for i, s in ipairs(p.stops) do
    local t = s.travel
    if t.kind ~= "there" then
      local b = view.legs:Next()
      b.stop = i
      local first
      for _, q in ipairs(W.Lines(t)[1].segs) do
        if q.k ~= "walk" then first = first or q end
      end
      b.icon:SetTexture(U.TravelIcon(first or { k = "walk" }))
      b.text:SetText(W.Leg(t, p))
      b.time:SetText(W.Dur(t.sec))
      b:SetSize(LIST, math.max(26, b.text:GetStringHeight() + 10))
      y = put(b, y)
    end
    local many = #s.stop.parts > 1
    if many then
      local h = view.heads:Next()
      h.name:SetText(ns.PlaceOf(s.stop.loc).name)
      h.pay:SetText(s.stop.reals .. " " .. U.COIN)
      number(i, 16, y + 12)
      y = put(h, y)
    end
    for _, q in ipairs(s.stop.parts) do
      local w = ns.Wing(q.run.id)
      local b = view.wings:Next()
      b.wing, b.stop = w.id, i
      U.SetPicture(b.pic, w.id)
      b.name:SetText(many and W.Side(w) or w.name)
      local got, all = ns.Progress(w)
      local info = ns.Clock(s.arrive + q.at) .. ", " .. W.Dur(q.run.sec)
      if got == all then info = info .. ", |cff40ff40done|r" elseif got > 0 then info = info .. (", |cff40ff40%d of %d|r"):format(got, all) end
      b.info:SetText(info)
      b.pay:SetText(q.run.reals .. " " .. U.COIN)
      b.pic:SetDesaturated(got == all)
      b.tick:SetShown(got == all)
      if not many then number(i, 13, y + 13) end
      y = put(b, y) + 2
    end
    y = y + 3
  end
  view.last:ClearAllPoints()
  view.last:SetPoint("TOPLEFT", 8, -(y + 2))
  if p.stops[1] then
    view.last:SetText(("|cffffd100%s|r  Last boss down."):format(ns.Clock(p.sec)))
  elseif p.empty == "short" then
    view.last:SetText(("No dungeon fits into %s. Give it a little more time."):format(W.Dur(p.cfg.hours * 3600)))
  else
    view.last:SetText("Nothing left to run. Every dungeon is done, left out or locked.")
  end
  y = y + view.last:GetStringHeight() + 12

  local out = {}
  for _, id in ipairs(p.left) do out[#out + 1] = { id, "It did not fit into your time" } end
  for _, w in ipairs(ns.Data.wings) do
    if p.skipped[w.id] then out[#out + 1] = { w.id, W.Why(p.skipped[w.id]), p.skipped[w.id] == "off" } end
  end
  view.rest:SetShown(out[1] ~= nil)
  view.rest:ClearAllPoints()
  if out[1] then
    view.rest:SetPoint("TOPLEFT", 8, -y)
    y = y + 16
    for _, q in ipairs(out) do
      local b = view.outs:Next()
      b.wing = q[1]
      b.name:SetText(ns.Wing(q[1]).name)
      b.why:SetText(q[2])
      b.back:SetShown(q[3] or false)
      y = put(b, y)
    end
  end
  for _, pool in ipairs({ view.legs, view.heads, view.numbers, view.wings, view.outs }) do pool:Finish() end
  view.scroll:Fit(y + 4)
end

local function refresh(why)
  local cfg, p = ns.me.cfg, ns.plan
  view.group:Refresh()
  view.goal:Refresh()
  view.pace:Refresh()
  view.start:Refresh()
  view.hours:SetShown(cfg.goal ~= "all")
  view.long:SetShown(cfg.goal == "all")
  view.hours:Refresh(cfg.hours)
  view.track:SetText(ns.me.track and "Untrack" or "Track")
  view.wait:SetText(ns.busy and "Planning the tour" or "")
  view.map:SetAlpha(ns.busy and 0.6 or 1)
  view.scroll:SetAlpha(ns.busy and 0.6 or 1)
  if not p then return end
  if why == "loot" then view.map:Marks(p) else view.map:Draw(p) end
  local some = p.stops[1] ~= nil
  local figures = {
    { p.reals .. " " .. U.COIN, p.reals == 1 and "Real each" or "Reals each" },
    { W.Dur(p.sec), "from start to last boss" },
    { W.Dur(p.travel), "of that on the road" },
    { W.Gold(p.perHour), "an hour each with Reals" },
  }
  for i, q in ipairs(view.figures) do
    q:SetShown(some)
    q.n:SetText(figures[i][1])
    q.t:SetText(figures[i][2])
  end
  view.said = some and notes(p) or {}
  view.notes:SetText(table.concat(view.said, " "))
  drawList(p)
end

ns.AddTab({ id = "tour", name = "Tour", icon = "INV_Misc_Map02", build = build, refresh = refresh })
