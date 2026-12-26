-- Turns the XML of the game's interface into widgets: templates, mixins, keys, layers, scripts.
return function(M, api)
  local D = M.data
  local templates = {}
  M.templates = templates

  local REGION = { Texture = "Texture", FontString = "FontString", MaskTexture = "MaskTexture", Line = "Line" }
  local ARGS = {
    OnEvent = "event, ...", OnUpdate = "elapsed", OnClick = "button, down", PreClick = "button, down", PostClick = "button, down",
    OnMouseDown = "button", OnMouseUp = "button, upInside", OnMouseWheel = "delta", OnEnter = "motion", OnLeave = "motion",
    OnValueChanged = "value, userInput", OnSizeChanged = "width, height", OnTextChanged = "userInput", OnChar = "text",
    OnKeyDown = "key", OnKeyUp = "key", OnAttributeChanged = "name, value", OnVerticalScroll = "offset", OnHorizontalScroll = "offset",
    OnScrollRangeChanged = "xrange, yrange", OnDragStart = "button", OnMinMaxChanged = "min, max", OnFinished = "requested",
    OnHyperlinkClick = "link, text, button", OnHyperlinkEnter = "link, text", OnCursorChanged = "x, y, w, h",
  }
  local MOUSE = { OnEnter = true, OnLeave = true, OnMouseDown = true, OnMouseUp = true, OnClick = true, OnDragStart = true, OnReceiveDrag = true }

  local function yes(v) return v == "true" or v == "1" end
  local function split(s)
    local out = {}
    for x in (s or ""):gmatch("[^,%s]+") do out[#out + 1] = x end
    return out
  end
  local function child(node, tag)
    for _, c in ipairs(node) do
      if c.tag == tag then return c end
    end
  end
  local function size(node)
    local d = child(node, "AbsDimension")
    local a = d and d.attr or node.attr
    return tonumber(a.x) or 0, tonumber(a.y) or 0
  end
  local function color(node)
    local a = node.attr
    local c = (a.color or a.name) and _G[a.color or a.name]
    if c then return c.r, c.g, c.b, tonumber(a.a) or c.a or 1 end
    return tonumber(a.r) or 0, tonumber(a.g) or 0, tonumber(a.b) or 0, tonumber(a.a) or 1
  end

  --- "$parentTitle" in the name of a widget stands for the closest parent with a name.
  function M.Names(name, parent)
    if not name then return nil end
    return (name:gsub("$[pP]arent", function()
      local up = parent
      while up and not D[up].name do up = D[up].parent end
      return up and D[up].name or ""
    end))
  end
  local function key(parent, path)
    local at
    for part in path:gmatch("[^%.]+") do
      if part:lower() == "$parent" then at = at and D[at].parent or parent else at = at and at[part] end
      if not at then return nil end
    end
    return at
  end

  -- ---------------------------------------------------------------- pieces of a node

  local function anchors(o, node)
    local list = child(node, "Anchors")
    if not list then return false end
    for _, a in ipairs(list) do
      local at = a.attr
      local x, y = tonumber(at.x) or 0, tonumber(at.y) or 0
      local off = child(a, "Offset")
      if off then x, y = size(off) end
      local to = D[o].parent
      if at.relativeKey then
        to = key(D[o].parent, at.relativeKey)
        if not to then error(("%s: no %s to anchor to"):format(M.Name(o), at.relativeKey)) end
      elseif at.relativeTo then
        to = _G[M.Names(at.relativeTo, D[o].parent)]
        if not to then error(("%s: no %s to anchor to"):format(M.Name(o), at.relativeTo)) end
      end
      o:SetPoint(at.point, to, at.relativePoint or at.point, x, y)
    end
    return true
  end

  local function value(node)
    local a = node.attr
    local v, kind = a.value, a.type
    if kind == "number" then return tonumber(v) end
    if kind == "boolean" then return yes(v) end
    if kind == "global" then
      -- "ScrollControllerMixin.Directions.Increase"
      local at = _G
      for part in v:gmatch("[^.]+") do at = at and at[part] end
      return at
    end
    if kind == "nil" then return nil end
    return v
  end

  local function scripts(o, node)
    for _, s in ipairs(node) do
      local fn
      local a = s.attr
      if a.method then
        local name = a.method
        fn = function(self, ...)
          local m = self[name]
          if not m then error(("%s has no method %s"):format(M.Name(self), name)) end
          return m(self, ...)
        end
      elseif a["function"] and a["function"] ~= "" then
        local name = a["function"]
        fn = function(...) return (_G[name] or error("no function " .. name))(...) end
      elseif s.text then
        fn = assert(loadstring(("return function(self, %s) %s\nend"):format(ARGS[s.tag] or "...", s.text), "=" .. M.Name(o) .. ":" .. s.tag))()
      end
      if fn then
        local d = D[o]
        if not d.class.handlers[s.tag] then error(M.Name(o) .. " has no script " .. s.tag) end
        d.scripts[s.tag] = d.scripts[s.tag] or {}
        local list = d.scripts[s.tag]
        local slot = a.intrinsicOrder == "precall" and "pre" or a.intrinsicOrder == "postcall" and "post" or M.intrinsic and "pre" or "own"
        local old = list[slot]
        if old and a.inherit == "prepend" then
          local new = fn
          fn = function(...) new(...) old(...) end
        elseif old and a.inherit == "append" then
          local new = fn
          fn = function(...) old(...) new(...) end
        end
        list[slot] = fn
        if MOUSE[s.tag] and d.isFrame then
          d.motion = true
          if s.tag ~= "OnEnter" and s.tag ~= "OnLeave" then d.mouse = true end
        end
        if s.tag == "OnMouseWheel" then d.wheel = true end
      end
    end
  end

  local function setKey(o, a)
    local up = D[o].parent
    if a.parentKey and up then
      up[a.parentKey] = o
      D[o].key = a.parentKey
    end
    if a.parentArray and up then
      up[a.parentArray] = up[a.parentArray] or {}
      table.insert(up[a.parentArray], o)
    end
  end

  -- ---------------------------------------------------------------- fonts

  local function fontNode(o, node)
    local a = node.attr
    local d = D[o]
    for _, name in ipairs(split(a.inherits)) do o:CopyFontObject(assert(_G[name], "no font " .. name)) end
    local file, tall = a.font, tonumber(a.height)
    local h = child(node, "FontHeight")
    if h then
      local v = child(h, "AbsValue")
      tall = tonumber(v and v.attr.val or h.attr.val) or tall
    end
    if file or tall or a.outline then
      local old = d.font or {}
      o:SetFont(file or old.file or "", tall or old.size or 12, a.outline or old.flags or "")
    end
    if a.justifyH then d.justifyH = a.justifyH end
    if a.justifyV then d.justifyV = a.justifyV end
    if a.spacing then d.spacing = tonumber(a.spacing) end
    local c = child(node, "Color")
    if c then o:SetTextColor(color(c)) end
    local s = child(node, "Shadow")
    if s then
      local off, sc = child(s, "Offset"), child(s, "Color")
      if off then o:SetShadowOffset(size(off)) end
      if sc then o:SetShadowColor(color(sc)) end
    end
  end
  local function makeFont(node)
    local a = node.attr
    local o = _G[a.name] or M.New("Font", nil, a.name)
    if node.tag == "FontFamily" then
      for _, member in ipairs(node) do
        if member.attr.alphabet == "roman" then fontNode(o, child(member, "Font")) end
      end
    else
      fontNode(o, node)
    end
  end
  function CreateFont(name)
    local o = _G[name] or M.New("Font", nil, name)
    return o
  end

  -- ---------------------------------------------------------------- pictures and texts

  local applyNode

  local function attributes(o, a)
    if a.hidden then D[o].shown = not yes(a.hidden) end
    if a.alpha then o:SetAlpha(tonumber(a.alpha)) end
    if a.scale then o:SetScale(tonumber(a.scale)) end
    if yes(a.setAllPoints) then o:SetAllPoints() end
  end
  local function mixins(o, a)
    for _, list in ipairs({ a.mixin or "", a.secureMixin or "" }) do
      for _, name in ipairs(split(list)) do
        local m = _G[name]
        if not m then error(("%s: no mixin %s"):format(M.Name(o), name)) end
        for k, v in pairs(m) do o[k] = v end
      end
    end
  end
  local function common(o, node)
    local a = node.attr
    attributes(o, a)
    local s = child(node, "Size")
    if s then
      local x, y = size(s)
      if x ~= 0 then D[o].w = x end
      if y ~= 0 then D[o].h = y end
      M.Moved()
    end
    local kv = child(node, "KeyValues")
    for _, q in ipairs(kv or {}) do
      local k = q.attr.key
      if q.attr.keyType == "number" then k = tonumber(k) elseif q.attr.keyType == "global" then k = _G[k] end
      o[k] = value(q)
    end
  end

  local function animations(o, node)
    local list = child(node, "Animations")
    for _, g in ipairs(list or {}) do
      if g.tag == "AnimationGroup" and not yes(g.attr.virtual) then
        local group = o:CreateAnimationGroup(M.Names(g.attr.name, o))
        applyNode(group, g)
      end
    end
  end
  local function animate(o, node)
    local a = node.attr
    mixins(o, a)
    for _, name in ipairs(split(a.inherits)) do applyNode(o, assert(templates[name], "no template " .. name)) end
    setKey(o, a)
    local d = D[o]
    if a.looping then d.looping = a.looping end
    if d.class.name == "AnimationGroup" then
      for _, c in ipairs(node) do
        if c.tag == "Scripts" then scripts(o, c) elseif c.tag ~= "KeyValues" then
          animate(o:CreateAnimation(api.widgets[c.tag] and c.tag or "Animation", M.Names(c.attr.name, o)), c)
        end
      end
    else
      d.duration, d.order, d.delay, d.endDelay = tonumber(a.duration), tonumber(a.order), tonumber(a.startDelay), tonumber(a.endDelay)
      local s = child(node, "Scripts")
      if s then scripts(o, s) end
    end
    local kv = child(node, "KeyValues")
    for _, q in ipairs(kv or {}) do o[q.attr.key] = value(q) end
  end

  local function paint(o, node)
    local a = node.attr
    mixins(o, a)
    for _, name in ipairs(split(a.inherits)) do
      if templates[name] then applyNode(o, templates[name], true)
      elseif D[o].class.name == "FontString" then o:SetFontObject(name)
      else error("no template " .. name) end
    end
    common(o, node)
    setKey(o, a)
    local d = D[o]
    if d.class.name == "FontString" then
      fontNode(o, { attr = { font = a.font, height = a.height, outline = a.outline, justifyH = a.justifyH, justifyV = a.justifyV, spacing = a.spacing },
        child(node, "FontHeight"), child(node, "Color"), child(node, "Shadow") })
      if a.wordwrap then o:SetWordWrap(yes(a.wordwrap)) end
      if a.maxLines then o:SetMaxLines(tonumber(a.maxLines)) end
      if a.text and a.text ~= "" then d.text = _G[a.text] or a.text end
    else
      if a.file then o:SetTexture(a.file) end
      if a.atlas then o:SetAtlas(a.atlas, yes(a.useAtlasSize)) end
      if a.alphaMode then o:SetBlendMode(a.alphaMode) end
      if a.horizTile then d.tileH = yes(a.horizTile) end
      if a.vertTile then d.tileV = yes(a.vertTile) end
      if yes(a.desaturated) then o:SetDesaturated(true) end
      if a.rotation then o:SetRotation(math.rad(tonumber(a.rotation))) end
      for _, c in ipairs(node) do
        if c.tag == "TexCoords" then
          local r = child(c, "Rect")
          local q = r and r.attr or c.attr
          if q.ULx then
            o:SetTexCoord(tonumber(q.ULx), tonumber(q.ULy), tonumber(q.LLx), tonumber(q.LLy), tonumber(q.URx), tonumber(q.URy), tonumber(q.LRx), tonumber(q.LRy))
          else
            o:SetTexCoord(tonumber(q.left) or 0, tonumber(q.right) or 1, tonumber(q.top) or 0, tonumber(q.bottom) or 1)
          end
        elseif c.tag == "Color" then
          if a.file or a.atlas or d.file or d.atlas then o:SetVertexColor(color(c)) else o:SetColorTexture(color(c)) end
        elseif c.tag == "Gradient" then
          local from, to = child(c, "MinColor"), child(c, "MaxColor")
          d.gradient = { c.attr.orientation or "HORIZONTAL", from and { color(from) }, to and { color(to) } }
        elseif c.tag == "MaskedTextures" then
          for _, m in ipairs(c) do
            local t = m.attr.childKey and D[o].parent[m.attr.childKey] or m.attr.target and _G[M.Names(m.attr.target, D[o].parent)]
            if t then t:AddMaskTexture(o) end
          end
        end
      end
    end
    local placed = anchors(o, node)
    return placed
  end

  local function regionOf(o, node, layer, sub)
    local kind = REGION[node.tag]
    local r = M.New(kind, o, M.Names(node.attr.name, o))
    D[r].layer, D[r].sub = layer or "ARTWORK", tonumber(node.attr.textureSubLevel) or sub or 0
    table.insert(D[o].regions, r)
    paint(r, node)
    -- A picture without a place fills its frame.
    if not next(D[r].points) and kind ~= "FontString" and not (node.attr.setAllPoints == "false") then
      if D[r].w or D[r].h then r:SetPoint("TOPLEFT") else r:SetAllPoints() end
    end
    local s = child(node, "Scripts")
    if s then scripts(r, s) end
    animations(r, node)
    if r.OnLoad and s and child(s, "OnLoad") then M.Call(r, "OnLoad") end
    return r
  end

  -- ---------------------------------------------------------------- frames

  local SLOT = {
    NormalTexture = "SetNormalTexture", PushedTexture = "SetPushedTexture", DisabledTexture = "SetDisabledTexture", HighlightTexture = "SetHighlightTexture",
    CheckedTexture = "SetCheckedTexture", DisabledCheckedTexture = "SetDisabledCheckedTexture", ThumbTexture = "SetThumbTexture", BarTexture = "SetStatusBarTexture",
  }
  local SLOT_LAYER = { HighlightTexture = "HIGHLIGHT", CheckedTexture = "OVERLAY", DisabledCheckedTexture = "OVERLAY" }

  local function slot(o, node)
    local r = M.New("Texture", o, M.Names(node.attr.name, o))
    D[r].layer, D[r].sub = SLOT_LAYER[node.tag] or "ARTWORK", 0
    table.insert(D[o].regions, r)
    paint(r, node)
    if not next(D[r].points) and node.tag ~= "ThumbTexture" then
      if D[r].w and D[r].h and node.attr.useAtlasSize then r:SetPoint("CENTER") else r:SetAllPoints() end
    end
    if node.tag == "HighlightTexture" and not node.attr.alphaMode and not D[r].blend then D[r].blend = "ADD" end
    o[SLOT[node.tag]](o, r)
  end

  local function frameNode(o, node)
    local a = node.attr
    local d = D[o]
    common(o, node)
    setKey(o, a)
    if a.id then d.id = tonumber(a.id) end
    if a.frameStrata and a.frameStrata ~= "PARENT" then d.strata = a.frameStrata end
    if a.toplevel then d.toplevel = yes(a.toplevel) end
    if a.movable then d.movable = yes(a.movable) end
    if a.clampedToScreen then d.clamped = yes(a.clampedToScreen) end
    if a.clipChildren then d.clips = yes(a.clipChildren) end
    if a.enableMouse then d.mouse, d.motion = yes(a.enableMouse), yes(a.enableMouse) end
    if a.enableMouseClicks then d.mouse = yes(a.enableMouseClicks) end
    if a.enableMouseMotion then d.motion = yes(a.enableMouseMotion) end
    if yes(a.useParentLevel) then o:SetUsingParentLevel(true) end
    if a.frameLevel then o:SetFrameLevel(tonumber(a.frameLevel)) end
    if a.registerForClicks then d.clicks = split(a.registerForClicks) end
    if a.motionScriptsWhileDisabled then d.motionOff = yes(a.motionScriptsWhileDisabled) end
    if a.orientation then d.orientation = a.orientation end
    if a.minValue or a.maxValue then d.low, d.high = tonumber(a.minValue) or 0, tonumber(a.maxValue) or 0 end
    if a.valueStep then d.step = tonumber(a.valueStep) end
    if a.obeyStepOnDrag then d.obey = yes(a.obeyStepOnDrag) end
    if a.letters then d.letters = tonumber(a.letters) end
    if a.autoFocus then d.auto = yes(a.autoFocus) end
    if a.numeric then d.numeric = yes(a.numeric) end
    if a.multiLine then d.multi = yes(a.multiLine) end
    anchors(o, node)
    for _, c in ipairs(node) do
      local tag = c.tag
      if tag == "Layers" then
        for _, layer in ipairs(c) do
          for _, r in ipairs(layer) do
            if REGION[r.tag] then regionOf(o, r, layer.attr.level, tonumber(layer.attr.textureSubLevel)) end
          end
        end
      elseif tag == "Attributes" then
        for _, q in ipairs(c) do d.attr[q.attr.name] = value(q) end
      elseif tag == "HitRectInsets" then
        local q = child(c, "AbsInset") or c
        o:SetHitRectInsets(tonumber(q.attr.left) or 0, tonumber(q.attr.right) or 0, tonumber(q.attr.top) or 0, tonumber(q.attr.bottom) or 0)
      elseif SLOT[tag] then
        slot(o, c)
      elseif tag == "ButtonText" then
        local r = M.New("FontString", o, M.Names(c.attr.name, o))
        D[r].layer, D[r].sub = "ARTWORK", 0
        table.insert(d.regions, r)
        paint(r, c)
        if not next(D[r].points) then r:SetPoint("CENTER") end
        o:SetFontString(r)
      elseif tag == "NormalFont" then o:SetNormalFontObject(c.attr.style)
      elseif tag == "HighlightFont" then o:SetHighlightFontObject(c.attr.style)
      elseif tag == "DisabledFont" then o:SetDisabledFontObject(c.attr.style)
      elseif tag == "TextInsets" then
        local q = child(c, "AbsInset") or c
        d.insets = { tonumber(q.attr.left) or 0, tonumber(q.attr.right) or 0, tonumber(q.attr.top) or 0, tonumber(q.attr.bottom) or 0 }
      elseif tag == "FontString" and (d.class.is.EditBox or d.class.is.FontInstance) then
        for _, name in ipairs(split(c.attr.inherits)) do o:SetFontObject(name) end
      elseif tag == "BarColor" then o:SetStatusBarColor(color(c))
      elseif tag == "Frames" then
        for _, f in ipairs(c) do M.Build(f, o) end
      elseif tag == "ScrollChild" then o:SetScrollChild(M.Build(c[1], o)) end
    end
    if d.class.is.EditBox and a.font and _G[a.font] then o:SetFontObject(a.font) end
    if a.text and d.class.is.Button then o:SetText(_G[a.text] or a.text) end
    animations(o, node)
    for _, c in ipairs(node) do
      if c.tag == "Scripts" then scripts(o, c) end
    end
  end

  --- Everything a node inherits, the oldest first. Parts of the interface that are not loaded leave gaps, but not for addons.
  M.gaps = {}
  local function chain(names, out, seen, loose)
    for _, name in ipairs(split(names)) do
      local t = templates[name]
      if not t then
        if not loose then error("no template " .. name) end
        M.gaps[name] = true
      elseif not seen[t] then
        seen[t] = true
        chain(t.attr.inherits, out, seen, true)
        out[#out + 1] = t
      end
    end
    return out
  end

  local function make(kind, name, parent, names, node)
    local base = kind
    local intrinsic = templates[kind] and yes(templates[kind].attr.intrinsic) and templates[kind]
    while templates[base] and yes(templates[base].attr.intrinsic) do base = templates[base].tag end
    for known in pairs(api.widgets) do
      if known:lower() == base:lower() then base = known end
    end
    if not M.Class(base).is.Frame then error("CreateFrame: no frame type " .. tostring(kind), 3) end
    local o = M.New(base, parent, name)
    local d = D[o]
    M.frames[#M.frames + 1] = o
    d.level = parent and D[parent].level + 1 or 0
    if parent then table.insert(D[parent].children, o) end
    if d.class.is.Button or d.class.is.EditBox or d.class.is.Slider then d.mouse, d.motion = true, true end
    local all = {}
    local list = intrinsic and chain(kind, {}, {}) or {}
    local inherited = chain(names, {}, {}, node ~= nil)
    for _, t in ipairs(list) do all[#all + 1] = { t, true } end
    for _, t in ipairs(inherited) do all[#all + 1] = { t } end
    if node then all[#all + 1] = { node } end
    for _, q in ipairs(all) do mixins(o, q[1].attr) end
    for _, q in ipairs(all) do
      local was = M.intrinsic
      M.intrinsic = q[2]
      -- The widget itself belongs to the intrinsic, but its children don't.
      frameNode(o, q[1])
      M.intrinsic = was
    end
    return o
  end

  --- A widget from a node, with everything in it.
  function M.Build(node, parent)
    local a = node.attr
    if a.parent then parent = _G[a.parent] end
    local was = M.intrinsic
    M.intrinsic = false
    local o = make(node.tag, M.Names(a.name, parent), parent, a.inherits, node)
    M.intrinsic = was
    M.Call(o, "OnLoad")
    if D[o].scripts.OnShow and M.Visible(o) then M.Call(o, "OnShow") end
    return o
  end

  function applyNode(o, node)
    local d = D[o]
    if d.class.is.AnimationGroup or d.class.is.Animation then animate(o, node) else paint(o, node) end
  end
  --- Templates for things that are no frames.
  function M.Apply(o, names)
    for _, name in ipairs(split(names)) do
      if templates[name] then applyNode(o, templates[name])
      elseif D[o].class.name == "FontString" and _G[name] and D[_G[name]] then o:SetFontObject(name)
      else error(("no template %s for a %s"):format(name, D[o].class.name), 3) end
    end
  end

  function CreateFrame(kind, name, parent, names, id)
    if type(parent) == "string" then parent = _G[parent] end
    if parent ~= nil and not D[parent] then error("CreateFrame: the parent is no frame", 2) end
    if names ~= nil and type(names) ~= "string" then error("CreateFrame: a template is a name", 2) end
    local o = make(kind, M.Names(name, parent), parent, names)
    if id then D[o].id = id end
    M.Call(o, "OnLoad")
    if D[o].scripts.OnShow and M.Visible(o) then M.Call(o, "OnShow") end
    return o
  end

  -- ---------------------------------------------------------------- files

  --- Everything in one file: templates are remembered, the rest is built.
  function M.Read(root, include)
    for _, node in ipairs(root) do
      local a = node.attr
      if node.tag == "Script" then
        if a.file then include(a.file) elseif node.text then M.Run("inline script", assert(loadstring(node.text))) end
      elseif node.tag == "Include" then include(a.file)
      elseif node.tag == "Font" or node.tag == "FontFamily" then makeFont(node)
      elseif yes(a.virtual) or yes(a.intrinsic) then templates[a.name] = node
      elseif M.Class and (templates[node.tag] or api.widgets[node.tag]) and node.tag ~= "Texture" then
        M.Run("building " .. (a.name or node.tag), M.Build, node, a.parent and _G[a.parent] or nil)
      elseif node.tag == "ScopedModifier" then M.Read(node, include)
      elseif node.tag ~= "AnimationGroup" and node.tag ~= "Texture" then
        error("what is a " .. node.tag)
      end
    end
  end
  return M
end
