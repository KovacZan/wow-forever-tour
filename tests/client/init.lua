-- A stand-in for the game client, just big enough to load Blizzard's own interface files and this addon.
-- `ui` is a copy of the interface files (github.com/Gethe/wow-ui-source, branch forever), `lists` the names the client
-- knows (github.com/Ketho/BlizzardInterfaceResources, branch forever, folder Resources).
return function(here, ui, lists)
  local real = { open = io.open, clock = os.clock, date = os.date, time = os.time, difftime = os.difftime, loadfile = loadfile }
  local function run(name) return assert(real.loadfile(here .. "/client/" .. name .. ".lua"))() end
  local function slurp(path)
    local f = real.open(path, "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
  end
  local function list(name, keep)
    -- Some lists return their table, the others only have a local one.
    local s = assert(slurp(lists .. "/" .. name .. ".lua"), "no list " .. name)
    local env = {}
    local value = setfenv(assert(loadstring(s, "=" .. name)), env)()
    return keep and env or value or env
  end

  local api = { events = {}, functions = {} }
  api.widgets = list("WidgetAPI")
  local names = list("GlobalAPI")
  for _, group in pairs(list("Events")) do
    for _, event in ipairs(group) do api.events[event] = true end
  end
  for _, name in ipairs(names[1]) do api.functions[name] = true end
  for _, name in ipairs(names[2]) do api.functions[name] = true end

  -- Which size an atlas has. Forever has its own art ("c60"), other versions of the game have the plain one.
  local atlases = {}
  for file, group in pairs(list("AtlasInfo")) do
    for name, q in pairs(group) do
      local c60, big = file:find("c60", 1, true) ~= nil, file:find("2x", 1, true) ~= nil
      local info = { file = file, width = q[1], height = q[2], leftTexCoord = q[3], rightTexCoord = q[4], topTexCoord = q[5], bottomTexCoord = q[6],
        tilesHorizontally = q[7], tilesVertically = q[8], c60 = c60, big = big }
      local key = name:lower()
      atlases[key] = atlases[key] or {}
      table.insert(atlases[key], info)
    end
  end

  local color
  local text = run("text")(run("fonts"), function(name) return color(name) end)
  local M = run("widgets")(api, text)
  M.text, M.api = text, api
  M.art = "c60" -- or "plain"
  local found = {}
  function M.Atlas(name)
    if type(name) ~= "string" then return nil end
    local key = M.art .. name:lower()
    if found[key] == nil then
      local best, rank = false, -9
      for _, q in ipairs(atlases[name:lower()] or {}) do
        local r = (q.big and 0 or 1) + (M.art == "c60" and q.c60 and 4 or 0)
        if M.art == "plain" and q.c60 then r = r - 2 end
        if r > rank then best, rank = q, r end
      end
      if best and best.big then
        -- The double size art counts half.
        best = setmetatable({ width = best.width / 2, height = best.height / 2 }, { __index = best })
      end
      found[key] = best
    end
    return found[key] or nil
  end

  -- ---------------------------------------------------------------- Lua as the game has it

  local G = _G
  local function pow2(op)
    local function go(a, b, ...)
      a, b = a % 2 ^ 32, (b or 0) % 2 ^ 32
      local out, p = 0, 1
      while a > 0 or b > 0 do
        if op(a % 2, b % 2) then out = out + p end
        a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
      end
      if ... then return go(out, ...) end
      return out
    end
    return go
  end
  G.bit = {
    band = pow2(function(a, b) return a == 1 and b == 1 end), bor = pow2(function(a, b) return a == 1 or b == 1 end),
    bxor = pow2(function(a, b) return a ~= b end), bnot = function(a) return 2 ^ 32 - 1 - a end,
    lshift = function(a, n) return a * 2 ^ n % 2 ^ 32 end, rshift = function(a, n) return math.floor(a / 2 ^ n) end,
    arshift = function(a, n) return math.floor(a / 2 ^ n) end, mod = function(a, b) return a % b end,
  }
  G.format, G.strsub, G.strlen, G.strfind, G.strmatch, G.gsub, G.gmatch = string.format, string.sub, string.len, string.find, string.match, string.gsub, string.gmatch
  G.strlower, G.strupper, G.strrep, G.strbyte, G.strchar, G.strrev = string.lower, string.upper, string.rep, string.byte, string.char, string.reverse
  G.strlenutf8 = function(s) return select(2, s:gsub("[^\128-\191]", "")) end
  G.tinsert, G.tremove, G.sort, G.getn, G.foreach, G.foreachi = table.insert, table.remove, table.sort, table.getn, table.foreach, table.foreachi
  G.abs, G.ceil, G.floor, G.max, G.min, G.mod, G.sqrt, G.random = math.abs, math.ceil, math.floor, math.max, math.min, math.fmod, math.sqrt, math.random
  G.exp, G.log, G.log10, G.deg, G.rad, G.frexp, G.ldexp = math.exp, math.log, math.log10, math.deg, math.rad, math.frexp, math.ldexp
  G.sin, G.cos, G.tan = function(a) return math.sin(math.rad(a)) end, function(a) return math.cos(math.rad(a)) end, function(a) return math.tan(math.rad(a)) end
  G.atan2 = function(a, b) return math.deg(math.atan2(a, b)) end
  G.fastrandom, G.date, G.time, G.difftime = math.random, real.date, real.time, real.difftime
  function G.wipe(t)
    for k in pairs(t) do t[k] = nil end
    return t
  end
  table.wipe = G.wipe
  function G.strsplit(sep, s, n)
    local out, at = {}, 1
    while not n or #out < n - 1 do
      local to = s:find("[" .. sep:gsub("[%]%^%%%-]", "%%%0") .. "]", at)
      if not to then break end
      out[#out + 1], at = s:sub(at, to - 1), to + 1
    end
    out[#out + 1] = s:sub(at)
    return unpack(out)
  end
  function G.strsplittable(sep, s, n) return { G.strsplit(sep, s, n) } end
  function G.strjoin(sep, ...) return table.concat({ ... }, sep) end
  G.strconcat = function(...) return table.concat({ ... }) end
  function G.strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
  string.split, string.join, string.trim, string.concat = G.strsplit, G.strjoin, G.strtrim, G.strconcat
  function string.startswith(s, x) return s:sub(1, #x) == x end
  function string.endswith(s, x) return x == "" or s:sub(-#x) == x end
  function string.contains(s, x) return s:find(x, 1, true) ~= nil end
  G.strcmputf8i = function(a, b) return a:lower() < b:lower() and -1 or a:lower() > b:lower() and 1 or 0 end
  function G.tContains(t, x)
    for _, v in pairs(t) do
      if v == x then return true end
    end
    return false
  end
  function G.tIndexOf(t, x)
    for i, v in ipairs(t) do
      if v == x then return i end
    end
  end
  function G.tDeleteItem(t, x)
    local n = #t
    for i = n, 1, -1 do
      if t[i] == x then table.remove(t, i) end
    end
    return n - #t
  end
  function G.tUnorderedRemove(t, i)
    t[i] = t[#t]
    t[#t] = nil
  end
  function G.CountTable(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
  end
  function G.TableIsEmpty(t) return next(t) == nil end
  function G.GetKeysArray(t)
    local out = {}
    for k in pairs(t) do out[#out + 1] = k end
    return out
  end
  function G.GetValuesArray(t)
    local out = {}
    for _, v in pairs(t) do out[#out + 1] = v end
    return out
  end
  function G.Clamp(x, low, high) return math.min(high, math.max(low, x)) end
  function G.Saturate(x) return G.Clamp(x, 0, 1) end
  function G.Lerp(a, b, t) return a + (b - a) * t end
  function G.Round(x, digits)
    local by = 10 ^ (digits or 0)
    return (x < 0 and math.ceil(x * by - 0.5) or math.floor(x * by + 0.5)) / by
  end
  function G.Sign(x) return x > 0 and 1 or x < 0 and -1 or 0 end
  math.clamp, math.saturate, math.lerp, math.round, math.sign = G.Clamp, G.Saturate, G.Lerp, G.Round, G.Sign
  function math.normalize(x, a, b) return a == b and 0 or (x - a) / (b - a) end
  function math.wrap(x, a, b) return a + (x - a) % (b - a) end
  table.contains, table.indexof, table.count, table.isempty, table.keys, table.values = G.tContains, G.tIndexOf, G.CountTable, G.TableIsEmpty, G.GetKeysArray, G.GetValuesArray
  table.removeunordered, table.removevalue = G.tUnorderedRemove, G.tDeleteItem
  function table.create() return {} end
  function table.freeze(t) return t end
  function table.isfrozen() return false end
  -- Not for addons in the game.
  G.io, G.os, G.require, G.module, G.package, G.dofile, G.loadfile, G.load, G.arg = nil, nil, nil, nil, nil, nil, nil, nil, nil
  local traceback = debug.traceback
  G.debug = nil

  -- ---------------------------------------------------------------- the game's own functions

  local game = {}
  M.game = game
  --- What the tests can change.
  M.world = {
    faction = "Horde", class = "WARRIOR", party = {}, raid = false, instance = { "", "none", 0, "", 5, 0, false, 0, 0 },
    map = 1411, at = { 0.5, 0.5 }, spot = { 1, 1676, -4430 }, bind = "Orgrimmar", hour = { 19, 0 }, held = 12, cap = 0, items = {}, combat = false,
    reset = 20000, server = 1766700000, cvars = {}, said = {}, sounds = {}, loot = {}, waypoint = nil, menus = {},
    -- The pictures of the two continents: how large they are in pixels, and for each map the continent, its north and west
    -- end, its height and its width in yards. These are the numbers of Classic.
    picture = { 1002, 668 }, lands = { [1414] = { 1, 12799.9, 17066.6, 24533.2, 36799.81 }, [1415] = { 0, 7466.6, 16000, 23466.6, 35199.9 } },
  }
  local world = M.world
  local secret = setmetatable({}, { __mode = "k" })
  --- A value that addons may not look at.
  function M.Secret(v)
    local p = newproxy(true)
    getmetatable(p).__tostring = function() return "secret" end
    getmetatable(p).__index = function() error("attempt to index a secret value", 2) end
    getmetatable(p).__concat = function() error("attempt to concatenate a secret value", 2) end
    secret[p] = { v }
    return p
  end
  game.issecretvalue = function(v) return secret[v] ~= nil end
  game.GetTime = function() return M.time end
  game.debugprofilestop = function() return real.clock() * 1000 end
  game.debugstack = function() return traceback("", 2) end
  game.debuglocals = function() return "" end
  game.geterrorhandler = function() return function(e) M.errors[#M.errors + 1] = tostring(e) end end
  game.seterrorhandler = function() end
  -- An error in one of these calls is reported, and the code around it goes on.
  local function apart(fn, ...)
    local args, out = { n = select("#", ...), ... }, { n = 0 }
    M.Run("a secure call", function()
      local function keep(...) out = { n = select("#", ...), ... } end
      keep(fn(unpack(args, 1, args.n)))
    end)
    return unpack(out, 1, out.n)
  end
  game.securecallfunction = apart
  game.securecallmethod = function(o, name, ...) return apart(o[name], o, ...) end
  game.securecall = function(fn, ...) return apart(type(fn) == "string" and G[fn] or fn, ...) end
  game.secureexecuterange = function(t, fn, ...)
    for k, v in pairs(t) do apart(fn, k, v, ...) end
  end
  game.issecure = function() return true end
  game.Mixin = function(o, ...)
    for i = 1, select("#", ...) do
      for k, v in pairs((select(i, ...))) do o[k] = v end
    end
    return o
  end
  game.CreateFromMixins = function(...) return game.Mixin({}, ...) end
  game.issecurevariable = function() return true end
  game.hooksecurefunc = function(a, b, c)
    local t, name, fn = a, b, c
    if type(a) == "string" then t, name, fn = G, a, b end
    local old = t[name]
    t[name] = function(...)
      local out = { old(...) }
      fn(...)
      return unpack(out)
    end
  end
  game.scrub = function(...) return ... end
  game.forceinsecure = function() end
  game.GetCurrentEnvironment = function() return G end
  game.InCombatLockdown = function() return world.combat end
  game.PlaySound = function(id)
    if type(id) ~= "number" then error("PlaySound needs a number, not " .. tostring(id), 2) end
    table.insert(world.sounds, id)
    return true
  end
  game.GetCursorPosition = function()
    if M.mouse then return M.mouse[1], M.mouse[2] end
    return 0, 0
  end
  game.GetMouseFoci = function() return { M.over } end
  game.IsShiftKeyDown, game.IsControlKeyDown, game.IsAltKeyDown, game.IsModifierKeyDown, game.IsMouseButtonDown = function() return false end, function() return false end, function() return false end, function() return false end, function() return false end
  game.GetLocale = function() return "enUS" end
  game.GetBuildInfo = function() return "1.60.1", "71619", "Dec 10 2026", 16001 end
  game.GetPhysicalScreenSize = function() return M.width, M.height end
  game.GetScreenWidth, game.GetScreenHeight = function() return M.width end, function() return M.height end
  game.IsMacClient, game.IsWindowsClient, game.IsLinuxClient = function() return false end, function() return true end, function() return false end
  game.GetFramerate = function() return 60 end
  game.GetTickTime = function() return 0.016 end
  game.UnitClass = function(unit)
    if unit == "player" then return world.class, world.class, 1 end
    local i = tonumber(unit:match("^party(%d)$"))
    local c = i and world.party[i]
    if c then return c, c, 1 end
  end
  game.UnitFactionGroup = function() return world.faction, world.faction end
  game.UnitExists = function(unit)
    local i = tonumber(unit:match("^party(%d)$"))
    return unit == "player" or world.party[i or 0] ~= nil
  end
  game.IsInGroup = function() return #world.party > 0 or world.raid end
  game.IsInRaid = function() return world.raid end
  game.GetInstanceInfo = function() return unpack(world.instance) end
  game.GetBindLocation = function() return world.bind or "" end
  game.GetServerTime = function() return world.server + math.floor(M.time) end
  game.GetGameTime = function() return world.hour[1], world.hour[2] end
  game.GetNumLootItems = function() return #world.loot end
  -- One mob for each slot, or a list of them.
  game.GetLootSourceInfo = function(slot)
    local mobs, out = world.loot[slot], {}
    for _, guid in ipairs(type(mobs) == "table" and mobs or { mobs }) do
      out[#out + 1] = guid
      out[#out + 1] = 1
    end
    return unpack(out)
  end
  game.UnitGUID = function() return "Player-1-00000001" end
  game.UnitRace = function() return "Orc", "Orc", 2 end
  game.UnitSex = function() return 2 end
  game.UnitName = function() return "Tester", nil end
  game.GetFrameMetatable = function() return M.Class("Frame").meta end
  game.GetButtonMetatable = function() return M.Class("Button").meta end
  game.GetEditBoxMetatable = function() return M.Class("EditBox").meta end
  game.GetFontStringMetatable = function() return M.Class("FontString").meta end
  game.GetTextureMetatable = function() return M.Class("Texture").meta end
  game.CreateUnsecuredFontStringPool, game.CreateSecureMixinCopy = nil, nil
  game.UpdateAddOnMemoryUsage = function() end
  game.IsGlobalMouseEventEnabled = nil

  local C = {}
  C.C_Timer = {
    After = function(s, fn)
      if type(s) ~= "number" or type(fn) ~= "function" then error("C_Timer.After(seconds, function)", 2) end
      table.insert(M.timers, { at = M.time + s, fn = function() fn() end })
    end,
    NewTimer = function(s, fn)
      local t = { at = M.time + s }
      t.fn = function() fn(t) end
      function t:Cancel() self.off = true end
      function t:IsCancelled() return self.off or false end
      table.insert(M.timers, t)
      return t
    end,
    NewTicker = function(s, fn, n)
      local t = { at = M.time + s, every = s, left = n }
      t.fn = function() fn(t) end
      function t:Cancel() self.off = true end
      function t:IsCancelled() return self.off or false end
      table.insert(M.timers, t)
      return t
    end,
  }
  -- With the plain art, the atlases that only Forever has are missing.
  local function atlas(name)
    local q = M.Atlas(name)
    if q and not (M.art == "plain" and q.c60) then return q end
  end
  C.C_Texture = { GetAtlasInfo = atlas, GetAtlasExists = function(name) return atlas(name) ~= nil end }
  C.C_CVar = {
    GetCVar = function(k) return world.cvars[k] or "0" end,
    GetCVarBool = function(k) return world.cvars[k] == "1" end,
    SetCVar = function(k, v) world.cvars[k] = tostring(v) return true end,
    GetCVarDefault = function() return "0" end, GetCVarInfo = function(k) return world.cvars[k] or "0", "0" end,
    GetCVarBitfield = function() return false end, RegisterCVar = function() end,
  }
  C.C_DateAndTime = { GetSecondsUntilDailyReset = function() return world.reset end }
  C.C_CurrencyInfo = { GetCurrencyInfo = function(id)
    if type(id) ~= "number" then error("GetCurrencyInfo needs a number", 2) end
    return { quantity = world.held, maxQuantity = world.cap, useTotalEarnedForMaxQty = false, name = "Tarnished Undermine Real" }
  end }
  C.C_Item = { GetItemCount = function(id)
    if type(id) ~= "number" then error("GetItemCount needs a number", 2) end
    return world.items[id] or 0
  end }
  C.C_ChatInfo = {
    SendChatMessage = function(s, kind)
      if #s > 255 then error("a chat message has 255 characters at most", 2) end
      table.insert(world.said, { kind, s })
    end,
    InChatMessagingLockdown = function() return world.combat end,
  }
  C.C_Map = {
    GetBestMapForUnit = function() return world.map end,
    GetPlayerMapPosition = function()
      if world.at then return G.CreateVector2D(world.at[1], world.at[2]) end
    end,
    GetWorldPosFromMapPos = function(map, at)
      local x, y = at:GetXY()
      local land = world.lands[map]
      if land then return land[1], G.CreateVector2D(land[2] - y * land[4], land[3] - x * land[5]) end
      return world.spot[1], G.CreateVector2D(world.spot[2], world.spot[3])
    end,
    GetMapInfo = function(id) return { mapID = id, name = "Map " .. id, mapType = 3, parentMapID = 947 } end,
    CanSetUserWaypointOnMap = function() return world.noWaypoints ~= true end,
    SetUserWaypoint = function(p)
      assert(p.uiMapID and p.position, "SetUserWaypoint needs a UiMapPoint")
      world.waypoint, world.marker = { p.uiMapID, p.position:GetXY() }, false
      return true
    end,
    GetMapArtLayers = function(id)
      return { { layerWidth = world.picture[1], layerHeight = world.picture[2], tileWidth = 256, tileHeight = 256, minScale = 0.7, maxScale = 1.5, additionalZoomSteps = 0 } }
    end,
    GetMapArtLayerTextures = function(id, layer)
      local out = {}
      for i = 1, math.ceil(world.picture[1] / 256) * math.ceil(world.picture[2] / 256) do out[i] = ("Interface\\WorldMap\\%s\\%s%d"):format(id == 1414 and "Kalimdor" or "Azeroth", id == 1414 and "Kalimdor" or "Azeroth", i) end
      return out
    end,
  }
  -- The marker on the screen that points to the pin on the map.
  C.C_SuperTrack = { SetSuperTrackedUserWaypoint = function(on)
    if type(on) ~= "boolean" then error("SetSuperTrackedUserWaypoint needs true or false", 2) end
    world.marker = on and world.waypoint ~= nil
  end }
  C.C_AddOns = {
    IsAddOnLoaded = function(name) return M.loaded[name] or false, M.loaded[name] or false end,
    LoadAddOn = function(name) return M.Load(name) end,
    GetAddOnMetadata = function() return nil end, GetNumAddOns = function() return 0 end, DoesAddOnExist = function() return false end,
    GetAddOnEnableState = function() return 2 end, IsAddOnLoadOnDemand = function() return false end,
  }
  C.C_EventUtils = { IsEventValid = function(event) return api.events[event] or false end }
  C.C_XMLUtil = { GetTemplateInfo = function(name)
    local node = M.templates[name]
    if not node then return nil end
    local w, h
    local function look(q)
      for _, c in ipairs(q) do
        if c.tag == "Size" then w, h = w or tonumber(c.attr.x), h or tonumber(c.attr.y) end
      end
      for up in (q.attr.inherits or ""):gmatch("[^,%s]+") do
        if M.templates[up] then look(M.templates[up]) end
      end
    end
    look(node)
    return { type = node.tag, width = w or 0, height = h or 0, keyValues = {} }
  end }
  C.C_Glue = { IsOnGlueScreen = function() return false end }
  C.C_GameRules = { IsGameRuleActive = function() return false end, GetGameRuleAsFloat = function() return 0 end, IsStandard = function() return true end, GetActiveGameMode = function() return 0 end }
  C.C_FunctionContainers = { CreateCallback = function(fn)
    return setmetatable({ Invoke = function(_, ...) return fn(...) end, Cancel = function(s) s.off = true end, IsCancelled = function(s) return s.off or false end }, { __call = function(_, ...) return fn(...) end })
  end }
  -- The client reads its colors from a table that is in no file. These are the ones that matter here.
  local colors = {
    NORMAL_FONT_COLOR = { 1, 0.82, 0 }, HIGHLIGHT_FONT_COLOR = { 1, 1, 1 }, WHITE_FONT_COLOR = { 1, 1, 1 }, RED_FONT_COLOR = { 1, 0.13, 0.13 },
    GREEN_FONT_COLOR = { 0.1, 1, 0.1 }, GRAY_FONT_COLOR = { 0.5, 0.5, 0.5 }, DISABLED_FONT_COLOR = { 0.5, 0.5, 0.5 }, LIGHTGRAY_FONT_COLOR = { 0.6, 0.6, 0.6 },
    TOOLTIP_DEFAULT_COLOR = { 1, 1, 1 }, TOOLTIP_DEFAULT_BACKGROUND_COLOR = { 0.09, 0.09, 0.19 }, PANEL_BACKGROUND_COLOR = { 0.1, 0.1, 0.1 },
  }
  M.colors = colors
  C.C_UIColor = { GetColors = function()
    local out = {}
    for name, c in pairs(colors) do out[#out + 1] = { baseTag = name, color = { r = c[1], g = c[2], b = c[3], a = 1 } } end
    return out
  end }
  local function code(c) return ("|cff%02x%02x%02x"):format(c.r * 255, c.g * 255, c.b * 255) end
  C.C_ColorUtil = { WrapTextInColor = function(s, c) return code(c) .. s .. "|r" end, WrapTextInColorCode = function(s, hex) return "|c" .. hex .. s .. "|r" end,
    GenerateTextColorCode = function(c) return code(c):sub(3) end }
  local CLASS = {
    HUNTER = { 0.67, 0.83, 0.45 }, WARLOCK = { 0.53, 0.53, 0.93 }, PRIEST = { 1, 1, 1 }, PALADIN = { 0.96, 0.55, 0.73 }, MAGE = { 0.25, 0.78, 0.92 },
    ROGUE = { 1, 0.96, 0.41 }, DRUID = { 1, 0.49, 0.04 }, SHAMAN = { 0, 0.44, 0.87 }, WARRIOR = { 0.78, 0.61, 0.43 },
  }
  C.C_ClassColor = { GetClassColor = function(c) return G.CreateColor(unpack(CLASS[c] or { 0.6, 0.6, 0.6 })) end }
  C.C_ColorOverrides = { GetColorForQuality = function() return G.CreateColor(0.7, 0.7, 0.7, 1) end }
  C.C_TradeSkillUI = { GetProfessionSkillLineID = function(id) return id end }
  C.C_ScriptedAnimations = { GetAllScriptedAnimationEffects = function() return {} end }
  C.C_UI = { ShouldUIParentAvoidNotch = function() return false end, GetTopLeftNotchSafeRegion = function() return 0, 0, 0, 0 end }

  -- An object of the client that takes every call and does nothing.
  local function dummy() return setmetatable({}, { __index = function() return function() end end }) end
  C.C_CurveUtil = { CreateCurve = dummy, CreateColorCurve = dummy }
  C.C_DurationUtil = { CreateDuration = dummy }

  -- ---------------------------------------------------------------- names the client knows

  M.missing = {} -- functions of the client that Blizzard's code called, but that do nothing here
  local function nothing(name)
    return function()
      M.missing[name] = (M.missing[name] or 0) + 1
    end
  end
  for name in pairs(api.functions) do
    local space, fn = name:match("^([%w_]+)%.([%w_]+)$")
    if space and space:find("^C_") then
      G[space] = G[space] or {}
      G[space][fn] = C[space] and C[space][fn] or nothing(name)
    elseif not space and G[name] == nil then
      G[name] = game[name] or nothing(name)
    end
  end
  for name, fn in pairs(game) do
    assert(api.functions[name], "the real client has no " .. name)
    G[name] = fn
  end
  for space, t in pairs(C) do
    for fn in pairs(t) do assert(api.functions[space .. "." .. fn], ("the real client has no %s.%s"):format(space, fn)) end
  end
  for k, v in pairs(list("LuaEnum", true)) do G[k] = v end
  -- "ItemQualityMeta" has the limits of "ItemQuality".
  setmetatable(G.Enum, { __index = function(t, k)
    local base = k:match("^(.*)Meta$")
    if not base or not rawget(t, base) then return nil end
    local low, high, n = math.huge, -math.huge, 0
    for _, v in pairs(t[base]) do low, high, n = math.min(low, v), math.max(high, v), n + 1 end
    return { MinValue = low, MaxValue = high, NumValues = n }
  end })
  for _, name in ipairs({ "VasTransactionPurchaseResult", "StoreError" }) do G.Enum[name] = setmetatable({}, { __index = function(_, k) return k end }) end
  -- Any other color is grey, and nobody plays with a gamepad.
  setmetatable(G, { __index = function(_, k)
    if type(k) == "string" and k:find("^SmartNavigation_") then return function() end end
    if type(k) == "string" and (k:find("_COLOR$") or k:find("_COLOR_%u+$")) and rawget(G, "CreateColor") then return G.CreateColor(0.7, 0.7, 0.7, 1) end
  end })
  setfenv(assert(loadstring(slurp(lists .. "/GlobalStrings/enUS.lua"))), setmetatable({ _G = G }, { __newindex = G, __index = G }))()
  -- Only for Blizzard's own code, so it is in no list.
  G.CreateSecureDelegate = function(fn) return fn end
  G.GamepadSharedUtility, G.SMART_NAV_INPUT_DIRECTION = setmetatable({}, { __index = function() return dummy end }), {}
  M.printed = {}
  G.print = function(...)
    local out = {}
    for i = 1, select("#", ...) do out[i] = tostring((select(i, ...))) end
    M.printed[#M.printed + 1] = table.concat(out, " ")
  end
  color = function(name)
    local c = G[name]
    if type(c) ~= "table" or not c.r then error("there is no color " .. name) end
    return ("%02x%02x%02x"):format(c.r * 255, c.g * 255, c.b * 255)
  end

  run("templates")(M, api)
  run("scene")(M)

  -- ---------------------------------------------------------------- the screen

  M.width, M.height = 1365, 768
  local root = M.New("Frame", nil, "UIParent")
  M.root = root
  M.frames[1] = root
  M.data[root].level = 0
  M.data[root].strata = "MEDIUM"
  G.WorldFrame = M.New("Frame", nil, "WorldFrame")
  M.data[G.WorldFrame].level = 0
  G.UISpecialFrames, G.UIPanelWindows, G.SlashCmdList, G.StaticPopupDialogs = {}, {}, {}, {}

  -- ---------------------------------------------------------------- loading

  local GAME = { camelot = true, forever = true, mainline = true }
  M.loaded = {}
  local function allowed(rest)
    for key, values in rest:gmatch("%[(%w+)%s+([^%]]*)%]") do
      local hit, global = false, false
      for v in values:lower():gmatch("[^,%s]+") do hit, global = hit or GAME[v], global or v == "global" end
      if key == "AllowLoadGameType" and not hit or key == "ExcludeLoadGameType" and hit or key == "AllowLoadEnvironment" and not global then return false end
    end
    return true
  end
  local function clean(path)
    path = path:gsub("\\", "/")
    local out = {}
    for part in path:gmatch("[^/]+") do
      if part == ".." and out[1] and out[#out] ~= ".." then out[#out] = nil elseif part ~= "." then out[#out + 1] = part end
    end
    return (path:sub(1, 1) == "/" and "/" or "") .. table.concat(out, "/")
  end

  --- One file of an addon. `env` is what its globals are, `more` what it gets as "...".
  local function file(path, env, ...)
    local source = slurp(path)
    if not source then error("no file " .. path) end
    if path:lower():find("%.lua$") then
      local fn, err = loadstring(source:gsub("^\239\187\191", ""), "@" .. path:gsub("^.*/AddOns/", ""))
      if not fn then error(err) end
      if env then setfenv(fn, env) end
      M.Run("loading " .. path, fn, ...)
    else
      local args = { ... }
      local dir = path:match("^(.*)/")
      M.Read(M.Xml(source, path), function(inner) file(clean(dir .. "/" .. inner), env, unpack(args)) end)
    end
  end
  M.Xml = run("xml")

  --- Load an addon by its TOC file: one of Blizzard's by name, or any other by folder.
  function M.Load(name, folder, env)
    if M.loaded[name] then return true end
    folder = folder or ui .. "/Interface/AddOns/" .. name
    local toc
    for _, end_ in ipairs({ "_Camelot", "_Mainline", "_Standard", "" }) do toc = toc or slurp(("%s/%s%s.toc"):format(folder, name, end_)) end
    if not toc then return false, "MISSING" end
    M.loaded[name] = true
    local space = {}
    for row in toc:gmatch("[^\r\n]+") do
      local path, rest = row:match("^%s*([^#%s].-%.[lx][um][al])%s*(.*)$")
      if path and allowed(rest) then
        path = path:gsub("%[Family%]", "Mainline"):gsub("%[Game%]", "Camelot")
        file(clean(folder .. "/" .. path), env, name, space)
      end
    end
    return true, space
  end
  --- Only some files of an addon, for the big ones.
  function M.LoadFiles(name, files)
    local space = {}
    for _, f in ipairs(files) do file(("%s/Interface/AddOns/%s/%s"):format(ui, name, f), nil, name, space) end
  end

  --- Globals for an addon under test: `read` has the names that are nil, `made` the ones it creates.
  function M.Watch()
    local env, seen = {}, { read = {}, made = {} }
    setmetatable(env, {
      __index = function(_, k)
        local v = rawget(G, k)
        if k == "_G" then return env end
        if v == nil and M.colors[k] == nil then seen.read[k] = true end
        return v
      end,
      __newindex = function(_, k, v)
        seen.made[k] = true
        rawset(G, k, v)
      end,
    })
    return env, seen
  end

  --- Blizzard's part of the interface that this addon builds on.
  function M.Blizzard()
    for _, name in ipairs({ "Blizzard_ProjectConstants", "Blizzard_SharedXMLBase", "Blizzard_Fonts_Shared", "Blizzard_Colors", "Blizzard_Menu", "Blizzard_HelpPlate",
      "Blizzard_Narration", "Blizzard_SharedXML", "Blizzard_SharedXMLGame", "Blizzard_FrameXMLBase", "Blizzard_MoneyFrame", "Blizzard_GameTooltip",
      "Blizzard_GameMenuEsc", "Blizzard_UIParentPanelManager", "Blizzard_Settings_Shared" }) do
      local ok, why = M.Load(name)
      if not ok then error(name .. ": " .. why) end
    end
    M.LoadFiles("Blizzard_ObjectAPI", { "Mainline/UiMapPoint.lua" })
    M.LoadFiles("Blizzard_ObjectiveTracker", { "Blizzard_ObjectiveTrackerFonts.xml" })
    -- Of the minimap only the place and the size, as in Mainline/Minimap.xml and Camelot/Minimap.lua of Blizzard_Minimap.
    local cluster = G.CreateFrame("Frame", "MinimapCluster", G.UIParent)
    cluster:SetFrameStrata("LOW")
    cluster:SetSize(256, 293)
    cluster:SetPoint("TOPRIGHT")
    local map = G.CreateFrame("Frame", "Minimap", cluster)
    map:EnableMouse(true)
    map:SetSize(198, 198)
    map:SetPoint("CENTER", cluster, "TOP", 10, -156.5)
    local border = G.CreateFrame("Frame", "MinimapBackdrop", map)
    border:SetSize(253, 253)
    border:SetPoint("CENTER")
  end
  return M
end
