-- A small list on the screen, in the look of the quest tracker: the way to the next stop, and the bosses once you are inside.
local _, ns = ...
local U, W, P = ns.UI, ns.Words, ns.Planner

local WIDTH = 248
local HEAD, TEXT, DONE = { 0.75, 0.61, 0 }, { 0.8, 0.8, 0.8 }, { 0.6, 0.6, 0.6 } -- the colors of the quest tracker

local frame

-- ------------------------------------------------------------------ building

local function menu(owner)
  U.Menu(owner, function(root)
    root:CreateTitle("World Tour")
    root:CreateButton("Open the window", function() ns.Open("tour") end)
    root:CreateButton("Waypoint to the next dungeon", ns.WaypointNext)
    root:CreateButton("Plan the rest from here", ns.FromHere)
    root:CreateDivider()
    root:CreateCheckbox("Lock its place", function() return ns.db.lockTracker end, function()
      ns.db.lockTracker = not ns.db.lockTracker
      ns.Fire("settings")
    end)
    root:CreateButton("Stop tracking", function() ns.Track(false) end)
  end)
end

local function create()
  frame = CreateFrame("Frame", "WoWForeverTourTracker", UIParent)
  frame:SetSize(WIDTH, 60)
  frame:SetFrameStrata("LOW")
  local place = ns.db.trackerPlace or { "TOPLEFT", "TOPLEFT", 280, -190 } -- at first right of the party and raid frames
  frame:SetPoint(place[1], UIParent, place[2], place[3], place[4])

  local head = CreateFrame("Button", nil, frame)
  head:SetSize(WIDTH, 28)
  head:SetPoint("TOPLEFT")
  local art = head:CreateTexture(nil, "BACKGROUND")
  art:SetAtlas("ui-questtracker-primary-objective-header")
  art:SetSize(WIDTH + 36, 36)
  art:SetPoint("CENTER")
  local name = U.Text(head, "ObjectiveTrackerHeaderFont")
  name:SetPoint("LEFT", 8, 0)
  name:SetText("World Tour")
  frame.pay = U.Text(head, "GameFontHighlightSmall")
  frame.pay:SetPoint("RIGHT", -30, 0)
  U.Movable(frame, head, "trackerPlace", function() return ns.db.lockTracker end)
  head:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  head:SetScript("OnClick", function(self, button)
    if button == "RightButton" then return menu(self) end
    U.Click()
    ns.Toggle()
  end)
  U.Tip(head, function(tip)
    GameTooltip_SetTitle(tip, "World Tour")
    GameTooltip_AddNormalLine(tip, "Click to open the window, right click for more. Drag to move it.")
  end)

  local fold = CreateFrame("Button", nil, head)
  fold:SetSize(18, 19)
  fold:SetPoint("RIGHT", -6, 0)
  fold:SetHighlightAtlas("ui-questtrackerbutton-red-highlight", "ADD")
  fold:SetScript("OnClick", function()
    U.Click()
    ns.db.folded = not ns.db.folded
    ns.DrawTracker()
  end)
  frame.fold = fold

  local block = CreateFrame("Button", nil, frame)
  block:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -4)
  block:SetSize(WIDTH, 16)
  block.text = U.Text(block, "ObjectiveTrackerLineFont", WIDTH - 20)
  block.text:SetPoint("TOPLEFT", 10, 0)
  block:SetScript("OnEnter", function(self) self.text:SetTextColor(NORMAL_FONT_COLOR:GetRGB()) end)
  block:SetScript("OnLeave", function(self) self.text:SetTextColor(HEAD[1], HEAD[2], HEAD[3]) end)
  block:SetScript("OnClick", function(self)
    U.Click()
    if self.wing then ns.OpenWing(self.wing) else ns.Open("tour") end
  end)
  frame.block = block

  frame.lines = U.Pool(function()
    local b = CreateFrame("Button", nil, frame)
    b.dash = U.Text(b, "ObjectiveTrackerLineFont")
    b.dash:SetPoint("TOPLEFT", 10, 0)
    b.dash:SetText("- ")
    b.tick = b:CreateTexture(nil, "ARTWORK")
    b.tick:SetAtlas("ui-questtracker-tracker-check")
    b.tick:SetSize(16, 16)
    b.tick:SetPoint("TOPLEFT", 4, 1)
    b.text = U.Text(b, "ObjectiveTrackerLineFont", WIDTH - 32)
    b.text:SetPoint("TOPLEFT", 22, 0)
    b.more = U.Text(b, "GameFontHighlightSmall", WIDTH - 32)
    b.more:SetPoint("TOPLEFT", b.text, "BOTTOMLEFT", 0, -2)
    b.more:SetSpacing(1)
    b:SetScript("OnClick", function(self)
      U.Click()
      if self.wing then ns.OpenWing(self.wing, self.step) else ns.Open("tour") end
    end)
    return b
  end)
end

-- ------------------------------------------------------------------ what it says

local bottom -- where the next line goes
local function headline(text, wing)
  frame.block.text:SetText(text)
  frame.block.text:SetTextColor(HEAD[1], HEAD[2], HEAD[3])
  frame.block.wing = wing
  frame.block:SetHeight(frame.block.text:GetStringHeight() + 3)
  bottom = 32 + frame.block:GetHeight()
end
--- `state` is "done", "next" or nil. `more` is a second, smaller text.
local function line(text, state, more, wing, step)
  local b = frame.lines:Next()
  b.wing, b.step = wing, step
  b.text:SetText(text)
  local c = state == "done" and DONE or state == "next" and { 1, 1, 1 } or TEXT
  b.text:SetTextColor(c[1], c[2], c[3])
  b.dash:SetTextColor(c[1], c[2], c[3])
  b.dash:SetShown(state ~= "done")
  b.tick:SetShown(state == "done")
  b.more:SetText(more or "")
  b.more:SetTextColor(0.7, 0.7, 0.7)
  b:SetSize(WIDTH, b.text:GetStringHeight() + (more and b.more:GetStringHeight() + 4 or 0) + 3)
  b:ClearAllPoints()
  b:SetPoint("TOPLEFT", 0, -bottom)
  bottom = bottom + b:GetHeight()
end

--- Inside: every boss of the run.
local function inside(p, w)
  local run = p.runs[w.id]
  local got, all = ns.Progress(w)
  headline(("%s  |cffffffff%d of %d|r"):format(w.name, got, all), w.id)
  -- Somebody without a Real can't be ticked off. That one is behind you when a later boss is down,
  -- and until then the boss after that is shown as well.
  local past = 0
  for i, q in ipairs(run.steps) do
    if ns.Looted(w.id, q.id) then past = i end
  end
  local first = true
  local info = P.StepsOf(w)
  for i, q in ipairs(run.steps) do
    local s = info[q.id]
    local pays = s.r > 0 or s.bonus
    if q.pass then
      line(s.n .. ", leave alive", nil, nil, w.id, i)
    elseif ns.Looted(w.id, q.id) or not pays and i < past then
      line(s.n, "done", nil, w.id, i)
    else
      local text = s.n .. (s.r > 1 and " x" .. s.r or not pays and " (no Real)" or "")
      line(text, first and "next" or nil, first and s.t or nil, w.id, i)
      if pays then first = false end
    end
  end
end

--- Outside: how you get to the next stop. You are player 1, so it is your own way.
local function outside(p, i)
  local s = p.stops[i]
  headline(("Stop %d of %d: %s"):format(i, #p.stops, ns.PlaceOf(s.stop.loc).name))
  local t = s.travel
  local set = i == 1 and p.start:sub(1, 1) ~= "@" and p.bind ~= "" and ns.MyInn() ~= p.bind
  if set then
    local now = GetBindLocation()
    line(("Set your hearthstone in %s"):format(W.Place(p.bind)), nil, now ~= "" and ("It points to %s now"):format(now) or nil)
  end
  for _, who in ipairs(t.summoned) do
    if who == 1 then line("Wait for the summon") end
  end
  for _, l in ipairs(t.lines) do
    local mine = false
    for _, who in ipairs(l.who) do mine = mine or who == 1 end
    if mine then
      for _, q in ipairs(l.segs) do line(W.Upper(W.Say(q))) end
    end
  end
  local names = {}
  for k, q in ipairs(s.stop.parts) do names[k] = ns.Wing(q.run.id).short end
  line(("%s, %s"):format(W.List(names), W.Reals(s.stop.reals)))
end

-- ------------------------------------------------------------------ show it

function ns.DrawTracker()
  if not ns.me or not ns.me.track then
    if frame then frame:Hide() end
    return
  end
  if not frame then create() end
  frame:Show()
  local folded = ns.db.folded or false
  frame.fold:SetNormalAtlas(folded and "ui-questtrackerbutton-expand-all" or "ui-questtrackerbutton-collapse-all")
  frame.fold:SetPushedAtlas(folded and "ui-questtrackerbutton-expand-all-pressed" or "ui-questtrackerbutton-collapse-all-pressed")
  frame.pay:SetText(("%d %s"):format((ns.Today()), U.COIN))
  frame.block:SetShown(not folded)
  frame.lines:Begin()
  bottom = 32
  local p = ns.plan
  if not folded then
    local w = p and ns.HereWing()
    local next = ns.NextStop()
    if not p then
      headline("Planning the tour")
      ns.NeedPlan()
    elseif w then inside(p, w) elseif next then outside(p, next) elseif p.stops[1] then
      headline("Every stop is done")
      line(("%s looted today"):format(W.Reals((ns.Today()))), "done")
    else
      headline("No dungeon fits into this plan")
    end
  end
  frame.lines:Finish()
  frame:SetHeight(bottom)
end

--- Turn the tracker on or off for this character. Once you closed it, it doesn't come back by itself on the same day.
function ns.Track(on)
  if (ns.me.track or false) == on then return end
  ns.me.track, ns.me.shy = on, not on
  ns.Fire("settings")
end

local waiting = false
--- Several things often change at once: draw one time for all of them.
local function soon()
  if waiting or not ns.me then return end
  waiting = true
  C_Timer.After(0.1, function()
    waiting = false
    ns.DrawTracker()
  end)
end
ns.On("plan", soon)
ns.On("settings", soon)
ns.On("loot", function(_, _, on)
  if on and ns.db.tracker and not ns.me.shy then ns.me.track = true end
  if not next(ns.me.looted) then ns.me.shy = false end
  soon()
end)
ns.Game("PLAYER_ENTERING_WORLD", function() C_Timer.After(2, soon) end)
ns.Game("ZONE_CHANGED_NEW_AREA", soon)
