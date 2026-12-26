-- A small reader for the XML files of the game's interface.
-- A node is { tag = "Frame", attr = { name = "x" }, [1..n] = child nodes, text = "code between the tags" }.
local ENTITY = { amp = "&", lt = "<", gt = ">", quot = '"', apos = "'" }

local function plain(s)
  return (s:gsub("&(#?x?%w+);", function(e)
    if ENTITY[e] then return ENTITY[e] end
    local hex, dec = e:match("^#x(%x+)$"), e:match("^#(%d+)$")
    local n = hex and tonumber(hex, 16) or tonumber(dec)
    return n and n < 128 and string.char(n) or "&" .. e .. ";"
  end))
end

return function(source, file)
  source = source:gsub("^\239\187\191", ""):gsub("<!%-%-.-%-%->", ""):gsub("<%?.-%?>", "")
  local root = { tag = "", attr = {} }
  local stack = { root }
  local at = 1
  while true do
    local from, to, close, tag, attr, empty = source:find("<(/?)([%w_:]+)(.-)(/?)>", at)
    if not from then break end
    local top = stack[#stack]
    -- A ">" inside of an attribute value ends the pattern too early.
    while select(2, attr:gsub('"', "")) % 2 == 1 do
      local _, more, rest, slash = source:find("(.-)(/?)>", to + 1)
      attr, empty, to = attr .. empty .. ">" .. rest, slash, more
    end
    local text = source:sub(at, from - 1)
    if text:find("%S") then top.text = (top.text or "") .. plain(text) end
    if close == "/" then
      if top.tag ~= tag then error(("%s: </%s> closes <%s>"):format(file, tag, top.tag)) end
      stack[#stack] = nil
    else
      local node = { tag = tag, attr = {} }
      for k, v in attr:gmatch('([%w_:]+)%s*=%s*"([^"]*)"') do node.attr[k] = plain(v) end
      top[#top + 1] = node
      if empty == "" then stack[#stack + 1] = node end
    end
    at = to + 1
  end
  if #stack > 1 then error(("%s: <%s> is not closed"):format(file, stack[#stack].tag)) end
  return root[1]
end
