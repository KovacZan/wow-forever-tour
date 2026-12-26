-- What the player would see: everything on the screen as a list, from the back to the front.
return function(M)
  local D = M.data
  local rect = M.Rect

  local function meet(a, b)
    if not a then return b end
    if not b then return a end
    return { math.max(a[1], b[1]), math.max(a[2], b[2]), math.min(a[3], b[3]), math.min(a[4], b[4]) }
  end
  --- The part of the screen a frame can be seen in.
  local function window(o)
    local clip
    while o do
      local d = D[o]
      local by = d.scroller or d.parent and D[d.parent].clips and d.parent
      if by then
        local l, b, r, t = rect(by)
        if l then clip = meet(clip, { l, b, r, t }) end
      end
      o = d.parent
    end
    return clip
  end
  local function alpha(o)
    local a = 1
    while o do
      a = a * D[o].alpha
      if D[o].noParentAlpha then break end
      o = D[o].parent
    end
    return a
  end

  local function picture(d, item)
    if d.atlas then
      local q = M.Atlas(d.atlas)
      item.file, item.coords = q.file, { q.leftTexCoord, q.rightTexCoord, q.topTexCoord, q.bottomTexCoord }
      item.size, item.slice = { q.width, q.height }, d.atlas
      if d.coords and #d.coords == 4 then
        local c, i = item.coords, d.coords
        item.coords = { c[1] + (c[2] - c[1]) * i[1], c[1] + (c[2] - c[1]) * i[2], c[3] + (c[4] - c[3]) * i[3], c[3] + (c[4] - c[3]) * i[4] }
      end
    elseif d.fill then item.fill = d.fill
    elseif d.file then item.file, item.coords = d.file, d.coords
    else return nil end
    return item
  end

  --- A list of { kind, box = { left, bottom, right, top }, … }.
  function M.Scene(top)
    local frames, out = {}, {}
    for _, f in ipairs(M.frames) do
      if M.Visible(f) then
        local inside, at = not top, f
        while at and not inside do
          inside = at == top
          at = D[at].parent
        end
        if inside then frames[#frames + 1] = f end
      end
    end
    -- Frames of the same level share their layers.
    local list = {}
    for _, f in ipairs(frames) do
      local fd = D[f]
      local base = { M.strata[M.Strata(f)], fd.level }
      local function put(o, layer, sub, kind) list[#list + 1] = { base[1], base[2], layer, sub, kind, D[o].serial, o = o, f = f } end
      for _, r in ipairs(fd.regions) do
        local d = D[r]
        local on = d.shown and d.class.name ~= "MaskTexture"
        if d.layer == "HIGHLIGHT" and not (M.over == f or fd.lit) then on = false end
        if r == fd.normal and fd.disabled and fd.dimmed then on = false end
        if r == fd.pushed or r == fd.dimmed and not fd.disabled then on = false end
        if r == fd.check and (not fd.checked or fd.disabled and fd.checkDimmed) then on = false end
        if r == fd.checkDimmed and not (fd.checked and fd.disabled) then on = false end
        if on then put(r, M.layers[d.layer], d.sub, d.class.name == "FontString" and 1 or 0) end
      end
      if fd.class.is.EditBox or fd.class.is.GameTooltip then put(f, M.layers.ARTWORK, 0, 1) end
    end
    table.sort(list, function(a, b)
      for i = 1, 5 do
        if a[i] ~= b[i] then return a[i] < b[i] end
      end
      return a[6] < b[6]
    end)

    local clips = {}
    local function clipOf(f)
      if clips[f] == nil then
        local clip = window(f)
        if D[f].clips then
          local l, b, r, t = rect(f)
          if l then clip = meet(clip, { l, b, r, t }) end
        end
        clips[f] = clip or false
      end
      return clips[f] or nil
    end
    for _, q in ipairs(list) do
      local f, o = q.f, q.o
      local fd, d, es = D[f], D[o], f:GetEffectiveScale()
      local function add(item)
        item.clip = clipOf(f)
        out[#out + 1] = item
      end
      local function write(t, lines, l, b, r, top, size, name)
        local step = (size + (t.spacing or 0)) * es
        local tall = #lines * step - (t.spacing or 0) * es
        local v = t.justifyV or "MIDDLE"
        local y = v == "TOP" and top or v == "BOTTOM" and b + tall or (b + top) / 2 + tall / 2
        for i, line in ipairs(lines) do
          local w = line.w * es
          local h = t.justifyH or "CENTER"
          local x = h == "LEFT" and l or h == "RIGHT" and r - w or (l + r) / 2 - w / 2
          local runs = {}
          for _, p in ipairs(line) do
            if not p.space then
              runs[#runs + 1] = { x = x, text = p.word, color = p.color, icon = p.icon, atlas = p.atlas and M.Atlas(p.atlas).file, crop = p.crop, w = p.w * es, h = (p.h or 0) * es, dy = (p.dy or 0) * es }
            end
            x = x + p.w * es
          end
          add({ kind = "text", box = { l, b, r, top }, y = y - (i - 1) * step, size = size * es, runs = runs, font = t.font.file, flags = t.font.flags, name = name,
            color = t.color or { 1, 1, 1, 1 }, tint = t.tint, alpha = alpha(o) * (t.color and t.color[4] or 1), shadow = t.shadow, shadowAt = t.shadowAt })
        end
      end
      if o == f and fd.class.is.EditBox then
        -- What somebody typed.
        local l, b, r, t = rect(f)
        local i = fd.insets or { 0, 0, 0, 0 }
        if l and (fd.text or "") ~= "" then write(fd, M.text.Lines(fd.text, fd.font), l + i[1] * es, b, r - i[2] * es, t, fd.font.size, M.Name(f)) end
      elseif o == f then
        -- The lines of a tooltip.
        local l, _, r, t = rect(f)
        for _, x in ipairs(l and fd.tip or {}) do
          local y = t - (10 + x.y) * es
          local tall = #x.lines * x.font.size * es
          write({ font = x.font, color = { x.lc[1], x.lc[2], x.lc[3], 1 }, justifyH = "LEFT" }, x.lines, l + 10 * es, y - tall, r - 10 * es, y, x.font.size, "tooltip")
          if x.right then
            write({ font = x.font, color = { x.rc[1], x.rc[2], x.rc[3], 1 }, justifyH = "RIGHT" }, (M.text.Lines(x.right, x.font)), l + 10 * es, y - tall, r - 10 * es, y, x.font.size, "tooltip")
          end
        end
      elseif d.class.name == "FontString" then
        local l, b, r, t = rect(o)
        if l and (d.text or "") ~= "" then write(d, M.Laid(o).lines, l, b, r, t, d.font.size, M.Name(o)) end
      elseif d.class.name == "Line" then
        local a, c = d.from, d.till
        local item = a and c and picture(d, { kind = "line", tint = d.tint, alpha = alpha(o), thick = (d.thick or 1) * es })
        if item then
          local function spot(p)
            local l, b, r, t = rect(p.to)
            local x = p.at:find("LEFT") and l or p.at:find("RIGHT") and r or (l + r) / 2
            local y = p.at:find("TOP") and t or p.at:find("BOTTOM") and b or (b + t) / 2
            return x + p.x * es, y + p.y * es
          end
          local x0, y0 = spot(a)
          local x1, y1 = spot(c)
          item.box = { x0, y0, x1, y1 }
          add(item)
        end
      else
        local l, b, r, t = rect(o)
        if o == fd.thumb and fd.high and fd.high > fd.low then
          -- The knob of a slider sits where the value is.
          local fl, fb, fr, ft = rect(f)
          local w, h, part = (d.w or 16) * es, (d.h or 16) * es, ((fd.value or fd.low) - fd.low) / (fd.high - fd.low)
          if fd.orientation == "HORIZONTAL" then
            l = fl + part * (fr - fl - w)
            r, b, t = l + w, (fb + ft) / 2 - h / 2, (fb + ft) / 2 + h / 2
          else
            t = ft - part * (ft - fb - h)
            b, l, r = t - h, (fl + fr) / 2 - w / 2, (fl + fr) / 2 + w / 2
          end
        end
        local item = l and r > l and t > b and picture(d, {
          kind = "tex", box = { l, b, r, t }, tint = d.tint, alpha = alpha(o), add = d.blend == "ADD", grey = d.grey, turn = d.turn, scale = es,
          tileH = d.tileH, tileV = d.tileV, gradient = d.gradient, name = M.Name(o),
        })
        if item and o == fd.bar then
          local part = (fd.high or 0) > (fd.low or 0) and ((fd.value or 0) - fd.low) / (fd.high - fd.low) or 0
          item.box[3] = l + (r - l) * part
          if part <= 0 then item = nil end
        end
        if item and d.masks then
          item.masks = {}
          for _, m in ipairs(d.masks) do
            local ml, mb, mr, mt = rect(m)
            local x = ml and D[m].shown and picture(D[m], { box = { ml, mb, mr, mt } })
            if x then table.insert(item.masks, x) end
          end
        end
        if item then add(item) end
      end
    end
    return out
  end

  local function json(v)
    local t = type(v)
    if t == "table" then
      local s = {}
      if v[1] ~= nil or next(v) == nil then
        for i, x in ipairs(v) do s[i] = json(x) end
        return "[" .. table.concat(s, ",") .. "]"
      end
      for k, x in pairs(v) do
        if type(x) ~= "function" then s[#s + 1] = ("%q:%s"):format(k, json(x)) end
      end
      return "{" .. table.concat(s, ",") .. "}"
    elseif t == "string" then
      return '"' .. v:gsub('[%c"\\]', function(c) return ("\\u%04x"):format(c:byte()) end) .. '"'
    elseif t == "number" then return ("%.6g"):format(v)
    elseif t == "boolean" then return tostring(v) end
    return "null"
  end
  M.Json = json
end
