-- The tour on a map of both continents: the game's own map pictures side by side, with the way and numbered stops on top.
local _, ns = ...
local U, W = ns.UI, ns.Words

-- Where the pictures of the two maps sit in the world in Classic, and which 480 of their 1002 columns are not just sea.
local LAND = {
  [1] = { map = 1414, left = 260, at = 0, north = 12799.9, south = -11733.3, west = 17066.6, east = -19733.21 }, -- Kalimdor
  [0] = { map = 1415, left = 290, at = 480, north = 7466.6, south = -16000, west = 16000, east = -19199.9 }, -- Eastern Kingdoms
}
local WIDE, TALL, FULL, HALF = 960, 668, 1002, 480

local COLOR = {
  fly = { 0.62, 0.86, 1 },
  ride = { 1, 0.84, 0.42 },
  jump = { 0.86, 0.7, 1 }, -- hearthstone, portal, Astral Recall
}

--- Forever has new land and new pictures of these maps: ask the game where they sit in the world.
local function survey()
  for c, land in pairs(LAND) do
    local on, a = C_Map.GetWorldPosFromMapPos(land.map, CreateVector2D(0, 0))
    local _, b = C_Map.GetWorldPosFromMapPos(land.map, CreateVector2D(0.5, 0.5)) -- the far corner can be off in the game
    if on == c and a and b and a.x > b.x and a.y > b.y then
      -- The same strip of the world stays in sight.
      local middle = land.west - (land.left + HALF / 2) / FULL * (land.west - land.east)
      land.north, land.west = a.x, a.y
      land.south, land.east = 2 * b.x - a.x, 2 * b.y - a.y
      local left = (land.west - middle) / (land.west - land.east) * FULL - HALF / 2
      land.left = math.min(FULL - HALF, math.max(0, left))
    end
  end
end

--- Put the pictures of one map into `canvas`. They come in tiles, and can be larger than the canvas.
local function paint(canvas, map)
  local layers, tiles = C_Map.GetMapArtLayers(map), C_Map.GetMapArtLayerTextures(map, 1)
  local info = layers and layers[1]
  if not info or not tiles then return end
  local cols = math.ceil(info.layerWidth / info.tileWidth)
  local rows = math.ceil(info.layerHeight / info.tileHeight)
  local wide, tall = info.tileWidth * FULL / info.layerWidth, info.tileHeight * TALL / info.layerHeight
  local made = {}
  for row = 1, rows do
    for col = 1, cols do
      local i = (row - 1) * cols + col
      local t = canvas:CreateTexture(nil, "BACKGROUND")
      t:SetSize(wide, tall)
      t:SetTexture(tiles[i], nil, nil, "TRILINEAR")
      if col > 1 then
        t:SetPoint("TOPLEFT", made[i - 1], "TOPRIGHT")
      elseif row > 1 then
        t:SetPoint("TOPLEFT", made[i - cols], "BOTTOMLEFT")
      else
        t:SetPoint("TOPLEFT")
      end
      made[i] = t
    end
  end
end

--- `width` is the width of the picture. `onPin(index, button)` is called for a click on a stop, `onOver(index)` while
--- the mouse is on one, and with nil when it leaves.
function ns.TourMap(parent, width, onPin, onOver)
  local k = width / WIDE
  local map = U.Panel(parent, width + 6, TALL * k + 6, true)
  map.bg:SetColorTexture(0.05, 0.13, 0.17)
  survey()
  for _, land in pairs(LAND) do
    local cut = CreateFrame("Frame", nil, map)
    cut:SetSize(HALF * k, TALL * k)
    cut:SetPoint("TOPLEFT", 3 + land.at * k, -3)
    cut:SetClipsChildren(true)
    local canvas = CreateFrame("Frame", nil, cut)
    canvas:SetScale(k)
    canvas:SetSize(FULL, TALL)
    canvas:SetPoint("TOPLEFT", -land.left, 0)
    paint(canvas, land.map)
  end
  local seam = CreateFrame("Frame", nil, map)
  seam:SetSize(2, TALL * k)
  seam:SetPoint("TOP", 0, -3)
  U.Fill(seam, "ARTWORK", 0, 0, 0, 0.55):SetAllPoints()

  local over = CreateFrame("Frame", nil, map)
  over:SetPoint("TOPLEFT", 3, -3)
  over:SetSize(width, TALL * k)
  over:SetClipsChildren(true)
  over:SetFrameLevel(map:GetFrameLevel() + 6)

  local function spot(q)
    local land = LAND[q.c]
    local x = (land.west - q.y) / (land.west - land.east) * FULL - land.left + land.at
    local y = (land.north - q.x) / (land.north - land.south) * TALL
    return x * k, y * k
  end
  local function where(id)
    local T = ns.Data.travel
    return T.hubs[id] or T.doors[id]
  end

  -- ---------------------------------------------------------------- the way

  local legs = {} -- everything that is drawn for the way to a stop
  local lines = U.Pool(function()
    local t = over:CreateLine(nil, "BORDER")
    t:SetTexture(U.MEDIA .. "Art\\Line")
    return t
  end)
  local dots = U.Pool(function()
    local t = over:CreateTexture(nil, "BORDER")
    t:SetTexture(U.MEDIA .. "Art\\Dot")
    return t
  end)

  local function line(leg, x0, y0, x1, y1, c)
    -- A dark line below keeps the way readable on snow and sand.
    for layer = 1, 2 do
      local t = lines:Next()
      t:SetDrawLayer("BORDER", layer)
      t:SetThickness(layer == 1 and 6 or 3.2)
      if layer == 1 then t:SetVertexColor(0, 0, 0, 0.65) else t:SetVertexColor(c[1], c[2], c[3], 1) end
      t:SetStartPoint("TOPLEFT", over, x0, -y0)
      t:SetEndPoint("TOPLEFT", over, x1, -y1)
      table.insert(leg, t)
    end
  end
  --- A row of dots in a slight bow: nobody walks there.
  local function jump(leg, x0, y0, x1, y1)
    local far = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
    local n = math.floor(far / 9)
    local bow = math.min(34, far * 0.16)
    local nx, ny = (y1 - y0) / math.max(far, 1), -(x1 - x0) / math.max(far, 1)
    if ny > 0 then nx, ny = -nx, -ny end -- always to the north
    for i = 1, n - 1 do
      local p = i / n
      local up = 4 * p * (1 - p) * bow
      local x, y = x0 + (x1 - x0) * p + nx * up, y0 + (y1 - y0) * p + ny * up
      for layer = 1, 2 do
        local t = dots:Next()
        t:SetDrawLayer("BORDER", layer)
        local size = layer == 1 and 6.5 or 4
        t:SetSize(size, size)
        if layer == 1 then t:SetVertexColor(0, 0, 0, 0.6) else t:SetVertexColor(COLOR.jump[1], COLOR.jump[2], COLOR.jump[3], 1) end
        t:ClearAllPoints()
        t:SetPoint("CENTER", over, "TOPLEFT", x, -y)
        table.insert(leg, t)
      end
    end
  end

  -- ---------------------------------------------------------------- towns and stops

  local towns = U.Pool(function()
    local f = CreateFrame("Frame", nil, over)
    f:SetSize(12, 12)
    f:SetFrameLevel(over:GetFrameLevel() + 1)
    local ring = f:CreateTexture(nil, "ARTWORK", nil, 1)
    ring:SetTexture(U.MEDIA .. "Art\\Dot")
    ring:SetVertexColor(0.1, 0.06, 0.02)
    ring:SetSize(10, 10)
    ring:SetPoint("CENTER")
    f.dot = f:CreateTexture(nil, "ARTWORK", nil, 2)
    f.dot:SetTexture(U.MEDIA .. "Art\\Dot")
    f.dot:SetSize(6.5, 6.5)
    f.dot:SetPoint("CENTER")
    f:EnableMouse(true)
    U.Tip(f, function(tip, self)
      GameTooltip_SetTitle(tip, self.name)
      for _, text in ipairs(self.notes) do GameTooltip_AddNormalLine(tip, text) end
    end)
    return f
  end)
  local pins = U.Pool(function()
    local b = CreateFrame("Button", nil, over)
    b:SetSize(24, 24)
    b:SetFrameLevel(over:GetFrameLevel() + 4)
    b.art = b:CreateTexture(nil, "ARTWORK")
    b.art:SetSize(38, 38)
    b.art:SetPoint("CENTER")
    local shine = b:CreateTexture(nil, "HIGHLIGHT")
    shine:SetAtlas("UI-QuestPoi-InnerGlow")
    shine:SetSize(38, 38)
    shine:SetPoint("CENTER")
    shine:SetBlendMode("ADD")
    b.no = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.no:SetPoint("CENTER")
    b.tick = b:CreateTexture(nil, "OVERLAY")
    b.tick:SetAtlas("ui-questtracker-tracker-check")
    b.tick:SetSize(17, 17)
    b.tick:SetPoint("CENTER")
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, button) onPin(self.stop, button) end)
    U.Tip(b, function(tip, self) ns.StopTip(tip, self.stop) end)
    b:HookScript("OnEnter", function(self) onOver(self.stop) end)
    b:HookScript("OnLeave", function() onOver(nil) end)
    return b
  end)

  -- ---------------------------------------------------------------- one plan

  --- Draw the way to every stop. The walk out of a dungeon is not on the map.
  local function way(p)
    local seen = {} -- towns on the way, once each
    local at = p.start ~= "" and where(p.start) or nil
    for i, s in ipairs(p.stops) do
      local leg = {}
      legs[i] = leg
      local spots = {}
      for _, l in ipairs(W.Lines(s.travel)) do
        local here = at
        for _, q in ipairs(l.segs) do
          local stops = {}
          for _, id in ipairs(q.via or {}) do stops[#stops + 1] = id end
          if q.b then stops[#stops + 1] = q.b end
          if q.a and where(q.a) then here = where(q.a) end
          for _, id in ipairs(stops) do
            local to = where(id)
            local key = here and here.n .. ">" .. to.n
            if here and here ~= to and not spots[key] then
              spots[key] = true
              local x0, y0 = spot(here)
              local x1, y1 = spot(to)
              if q.k == "fly" or q.k == "ride" then line(leg, x0, y0, x1, y1, COLOR[q.k])
              elseif q.k ~= "bind" then jump(leg, x0, y0, x1, y1) end
            end
            if ns.Data.travel.hubs[id] then
              if not seen[id] then seen[id] = {} end
              if id == q.b then
                local text = ("Stop %d: %s"):format(i, W.Say(q))
                if seen[id][#seen[id]] ~= text then table.insert(seen[id], text) end
              end
            end
            here = to
          end
        end
      end
      at = where(s.stop.exit)
    end
    if p.start ~= "" and ns.Data.travel.hubs[p.start] then
      seen[p.start] = seen[p.start] or {}
      table.insert(seen[p.start], 1, "Your tour starts here")
    end
    if ns.Data.travel.hubs[p.bind] and seen[p.bind] then table.insert(seen[p.bind], "Set your hearthstone here before the start") end
    for id, notes in pairs(seen) do
      local f = towns:Next()
      local hub = where(id)
      f.name, f.notes = hub.n, notes
      if id == p.start then f.dot:SetVertexColor(0.35, 1, 0.35) else f.dot:SetVertexColor(1, 0.95, 0.8) end
      local x, y = spot(hub)
      f:ClearAllPoints()
      f:SetPoint("CENTER", over, "TOPLEFT", x, -y)
    end
  end

  --- Look at the way to one stop, or at the whole tour.
  function map:Focus(stop)
    for i, leg in ipairs(legs) do
      for _, t in ipairs(leg) do t:SetAlpha((not stop or i == stop) and 1 or 0.18) end
    end
    for i, b in ipairs(pins.all) do b:SetAlpha((not stop or i == stop or i == stop - 1) and 1 or 0.55) end
  end

  --- What is done gets a tick, and the stop you go to next is bright.
  function map:Marks(p)
    local next = ns.NextStop()
    for i, s in ipairs(p.stops) do
      local b = pins.all[i]
      local done = true
      for _, q in ipairs(s.stop.parts) do
        local got, all = ns.Progress(ns.Wing(q.run.id))
        done = done and got == all
      end
      U.SetPin(b.art, b.no, done and "" or i, i == next)
      b.tick:SetShown(done)
    end
  end

  --- Show a plan, or an empty map.
  function map:Draw(p)
    wipe(legs)
    lines:Begin()
    dots:Begin()
    towns:Begin()
    pins:Begin()
    if p and p.stops[1] then
      way(p)
      for i, s in ipairs(p.stops) do
        local b = pins:Next()
        b.stop = i
        -- Whoever is inside already has no way in, only a way out.
        local x, y = spot(where(s.stop.entry) or where(s.stop.exit))
        b:ClearAllPoints()
        b:SetPoint("CENTER", over, "TOPLEFT", x, -y)
      end
      map:Marks(p)
    end
    lines:Finish()
    dots:Finish()
    towns:Finish()
    pins:Finish()
    map:Focus(nil)
  end
  return map
end
