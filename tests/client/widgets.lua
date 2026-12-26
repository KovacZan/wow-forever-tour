-- Stand-ins for the widgets of the game: frames, buttons, pictures and texts, and where they end up on the screen.
-- Which methods, scripts and events exist comes from the lists of the real client, so a wrong name is an error here too.
return function(api, text)
  local M = { errors = {}, stubbed = {}, frames = {}, time = 1000 }
  local D = setmetatable({}, { __mode = "k" }) -- what the client knows about each widget
  M.data = D

  local traceback = debug.traceback
  local pack = function(...) return { n = select("#", ...), ... } end
  local function known(list, x)
    for _, v in ipairs(list) do
      if v == x then return true end
    end
  end

  --- Run code of the interface. An error is kept, as the game does, and the rest goes on.
  function M.Run(what, fn, ...)
    local args = pack(...)
    local ok, err = xpcall(function() return fn(unpack(args, 1, args.n)) end, function(e)
      return ("%s\n  in %s\n%s"):format(tostring(e), what, traceback("", 2))
    end)
    if not ok then M.errors[#M.errors + 1] = err end
    return ok and err
  end

  -- ---------------------------------------------------------------- places on the screen

  local epoch = 1
  local function moved() epoch = epoch + 1 end
  M.Moved = moved

  local XPOS = { TOPLEFT = 0, LEFT = 0, BOTTOMLEFT = 0, TOP = 1, CENTER = 1, BOTTOM = 1, TOPRIGHT = 2, RIGHT = 2, BOTTOMRIGHT = 2 }
  local YPOS = { TOPLEFT = 2, TOP = 2, TOPRIGHT = 2, LEFT = 1, CENTER = 1, RIGHT = 1, BOTTOMLEFT = 0, BOTTOM = 0, BOTTOMRIGHT = 0 }

  local ORDER = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }

  local function scaleOf(o)
    local s = 1
    while o do
      s = s * D[o].scale
      if D[o].noParentScale then break end
      o = D[o].parent
    end
    return s
  end

  --- Lines of a text for the room it has.
  local function lay(o, room, tall)
    local d = D[o]
    local key = ("%s\0%s\0%s\0%s\0%s\0%s\0%s\0%s"):format(d.text or "", d.font and d.font.file or "", d.font and d.font.size or 0, room or "", tostring(d.wrap), d.most or 0, tall or "", d.spacing or 0)
    if d.layKey ~= key then
      d.layKey = key
      if not d.font or (d.text or "") == "" then d.lay = { lines = {}, w = 0, h = 0 } else
        local step = d.font.size + (d.spacing or 0)
        local most = (d.most or 0) > 0 and d.most or nil
        if tall then most = math.min(most or 99, math.max(1, math.floor((tall + (d.spacing or 0)) / step + 0.35))) end
        local lines, w, cut = text.Lines(d.text, d.font, room, d.wrap ~= false, most)
        d.lay = { lines = lines, w = w, h = #lines * step - (d.spacing or 0), cut = cut }
      end
    end
    return d.lay
  end

  local rect
  local function edges(o)
    local d = D[o]
    local es = scaleOf(o)
    local l, r, cx, b, t, cy
    -- When two points say something else about the same side, the first of this order counts.
    for _, name in ipairs(ORDER) do
      local p = d.points[name]
      if p then
        local rl, rb, rr, rt
        if p.to then rl, rb, rr, rt = rect(p.to) else rl, rb, rr, rt = 0, 0, M.width, M.height end
        if not rl then return nil end
        local i, j = XPOS[p.at], YPOS[p.at]
        local x = (i == 0 and rl or i == 2 and rr or (rl + rr) / 2) + p.x * es
        local y = (j == 0 and rb or j == 2 and rt or (rb + rt) / 2) + p.y * es
        local a, c = XPOS[name], YPOS[name]
        if a == 0 then l = l or x elseif a == 2 then r = r or x else cx = cx or x end
        if c == 0 then b = b or y elseif c == 2 then t = t or y else cy = cy or y end
      end
    end
    return l, b, r, t, cx, cy, es
  end

  --- Left, bottom, right and top in units of the screen, or nil when the widget has no place.
  function rect(o)
    local d = D[o]
    if d.epoch == epoch then return d.l, d.b, d.r, d.t end
    if d.looking then error("the anchors of " .. M.Name(o) .. " depend on each other") end
    d.looking = true
    local l, b, r, t
    if o == M.root then l, b, r, t = 0, 0, M.width, M.height
    elseif d.scroller then
      -- The content of a scroll frame hangs at its top left corner.
      local s = D[d.scroller]
      local sl, _, _, st = rect(d.scroller)
      if sl then
        local es, ps = scaleOf(o), scaleOf(d.scroller)
        l, t = sl - (s.scrollX or 0) * ps, st + (s.scrollY or 0) * ps
        r, b = l + (d.w or 0) * es, t - (d.h or 0) * es
      end
    elseif next(d.points) then
      local cx, cy, es
      l, b, r, t, cx, cy, es = edges(o)
      if es then
        local w, h = d.w, d.h
        if d.class.name == "FontString" then
          local room = w or l and r and (r - l) / es or nil
          local tall = h or b and t and (t - b) / es or nil
          local q = lay(o, room, tall)
          w, h = w or q.w, h or math.max(q.h, d.font and d.font.size or 0)
        end
        w, h = (w or 0) * es, (h or 0) * es
        if l and r then -- both sides are fixed
        elseif l then r = cx and 2 * cx - l or l + w
        elseif r then l = cx and 2 * cx - r or r - w
        elseif cx then l, r = cx - w / 2, cx + w / 2 end
        if b and t then
        elseif b then t = cy and 2 * cy - b or b + h
        elseif t then b = cy and 2 * cy - t or t - h
        elseif cy then b, t = cy - h / 2, cy + h / 2 end
        if not (l and b) then l, b, r, t = nil, nil, nil, nil end
      end
    end
    d.looking = false
    d.l, d.b, d.r, d.t, d.epoch = l, b, r, t, epoch
    return l, b, r, t
  end
  M.Rect = function(o)
    local l, b, r, t = rect(o)
    return l, b, r, t
  end

  --- A name to find a widget in messages.
  function M.Name(o)
    local d = D[o]
    if not d then return tostring(o) end
    if d.name then return d.name end
    local up = d.parent
    if up then
      for k, v in pairs(up) do
        if v == o and type(k) == "string" then return M.Name(up) .. "." .. k end
      end
      return M.Name(up) .. "." .. d.class.name
    end
    return d.class.name
  end

  -- ---------------------------------------------------------------- scripts

  local function call(o, name, ...)
    local d = D[o]
    for _, part in ipairs({ "pre", "own", "post" }) do
      local fn = d.scripts[name] and d.scripts[name][part]
      if fn then M.Run(M.Name(o) .. " " .. name, fn, o, ...) end
    end
    for _, fn in ipairs(d.hooks[name] or {}) do M.Run(M.Name(o) .. " " .. name .. " (hook)", fn, o, ...) end
  end
  M.Call = call

  local function visible(o)
    while o do
      if not D[o].shown then return false end
      o = D[o].parent
    end
    return true
  end
  M.Visible = visible

  local function setShown(o, on)
    local d = D[o]
    on = on and true or false
    if d.shown == on then return end
    local list = {}
    local function collect(q)
      if D[q].isFrame then
        list[#list + 1] = q
        for _, c in ipairs(D[q].children) do
          if D[c].shown then collect(c) end
        end
      end
    end
    if not on then
      local was = visible(o)
      d.shown = false
      if was and d.isFrame then
        collect(o)
        for _, q in ipairs(list) do call(q, "OnHide") end
      end
    else
      d.shown = true
      if d.isFrame and visible(o) then
        collect(o)
        for _, q in ipairs(list) do
          if visible(q) then call(q, "OnShow") end
        end
      end
    end
    moved()
  end

  -- ---------------------------------------------------------------- classes

  local impl, classes = {}, {}
  M.impl = impl
  local function class(name)
    if classes[name] then return classes[name] end
    local def = assert(api.widgets[name], "no widget " .. name)
    local c = { name = name, methods = {}, handlers = {}, is = { [name] = true } }
    classes[name] = c
    for _, up in ipairs(def.inherits) do
      if up == name then up = "ScriptRegion" end -- a slip in the lists
      local u = class(up)
      for k, v in pairs(u.methods) do c.methods[k] = v end
      for k in pairs(u.handlers) do c.handlers[k] = true end
      for k in pairs(u.is) do c.is[k] = true end
    end
    for _, h in ipairs(def.handlers or {}) do c.handlers[h] = true end
    for _, m in ipairs(def.methods) do
      c.methods[m] = c.methods[m] or function()
        M.stubbed[name .. ":" .. m] = (M.stubbed[name .. ":" .. m] or 0) + 1
      end
    end
    for m, fn in pairs(impl[name] or {}) do
      assert(c.methods[m], ("the real client has no %s:%s"):format(name, m))
      c.methods[m] = fn
    end
    c.meta = { __index = c.methods, __name = name }
    return c
  end
  M.Class = class

  function M.New(name, parent, global)
    local c = class(name)
    local o = setmetatable({ [0] = newproxy() }, c.meta)
    M.serial = (M.serial or 0) + 1
    D[o] = {
      class = c, name = global, parent = parent, points = {}, scripts = {}, hooks = {}, children = {}, regions = {}, attr = {}, events = {},
      shown = true, alpha = 1, scale = 1, serial = M.serial, isFrame = c.is.Frame,
    }
    if global then _G[global] = o end
    return o
  end

  -- ---------------------------------------------------------------- every widget

  impl.FrameScriptObject = {
    GetName = function(o) return D[o].name end,
    GetObjectType = function(o) return D[o].class.name end,
    IsObjectType = function(o, t)
      for k in pairs(D[o].class.is) do
        if k:lower() == t:lower() then return true end
      end
      return false
    end,
    IsForbidden = function() return false end,
    SetForbidden = function() end,
    HasSecretValues = function() return false end,
    HasAnySecretAspect = function() return false end,
    HasSecretAspect = function() return false end,
    IsPreventingSecretValues = function() return false end,
    SetToDefaults = function(o)
      -- As if it was new. Only its family stays.
      local d = D[o]
      local keep = {}
      for _, k in ipairs({ "class", "name", "key", "parent", "children", "regions", "groups", "attr", "serial", "isFrame", "level", "list" }) do keep[k] = d[k] end
      if d.isFrame and M.over == o then M.over = nil end
      for k in pairs(d) do d[k] = nil end
      for k, v in pairs(keep) do d[k] = v end
      d.points, d.order, d.scripts, d.hooks, d.events = {}, {}, {}, {}, {}
      d.shown, d.alpha, d.scale = true, 1, 1
      if not d.isFrame then d.layer, d.sub = "ARTWORK", 0 end
      if d.class.is.Button or d.class.is.EditBox or d.class.is.Slider then d.mouse, d.motion = true, true end
      M.Moved()
    end,
  }
  impl.Object = {
    GetParent = function(o) return D[o].parent end,
    GetDebugName = function(o) return M.Name(o) end,
    GetParentKey = function(o) return D[o].key end,
    SetParentKey = function(o, key)
      D[o].key = key
      D[o].parent[key] = o
    end,
  }
  impl.ScriptObject = {
    HasScript = function(o, name) return D[o].class.handlers[name] or false end,
    GetScript = function(o, name) return D[o].scripts[name] and D[o].scripts[name].own end,
    SetScript = function(o, name, fn)
      if not D[o].class.handlers[name] then error(("%s has no script %s"):format(M.Name(o), tostring(name)), 2) end
      if fn ~= nil and type(fn) ~= "function" then error("a script must be a function", 2) end
      D[o].scripts[name] = D[o].scripts[name] or {}
      D[o].scripts[name].own = fn
      D[o].hooks[name] = nil
    end,
    HookScript = function(o, name, fn)
      if not D[o].class.handlers[name] then error(("%s has no script %s"):format(M.Name(o), tostring(name)), 2) end
      assert(type(fn) == "function", "a hook must be a function")
      D[o].hooks[name] = D[o].hooks[name] or {}
      table.insert(D[o].hooks[name], fn)
    end,
  }

  local function side(o, i)
    return function()
      local v = select(i, rect(o))
      return v and v / scaleOf(o)
    end
  end
  local function width(o)
    local l, _, r = rect(o)
    if l then return (r - l) / scaleOf(o) end
    if D[o].class.name == "FontString" and not D[o].w then return lay(o).w end
    return D[o].w or 0
  end
  local function height(o)
    local l, b, _, t = rect(o)
    if l then return (t - b) / scaleOf(o) end
    if D[o].class.name == "FontString" and not D[o].h then return lay(o, D[o].w).h end
    return D[o].h or 0
  end
  local function anchor(o, point, ...)
    local to, at, x, y = ...
    local n = select("#", ...)
    if type(to) == "number" or n == 0 then
      to, at, x, y = D[o].parent, point, to, at
    elseif type(at) == "number" then
      at, x, y = point, at, x
    end
    if type(to) == "string" then to = assert(_G[to], "SetPoint: no widget " .. to) end
    at = at or point
    if not XPOS[point] or not XPOS[at] then error(("SetPoint: bad point %s, %s"):format(tostring(point), tostring(at)), 3) end
    if to ~= nil and not D[to] then error("SetPoint: relative to something that is no widget", 3) end
    if to == o then error("SetPoint: anchored to itself", 3) end
    if (x ~= nil and type(x) ~= "number") or (y ~= nil and type(y) ~= "number") then error("SetPoint: an offset must be a number", 3) end
    if x ~= x or y ~= y or x == math.huge or y == math.huge then error("SetPoint: an offset is not a number", 3) end
    return { point = point, to = to, at = at, x = x or 0, y = y or 0 }
  end
  local function number(v, what)
    if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then error(what .. " needs a number, not " .. tostring(v), 3) end
    return v
  end

  impl.ScriptRegion = {
    SetPoint = function(o, point, ...)
      local p = anchor(o, point, ...)
      D[o].points[p.point] = p
      D[o].order = D[o].order or {}
      if not known(D[o].order, p.point) then table.insert(D[o].order, p.point) end
      moved()
    end,
    SetAllPoints = function(o, to)
      if type(to) == "string" then to = _G[to] end
      to = D[to] and to or D[o].parent
      D[o].points = { TOPLEFT = { point = "TOPLEFT", to = to, at = "TOPLEFT", x = 0, y = 0 }, BOTTOMRIGHT = { point = "BOTTOMRIGHT", to = to, at = "BOTTOMRIGHT", x = 0, y = 0 } }
      D[o].order = { "TOPLEFT", "BOTTOMRIGHT" }
      moved()
    end,
    ClearAllPoints = function(o)
      D[o].points, D[o].order = {}, {}
      moved()
    end,
    ClearPoint = function(o, point)
      D[o].points[point] = nil
      for i, v in ipairs(D[o].order or {}) do
        if v == point then table.remove(D[o].order, i) end
      end
      moved()
    end,
    GetNumPoints = function(o) return #(D[o].order or {}) end,
    GetPoint = function(o, i)
      local p = D[o].points[(D[o].order or {})[i or 1]]
      if p then return p.point, p.to, p.at, p.x, p.y end
    end,
    GetPointByName = function(o, name)
      local p = D[o].points[name]
      if p then return p.point, p.to, p.at, p.x, p.y end
    end,
    AdjustPointsOffset = function(o, x, y)
      for _, p in pairs(D[o].points) do p.x, p.y = p.x + x, p.y + y end
      moved()
    end,
    SetPointsOffset = function(o, x, y)
      for _, p in pairs(D[o].points) do p.x, p.y = x, y end
      moved()
    end,
    SetSize = function(o, w, h)
      number(w, "SetSize")
      number(h, "SetSize")
      D[o].w, D[o].h = w ~= 0 and w or nil, h ~= 0 and h or nil
      moved()
    end,
    SetWidth = function(o, w)
      D[o].w = number(w, "SetWidth") ~= 0 and w or nil
      moved()
    end,
    SetHeight = function(o, h)
      D[o].h = number(h, "SetHeight") ~= 0 and h or nil
      moved()
    end,
    GetWidth = width,
    GetHeight = height,
    GetSize = function(o) return width(o), height(o) end,
    GetLeft = function(o) return side(o, 1)() end,
    GetBottom = function(o) return side(o, 2)() end,
    GetRight = function(o) return side(o, 3)() end,
    GetTop = function(o) return side(o, 4)() end,
    GetCenter = function(o)
      local l, b, r, t = rect(o)
      local s = scaleOf(o)
      if l then return (l + r) / 2 / s, (b + t) / 2 / s end
    end,
    GetRect = function(o)
      local l, b, r, t = rect(o)
      local s = scaleOf(o)
      if l then return l / s, b / s, (r - l) / s, (t - b) / s end
    end,
    GetScaledRect = function(o)
      local l, b, r, t = rect(o)
      if l then return l, b, r - l, t - b end
    end,
    IsRectValid = function(o) return rect(o) ~= nil end,
    SetScale = function(o, s)
      if number(s, "SetScale") <= 0 then error("SetScale: must be above 0", 2) end
      D[o].scale = s
      moved()
    end,
    GetScale = function(o) return D[o].scale end,
    GetEffectiveScale = scaleOf,
    SetIgnoreParentScale = function(o, on)
      D[o].noParentScale = on
      moved()
    end,
    IsIgnoringParentScale = function(o) return D[o].noParentScale or false end,
    SetIgnoreParentAlpha = function(o, on) D[o].noParentAlpha = on end,
    IsIgnoringParentAlpha = function(o) return D[o].noParentAlpha or false end,
    SetAlpha = function(o, a) D[o].alpha = math.min(1, math.max(0, number(a, "SetAlpha"))) end,
    GetAlpha = function(o) return D[o].alpha end,
    SetAlphaFromBoolean = function(o, on, yes, no) D[o].alpha = on and (yes or 1) or (no or 0) end,
    Show = function(o) setShown(o, true) end,
    Hide = function(o) setShown(o, false) end,
    SetShown = function(o, on)
      if on == nil then error("SetShown needs true or false, not nil", 2) end
      setShown(o, on)
    end,
    IsShown = function(o) return D[o].shown end,
    IsVisible = visible,
    IsCollapsed = function() return false end,
    CollapsesLayout = function(o) return D[o].collapses or false end,
    SetCollapsesLayout = function(o, on) D[o].collapses = on end,
    IsProtected = function() return false, false end,
    CanChangeProtectedState = function() return true end,
    IsAnchoringRestricted = function() return false end,
    IsAnchoringSecret = function() return false end,
    EnableMouse = function(o, on)
      D[o].mouse = on ~= false
      D[o].motion = on ~= false
    end,
    EnableMouseMotion = function(o, on) D[o].motion = on ~= false end,
    EnableMouseWheel = function(o, on) D[o].wheel = on ~= false end,
    SetMouseClickEnabled = function(o, on) D[o].mouse = on ~= false end,
    SetMouseMotionEnabled = function(o, on) D[o].motion = on ~= false end,
    IsMouseEnabled = function(o) return D[o].mouse or false end,
    IsMouseClickEnabled = function(o) return D[o].mouse or false end,
    IsMouseMotionEnabled = function(o) return D[o].motion or false end,
    IsMouseWheelEnabled = function(o) return D[o].wheel or false end,
    IsMouseMotionFocus = function(o) return M.over == o end,
    SetPropagateMouseClicks = function(o, on) D[o].passClicks = on end,
    SetPropagateMouseMotion = function(o, on) D[o].passMotion = on end,
    CanPropagateMouseClicks = function(o) return D[o].passClicks or false end,
    CanPropagateMouseMotion = function(o) return D[o].passMotion or false end,
    IsMouseOver = function(o, top, bottom, left, right)
      local l, b, r, t = rect(o)
      if not l or not M.mouse then return false end
      local s = scaleOf(o)
      local x, y = M.mouse[1], M.mouse[2]
      return x >= l + (left or 0) * s and x <= r + (right or 0) * s and y >= b + (bottom or 0) * s and y <= t + (top or 0) * s
    end,
    IsDragging = function() return false end,
    SetParent = function(o, p)
      if type(p) == "string" then p = _G[p] end
      local d = D[o]
      local list = d.isFrame and "children" or "regions"
      local was = visible(o)
      if d.parent then
        for i, c in ipairs(D[d.parent][list]) do
          if c == o then
            table.remove(D[d.parent][list], i)
            break
          end
        end
      end
      d.parent = p
      if p then table.insert(D[p][list], o) end
      moved()
      if d.isFrame and was ~= visible(o) then call(o, was and "OnHide" or "OnShow") end
    end,
    CreateAnimationGroup = function(o, name, template)
      local g = M.New("AnimationGroup", o, name)
      D[g].list = {}
      D[o].groups = D[o].groups or {}
      table.insert(D[o].groups, g)
      if template then M.Apply(g, template) end
      return g
    end,
    GetAnimationGroups = function(o) return unpack(D[o].groups or {}) end,
    StopAnimating = function() end,
    GetSourceLocation = function() return "" end,
  }

  local LAYER = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }
  impl.Region = {
    SetDrawLayer = function(o, layer, sub)
      if not LAYER[layer] then error("no draw layer " .. tostring(layer), 2) end
      if sub and (sub < -8 or sub > 7) then error("a sublevel goes from -8 to 7", 2) end
      D[o].layer, D[o].sub = layer, sub or 0
    end,
    GetDrawLayer = function(o) return D[o].layer, D[o].sub end,
    SetVertexColor = function(o, r, g, b, a) D[o].tint = { number(r, "SetVertexColor"), number(g, "SetVertexColor"), number(b, "SetVertexColor"), a or 1 } end,
    GetVertexColor = function(o) return unpack(D[o].tint or { 1, 1, 1, 1 }) end,
    SetRotation = function(o, a) D[o].turn = number(a, "SetRotation") end,
    GetRotation = function(o) return D[o].turn or 0 end,
  }

  -- ---------------------------------------------------------------- fonts and texts

  local function copyFont(d, from)
    for _, k in ipairs({ "font", "color", "shadow", "shadowAt", "justifyH", "justifyV", "spacing" }) do
      if from[k] ~= nil then d[k] = from[k] end
    end
  end
  impl.FontInstance = {
    SetFont = function(o, file, size, flags)
      D[o].font = { file = file, size = number(size, "SetFont"), flags = flags or "" }
      moved()
      return true
    end,
    GetFont = function(o)
      local f = D[o].font
      if f then return f.file, f.size, f.flags end
    end,
    SetFontObject = function(o, font)
      if type(font) == "string" then font = _G[font] or error("no font " .. font, 2) end
      if font == nil then return end
      if not D[font] or not D[font].font then error("SetFontObject: that is no font", 2) end
      D[o].fontObject = font
      copyFont(D[o], D[font])
      moved()
    end,
    GetFontObject = function(o) return D[o].fontObject end,
    SetTextColor = function(o, r, g, b, a) D[o].color = { number(r, "SetTextColor"), number(g, "SetTextColor"), number(b, "SetTextColor"), a or 1 } end,
    GetTextColor = function(o) return unpack(D[o].color or { 1, 1, 1, 1 }) end,
    SetShadowColor = function(o, ...) D[o].shadow = { ... } end,
    GetShadowColor = function(o) return unpack(D[o].shadow or { 0, 0, 0, 0 }) end,
    SetShadowOffset = function(o, x, y) D[o].shadowAt = { x, y } end,
    GetShadowOffset = function(o) return unpack(D[o].shadowAt or { 0, 0 }) end,
    SetJustifyH = function(o, h)
      if not known({ "LEFT", "CENTER", "RIGHT" }, h) then error("SetJustifyH: " .. tostring(h), 2) end
      D[o].justifyH = h
    end,
    GetJustifyH = function(o) return D[o].justifyH or "CENTER" end,
    SetJustifyV = function(o, v)
      if not known({ "TOP", "MIDDLE", "BOTTOM" }, v) then error("SetJustifyV: " .. tostring(v), 2) end
      D[o].justifyV = v
    end,
    GetJustifyV = function(o) return D[o].justifyV or "MIDDLE" end,
    SetSpacing = function(o, n)
      D[o].spacing = n
      moved()
    end,
    GetSpacing = function(o) return D[o].spacing or 0 end,
    SetIndentedWordWrap = function() end,
    GetIndentedWordWrap = function() return false end,
  }
  impl.Font = {
    CopyFontObject = function(o, from)
      if type(from) == "string" then from = _G[from] end
      copyFont(D[o], D[from])
    end,
    GetAlpha = function(o) return D[o].alpha end,
    SetAlpha = function(o, a) D[o].alpha = a end,
  }

  local function roomOf(o)
    local d = D[o]
    if d.w then return d.w end
    if (d.points.TOPLEFT or d.points.LEFT or d.points.BOTTOMLEFT) and (d.points.TOPRIGHT or d.points.RIGHT or d.points.BOTTOMRIGHT) then
      local l, _, r = rect(o)
      return l and (r - l) / scaleOf(o)
    end
  end
  local function laid(o) return lay(o, roomOf(o), D[o].h) end
  M.Laid = laid
  local function say(o, s)
    if not D[o].font then error(M.Name(o) .. ": Font not set", 3) end
    if type(s) == "table" or type(s) == "boolean" or type(s) == "function" then error("SetText: not a text: " .. tostring(s), 3) end
    D[o].text = s ~= nil and tostring(s) or ""
    moved()
  end
  impl.FontString = {
    SetText = function(o, s) say(o, s) end,
    SetTextToFit = function(o, s) say(o, s) end,
    SetFormattedText = function(o, ...) say(o, string.format(...)) end,
    ClearText = function(o) say(o, "") end,
    GetText = function(o) return D[o].text ~= "" and D[o].text or nil end,
    GetStringWidth = function(o) return laid(o).w end,
    GetWrappedWidth = function(o) return laid(o).w end,
    GetUnboundedStringWidth = function(o) return lay(o).w end,
    GetStringHeight = function(o) return laid(o).h end,
    GetNumLines = function(o) return #laid(o).lines end,
    GetLineHeight = function(o) return D[o].font.size end,
    GetFontHeight = function(o) return D[o].font.size end,
    SetFontHeight = function(o, h) D[o].font = { file = D[o].font.file, size = h, flags = D[o].font.flags } end,
    SetTextHeight = function(o, h) D[o].font = { file = D[o].font.file, size = h, flags = D[o].font.flags } end,
    GetFieldSize = function() return 0 end,
    IsTruncated = function(o) return laid(o).cut or false end,
    SetWordWrap = function(o, on)
      D[o].wrap = on
      moved()
    end,
    CanWordWrap = function(o) return D[o].wrap ~= false end,
    SetNonSpaceWrap = function() end,
    CanNonSpaceWrap = function() return false end,
    SetMaxLines = function(o, n)
      D[o].most = n
      moved()
    end,
    GetMaxLines = function(o) return D[o].most or 0 end,
    SetTextScale = function() end,
    GetTextScale = function() return 1 end,
    SetFixedColor = function() end,
    SetAlphaGradient = function() end,
  }

  -- ---------------------------------------------------------------- pictures

  local WRAP = { CLAMP = true, REPEAT = true, MIRROR = true, CLAMPTOBLACK = true, CLAMPTOBLACKADDITIVE = true, CLAMPTOWHITE = true }
  local FILTER = { LINEAR = true, BILINEAR = true, TRILINEAR = true, NEAREST = true }
  M.files = {} -- every file and atlas that was used
  impl.TextureBase = {
    SetTexture = function(o, file, wrapH, wrapV, filter)
      if file ~= nil and type(file) ~= "string" and type(file) ~= "number" then error("SetTexture: " .. tostring(file), 2) end
      if type(wrapH) == "string" and not WRAP[wrapH] or type(wrapV) == "string" and not WRAP[wrapV] then error("SetTexture: wrap mode", 2) end
      if filter and not FILTER[filter] then error("SetTexture: filter mode " .. tostring(filter), 2) end
      local d = D[o]
      d.file, d.atlas, d.fill = file, nil, nil
      if file then M.files[file] = true end
      return true
    end,
    GetTexture = function(o) return D[o].file end,
    GetTextureFilePath = function(o) return D[o].file end,
    SetColorTexture = function(o, r, g, b, a)
      D[o].fill, D[o].file, D[o].atlas = { number(r, "SetColorTexture"), number(g, "SetColorTexture"), number(b, "SetColorTexture"), a or 1 }, nil, nil
    end,
    SetAtlas = function(o, name, useSize, filter, reset)
      local info = name and M.Atlas(name)
      if name and not info then error("there is no atlas " .. tostring(name), 2) end
      local d = D[o]
      d.atlas, d.file, d.fill = name, nil, nil
      if name then
        M.files[name] = true
        d.coords = nil
        -- The game stretches some art by rules of its own. The lists don't say which: this was seen in the game.
        d.slice = name:find("^common%-button%-list%-") and "atlas" or nil
        if useSize then d.w, d.h = info.width, info.height end
        if info.tilesHorizontally then d.tileH = true end
        if info.tilesVertically then d.tileV = true end
      end
      moved()
      return true
    end,
    GetAtlas = function(o) return D[o].atlas end,
    SetTexCoord = function(o, ...)
      local n = select("#", ...)
      if n ~= 4 and n ~= 8 then error("SetTexCoord takes 4 or 8 numbers", 2) end
      for i = 1, n do number((select(i, ...)), "SetTexCoord") end
      if D[o].slice == "atlas" then error("SetTexCoord: the game stretches this atlas by its own rules, a part of it comes out wrong", 2) end
      D[o].coords = { ... }
    end,
    GetTexCoord = function(o)
      local c = D[o].coords
      if c and #c == 8 then return unpack(c) end
      local l, r, t, b = unpack(c or { 0, 1, 0, 1 })
      return l, t, l, b, r, t, r, b
    end,
    ResetTexCoord = function(o) D[o].coords = nil end,
    SetBlendMode = function(o, mode)
      if not known({ "DISABLE", "BLEND", "ALPHAKEY", "ADD", "MOD" }, mode) then error("SetBlendMode: " .. tostring(mode), 2) end
      D[o].blend = mode
    end,
    GetBlendMode = function(o) return D[o].blend or "BLEND" end,
    SetDesaturated = function(o, on) D[o].grey = on and 1 or 0 end,
    IsDesaturated = function(o) return (D[o].grey or 0) > 0 end,
    SetDesaturation = function(o, x) D[o].grey = x end,
    GetDesaturation = function(o) return D[o].grey or 0 end,
    SetHorizTile = function(o, on) D[o].tileH = on end,
    SetVertTile = function(o, on) D[o].tileV = on end,
    GetHorizTile = function(o) return D[o].tileH or false end,
    GetVertTile = function(o) return D[o].tileV or false end,
    SetGradient = function(o, dir, from, to) D[o].gradient = { dir, from, to } end,
    SetTextureSliceMargins = function(o, l, t, r, b) D[o].slice = { l, t, r, b } end,
    SetTextureSliceMode = function(o, mode) D[o].sliceMode = mode end,
    ClearTextureSlice = function(o) D[o].slice = nil end,
    SetSnapToPixelGrid = function() end,
    SetTexelSnappingBias = function() end,
    GetTextureFileID = function() return 0 end,
  }
  impl.Texture = {
    AddMaskTexture = function(o, mask)
      D[o].masks = D[o].masks or {}
      table.insert(D[o].masks, mask)
    end,
    RemoveMaskTexture = function(o, mask)
      for i, m in ipairs(D[o].masks or {}) do
        if m == mask then table.remove(D[o].masks, i) end
      end
    end,
    GetNumMaskTextures = function(o) return #(D[o].masks or {}) end,
    GetMaskTexture = function(o, i) return (D[o].masks or {})[i] end,
  }
  local function endOf(key)
    return function(o, at, to, x, y)
      if not XPOS[at] then error("a line ends at a point such as CENTER, not " .. tostring(at), 2) end
      D[o][key] = { at = at, to = to or D[o].parent, x = number(x or 0, "line"), y = number(y or 0, "line") }
    end
  end
  impl.Line = {
    SetStartPoint = endOf("from"),
    SetEndPoint = endOf("till"),
    SetThickness = function(o, n) D[o].thick = number(n, "SetThickness") end,
    GetThickness = function(o) return D[o].thick or 0 end,
  }

  -- ---------------------------------------------------------------- frames

  local STRATA = { WORLD = 0, BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
  M.strata, M.layers = STRATA, LAYER
  local function strata(o)
    while o do
      if D[o].strata then return D[o].strata end
      o = D[o].parent
    end
    return "MEDIUM"
  end
  M.Strata = strata
  local function shift(o, by)
    for _, c in ipairs(D[o].children) do
      if not D[c].fixedLevel then
        D[c].level = math.max(0, D[c].level + by)
        shift(c, by)
      end
    end
  end
  local function region(kind)
    return function(o, name, layer, template, sub)
      if template ~= nil and type(template) ~= "string" then error("a template is a name", 2) end
      local r = M.New(kind, o, name and M.Names(name, o))
      local d = D[r]
      if layer and not LAYER[layer] then error("no draw layer " .. tostring(layer), 2) end
      d.layer, d.sub = layer or "ARTWORK", sub or 0
      table.insert(D[o].regions, r)
      if template then M.Apply(r, template) end
      return r
    end
  end
  impl.Frame = {
    CreateTexture = region("Texture"),
    CreateFontString = region("FontString"),
    CreateMaskTexture = region("MaskTexture"),
    CreateLine = region("Line"),
    GetChildren = function(o) return unpack(D[o].children) end,
    GetNumChildren = function(o) return #D[o].children end,
    GetRegions = function(o) return unpack(D[o].regions) end,
    GetNumRegions = function(o) return #D[o].regions end,
    SetFrameLevel = function(o, n)
      number(n, "SetFrameLevel")
      if n < 0 or n > 10000 then error("SetFrameLevel: from 0 to 10000", 2) end
      local by = n - D[o].level
      D[o].level = n
      shift(o, by)
    end,
    GetFrameLevel = function(o) return D[o].level end,
    GetRaisedFrameLevel = function(o) return D[o].level end,
    SetFixedFrameLevel = function(o, on) D[o].fixedLevel = on end,
    HasFixedFrameLevel = function(o) return D[o].fixedLevel or false end,
    SetFrameStrata = function(o, s)
      if not STRATA[s] then error("no strata " .. tostring(s), 2) end
      D[o].strata = s
    end,
    GetFrameStrata = strata,
    SetFixedFrameStrata = function() end,
    SetToplevel = function(o, on) D[o].toplevel = on end,
    IsToplevel = function(o) return D[o].toplevel or false end,
    Raise = function(o)
      local top = 0
      for _, f in ipairs(M.frames) do
        if f ~= o and D[f].parent == D[o].parent and strata(f) == strata(o) then top = math.max(top, D[f].level) end
      end
      if top >= D[o].level then impl.Frame.SetFrameLevel(o, top + 1) end
    end,
    Lower = function() end,
    SetUsingParentLevel = function(o, on)
      D[o].sameLevel = on
      if on and D[o].parent then impl.Frame.SetFrameLevel(o, D[D[o].parent].level) end
    end,
    IsUsingParentLevel = function(o) return D[o].sameLevel or false end,
    SetID = function(o, id) D[o].id = id end,
    GetID = function(o) return D[o].id or 0 end,
    SetClipsChildren = function(o, on) D[o].clips = on end,
    DoesClipChildren = function(o) return D[o].clips or false end,
    SetHitRectInsets = function(o, l, r, t, b) D[o].hit = { number(l, "SetHitRectInsets"), number(r, "SetHitRectInsets"), number(t, "SetHitRectInsets"), number(b, "SetHitRectInsets") } end,
    GetHitRectInsets = function(o) return unpack(D[o].hit or { 0, 0, 0, 0 }) end,
    GetEffectiveAlpha = function(o)
      local a = 1
      while o do
        a = a * D[o].alpha
        if D[o].noParentAlpha then break end
        o = D[o].parent
      end
      return a
    end,
    RegisterEvent = function(o, event)
      if not api.events[event] then error("unknown event " .. tostring(event), 2) end
      D[o].events[event] = true
      return true
    end,
    RegisterUnitEvent = function(o, event)
      if not api.events[event] then error("unknown event " .. tostring(event), 2) end
      D[o].events[event] = true
      return true
    end,
    UnregisterEvent = function(o, event) D[o].events[event] = nil end,
    UnregisterAllEvents = function(o) D[o].events = {} end,
    IsEventRegistered = function(o, event) return D[o].events[event] or false end,
    SetAttribute = function(o, k, v)
      D[o].attr[k] = v
      if D[o].class.handlers.OnAttributeChanged then call(o, "OnAttributeChanged", k, v) end
    end,
    SetAttributeNoHandler = function(o, k, v) D[o].attr[k] = v end,
    GetAttribute = function(o, k) return D[o].attr[k] end,
    ClearAttribute = function(o, k) D[o].attr[k] = nil end,
    ClearAttributes = function(o) D[o].attr = {} end,
    SetMovable = function(o, on) D[o].movable = on end,
    IsMovable = function(o) return D[o].movable or false end,
    SetResizable = function(o, on) D[o].resizable = on end,
    IsResizable = function(o) return D[o].resizable or false end,
    SetClampedToScreen = function(o, on) D[o].clamped = on end,
    IsClampedToScreen = function(o) return D[o].clamped or false end,
    SetUserPlaced = function(o, on) D[o].userPlaced = on end,
    IsUserPlaced = function(o) return D[o].userPlaced or false end,
    SetDontSavePosition = function() end,
    StartMoving = function(o)
      if not D[o].movable then error("StartMoving: the frame is not movable", 2) end
      M.moving = o
    end,
    StopMovingOrSizing = function(o)
      if M.moving ~= o then return end
      M.moving = nil
      local l, _, _, t = rect(o)
      local s = scaleOf(o)
      D[o].points = { TOPLEFT = { point = "TOPLEFT", at = "TOPLEFT", x = l / s, y = (t - M.height) / s } }
      D[o].order = { "TOPLEFT" }
      moved()
    end,
    RegisterForDrag = function(o, ...) D[o].drag = { ... } end,
    EnableKeyboard = function(o, on) D[o].keys = on end,
    IsKeyboardEnabled = function(o) return D[o].keys or false end,
    SetPropagateKeyboardInput = function() end,
    LockHighlight = function(o) D[o].lit = true end,
    UnlockHighlight = function(o) D[o].lit = false end,
    SetHighlightLocked = function(o, on) D[o].lit = on end,
    IsHighlightLocked = function(o) return D[o].lit or false end,
    SetDrawLayerEnabled = function() end,
    EnableDrawLayer = function() end,
    DisableDrawLayer = function() end,
    SetFlattensRenderLayers = function() end,
    GetBoundsRect = function(o)
      local l, b, r, t = rect(o)
      if l then return l, b, r - l, t - b end
    end,
    DesaturateHierarchy = function() end,
    SetHyperlinksEnabled = function() end,
    GetWindow = function() end,
    SetWindow = function() end,
    GetResizeBounds = function() return 0, 0, 0, 0 end,
    SetResizeBounds = function() end,
    GetClampRectInsets = function() return 0, 0, 0, 0 end,
    SetClampRectInsets = function() end,
  }

  -- ---------------------------------------------------------------- buttons

  local function art(key, layer)
    return function(o, x)
      if x == nil then
        if o[key] and D[o[key]] then impl.TextureBase.SetTexture(o[key], nil) end
        return
      end
      if D[x] then
        D[o][key] = x
        D[x].layer = layer
        return
      end
      local t = D[o][key]
      if not t then
        t = o:CreateTexture(nil, layer)
        t:SetAllPoints()
        D[o][key] = t
      end
      if M.Atlas(x) then t:SetAtlas(x) else t:SetTexture(x) end
    end
  end
  local function atlasArt(key, layer)
    return function(o, x, blend)
      if not M.Atlas(x) then error("there is no atlas " .. tostring(x), 2) end
      art(key, layer)(o, x)
      if blend then D[o][key]:SetBlendMode(blend) end
    end
  end
  local function font(key)
    return function(o, f)
      if type(f) == "string" then f = _G[f] or error("no font " .. f, 2) end
      D[o][key] = f
      M.Dress(o)
    end
  end
  --- The text of a button has the font of its state.
  function M.Dress(o)
    local d = D[o]
    if not d.label then return end
    local f = d.disabled and d.fontDisabled or (d.lit or M.over == o) and not d.disabled and d.fontHighlight or d.fontNormal
    if f then impl.FontInstance.SetFontObject(d.label, f) end
  end
  local function label(o)
    local d = D[o]
    if not d.label then
      d.label = o:CreateFontString(nil, "ARTWORK")
      d.label:SetPoint("CENTER")
      if d.fontNormal then M.Dress(o) end
    end
    return d.label
  end
  local function enable(o, on)
    if (D[o].disabled or false) == not on then return end
    D[o].disabled = not on
    M.Dress(o)
    call(o, on and "OnEnable" or "OnDisable")
  end
  impl.Button = {
    SetNormalTexture = art("normal", "ARTWORK"), SetPushedTexture = art("pushed", "ARTWORK"),
    SetDisabledTexture = art("dimmed", "ARTWORK"), SetHighlightTexture = function(o, x, blend)
      art("shine", "HIGHLIGHT")(o, x)
      if D[o].shine then D[o].shine:SetBlendMode(blend or D[D[o].shine].blend or "ADD") end
    end,
    SetNormalAtlas = atlasArt("normal", "ARTWORK"), SetPushedAtlas = atlasArt("pushed", "ARTWORK"),
    SetDisabledAtlas = atlasArt("dimmed", "ARTWORK"), SetHighlightAtlas = atlasArt("shine", "HIGHLIGHT"),
    GetNormalTexture = function(o) return D[o].normal end, GetPushedTexture = function(o) return D[o].pushed end,
    GetDisabledTexture = function(o) return D[o].dimmed end, GetHighlightTexture = function(o) return D[o].shine end,
    ClearNormalTexture = function(o) D[o].normal = nil end, ClearPushedTexture = function(o) D[o].pushed = nil end,
    ClearDisabledTexture = function(o) D[o].dimmed = nil end, ClearHighlightTexture = function(o) D[o].shine = nil end,
    SetNormalFontObject = font("fontNormal"), SetHighlightFontObject = font("fontHighlight"), SetDisabledFontObject = font("fontDisabled"),
    GetNormalFontObject = function(o) return D[o].fontNormal end, GetHighlightFontObject = function(o) return D[o].fontHighlight end,
    GetDisabledFontObject = function(o) return D[o].fontDisabled end,
    SetFontString = function(o, t) D[o].label = t end,
    GetFontString = function(o) return D[o].label end,
    SetText = function(o, s) label(o):SetText(s) end,
    SetFormattedText = function(o, ...) label(o):SetText(string.format(...)) end,
    GetText = function(o) return D[o].label and D[o].label:GetText() end,
    GetTextWidth = function(o) return D[o].label and D[o].label:GetStringWidth() or 0 end,
    GetTextHeight = function(o) return D[o].label and D[o].label:GetStringHeight() or 0 end,
    SetPushedTextOffset = function() end,
    GetPushedTextOffset = function() return 1, -1 end,
    Enable = function(o) enable(o, true) end,
    Disable = function(o) enable(o, false) end,
    SetEnabled = function(o, on) enable(o, on and true or false) end,
    IsEnabled = function(o) return not D[o].disabled end,
    RegisterForClicks = function(o, ...)
      for _, c in ipairs({ ... }) do
        if not c:match("^%a+Up$") and not c:match("^%a+Down$") then error("RegisterForClicks: " .. c, 2) end
      end
      D[o].clicks = { ... }
    end,
    RegisterForMouse = function() end,
    SetButtonState = function(o, state) D[o].state = state end,
    GetButtonState = function(o) return D[o].disabled and "DISABLED" or D[o].state or "NORMAL" end,
    SetMotionScriptsWhileDisabled = function(o, on) D[o].motionOff = on end,
    GetMotionScriptsWhileDisabled = function(o) return D[o].motionOff or false end,
    Click = function(o, button) M.Press(o, button or "LeftButton") end,
  }
  impl.CheckButton = {
    SetChecked = function(o, on) D[o].checked = on and true or false end,
    GetChecked = function(o) return D[o].checked or false end,
    SetCheckedTexture = art("check", "OVERLAY"), GetCheckedTexture = function(o) return D[o].check end,
    SetDisabledCheckedTexture = art("checkDimmed", "OVERLAY"), GetDisabledCheckedTexture = function(o) return D[o].checkDimmed end,
  }

  -- ---------------------------------------------------------------- scrolling, sliders, bars

  local function range(o)
    local child = D[o].child
    if not child then return 0, 0 end
    local s = D[child].scale
    return math.max(0, width(child) * s - width(o)), math.max(0, height(child) * s - height(o))
  end
  impl.ScrollFrame = {
    SetScrollChild = function(o, child)
      if type(child) == "string" then child = _G[child] end
      if D[child].parent ~= o then child:SetParent(o) end
      D[o].child, D[child].scroller = child, o
      moved()
    end,
    GetScrollChild = function(o) return D[o].child end,
    SetVerticalScroll = function(o, y)
      number(y, "SetVerticalScroll")
      if (D[o].scrollY or 0) == y then return end
      D[o].scrollY = y
      moved()
      call(o, "OnVerticalScroll", y)
    end,
    GetVerticalScroll = function(o) return D[o].scrollY or 0 end,
    SetHorizontalScroll = function(o, x)
      if (D[o].scrollX or 0) == x then return end
      D[o].scrollX = x
      moved()
      call(o, "OnHorizontalScroll", x)
    end,
    GetHorizontalScroll = function(o) return D[o].scrollX or 0 end,
    GetVerticalScrollRange = function(o) return (select(2, range(o))) end,
    GetHorizontalScrollRange = function(o) return (range(o)) end,
    UpdateScrollChildRect = function() moved() end,
  }

  local function setValue(o, v, user)
    local d = D[o]
    number(v, "SetValue")
    v = math.min(d.high or 0, math.max(d.low or 0, v))
    if d.class.name == "Slider" and user and d.step and d.step > 0 then v = d.low + math.floor((v - d.low) / d.step + 0.5) * d.step end
    if d.value == v then return end
    d.value = v
    moved()
    call(o, "OnValueChanged", v, user or false)
  end
  M.SetValue = setValue
  local function minmax(o, low, high)
    number(low, "SetMinMaxValues")
    number(high, "SetMinMaxValues")
    D[o].low, D[o].high = low, high
    if D[o].value then setValue(o, D[o].value) end
    if D[o].class.handlers.OnMinMaxChanged then call(o, "OnMinMaxChanged", low, high) end
  end
  impl.Slider = {
    SetMinMaxValues = minmax, GetMinMaxValues = function(o) return D[o].low or 0, D[o].high or 0 end,
    SetValue = function(o, v) setValue(o, v) end, GetValue = function(o) return D[o].value or 0 end,
    SetValueStep = function(o, s) D[o].step = s end, GetValueStep = function(o) return D[o].step or 0 end,
    SetObeyStepOnDrag = function(o, on) D[o].obey = on end, GetObeyStepOnDrag = function(o) return D[o].obey or false end,
    SetThumbTexture = art("thumb", "ARTWORK"), GetThumbTexture = function(o) return D[o].thumb end,
    SetOrientation = function(o, v) D[o].orientation = v end, GetOrientation = function(o) return D[o].orientation or "VERTICAL" end,
    SetStepsPerPage = function() end, IsDraggingThumb = function() return false end,
    Enable = function(o) enable(o, true) end, Disable = function(o) enable(o, false) end,
    SetEnabled = function(o, on) enable(o, on) end, IsEnabled = function(o) return not D[o].disabled end,
  }
  impl.StatusBar = {
    SetMinMaxValues = minmax, GetMinMaxValues = impl.Slider.GetMinMaxValues,
    SetValue = function(o, v) setValue(o, v) end, GetValue = impl.Slider.GetValue,
    SetStatusBarTexture = art("bar", "ARTWORK"), GetStatusBarTexture = function(o) return D[o].bar end,
    SetStatusBarColor = function(o, r, g, b, a)
      if not D[o].bar then error("SetStatusBarColor: no texture yet", 2) end
      D[o].bar:SetVertexColor(r, g, b, a)
    end,
    GetStatusBarColor = function(o) return D[o].bar:GetVertexColor() end,
    SetOrientation = impl.Slider.SetOrientation, GetOrientation = function(o) return D[o].orientation or "HORIZONTAL" end,
    SetReverseFill = function(o, on) D[o].reverse = on end,
  }

  -- ---------------------------------------------------------------- typing

  local function edit(o, s, user)
    s = tostring(s or "")
    local most = D[o].letters or 0
    if most > 0 then s = s:sub(1, most) end
    if D[o].text == s then return end
    D[o].text = s
    call(o, "OnTextChanged", user or false)
  end
  M.Edit = edit
  local function blur(o)
    if M.focus ~= o then return end
    M.focus = nil
    call(o, "OnEditFocusLost")
  end
  impl.EditBox = {
    SetText = function(o, s)
      if not D[o].font then error(M.Name(o) .. ": Font not set", 2) end
      if s == nil then error("SetText needs a text", 2) end
      edit(o, s)
    end,
    GetText = function(o) return D[o].text or "" end,
    HasText = function(o) return (D[o].text or "") ~= "" end,
    GetNumLetters = function(o) return #(D[o].text or "") end,
    SetNumber = function(o, n) edit(o, n) end, GetNumber = function(o) return tonumber(D[o].text) or 0 end,
    Insert = function(o, s) edit(o, (D[o].text or "") .. s, true) end,
    SetFocus = function(o)
      if M.focus == o then return end
      if M.focus then blur(M.focus) end
      M.focus = o
      call(o, "OnEditFocusGained")
    end,
    ClearFocus = blur,
    HasFocus = function(o) return M.focus == o end,
    SetAutoFocus = function(o, on) D[o].auto = on end, IsAutoFocus = function(o) return D[o].auto ~= false end,
    SetMaxLetters = function(o, n) D[o].letters = n end, GetMaxLetters = function(o) return D[o].letters or 0 end,
    SetNumeric = function(o, on) D[o].numeric = on end, IsNumeric = function(o) return D[o].numeric or false end,
    SetMultiLine = function(o, on) D[o].multi = on end, IsMultiLine = function(o) return D[o].multi or false end,
    SetCursorPosition = function(o, n) D[o].cursor = n end, GetCursorPosition = function(o) return D[o].cursor or 0 end,
    HighlightText = function(o, a, b)
      if D[o].text then D[o].marked = not (a == 0 and b == 0) end
    end,
    ClearHighlightText = function(o) D[o].marked = false end,
    SetTextInsets = function(o, ...) D[o].insets = { ... } end, GetTextInsets = function(o) return unpack(D[o].insets or { 0, 0, 0, 0 }) end,
    Enable = function(o) enable(o, true) end, Disable = function(o) enable(o, false) end,
    SetEnabled = function(o, on) enable(o, on) end, IsEnabled = function(o) return not D[o].disabled end,
    SetHistoryLines = function() end, SetAltArrowKeyMode = function() end, SetSecurityDisablePaste = function() end,
    SetCountInvisibleLetters = function() end, SetMaxBytes = function() end, SetBlinkSpeed = function() end,
  }

  -- ---------------------------------------------------------------- the tooltip

  local function tip(o) return D[o] end
  impl.GameTooltip = {
    SetOwner = function(o, owner, at)
      if not D[owner] then error("SetOwner needs a frame", 2) end
      D[o].owner, D[o].anchorType, D[o].tip = owner, at or "ANCHOR_LEFT", {}
      setShown(o, false)
    end,
    GetOwner = function(o) return D[o].owner end,
    IsOwned = function(o, owner) return D[o].owner == owner end,
    GetAnchorType = function(o) return D[o].anchorType end,
    SetAnchorType = function(o, at) D[o].anchorType = at end,
    ClearLines = function(o) D[o].tip = {} end,
    AddLine = function(o, s, r, g, b, wrap)
      if s == nil then error("AddLine needs a text", 2) end
      D[o].tip = D[o].tip or {}
      table.insert(D[o].tip, { left = tostring(s), lc = { r or 1, g or 0.82, b or 0 }, wrap = wrap })
    end,
    AddDoubleLine = function(o, s, q, r, g, b, r2, g2, b2)
      if s == nil or q == nil then error("AddDoubleLine needs two texts", 2) end
      D[o].tip = D[o].tip or {}
      table.insert(D[o].tip, { left = tostring(s), right = tostring(q), lc = { r or 1, g or 0.82, b or 0 }, rc = { r2 or 1, g2 or 0.82, b2 or 0 } })
    end,
    SetText = function(o, s, r, g, b, _, wrap)
      if s == nil then error("SetText needs a text", 2) end
      D[o].tip = { { left = tostring(s), lc = { r or 1, g or 0.82, b or 0 }, wrap = wrap } }
      setShown(o, true)
    end,
    AppendText = function(o, s) D[o].tip[1].left = D[o].tip[1].left .. s end,
    NumLines = function(o) return #(tip(o).tip or {}) end,
    SetMinimumWidth = function(o, w) D[o].minimum = w end, GetMinimumWidth = function(o) return D[o].minimum or 0 end,
    SetPadding = function() end, GetPadding = function() return 0, 0, 0, 0 end, ClearPadding = function() end,
    FadeOut = function(o) setShown(o, false) end,
    SetCustomLineSpacing = function() end, GetCustomLineSpacing = function() return 0 end,
    SetAllowShowWithNoLines = function() end, SetCustomWordWrapMinWidth = function() end, SetShrinkToFitWrapped = function() end,
    Show = function(o)
      local list = D[o].tip or {}
      if #list == 0 then return end
      -- As wide as the longest line that doesn't wrap.
      local w, h = D[o].minimum or 0, 0
      for i, q in ipairs(list) do
        q.font = D[i == 1 and GameTooltipHeaderText or GameTooltipText].font
        local _, a = text.Lines(q.left, q.font)
        local _, b = text.Lines(q.right or "", q.font)
        if not q.wrap or a < 220 then w = math.max(w, a + (q.right and b + 24 or 0)) elseif w < 220 then w = 220 end
      end
      for _, q in ipairs(list) do
        q.lines = text.Lines(q.left, q.font, q.wrap and w or nil, q.wrap)
        q.y = h
        h = h + #q.lines * q.font.size + 2
      end
      D[o].w, D[o].h = w + 20, h + 18
      local owner, at = D[o].owner, D[o].anchorType
      D[o].points = {}
      if owner and at ~= "ANCHOR_NONE" then
        local left = at == "ANCHOR_LEFT" or at == "ANCHOR_BOTTOMLEFT"
        o:SetPoint(left and "BOTTOMRIGHT" or "BOTTOMLEFT", owner, left and "TOPLEFT" or "TOPRIGHT")
        -- It never leaves the screen.
        moved()
        local l, _, r, t = rect(o)
        if l then
          local p = select(2, next(D[o].points))
          p.x, p.y = p.x - math.max(0, r - M.width) + math.max(0, -l), p.y - math.max(0, t - M.height)
        end
      end
      moved()
      setShown(o, true)
    end,
  }

  -- ---------------------------------------------------------------- animations

  local function play(o)
    local g, long, by = D[o], 0, {}
    for _, a in ipairs(g.list) do
      local d = D[a]
      by[d.order or 1] = math.max(by[d.order or 1] or 0, (d.delay or 0) + (d.duration or 0) + (d.endDelay or 0))
    end
    for _, x in pairs(by) do long = long + x end
    g.playing, g.ends = true, M.time + long
    call(o, "OnPlay")
  end
  impl.AnimationGroup = {
    CreateAnimation = function(o, kind, name, template)
      local a = M.New(kind or "Animation", o, name)
      table.insert(D[o].list, a)
      if template then M.Apply(a, template) end
      return a
    end,
    GetAnimations = function(o) return unpack(D[o].list) end,
    Play = play, Restart = play,
    SetPlaying = function(o, on)
      if on then play(o) else D[o].playing = false end
    end,
    Stop = function(o)
      if D[o].playing then
        D[o].playing = false
        call(o, "OnStop", true)
      end
    end,
    Finish = function(o) D[o].ends = M.time end,
    Pause = function(o) D[o].playing = false end,
    IsPlaying = function(o) return D[o].playing or false end,
    IsDone = function(o) return not D[o].playing end,
    IsPaused = function() return false end, IsPendingFinish = function() return false end, IsReverse = function() return false end,
    SetLooping = function(o, how) D[o].looping = how end, GetLooping = function(o) return D[o].looping or "NONE" end,
    SetToFinalAlpha = function() end, IsSetToFinalAlpha = function() return false end,
    GetDuration = function() return 0 end, GetProgress = function() return 0 end, GetElapsed = function() return 0 end,
    SetAnimationSpeedMultiplier = function() end, GetAnimationSpeedMultiplier = function() return 1 end,
  }
  impl.Animation = {
    SetDuration = function(o, s) D[o].duration = s end, GetDuration = function(o) return D[o].duration or 0 end,
    SetOrder = function(o, n) D[o].order = n end, GetOrder = function(o) return D[o].order or 1 end,
    SetStartDelay = function(o, s) D[o].delay = s end, GetStartDelay = function(o) return D[o].delay or 0 end,
    SetEndDelay = function(o, s) D[o].endDelay = s end,
    SetChildKey = function(o, key) D[o].childKey = key return true end,
    SetTarget = function(o, t) D[o].target = t return true end,
    GetTarget = function(o) return D[o].target end,
    GetRegionParent = function(o) return D[D[o].parent].parent end,
    IsPlaying = function(o) return D[D[o].parent].playing or false end,
    SetSmoothing = function() end,
  }

  -- ---------------------------------------------------------------- the mouse

  --- What is under a point of the screen: the highest frame that takes the mouse there.
  local function clipped(o, x, y)
    local at = o
    while at do
      local d = D[at]
      local up = d.parent
      local by = d.scroller or up and D[up].clips and up
      if by then
        local l, b, r, t = rect(by)
        if not l or x < l or x > r or y < b or y > t then return true end
      end
      at = up
    end
    return false
  end
  function M.At(x, y, need)
    local best, high
    for _, f in ipairs(M.frames) do
      local d = D[f]
      if (d[need or "motion"] or d.mouse) and visible(f) then
        local l, b, r, t = rect(f)
        if l then
          local s, h = scaleOf(f), d.hit or { 0, 0, 0, 0 }
          if x >= l + h[1] * s and x <= r - h[2] * s and y >= b + h[4] * s and y <= t - h[3] * s and not clipped(f, x, y) then
            local key = STRATA[strata(f)] * 1e9 + d.level * 1e5 + d.serial / 1e3
            if not high or key > high then best, high = f, key end
          end
        end
      end
    end
    return best
  end
  function M.Middle(o)
    local l, b, r, t = rect(o)
    if not l then return end
    return (l + r) / 2, (b + t) / 2
  end
  --- Move the mouse onto a widget, or away with nil.
  function M.Hover(o)
    if M.over == o then return end
    local old = M.over
    M.over = o
    if old then
      M.Dress(old)
      call(old, "OnLeave", true)
    end
    if o then
      local x, y = M.Middle(o)
      M.mouse = { x, y }
      M.Dress(o)
      if not D[o].disabled or D[o].motionOff then call(o, "OnEnter", true) end
    end
  end
  --- What a click does: the scripts of a button in the order of the game.
  function M.Press(o, button)
    local d = D[o]
    button = button or "LeftButton"
    if d.disabled then return false end
    call(o, "OnMouseDown", button)
    call(o, "OnMouseUp", button, true)
    if d.class.is.Button then
      local ok = button == "LeftButton" and not d.clicks
      for _, c in ipairs(d.clicks or {}) do ok = ok or c == "AnyUp" or c == button .. "Up" or c == "AnyDown" or c == button .. "Down" end
      if not ok then return false end
      if d.class.is.CheckButton then d.checked = not d.checked end
      call(o, "PreClick", button, false)
      call(o, "OnClick", button, false)
      call(o, "PostClick", button, false)
    elseif d.class.is.EditBox then
      o:SetFocus()
    end
    return true
  end

  -- ---------------------------------------------------------------- time

  M.timers = {}
  --- Sizes and scroll ranges that changed since the last picture.
  local function settle()
    for _ = 1, 6 do
      local again = false
      for i = 1, #M.frames do
        local f = M.frames[i]
        local d = D[f]
        if d.scripts.OnSizeChanged or d.hooks.OnSizeChanged then
          local l, b, r, t = rect(f)
          if l then
            local w, h = (r - l) / scaleOf(f), (t - b) / scaleOf(f)
            if math.abs((d.sawW or -1) - w) > 0.01 or math.abs((d.sawH or -1) - h) > 0.01 then
              d.sawW, d.sawH, again = w, h, true
              call(f, "OnSizeChanged", w, h)
            end
          end
        end
        if d.child then
          local x, y = range(f)
          if x ~= d.sawX or y ~= d.sawY then
            d.sawX, d.sawY, again = x, y, true
            call(f, "OnScrollRangeChanged", x, y)
          end
        end
      end
      if not again then return end
    end
    error("the layout never comes to rest")
  end
  M.Settle = settle

  --- One picture on the screen.
  function M.Tick(elapsed)
    M.time = M.time + elapsed
    local due = {}
    for i = #M.timers, 1, -1 do
      if M.timers[i].at <= M.time then table.insert(due, 1, table.remove(M.timers, i)) end
    end
    table.sort(due, function(a, b) return a.at < b.at end)
    for _, t in ipairs(due) do
      if not t.off then M.Run("timer", t.fn, t) end
      if t.every and not t.off and t.left ~= 1 then
        t.left, t.at = t.left and t.left - 1, t.at + t.every
        table.insert(M.timers, t)
      end
    end
    for i = 1, #M.frames do
      local f = M.frames[i]
      local d = D[f]
      if (d.scripts.OnUpdate or d.hooks.OnUpdate) and visible(f) then call(f, "OnUpdate", elapsed) end
    end
    for o, d in pairs(D) do
      if d.playing and d.looping ~= "REPEAT" and d.looping ~= "BOUNCE" and d.ends <= M.time then
        d.playing = false
        call(o, "OnFinished", false)
      end
    end
    settle()
  end
  --- Let some seconds pass.
  function M.Wait(seconds)
    local till = M.time + seconds
    repeat M.Tick(math.min(0.05, till - M.time + 0.001)) until M.time >= till
  end
  --- Something happens in the game.
  function M.Event(event, ...)
    assert(api.events[event], "unknown event " .. event)
    for i = 1, #M.frames do
      local f = M.frames[i]
      if D[f].events[event] then call(f, "OnEvent", event, ...) end
    end
  end
  return M
end
