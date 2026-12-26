-- The fourth tab: how long to play, which dungeons pay best, and the prices behind it all.
local _, ns = ...
local U, W, P = ns.UI, ns.Words, ns.Planner

local LEFT, RIGHT = 440, 424 -- width of the two halves
local PLOT, TALL = 392, 150 -- the bars of the chart

local view
local show = "gold" -- the chart: gold per hour, or Reals

local FROM = { method = "Method.gg", model = "modeled", mine = "estimate" }

-- ------------------------------------------------------------------ prices

--- Gold per Real for something Pix Xizzix sells.
local function perReal(q)
  return (ns.db.shop[q.id] or q.price) * (q.ah and ns.Data.afterCut or 1) / q.reals
end

local perDay
--- How many of each good a full day brings: every dungeon once, for the whole group.
local function dayOf(id)
  if not perDay then
    perDay = {}
    for _, route in pairs(ns.Data.routes) do
      local full
      for _, v in ipairs(route.variants) do
        if #v.d == 0 then full = full or v end
      end
      for _, li in ipairs((full or route.variants[1]).l) do
        local x = route.legs[li].x or {}
        for i = 1, #x, 2 do perDay[x[i]] = (perDay[x[i]] or 0) + x[i + 1] end
      end
    end
  end
  return perDay[id] or 0
end

--- What it says above the prices of the drops.
local function origin(auctions)
  local day = W.Day(ns.Data.checked)
  return "The counts are for your whole group and a full day. " .. (auctions
    and ("The prices are from Auctionator. What it hasn't seen has the price of %s, the middle of eight auction houses."):format(day)
    or ("The prices are from %s, the middle of eight auction houses."):format(day)) .. " Type yours and every plan follows them."
end

-- ------------------------------------------------------------------ building

local function buildChart(f)
  local panel = U.Panel(f, LEFT, 226)
  panel:SetPoint("TOPLEFT", 0, -50)
  view.title = U.Text(panel, "GameFontNormalMed3")
  view.title:SetPoint("TOPLEFT", 12, -10)
  view.sub = U.Text(panel, "GameFontHighlightSmall")
  view.sub:SetPoint("TOPLEFT", 12, -27)
  view.swap = U.Button(panel, "", 116, function()
    show = show == "gold" and "reals" or "gold"
    ns.ShowGold()
  end)
  view.swap:SetPoint("TOPRIGHT", -10, -11)
  local plot = CreateFrame("Frame", nil, panel)
  plot:SetSize(PLOT, TALL)
  plot:SetPoint("BOTTOMRIGHT", -12, 24)
  local base = U.Fill(plot, "ARTWORK", 0.55, 0.45, 0.3, 0.9)
  base:SetPoint("BOTTOMLEFT")
  base:SetPoint("BOTTOMRIGHT")
  base:SetHeight(1)
  view.levels = U.Pool(function()
    local l = CreateFrame("Frame", nil, plot)
    l:SetSize(PLOT, 1)
    U.Fill(l, "BACKGROUND", 1, 1, 1, 0.1):SetAllPoints()
    l.n = U.Text(l, "GameFontDisableSmall")
    l.n:SetPoint("RIGHT", l, "LEFT", -5, 0)
    return l
  end)
  view.bars = U.Pool(function()
    local b = CreateFrame("Button", nil, plot)
    b.fill = b:CreateTexture(nil, "ARTWORK")
    b.fill:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    b.fill:SetPoint("BOTTOMLEFT", 1, 0)
    b.fill:SetPoint("BOTTOMRIGHT", -1, 0)
    local over = b:CreateTexture(nil, "HIGHLIGHT")
    over:SetColorTexture(1, 1, 1, 0.12)
    over:SetAllPoints()
    b.h = U.Text(b, "GameFontDisableSmall")
    b.h:SetPoint("TOP", b, "BOTTOM", 0, -5)
    b:SetScript("OnClick", function(self)
      U.Click()
      ns.me.cfg.goal = show
      ns.Set("hours", math.min(13, math.max(1, self.hours)))
      ns.Print(("Planned the best %s for %s."):format(W.Dur(ns.me.cfg.hours * 3600), show == "gold" and "gold" or "Reals"))
    end)
    U.Tip(b, function(tip, self)
      GameTooltip_SetTitle(tip, W.Dur(self.hours * 3600))
      GameTooltip_AddNormalLine(tip, self.text)
      GameTooltip_AddInstructionLine(tip, "Click to plan it")
    end)
    return b
  end)
  view.empty = U.Text(plot, "GameFontDisable")
  view.empty:SetPoint("CENTER")
end

local function buildWorth(f)
  local panel = U.Panel(f, LEFT, 272)
  panel:SetPoint("BOTTOMLEFT")
  local head = U.Headline(panel, "What is a Real worth?", LEFT - 24)
  head:SetPoint("TOPLEFT", 12, -10)
  local unit = U.Text(panel, "GameFontHighlight")
  unit:SetPoint("TOPRIGHT", -14, -10)
  unit:SetText("g")
  view.real = U.Number(panel, 46, function(v)
    ns.db.realGold = v or P.DEFAULTS.realGold
    ns.Changed()
  end)
  view.real:SetPoint("RIGHT", unit, "LEFT", -4, 0)
  local text = U.Text(panel, "GameFontHighlightSmall", LEFT - 28)
  text:SetPoint("TOPLEFT", 14, -37)
  text:SetText("Pix Xizzix sells things you can sell on. Type the prices from your auction house and use the best one. The auction house keeps 5%.")
  view.wares = {}
  for i, q in ipairs(ns.Data.shop) do
    local y = -68 - (i - 1) * 23
    local name = U.Text(panel, "GameFontNormal")
    name:SetPoint("TOPLEFT", 14, y - 4)
    name:SetText(q.n)
    local cost = U.Text(panel, "GameFontHighlight")
    cost:SetPoint("TOPRIGHT", -178, y - 4)
    cost:SetText(q.reals .. " " .. U.COIN)
    local g = U.Text(panel, "GameFontHighlight")
    g:SetPoint("TOPRIGHT", -112, y - 4)
    g:SetText("g")
    local box = U.Number(panel, 40, function(v)
      ns.db.shop[q.id] = v
      ns.Fire("settings")
    end)
    box:SetPoint("RIGHT", g, "LEFT", -4, 0)
    local per = U.Text(panel, "GameFontHighlightSmall")
    per:SetPoint("TOPRIGHT", -46, y - 5)
    local use = U.Link(panel, "GameFontNormalSmall", function()
      ns.db.realGold = tonumber(("%.2f"):format(perReal(q)))
      ns.Changed()
    end)
    use:Set("Use")
    use:SetPoint("TOPRIGHT", -14, y - 4)
    if q.note then
      local area = CreateFrame("Frame", nil, panel)
      area:SetAllPoints(name)
      area:EnableMouse(true)
      U.Tip(area, q.n, q.note)
    end
    view.wares[i] = { q = q, box = box, per = per, use = use }
  end
  local farm = U.Headline(panel, "Tour or farm?", LEFT - 24)
  farm:SetPoint("TOPLEFT", 12, -191)
  local alone = U.Text(panel, "GameFontHighlight")
  alone:SetPoint("TOPRIGHT", -14, -191)
  alone:SetText("g an hour alone")
  view.farm = U.Number(panel, 40, function(v)
    ns.db.farm = v or 80
    ns.Fire("settings")
  end)
  view.farm:SetPoint("RIGHT", alone, "LEFT", -4, 0)
  view.verdict = U.Text(panel, "GameFontHighlight", LEFT - 28)
  view.verdict:SetPoint("TOPLEFT", 14, -220)
  view.verdict:SetSpacing(2)
end

local function buildLists(f)
  local panel = U.Panel(f, RIGHT + 28, 506)
  panel:SetPoint("BOTTOMRIGHT")
  view.scroll = U.Scroll(panel, RIGHT, 494)
  view.scroll:SetPoint("TOPLEFT", 5, -6)
  local page = view.scroll.child

  local head = U.Headline(page, "Dungeon by dungeon", RIGHT - 12)
  head:SetPoint("TOPLEFT", 6, -4)
  local text = U.Text(page, "GameFontHighlightSmall", RIGHT - 16)
  text:SetPoint("TOPLEFT", 8, -31)
  text:SetText("Full runs at your pace, without travel. Type your own minutes and every plan follows them.")
  local function column(right, name)
    local t = U.Text(page, "GameFontDisableSmall")
    t:SetPoint("TOPRIGHT", right, -58)
    t:SetText(name)
  end
  column(-196, "gold an hour")
  column(-86, "Reals an hour")
  column(-8, "minutes")
  view.ranks = {}
  for i = 1, #ns.Data.wings do
    local b = CreateFrame("Button", nil, page)
    b:SetSize(RIGHT, 23)
    b:SetPoint("TOPLEFT", 0, -72 - (i - 1) * 23)
    if i % 2 == 1 then U.Fill(b, "BACKGROUND", 1, 1, 1, 0.04):SetAllPoints() end
    local over = b:CreateTexture(nil, "HIGHLIGHT")
    over:SetColorTexture(1, 1, 1, 0.07)
    over:SetAllPoints()
    b.name = U.Text(b, "GameFontNormal")
    b.name:SetPoint("LEFT", 8, 0)
    b.gold = U.Bar(b, 112, 14)
    b.gold:SetPoint("RIGHT", -190, 0)
    b.gold:SetStatusBarColor(0.72, 0.5, 0.12)
    b.reals = U.Bar(b, 100, 14)
    b.reals:SetPoint("RIGHT", -82, 0)
    b.reals:SetStatusBarColor(0.6, 0.26, 0.1)
    b.min = U.Number(b, 34, function(v)
      if v and (v < 5 or v > 240) then v = nil end
      ns.db.mine[b.wing] = v
      ns.Changed()
    end)
    b.min:SetPoint("RIGHT", -10, 0)
    b:SetScript("OnClick", function(self)
      U.Click()
      ns.OpenWing(self.wing)
    end)
    U.Tip(b, function(tip, self)
      local w, r = ns.Wing(self.wing), self.run
      GameTooltip_SetTitle(tip, w.name)
      GameTooltip_AddNormalLine(tip, ("%s, and about %s each in coin and loot."):format(W.Reals(r.reals), W.Gold(r.gold)))
      GameTooltip_AddNormalLine(tip, "Time: " .. (ns.db.mine[self.wing] and "yours" or FROM[w.minSrc]))
    end)
    view.ranks[i] = b
  end
  local y = 72 + #ns.Data.wings * 23 + 14

  head = U.Headline(page, "What the drops sell for", RIGHT - 12)
  head:SetPoint("TOPLEFT", 6, -y)
  y = y + 27
  text = U.Text(page, "GameFontHighlightSmall", RIGHT - 16)
  text:SetPoint("TOPLEFT", 8, -y)
  -- Auctionator's prices can come later, so there is room for the longer text.
  text:SetText(origin(true))
  y = y + text:GetStringHeight() + 8
  view.origin = text
  view.goods = {}
  for i, q in ipairs(ns.Data.goods) do
    local b = CreateFrame("Frame", nil, page)
    b:SetSize(RIGHT, 30)
    b:SetPoint("TOPLEFT", 0, -y)
    if i % 2 == 1 then U.Fill(b, "BACKGROUND", 1, 1, 1, 0.04):SetAllPoints() end
    local name = U.Text(b, "GameFontNormal")
    name:SetPoint("TOPLEFT", 8, -3)
    name:SetText(q.n)
    local from = U.Text(b, "GameFontDisableSmall")
    from:SetPoint("BOTTOMLEFT", 8, 3)
    from:SetText(q.from)
    local many = U.Text(b, "GameFontHighlightSmall")
    many:SetPoint("RIGHT", -84, 0)
    many:SetText(W.Often(dayOf(q.id)))
    local g = U.Text(b, "GameFontHighlight")
    g:SetPoint("RIGHT", -10, 0)
    g:SetText("g")
    local box = U.Number(b, 42, function(v)
      ns.db.market[q.id] = v ~= ns.Offer(q) and v or nil
      ns.Changed()
    end)
    box:SetPoint("RIGHT", g, "LEFT", -4, 0)
    U.Tip(b, function(tip)
      local price, from, days = ns.Offer(q)
      GameTooltip_SetTitle(tip, q.n)
      if from == "auctionator" then
        local when = days and (days < 1 and ", seen today" or days < 2 and ", seen yesterday" or (", seen %d days ago"):format(days)) or ""
        GameTooltip_AddNormalLine(tip, ("Auctionator: %s%s"):format(W.Gold(price, 2), when))
        if q.id == "herb" then GameTooltip_AddNormalLine(tip, "This is the price of Dreamfoil.") end
      else
        GameTooltip_AddNormalLine(tip, ("Middle of eight auction houses on %s: %s"):format(W.Day(ns.Data.checked), W.Gold(price, 2)))
      end
      if ns.db.market[q.id] then GameTooltip_AddNormalLine(tip, "You typed your own price. Empty the box to use this one.") end
    end)
    view.goods[i] = { q = q, box = box }
    y = y + 30
  end
  view.forget = U.Link(page, "GameFontNormalSmall", function()
    ns.db.market, ns.db.mine, ns.db.shop = {}, {}, {}
    ns.db.realGold = P.DEFAULTS.realGold
    ns.Changed()
  end)
  view.forget:Set("Forget my prices and minutes")
  view.forget:SetPoint("TOPLEFT", 8, -y - 8)
  view.scroll:Fit(y + 30)
end

local function build(f)
  view = { f = f }
  view.head = U.Text(f, "GameFontHighlight", 836)
  view.head:SetPoint("TOPLEFT", 62, -14)
  buildChart(f)
  buildWorth(f)
  buildLists(f)
end

-- ------------------------------------------------------------------ show it

--- A round number that fits into `top` four times at most: the distance between the lines of the chart.
local function distance(top)
  local unit = 1
  while top / (unit * 5) > 4.2 do unit = unit * 10 end
  for _, s in ipairs({ 1, 2, 2.5, 5 }) do
    if s * unit % 1 == 0 and top / (s * unit) <= 4.2 then return s * unit end
  end
end

local function drawChart(p)
  local curve = ns.curves and ns.curves[show]
  local gold = show == "gold"
  view.title:SetText(gold and "Short sessions pay best" or "Reals keep coming")
  view.sub:SetText(gold and "Gold per hour, by how long you play" or "Most Reals, by how long you play")
  view.swap:SetText(gold and "Show Reals" or "Show gold")
  view.levels:Begin()
  view.bars:Begin()
  local list, top = {}, 0
  for _, q in ipairs(curve or {}) do
    -- One bar for every half hour that pays something.
    if q.h * 2 % 1 == 0 and q.v > 0 then
      local v = gold and q.v / q.h or q.v
      list[#list + 1] = { h = q.h, v = v }
      top = math.max(top, v)
    end
  end
  view.empty:SetText(not curve and "Working it out" or not list[1] and "Nothing to plan." or "")
  if list[1] then
    local every = distance(top)
    top = top * 1.04
    for v = every, top, every do
      local l = view.levels:Next()
      l.n:SetText(top >= 10000 and v / 1000 .. "k" or v)
      l:ClearAllPoints()
      l:SetPoint("BOTTOMLEFT", 0, v / top * TALL)
    end
    local wide = PLOT / #list
    -- The bar next to your own plan.
    local mine, near = nil, nil
    for i, q in ipairs(list) do
      local far = p and p.stops[1] and math.abs(q.h - p.sec / 3600)
      if far and (not near or far < near) then mine, near = i, far end
    end
    for i, q in ipairs(list) do
      local b = view.bars:Next()
      b:SetSize(wide, TALL)
      b:ClearAllPoints()
      b:SetPoint("BOTTOMLEFT", (i - 1) * wide, 0)
      b.fill:SetHeight(math.max(1, q.v / top * TALL))
      if i == mine then b.fill:SetVertexColor(1, 0.86, 0.3) elseif gold then b.fill:SetVertexColor(0.72, 0.5, 0.12) else b.fill:SetVertexColor(0.6, 0.26, 0.1) end
      b.hours = q.h
      b.text = gold and ("The best plan makes %s an hour."):format(W.Gold(q.v)) or ("The best plan brings %s."):format(W.Reals(q.v))
      if i == mine then b.text = b.text .. " This is about as long as your tour." end
      b.h:SetText(q.h % 1 == 0 and (#list < 20 or q.h % 2 == 0) and q.h .. " h" or "")
    end
  end
  view.levels:Finish()
  view.bars:Finish()
end

local function refresh()
  local p, cfg = ns.plan, ns.Config()
  ns.NeedCurves()
  drawChart(p)
  if not p then return end
  local farm = ns.db.farm
  if not p.stops[1] then
    view.head:SetText("There is no plan right now. Put a dungeon back or add some time.")
    view.verdict:SetText("")
  else
    view.head:SetText(("Your tour pays |cffffd100%s|r an hour each: %s in coin and loot, plus %s at %s."):format(
      W.Gold(p.perHour), W.Gold(p.gold), W.Reals(p.reals), W.Gold(p.cfg.realGold, 2)))
    if p.perHour >= farm then
      view.verdict:SetText(("|cffffd100The tour wins|r by %s an hour."):format(W.Gold(p.perHour - farm)))
    else
      local even = p.reals > 0 and (farm * p.sec / 3600 - p.gold) / p.reals or 0
      view.verdict:SetText(("|cffffd100In gold alone, farming wins.|r The tour catches up once a Real is worth %s to you. Below that, run it for the gear."):format(W.Gold(even, 2)))
    end
  end
  view.farm:Refresh(farm)
  view.real:Refresh(ns.db.realGold)
  for _, w in ipairs(view.wares) do
    local price = ns.db.shop[w.q.id] or w.q.price
    w.box:Refresh(price > 0 and price or nil)
    local per = perReal(w.q)
    w.per:SetText(per > 0 and W.Gold(per, 2) .. " each" or "")
    w.use:SetShown(per > 0 and math.abs(per - ns.db.realGold) >= 0.006)
  end

  local rows, runs, best, most = {}, P.FullRuns(cfg), 0, 0
  for i, w in ipairs(ns.Data.wings) do
    local r = runs[w.id]
    local hours = r.sec / 3600
    rows[i] = { w = w, r = r, gold = (r.reals * cfg.realGold + r.gold) / hours, reals = r.reals / hours }
    best, most = math.max(best, rows[i].gold), math.max(most, rows[i].reals)
  end
  table.sort(rows, function(a, b) return a.gold > b.gold end)
  for i, q in ipairs(rows) do
    local b = view.ranks[i]
    b.wing, b.run = q.w.id, q.r
    U.SetName(b.name, q.w, RIGHT - 318)
    b.gold:SetValue(q.gold / best)
    b.gold.text:SetText(W.Gold(q.gold))
    b.reals:SetValue(q.reals / most)
    b.reals.text:SetText(("%.1f"):format(q.reals))
    b.min:Refresh(W.Round(q.r.sec / 60))
  end
  view.origin:SetText(origin(ns.HasAuctions()))
  for _, g in ipairs(view.goods) do g.box:Refresh(ns.db.market[g.q.id] or (ns.Offer(g.q))) end
  view.forget:SetShown(next(ns.db.market) ~= nil or next(ns.db.mine) ~= nil or next(ns.db.shop) ~= nil or ns.db.realGold ~= P.DEFAULTS.realGold)
end
ns.ShowGold = refresh

ns.AddTab({ id = "gold", name = "Gold", icon = "INV_Misc_Coin_02", build = build, refresh = refresh })
