-- The third tab: Reals you hold and looted today, which bosses pay, and what the Reals buy.
local _, ns = ...
local U, W, P = ns.UI, ns.Words, ns.Planner

local LEFT, RIGHT = 496, 346 -- width of the lists

local view

local RULES = {
  { "How often does a boss pay?", "Once a day for each character. A second kill before the daily reset pays nothing. Everyone in the group loots their own." },
  { "Which bosses pay nothing?", "Rare spawns, the early bosses of Blackrock Depths, and a few who look as if they should, such as Quartermaster Zigris. The notes of each dungeon name those you can leave alone." },
  { "Is there a cap?", function()
    local cap, sure = ns.Cap()
    if sure then return ("Yes. You can hold %d Reals, and what you loot above that is lost."):format(cap) end
    return "Yes, and Reals above it are lost. Older guides say 165, newer ones read 250 in the live game. Spend some before 165 and you are safe either way."
  end },
  { "Can you trade or sell them?", "No, they bind to your character and sit in the currency tab. You can sell some of what they buy, see the Gold tab." },
  { "Is there a quest for the first one?", "Pix Xizzix asks for one Real in Show Me the Money!, from level 55. Take it before your first run: players report that Reals you already have don't count." },
}

--- Most Reals inside so many hours, or nil while the numbers are not there yet.
local function within(hours)
  for _, q in ipairs(ns.curves and ns.curves.reals or {}) do
    if math.abs(q.h - hours) < 0.01 then return q.v end
  end
end

local function build(f)
  view = { f = f }

  local function bar(x, width, text)
    local t = U.Text(f, "GameFontNormalSmall")
    t:SetPoint("TOPLEFT", x, -4)
    t:SetText(text)
    local b = U.Bar(f, width, 18)
    b:SetPoint("TOPLEFT", x, -19)
    return b
  end
  view.purse = bar(62, 402, "In your purse")
  view.purse:SetStatusBarColor(0.72, 0.5, 0.12)
  view.today = bar(484, 420, "Looted today")
  view.today:SetStatusBarColor(0.2, 0.55, 0.2)
  local over = U.Link(f, "GameFontNormalSmall", ns.FreshStart)
  over:Set("Start over")
  over:SetPoint("BOTTOMRIGHT", view.today, "TOPRIGHT", 0, 2)
  U.Tip(over, "Forget what you looted today", "This happens by itself at the daily reset.")

  -- Which bosses pay.
  local left = U.Panel(f, LEFT + 28, 506)
  left:SetPoint("BOTTOMLEFT")
  view.bosses = U.Scroll(left, LEFT, 494)
  view.bosses:SetPoint("TOPLEFT", 5, -6)
  local page = view.bosses.child
  local head = U.Headline(page, "Which bosses drop Reals?", LEFT - 12)
  head:SetPoint("TOPLEFT", 6, -4)
  view.rows = U.Pool(function()
    local b = U.Row(page, LEFT, 40)
    b.pic = U.Picture(b, 55, 30)
    b.pic.edge:SetPoint("TOPLEFT", 5, -5)
    b.name = U.Text(b, "GameFontNormal")
    b.name:SetPoint("TOPLEFT", 70, -6)
    b.rate = U.Text(b, "GameFontDisableSmall")
    b.rate:SetPoint("LEFT", b.name, "RIGHT", 8, 0)
    b.who = U.Text(b, "GameFontHighlightSmall", LEFT - 130)
    b.who:SetPoint("TOPLEFT", 70, -21)
    b.who:SetSpacing(2)
    b.pay = U.Text(b, "GameFontHighlight")
    b.pay:SetPoint("RIGHT", -10, 0)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, button)
      if button == "RightButton" then return ns.WingMenu(self, self.wing) end
      U.Click()
      ns.OpenWing(self.wing)
    end)
    return b
  end)
  view.foot = U.Text(page, "GameFontDisableSmall", LEFT - 16)

  -- What they buy, and the rules.
  local right = U.Panel(f, RIGHT + 28, 506)
  right:SetPoint("BOTTOMRIGHT")
  view.shop = U.Scroll(right, RIGHT, 494)
  view.shop:SetPoint("TOPLEFT", 5, -6)
  local sheet = view.shop.child
  head = U.Headline(sheet, "What Pix Xizzix sells", RIGHT - 12)
  head:SetPoint("TOPLEFT", 6, -4)
  local way = U.Link(head, "GameFontNormalSmall", function() ns.Waypoint(ns.PIX, "Pix Xizzix") end)
  way:Set("Booty Bay, set a waypoint")
  way:SetPoint("BOTTOMRIGHT", 0, 5)
  local y = 32
  view.days = {}
  for i, q in ipairs(ns.Data.prices) do
    local n = U.Text(sheet, "GameFontHighlight", 44, "RIGHT")
    n:SetPoint("TOPLEFT", 2, -y)
    n:SetText(q.reals .. " " .. U.COIN)
    local name = U.Text(sheet, "GameFontNormal")
    name:SetPoint("TOPLEFT", 56, -y)
    name:SetText(q.n)
    local days = U.Text(sheet, "GameFontHighlightSmall")
    days:SetPoint("TOPRIGHT", -6, -y - 1)
    view.days[i] = days
    local what = U.Text(sheet, "GameFontDisableSmall", RIGHT - 66)
    what:SetPoint("TOPLEFT", 56, -y - 14)
    what:SetText(q.what)
    y = y + 14 + what:GetStringHeight() + 8
  end
  view.pace = U.Text(sheet, "GameFontDisableSmall", RIGHT - 16)
  view.pace:SetPoint("TOPLEFT", 8, -y)
  y = y + 24
  head = U.Headline(sheet, "How Reals work", RIGHT - 12)
  head:SetPoint("TOPLEFT", 6, -y - 6)
  y = y + 36
  for _, q in ipairs(RULES) do
    local t = U.Text(sheet, "GameFontNormal", RIGHT - 16)
    t:SetPoint("TOPLEFT", 8, -y)
    t:SetText(q[1])
    y = y + t:GetStringHeight() + 3
    local a = U.Text(sheet, "GameFontHighlightSmall", RIGHT - 16)
    a:SetPoint("TOPLEFT", 8, -y)
    a:SetSpacing(2)
    a:SetText(type(q[2]) == "function" and q[2]() or q[2])
    y = y + a:GetStringHeight() + 10
  end
  view.shop:Fit(y)
end

local function refresh()
  local held, cap = ns.Held(), (ns.Cap())
  view.purse:SetValue(math.min(1, held / cap))
  view.purse.text:SetText(("%d of %d"):format(held, cap))
  local got, all = ns.Today()
  view.today:SetValue(got / all)
  view.today.text:SetText(("%d of %d"):format(got, all))

  -- Best Reals per hour first, like the tour picks them when time is short.
  local rows, runs = {}, P.FullRuns(ns.Config())
  for i, w in ipairs(ns.Data.wings) do
    local r = runs[w.id]
    rows[i] = { w = w, r = r, rate = r.reals / r.sec * 3600, at = i }
  end
  table.sort(rows, function(a, b)
    if a.rate ~= b.rate then return a.rate > b.rate end
    return a.at < b.at
  end)
  local y, sum, count = 32, 0, 0
  view.rows:Begin()
  for _, q in ipairs(rows) do
    local b = view.rows:Next()
    local w = q.w
    b.wing = w.id
    U.SetPicture(b.pic, w.id)
    b.name:SetText(w.name)
    b.rate:SetText(("%s, %.1f an hour"):format(W.Dur(q.r.sec), q.rate))
    local names = {}
    for _, step in ipairs(q.r.steps) do
      if step.reals > 0 then
        local s = P.StepsOf(w)[step.id]
        local text = s.n .. (s.r > 1 and " x" .. s.r or "")
        names[#names + 1] = ns.Looted(w.id, s.i) and "|cff40ff40" .. text .. "|r" or text
        count = count + 1
      end
    end
    b.who:SetText(table.concat(names, ", "))
    b.pay:SetText(q.r.reals .. " " .. U.COIN)
    sum = sum + q.r.reals
    b:SetHeight(math.max(40, 21 + b.who:GetStringHeight() + 8))
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", 0, -y)
    y = y + b:GetHeight() + 2
  end
  view.rows:Finish()
  view.foot:SetPoint("TOPLEFT", 8, -y - 4)
  view.foot:SetText(("%d bosses pay %d Reals a day. Green is what you looted today."):format(count, sum))
  view.bosses:Fit(y + view.foot:GetStringHeight() + 10)

  ns.NeedCurves()
  local hours = ns.me.cfg.goal == "all" and 4 or ns.me.cfg.hours
  local most = within(hours)
  for i, q in ipairs(ns.Data.prices) do
    local days = most and most > 0 and math.ceil(q.reals / most)
    view.days[i]:SetText(days and (days == 1 and "1 day" or days .. " days") or "")
  end
  view.pace:SetText(most and ("With %s a day, that's %d Reals."):format(W.Dur(hours * 3600), most) or "")
end

ns.AddTab({ id = "reals", name = "Reals", icon = "INV_Misc_Coin_16", build = build, refresh = refresh })
