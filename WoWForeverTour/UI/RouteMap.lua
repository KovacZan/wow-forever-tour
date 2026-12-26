-- The map of one dungeon: floor plan on parchment, the way you walk, and a number for every boss.
-- Drag to move it, turn the wheel to zoom, click a number to see its part of the way.
local _, ns = ...
local U = ns.UI

local INK = { 0.22, 0.1, 0.03 }
local RED = { 0.66, 0.07, 0.03 }

--- `pick(i)` is called for a click on boss number i, and with 0 for the whole route.
function ns.RouteMap(parent, width, height, pick)
  local box = U.Panel(parent, width, height, true)
  -- The paper of the quest window, without its torn edges.
  box.bg:SetTexture("Interface\\QuestFrame\\QuestBackgroundParchment")
  box.bg:SetTexCoord(0.0205, 0.279, 0.0156, 0.377)
  local WW, HH = width - 6, height - 6
  local cut = CreateFrame("Frame", nil, box)
  cut:SetPoint("TOPLEFT", 3, -3)
  cut:SetSize(WW, HH)
  cut:SetClipsChildren(true)
  cut:EnableMouse(true)
  cut:EnableMouseWheel(true)
  local page = CreateFrame("Frame", nil, cut)
  page:SetAllPoints()

  local data, steps, sel = nil, {}, 0 -- 0 = the whole route
  local view = { x = 0, y = 0, k = 1 }
  local floor = page:CreateTexture(nil, "BACKGROUND")

  -- ---------------------------------------------------------------- pieces

  local lines = U.Pool(function()
    local t = page:CreateLine(nil, "BORDER")
    t:SetTexture(U.MEDIA .. "Art\\Line")
    return t
  end)
  local arrows = U.Pool(function()
    local t = page:CreateTexture(nil, "ARTWORK")
    t:SetTexture(U.MEDIA .. "Art\\Arrow")
    return t
  end)
  local names = U.Pool(function() return U.Text(page, "GameFontBlackSmall") end)
  local crosses = U.Pool(function()
    local f = CreateFrame("Frame", nil, page)
    f:SetSize(14, 14)
    f:SetFrameLevel(page:GetFrameLevel() + 2)
    local t = f:CreateTexture(nil, "ARTWORK")
    t:SetAtlas("common-icon-redx")
    t:SetAllPoints()
    t:SetAlpha(0.75)
    f:EnableMouse(true)
    U.Tip(f, function(tip, self)
      GameTooltip_SetTitle(tip, self.name)
      GameTooltip_AddNormalLine(tip, "Not worth a stop")
    end)
    return f
  end)
  local marks = U.Pool(function(i)
    local b = CreateFrame("Button", nil, page)
    b.art = b:CreateTexture(nil, "ARTWORK")
    b.art:SetPoint("CENTER")
    b.no = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.no:SetPoint("CENTER")
    b.tick = b:CreateTexture(nil, "OVERLAY")
    b.tick:SetAtlas("ui-questtracker-tracker-check")
    b.tick:SetSize(16, 16)
    b.tick:SetPoint("CENTER")
    local shine = b:CreateTexture(nil, "HIGHLIGHT")
    shine:SetAtlas("UI-QuestPoi-InnerGlow")
    shine:SetSize(36, 36)
    shine:SetPoint("CENTER")
    shine:SetBlendMode("ADD")
    b:SetScript("OnClick", function()
      U.Click()
      pick(i)
    end)
    U.Tip(b, function(tip)
      GameTooltip_SetTitle(tip, steps[i].name)
      GameTooltip_AddNormalLine(tip, steps[i].tag)
    end)
    return b
  end)
  local door = CreateFrame("Frame", nil, page)
  door:SetSize(26, 26)
  door:SetFrameLevel(page:GetFrameLevel() + 3)
  door:EnableMouse(true)
  local swirl = door:CreateTexture(nil, "ARTWORK")
  swirl:SetAtlas("Dungeon")
  swirl:SetSize(34, 34)
  swirl:SetPoint("CENTER")
  U.Tip(door, "The way in")

  -- ---------------------------------------------------------------- camera

  local function frameOf(list, pad, least)
    local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
    for _, p in ipairs(list) do
      x0, x1 = math.min(x0, p[1]), math.max(x1, p[1])
      y0, y1 = math.min(y0, p[2]), math.max(y1, p[2])
    end
    return { x = (x0 + x1) / 2, y = (y0 + y1) / 2, k = math.min(WW / math.max(x1 - x0 + pad * 2, least), HH / math.max(y1 - y0 + pad * 2, least)) }
  end
  local function points(leg, into)
    into = into or {}
    for i = 1, #leg, 2 do into[#into + 1] = { leg[i], leg[i + 1] } end
    return into
  end
  local function aim()
    local all = {}
    if sel == 0 then
      for _, s in ipairs(steps) do
        points(data.legs[s.leg], all)
        all[#all + 1] = data.marks[s.id]
      end
      all[#all + 1] = data.start
      return frameOf(all, data.sketch and 48 or 26, 120)
    end
    points(data.legs[steps[sel].leg], all)
    all[#all + 1] = data.marks[steps[sel].id]
    return frameOf(all, data.sketch and 44 or 36, data.sketch and 170 or 150)
  end

  -- ---------------------------------------------------------------- drawing

  local function spot(p) return (p[1] - view.x) * view.k + WW / 2, (p[2] - view.y) * view.k + HH / 2 end
  local function inside(x, y, m) return x > -m and x < WW + m and y > -m and y < HH + m end

  local function way(leg, kind)
    local thick = kind == "now" and 4.4 or kind == "all" and 3 or 2.4
    local c = (kind == "now" or kind == "all") and RED or INK
    local alpha = kind == "past" and 0.28 or kind == "next" and 0.5 or 0.95
    local every = kind == "now" and 64 or kind == "all" and 92 or nil
    local d = every and every / 2
    local x0, y0
    for i = 1, #leg, 2 do
      local x1, y1 = spot({ leg[i], leg[i + 1] })
      if x0 then
        if inside(x0, y0, 400) or inside(x1, y1, 400) then
          local t = lines:Next()
          t:SetThickness(thick)
          t:SetVertexColor(c[1], c[2], c[3], alpha)
          t:SetStartPoint("TOPLEFT", page, x0, -y0)
          t:SetEndPoint("TOPLEFT", page, x1, -y1)
        end
        local long = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
        while d and d < long do
          local x, y = x0 + (x1 - x0) * d / long, y0 + (y1 - y0) * d / long
          if inside(x, y, 0) then
            local a = arrows:Next()
            local size = kind == "now" and 13 or 10
            a:SetSize(size, size)
            a:SetVertexColor(c[1], c[2], c[3], 1)
            a:SetRotation(math.atan2(y0 - y1, x1 - x0))
            a:ClearAllPoints()
            a:SetPoint("CENTER", page, "TOPLEFT", x, -y)
          end
          d = d + every
        end
        if d then d = d - long end
      end
      x0, y0 = x1, y1
    end
  end

  local function apart(list)
    -- Several bosses can stand on the same spot: push their numbers apart.
    for _ = 1, 8 do
      for i = 1, #list - 1 do
        for j = i + 1, #list do
          local a, b = list[i], list[j]
          local dx, dy = b.x - a.x, b.y - a.y
          local far, need = math.sqrt(dx * dx + dy * dy), a.r + b.r
          if far < need then
            if far < 0.5 then dx, dy, far = 1, 0, 1 end
            local m = (need - far) / 2 / far
            a.x, a.y, b.x, b.y = a.x - dx * m, a.y - dy * m, b.x + dx * m, b.y + dy * m
          end
        end
      end
    end
  end

  local taken
  local whole = U.Button(box.edge, "Whole route", 104, function() pick(0) end)
  whole:SetPoint("BOTTOMLEFT", 9, 9)
  --- Write a name where nothing else is. `gap` = distance from a mark, 0 = centered on the spot.
  local function write(x, y, text, gap, strong)
    if not inside(x, y, 0) then return end
    local t = names:Next()
    t:SetFontObject(strong and "GameFontBlackMedium" or "GameFontBlackSmall")
    t:SetText(text)
    t:SetTextColor(INK[1], INK[2], INK[3])
    t:SetAlpha(strong and 1 or 0.8)
    local w, h = t:GetStringWidth(), t:GetStringHeight()
    local tries = gap > 0 and { { gap + w / 2, 0 }, { -gap - w / 2, 0 }, { 0, -gap - h / 2 }, { 0, gap + h / 2 } } or { { 0, 0 }, { 0, -20 }, { 0, 20 } }
    for _, q in ipairs(tries) do
      local cx, cy = x + q[1], y + q[2]
      local b = { cx - w / 2 - 2, cy - h / 2 - 1, cx + w / 2 + 2, cy + h / 2 + 1 }
      local free = b[1] > 4 and b[3] < WW - 4 and b[2] > 4 and b[4] < HH - 4
      for _, o in ipairs(taken) do free = free and not (b[1] < o[3] and b[3] > o[1] and b[2] < o[4] and b[4] > o[2]) end
      if free then
        t:ClearAllPoints()
        t:SetPoint("CENTER", page, "TOPLEFT", cx, -cy)
        taken[#taken + 1] = b
        return
      end
    end
    t:SetText("")
  end

  local function paint()
    if not data then return end
    local x, y = spot({ data.x, data.y })
    floor:SetSize(data.size * view.k, data.size * view.k)
    floor:ClearAllPoints()
    floor:SetPoint("TOPLEFT", page, "TOPLEFT", x, -y)
    for _, pool in ipairs({ lines, arrows, names, crosses, marks }) do pool:Begin() end
    for i, s in ipairs(steps) do
      if i ~= sel then way(data.legs[s.leg], sel == 0 and "all" or i < sel and "past" or "next") end
    end
    if sel > 0 then way(data.legs[steps[sel].leg], "now") end

    local list = {}
    taken = { { WW - 34, 0, WW, 62 } } -- the two buttons for the zoom
    whole:SetShown(sel > 0)
    if sel > 0 then taken[2] = { 0, HH - 34, 116, HH } end
    for i, s in ipairs(steps) do
      local mx, my = spot(data.marks[s.id])
      list[i] = { x = mx, y = my, r = i == sel and 16 or s.gate and 9.5 or 12 }
    end
    apart(list)
    for i, q in ipairs(list) do
      local s, b = steps[i], marks:Next()
      b:SetSize(q.r * 2, q.r * 2)
      b:SetFrameLevel(page:GetFrameLevel() + (i == sel and 8 or 5))
      b.no:SetFontObject(i == sel and "GameFontNormalLarge" or s.gate and "GameFontNormalSmall" or "GameFontNormal")
      U.SetPin(b.art, b.no, s.got and "" or i, i == sel, s.gate)
      b.art:SetSize(q.r * 3.1, q.r * 3.1)
      b.tick:SetShown(s.got)
      b:SetAlpha((sel == 0 or i >= sel) and 1 or 0.7)
      b:SetShown(inside(q.x, q.y, 24))
      b:ClearAllPoints()
      b:SetPoint("CENTER", page, "TOPLEFT", q.x, -q.y)
      taken[#taken + 1] = { q.x - q.r, q.y - q.r, q.x + q.r, q.y + q.r }
    end

    local dx, dy = spot(data.start)
    door:ClearAllPoints()
    door:SetPoint("CENTER", page, "TOPLEFT", dx, -dy)
    door:SetShown(inside(dx, dy, 16))
    taken[#taken + 1] = { dx - 11, dy - 11, dx + 11, dy + 11 }
    for _, s in ipairs(data.skips) do
      local cx, cy = spot({ s[2], s[3] })
      if inside(cx, cy, 0) then
        local f = crosses:Next()
        f.name = s[1]
        f:ClearAllPoints()
        f:SetPoint("CENTER", page, "TOPLEFT", cx, -cy)
        taken[#taken + 1] = { cx - 7, cy - 7, cx + 7, cy + 7 }
      end
    end
    if sel > 0 then write(list[sel].x, list[sel].y, steps[sel].name, 20, true) end
    write(dx, dy, "Way in", 14)
    for _, p in ipairs(data.places) do
      local px, py = spot({ p[2], p[3] })
      write(px, py, p[1], 0)
    end
    for _, pool in ipairs({ lines, arrows, names, crosses, marks }) do pool:Finish() end
  end

  -- ---------------------------------------------------------------- moving

  local glide
  local function go(to, slowly)
    if not slowly then
      glide = nil
      view = to
      return paint()
    end
    glide = { from = view, to = to, t = 0 }
  end
  local drag
  page:SetScript("OnUpdate", function(_, elapsed)
    if drag then
      local mx, my = GetCursorPosition()
      local scale = page:GetEffectiveScale()
      view = { x = drag.x - (mx - drag.mx) / scale / view.k, y = drag.y + (my - drag.my) / scale / view.k, k = view.k }
      return paint()
    end
    if not glide then return end
    glide.t = math.min(1, glide.t + elapsed / 0.45)
    local e = glide.t < 0.5 and 4 * glide.t ^ 3 or 1 - (2 - 2 * glide.t) ^ 3 / 2
    local a, b = glide.from, glide.to
    view = { x = a.x + (b.x - a.x) * e, y = a.y + (b.y - a.y) * e, k = math.exp(math.log(a.k) + math.log(b.k / a.k) * e) }
    if glide.t >= 1 then glide = nil end
    paint()
  end)
  cut:SetScript("OnMouseDown", function(_, button)
    if button ~= "LeftButton" or not data then return end
    glide = nil
    local mx, my = GetCursorPosition()
    drag = { mx = mx, my = my, x = view.x, y = view.y }
  end)
  cut:SetScript("OnMouseUp", function() drag = nil end)
  cut:SetScript("OnHide", function() drag = nil end)
  local function zoom(by)
    if not data then return end
    local base = math.min(WW, HH) / data.size
    go({ x = view.x, y = view.y, k = math.min(math.max(view.k * by, base * 0.6), 12) }, true)
  end
  cut:SetScript("OnMouseWheel", function(_, turn) zoom(turn > 0 and 1.35 or 1 / 1.35) end)

  for i, q in ipairs({ { "common-icon-zoomin", 1.5, "Closer" }, { "common-icon-zoomout", 1 / 1.5, "Further away" } }) do
    local b = CreateFrame("Button", nil, box)
    b:SetSize(24, 24)
    b:SetPoint("TOPRIGHT", -8, -8 - (i - 1) * 27)
    b:SetFrameLevel(box:GetFrameLevel() + 30)
    local t = b:CreateTexture(nil, "ARTWORK")
    t:SetAtlas(q[1])
    t:SetAllPoints()
    local over = b:CreateTexture(nil, "HIGHLIGHT")
    over:SetAtlas(q[1])
    over:SetAllPoints()
    over:SetBlendMode("ADD")
    over:SetAlpha(0.4)
    b:SetScript("OnClick", function()
      U.Click()
      zoom(q[2])
    end)
    U.Tip(b, q[3])
  end

  --- Draw these steps and look at number `at`, or at the whole route with 0.
  --- A step is { id, leg, name, tag, gate, got }.
  function box:Draw(wing, list, at)
    local new = ns.Data.maps[wing] ~= data
    if new then
      data = ns.Data.maps[wing]
      floor:SetTexture(U.MEDIA .. "Maps\\" .. wing, nil, nil, "TRILINEAR")
    end
    local moved = new or at ~= sel or #list ~= #steps
    steps, sel = list, list[at] and at or 0
    if moved then go(aim(), not new) else paint() end
  end
  return box
end
