-- How the game breaks a text into lines, with colors, pictures and links inside of it.
return function(fonts, colorOf)
  local T = {}

  local function widths(file)
    file = (file or ""):upper()
    for name, w in pairs(fonts) do
      if file:find(name, 1, true) then return w end
    end
    return fonts.FRIZQT
  end
  T.stretch = 1 -- make every text wider, to see what happens to the layout

  local function wide(letters, font)
    local w, sum = widths(font.file), 0
    for i = 1, #letters do
      local c = letters:byte(i)
      if c < 128 then sum = sum + (w[c - 31] or 0) elseif c >= 192 then sum = sum + 560 end
    end
    return sum / 1000 * font.size * T.stretch
  end
  T.Wide = wide

  --- Text into pieces: { word, w, color }, { space, w }, { icon, w, h }, { atlas, w, h } or { stop = true }.
  local function pieces(text, font)
    local out, color, i = {}, nil, 1
    local function letters(s, space)
      local last = out[#out]
      if last and last.word and not space and not last.space and last.color == color then
        last.word, last.w = last.word .. s, last.w + wide(s, font)
      else
        out[#out + 1] = { word = s, w = wide(s, font), color = color, space = space }
      end
    end
    while i <= #text do
      local c = text:sub(i, i)
      if c == "\n" then
        out[#out + 1], i = { stop = true }, i + 1
      elseif c == " " then
        letters(c, true)
        i = i + 1
      elseif c ~= "|" then
        local s = text:match("^[^ |\n]+", i)
        letters(s)
        i = i + #s
      else
        local kind = text:sub(i + 1, i + 1)
        if kind == "|" then
          letters("|")
          i = i + 2
        elseif kind == "n" then
          out[#out + 1], i = { stop = true }, i + 2
        elseif kind == "r" then
          color, i = nil, i + 2
        elseif kind == "c" and text:sub(i + 2, i + 2) == "n" then
          local name, to = text:match("^([%w_]+):()", i + 3)
          color, i = colorOf(name), to
        elseif kind == "c" then
          color = assert(text:match("^%x%x(%x%x%x%x%x%x)", i + 2), "broken color in " .. text)
          i = i + 10
        elseif kind == "H" then
          i = assert(text:match("^.-|h()", i + 2), "broken link in " .. text)
        elseif kind == "h" then
          i = i + 2
        elseif kind == "T" or kind == "A" then
          local body, to = text:match(kind == "T" and "^(.-)|t()" or "^(.-)|a()", i + 2)
          assert(body, "broken picture in " .. text)
          local q = {}
          for x in (body .. ":"):gmatch("(.-):") do q[#q + 1] = x end
          local h = tonumber(q[2]) or 0
          if h == 0 then h = font.size end
          local w = tonumber(q[3]) or 0
          if w == 0 then w = h end
          local icon = { w = w, h = h, dy = tonumber(q[5]) or 0, [kind == "T" and "icon" or "atlas"] = q[1] }
          if q[11] then
            local fw, fh = tonumber(q[6]), tonumber(q[7])
            icon.crop = { q[8] / fw, q[9] / fw, q[10] / fh, q[11] / fh }
          end
          out[#out + 1], i = icon, to
        else
          error("the game doesn't know |" .. kind .. " in " .. text)
        end
      end
    end
    return out
  end

  --- `room` is the width a line can have, or nil. `most` is the number of lines, or nil.
  function T.Lines(text, font, room, wrap, most)
    local lines, cut = { { w = 0 } }, false
    local function add(p)
      local line = lines[#lines]
      line[#line + 1], line.w = p, line.w + p.w
    end
    local list = pieces(text, font)
    local i = 1
    while i <= #list do
      local p = list[i]
      if p.stop then
        lines[#lines + 1] = { w = 0 }
        i = i + 1
      else
        -- A word can have several colors: it stays together.
        local j, w = i, 0
        repeat
          w = w + list[j].w
          j = j + 1
        until p.space or not list[j] or list[j].stop or list[j].space
        local line = lines[#lines]
        if wrap and room and not p.space and line.w > 0 and line.w + w > room + 0.01 then
          while line[#line] and line[#line].space do line.w = line.w - table.remove(line).w end
          lines[#lines + 1] = { w = 0 }
        end
        for k = i, j - 1 do add(list[k]) end
        i = j
      end
    end
    if most and #lines > most then
      cut = true
      for k = #lines, most + 1, -1 do lines[k] = nil end
    end
    -- What is too long ends with dots.
    for k, line in ipairs(lines) do
      local over = room and line.w > room + 0.01
      if over or cut and k == #lines then
        cut = true
        local dots = wide("...", font)
        while line[1] and line.w + dots > (room or math.huge) do
          local p = line[#line]
          line.w = line.w - p.w
          if p.word and #p.word > 1 then
            p.word = p.word:sub(1, -2)
            p.w = wide(p.word, font)
            line.w = line.w + p.w
          else
            line[#line] = nil
          end
        end
        line[#line + 1] = { word = "...", w = dots, color = line[#line] and line[#line].color }
        line.w = line.w + dots
      end
    end
    local most_w = 0
    for _, line in ipairs(lines) do most_w = math.max(most_w, line.w) end
    return lines, most_w, cut
  end
  return T
end
