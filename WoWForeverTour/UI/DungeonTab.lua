-- The second tab: every dungeon with its map, its bosses in the order of the run, and notes.
local _, ns = ...
local U, W, P = ns.UI, ns.Words, ns.Planner

local LIST, STEPS = 204, 270 -- width of the rows on the left and on the right

local view
local wing, sel, notes = nil, 0, false -- the dungeon, the boss (0 = whole route), and whether the notes are open

-- ------------------------------------------------------------------ facts

--- Every dungeon: first the tour in order, then the rest. { id, run, stop, from }
local function slots(p)
  local out, seen = {}, {}
  for i, s in ipairs(p.stops) do
    for _, q in ipairs(s.stop.parts) do
      out[#out + 1] = { id = q.run.id, run = q.run, stop = i, from = s.arrive + q.at }
      seen[q.run.id] = true
    end
  end
  for _, w in ipairs(ns.Data.wings) do
    if not seen[w.id] then out[#out + 1] = { id = w.id, run = p.runs[w.id] } end
  end
  return out
end

local function slotOf(p, id)
  for _, s in ipairs(slots(p)) do
    if s.id == id then return s end
  end
end

--- Seconds a group of optional bosses costs.
local function cost(id, group)
  local full, one
  for _, v in ipairs(ns.Data.routes[id].variants) do
    if #v.d == 0 then full = full or v end
    if #v.d == 1 and v.d[1] == group then one = one or v end
  end
  return full and one and math.max(0, full.m - one.m) * 60 * ns.me.cfg.pace or 0
end

local function setLeft(id, group, out)
  local no = P.copy(ns.me.cfg.no)
  no[id .. ":" .. group] = out or nil
  ns.Set("no", no)
end

--- What a step gives, in a few words.
local function tagOf(w, step, q)
  if q.pass then return "Leave alive" end
  if q.shut then return "Can't be attacked yet" end
  if step.r > 0 then return W.Reals(step.r) end
  if step.bonus then
    local each = P.Sales(ns.Data.routes[w.id].legs[q.leg].x, ns.Market()) / w.size
    return ("No Real, but %s each in loot"):format(W.Gold(each))
  end
  return "No Real, but needed"
end

-- ------------------------------------------------------------------ building

local function build(f)
  view = { f = f }

  -- All dungeons.
  local head = U.Text(f, "GameFontNormalSmall")
  head:SetPoint("TOPLEFT", 60, -12)
  head:SetText("In the order of your tour")
  view.panel = U.Panel(f, LIST + 8, 524)
  view.panel:SetPoint("TOPLEFT", 0, -32)
  view.wings = U.Pool(function(i)
    local b = U.Row(view.panel, LIST, 42)
    b:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 43)
    b.pic = U.Picture(b, 58, 32)
    b.pic.edge:SetPoint("LEFT", 5, 0)
    b.name = U.Text(b, "GameFontNormal")
    b.name:SetPoint("TOPLEFT", 71, -7)
    b.info = U.Text(b, "GameFontHighlightSmall")
    b.info:SetPoint("BOTTOMLEFT", 71, 8)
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
    return b
  end)

  -- Name and figures.
  view.name = U.Text(f, "GameFontNormalLarge")
  view.name:SetPoint("TOPLEFT", 224, -2)
  view.when = U.Text(f, "GameFontHighlightSmall")
  view.when:SetPoint("TOPLEFT", 224, -24)
  view.toggle = U.Button(f, "Notes", 92, function()
    notes = not notes
    ns.ShowWing()
  end)
  view.toggle:SetPoint("TOPRIGHT", 0, -8)
  view.way = U.Button(f, "Waypoint", 92, function()
    local w = ns.Wing(wing)
    ns.Waypoint(w.way, w.name)
  end)
  view.way:SetPoint("RIGHT", view.toggle, "LEFT", -4, 0)
  U.Tip(view.way, "Set a waypoint at the entrance", "Uses TomTom if you have it.")

  -- Map and bosses.
  view.route = CreateFrame("Frame", nil, f)
  view.route:SetPoint("TOPLEFT", 220, -44)
  view.route:SetPoint("BOTTOMRIGHT")
  view.map = ns.RouteMap(view.route, 382, 512, function(i) ns.OpenWing(wing, i) end)
  view.map:SetPoint("TOPLEFT")
  local right = U.Panel(view.route, STEPS + 28, 512)
  right:SetPoint("TOPRIGHT")
  view.scroll = U.Scroll(right, STEPS, 500)
  view.scroll:SetPoint("TOPLEFT", 5, -6)
  local list = view.scroll.child

  view.steps = U.Pool(function(i)
    local b = U.Row(list, STEPS, 36)
    b.pin = b:CreateTexture(nil, "ARTWORK")
    b.pin:SetSize(36, 36)
    b.pin:SetPoint("CENTER", b, "TOPLEFT", 19, -18)
    b.no = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.no:SetPoint("CENTER", b.pin)
    b.name = U.Text(b, "GameFontNormal", STEPS - 66)
    b.name:SetPoint("TOPLEFT", 34, -6)
    b.name:SetWordWrap(false)
    b.info = U.Text(b, "GameFontHighlightSmall", STEPS - 66)
    b.info:SetPoint("TOPLEFT", 34, -20)
    b.info:SetWordWrap(false)
    b.text = U.Text(b, "GameFontHighlight", STEPS - 48)
    b.text:SetPoint("TOPLEFT", 34, -40)
    b.text:SetSpacing(2)
    b.sell = U.Text(b, "GameFontNormalSmall", STEPS - 48)
    b.sell:SetSpacing(2)
    b.skip = U.Link(b, "GameFontNormalSmall", function() setLeft(wing, b.group, true) end)
    b.box = CreateFrame("CheckButton", nil, b, "MinimalCheckboxTemplate")
    b.box:SetScale(0.75)
    b.box:SetPoint("TOPRIGHT", -11, -9)
    b.box:SetScript("OnClick", function(self)
      local on = self:GetChecked() and true or false
      PlaySound(on and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
      ns.SetLooted(wing, b.step, on)
    end)
    U.Tip(b.box, "Looted today", "Gets checked by itself when his Real is in your purse.")
    b:SetScript("OnClick", function()
      U.Click()
      ns.OpenWing(wing, sel == i and 0 or i)
    end)
    return b
  end)
  view.outHead = U.Text(list, "GameFontNormalSmall")
  view.outHead:SetText("Left out on this run")
  view.outs = U.Pool(function()
    local b = CreateFrame("Frame", nil, list)
    b:SetSize(STEPS, 18)
    b.text = U.Text(b, "GameFontHighlightSmall", STEPS - 70)
    b.text:SetPoint("LEFT", 8, 0)
    b.text:SetWordWrap(false)
    b.back = U.Link(b, "GameFontNormalSmall", function() setLeft(wing, b.group, false) end)
    b.back:Set("Put back")
    b.back:SetPoint("RIGHT", -8, 0)
    return b
  end)
  view.see = U.Text(list, "GameFontHighlightSmall", STEPS - 16)
  view.see:SetSpacing(2)
  view.seeLink = U.Link(list, "GameFontNormalSmall", function()
    local see = ns.Wing(wing).see
    ns.OpenWing(see.wing, see.step)
  end)

  -- Notes instead of the map.
  view.notes = U.Panel(f, 684, 512)
  view.notes:SetPoint("TOPRIGHT", 0, -44)
  view.pages = U.Scroll(view.notes, 656, 500)
  view.pages:SetPoint("TOPLEFT", 5, -6)
  local page = view.pages.child
  view.titles = U.Pool(function() return U.Headline(page, "", 306) end)
  view.lines = U.Pool(function()
    local b = CreateFrame("Frame", nil, page)
    b.icon = U.Icon(b, 18)
    b.icon:SetPoint("TOPLEFT", 0, -1)
    b.text = U.Text(b, "GameFontHighlight", 300)
    return b
  end)
end

-- ------------------------------------------------------------------ the bosses

local function drawSteps(slot)
  local w, run = ns.Wing(slot.id), slot.run
  local info = P.StepsOf(w)
  local list = view.scroll.child
  local marks, on = {}, {}
  view.steps:Begin()
  local y, at, top, bottom = 2, 0, 0, 0
  for i, q in ipairs(run.steps) do
    local step = info[q.id]
    on[q.id] = true
    at = at + q.sec
    local b = view.steps:Next()
    local open = i == sel
    local worth = step.r > 0 or step.bonus == true
    local pays = worth and not q.pass and not q.shut
    local got = ns.Looted(w.id, q.id)
    b.step, b.group = step.i, step.group
    b:Pick(open)
    U.SetPin(b.pin, b.no, i, open, not pays)
    U.SetLine(b.name, step.n, "GameFontNormal", "GameFontNormalSmall")
    local tag = tagOf(w, step, q)
    local coin = pays and step.r > 0
    local bits = { coin and step.r .. " " .. U.COIN or tag }
    if q.done then bits[#bits + 1] = "down" else
      if q.sec > 25 then bits[#bits + 1] = W.Dur(q.sec) end
      if coin then bits[#bits + 1] = slot.stop and "down by " .. ns.Clock(slot.from + at) or W.Dur(at) .. " in" end
    end
    b.info:SetText(table.concat(bits, ", "))
    b.box:SetShown(pays)
    b.box:SetChecked(got)
    b.name:SetAlpha(got and 0.6 or 1)
    b.info:SetAlpha(got and 0.6 or 1)
    b.text:SetText(open and step.t or "")
    b.sell:SetText(open and pays and step.sell or "")
    b.skip:SetShown(open and step.group ~= nil and worth and not q.pass)
    b.sell:ClearAllPoints() -- also when it stays hidden, so that it doesn't make the list longer
    b.skip:ClearAllPoints()
    local tall = 37
    if open then
      tall = 40 + b.text:GetStringHeight()
      if pays and step.sell then
        tall = tall + 6
        b.sell:SetPoint("TOPLEFT", 34, -tall)
        tall = tall + b.sell:GetStringHeight()
      end
      if b.skip:IsShown() then
        local extra = cost(w.id, step.group)
        b.skip:Set(extra > 30 and ("Leave out, saves %s"):format(W.Dur(extra)) or "Leave out")
        tall = tall + 6
        b.skip:SetPoint("TOPLEFT", 34, -tall)
        tall = tall + 14
      end
      tall = tall + 11 -- the border needs some of it
      top, bottom = y, y + tall
    end
    b:SetHeight(tall)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", 0, -y)
    b:SetPoint("TOPRIGHT", 0, -y)
    y = y + tall + 2
    marks[i] = { id = q.id, leg = q.leg, name = step.n, tag = tag, gate = not pays, got = got }
  end
  view.steps:Finish()

  -- Worth a kill, but not on this run.
  view.outs:Begin()
  view.outHead:ClearAllPoints()
  local first = true
  for _, step in ipairs(w.steps) do
    if (step.r > 0 or step.bonus) and not on[step.i] then
      if first then
        view.outHead:SetPoint("TOPLEFT", 8, -(y + 8))
        y, first = y + 24, false
      end
      local b = view.outs:Next()
      b.group = step.group
      local saves = step.group and cost(w.id, step.group) or 0
      b.text:SetText(("%s, %s"):format(step.n, saves > 30 and "saves " .. W.Dur(saves) or step.r > 0 and W.Reals(step.r) or "no Real"))
      b.back:SetShown(step.group ~= nil and ns.me.cfg.no[w.id .. ":" .. step.group] == true)
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", 0, -y)
      b:SetPoint("TOPRIGHT", 0, -y)
      y = y + 18
    end
  end
  view.outHead:SetShown(not first)
  view.outs:Finish()

  view.see:SetShown(w.see ~= nil)
  view.seeLink:SetShown(w.see ~= nil)
  view.see:ClearAllPoints()
  view.seeLink:ClearAllPoints()
  if w.see then
    view.see:SetText(("|cffffd100%s|r  %s"):format(w.see.n, w.see.t))
    view.see:SetPoint("TOPLEFT", 8, -(y + 8))
    y = y + 8 + view.see:GetStringHeight() + 4
    view.seeLink:Set("Show the stop in " .. ns.Wing(w.see.wing).short)
    view.seeLink:SetPoint("TOPLEFT", list, "TOPLEFT", 8, -y)
    y = y + 20
  end
  view.scroll:Fit(y + 4)
  view.map:Draw(w.id, marks, sel)
  return top, bottom
end

-- ------------------------------------------------------------------ the notes

local function drawNotes(slot)
  local w, run = ns.Wing(slot.id), slot.run
  view.titles:Begin()
  view.lines:Begin()
  local at, y = { 8, 340 }, { 6, 6 }
  local side
  local function title(col, text)
    side = col
    if y[col] > 6 then y[col] = y[col] + 8 end
    local t = view.titles:Next()
    t.text:SetText(text)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", at[col], -y[col])
    y[col] = y[col] + 29
  end
  local function line(text, icon, quiet)
    local b = view.lines:Next()
    b.icon:SetShown(icon ~= nil)
    if type(icon) == "function" then icon(b.icon) elseif icon then
      b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
      b.icon:SetTexture(icon)
    end
    b.text:ClearAllPoints()
    b.text:SetPoint("TOPLEFT", icon and 25 or 0, -2)
    b.text:SetWidth(icon and 280 or 304)
    b.text:SetFontObject(quiet and "GameFontDisableSmall" or "GameFontHighlight")
    b.text:SetJustifyH("LEFT") -- a new font can bring its own
    b.text:SetSpacing(2)
    b.text:SetText(text)
    local tall = math.max(icon and 22 or 0, b.text:GetStringHeight() + 8)
    b:SetSize(306, tall)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", at[side], -y[side])
    y[side] = y[side] + tall
  end
  local gold = "|cffffd100%s|r  %s"

  if w.needs[1] then
    title(1, "Keys and entrance")
    for _, text in ipairs(w.needs) do line(text, "Interface\\Icons\\INV_Misc_Key_13") end
  end
  title(1, "Class tips")
  local mine, others = {}, {}
  for _, m in ipairs(ns.me.cfg.group) do mine[m.cls] = true end
  for _, cls in ipairs(P.CLASSES) do
    if w.tips[cls] then table.insert(mine[cls] and mine or others, cls) end
  end
  local function tips(list)
    for _, cls in ipairs(list) do
      line(("%s  %s"):format(U.ClassColor(cls):WrapTextInColorCode(ns.CLASS_NAME[cls]), w.tips[cls]), function(t)
        t:SetTexCoord(0, 1, 0, 1)
        U.SetClass(t, cls)
      end)
    end
  end
  tips(mine)
  if mine[1] and others[1] then line("Classes that are not in your group", nil, true) end
  tips(others)
  if w.skips[1] then
    title(1, "What to skip")
    for _, s in ipairs(w.skips) do line(gold:format(s.n, s.t)) end
  end

  -- What this run drops for the auction house.
  local sum, rows, market = {}, {}, ns.Market()
  for _, q in ipairs(run.steps) do
    if not q.done and not q.shut then
      local x = ns.Data.routes[w.id].legs[q.leg].x or {}
      for i = 1, #x, 2 do sum[x[i]] = (sum[x[i]] or 0) + x[i + 1] end
    end
  end
  for _, g in ipairs(ns.Data.goods) do
    local each = P.PriceOf(g.id, market)
    if sum[g.id] and sum[g.id] * each >= 0.6 then rows[#rows + 1] = { n = g.n, many = sum[g.id], each = each } end
  end
  table.sort(rows, function(a, b) return a.many * a.each > b.many * b.each end)
  if rows[1] then
    title(2, "Loot worth selling")
    for _, r in ipairs(rows) do line(gold:format(r.n, ("%s, %s each"):format(W.Often(r.many), W.Gold(r.each, 2)))) end
    line(("Per run for the whole group, at %s. Change them on the Gold tab."):format(next(ns.db.market) and "your auction prices" or ns.HasAuctions() and "Auctionator's prices" or "auction prices of " .. W.Day(ns.Data.checked)), nil, true)
  end
  title(2, "Quests to bring")
  local any = false
  for _, q in ipairs(w.quests) do
    if not q.side or q.side == ns.me.cfg.faction then
      line(gold:format(q.n, ("|cff999999%s|r\n%s"):format(q.who, q.t)))
      any = true
    end
  end
  if not any then line("None for your side.") end
  view.titles:Finish()
  view.lines:Finish()
  view.pages:Fit(math.max(y[1], y[2]) + 8)
end

-- ------------------------------------------------------------------ show it

local function drawWings(p)
  view.wings:Begin()
  for _, s in ipairs(slots(p)) do
    local w = ns.Wing(s.id)
    local b = view.wings:Next()
    b.wing = s.id
    U.SetPicture(b.pic, s.id)
    U.SetName(b.name, w, LIST - 76)
    local got, all = ns.Progress(w)
    local info = ("%d %s  %s"):format(s.run.reals, U.COIN, W.Dur(s.run.sec))
    if got > 0 and got < all then info = info .. ("  |cff40ff40%d/%d|r"):format(got, all) end
    b.info:SetText(info)
    b.tick:SetShown(got == all)
    b.pic:SetDesaturated(got == all or not s.stop)
    b.name:SetFontObject(s.stop and "GameFontNormal" or "GameFontDisable")
    b:Pick(s.id == wing)
  end
  view.wings:Finish()
end

local function refresh(why)
  local p = ns.plan
  view.f:SetAlpha(ns.busy and 0.7 or 1)
  if not p then return end
  wing = wing or ns.HereWing() and ns.HereWing().id or slots(p)[1].id
  local slot = slotOf(p, wing)
  local w = ns.Wing(wing)
  if type(sel) == "string" then
    -- A boss by name: from the notes of another dungeon.
    local name = sel
    sel = 0
    for i, q in ipairs(slot.run.steps) do
      if q.id == name then sel = i end
    end
  end
  if sel > #slot.run.steps then sel = 0 end
  drawWings(p)
  view.name:SetText(w.name)
  local when
  if slot.stop then
    when = ("Stop %d of %d, %s to %s"):format(slot.stop, #p.stops, ns.Clock(slot.from), ns.Clock(slot.from + slot.run.sec))
  else
    when = "Not on your tour: " .. W.Lower(W.Why(p.skipped[wing]))
  end
  view.when:SetText(("%s.  %d %s, %s to clear, %s each in coin and loot%s"):format(when, slot.run.reals, U.COIN, W.Dur(slot.run.sec), W.Gold(slot.run.gold),
    w.size == 10 and ", ten players" or ""))
  view.toggle:SetText(notes and "Route" or "Notes")
  view.route:SetShown(not notes)
  view.notes:SetShown(notes)
  if notes then drawNotes(slot) else
    local top, bottom = drawSteps(slot)
    if why == "pick" then
      if sel > 0 then view.scroll:Reveal(top, bottom) else view.scroll:SetVerticalScroll(0) end
    end
  end
end

--- Draw this tab again after a click in it.
function ns.ShowWing() refresh("pick") end

--- Open a dungeon, and one of its bosses by number or by id. Number 0 is the whole route.
function ns.OpenWing(id, step)
  local same = wing == id
  wing = id
  sel = step or 0
  if not same and step == nil then notes = false end
  if step then notes = false end
  ns.Open("dungeons")
  if view and ns.plan then refresh("pick") end
end

ns.AddTab({ id = "dungeons", name = "Dungeons", icon = "INV_Misc_Key_13", build = build, refresh = refresh })
