-- Opens the addon in a stand-in for the game client (tests/client) and uses it the way a player does.
--
--   lua5.1 tests/ui.lua <wow-ui-source> <BlizzardInterfaceResources/Resources> <test>
--   lua5.1 tests/ui.lua                      lists the tests
--
-- Every test needs a fresh client, so one call runs one test. tests/run.sh runs them all.
local here = arg[0]:match("^(.*)/[^/]*$") or "."
local ui, lists, name = arg[1], arg[2], arg[3]
local say, stop, tests, order = print, os.exit, {}, {}
local function test(id, fn)
  tests[id], order[#order + 1] = fn, id
end

local failed, checked = 0, 0
local function check(ok, what, ...)
  checked = checked + 1
  if ok then return true end
  failed = failed + 1
  if failed <= 25 then say("FAILED " .. what, ...) end
  return false
end

-- ------------------------------------------------------------------ the game

local M, ns, seen
--- Log in. `more` changes the world before that: any field of M.world, and db, char (saved settings), art, stretch, width, height.
local function login(more)
  more = more or {}
  M = dofile(here .. "/client/init.lua")(here, ui, lists)
  M.art = more.art or "plain"
  M.text.stretch = more.stretch or 1
  M.width, M.height = more.width or M.width, more.height or M.height
  for k, v in pairs(more) do
    if M.world[k] ~= nil then M.world[k] = v end
  end
  M.Blizzard()
  local env
  env, seen = M.Watch()
  WoWForeverTourDB, WoWForeverTourCharDB = more.db, more.char
  local _
  _, ns = M.Load("WoWForeverTour", here .. "/../WoWForeverTour", env)
  M.Event("ADDON_LOADED", "SomethingElse")
  M.Event("ADDON_LOADED", "WoWForeverTour")
  M.Event("PLAYER_LOGIN")
  M.Event("PLAYER_ENTERING_WORLD", true, false)
  M.Wait(3)
end

--- No error came up since the last call.
local function quiet(what)
  check(#M.errors == 0, what .. ": " .. #M.errors .. " errors", M.errors[1])
  M.errors = {}
end

--- Wait for something that is worked out in the background. That takes as long as the computer needs for it.
local function await(ready)
  local n = 0
  repeat
    M.Tick(0.02)
    n = n + 1
  until n > 8 and ready() or n > 20000
end

--- Wait until the planner is done and everything has come to rest.
local function settle()
  await(function() return not ns.busy end)
  M.Wait(0.6)
end

local function open(id)
  ns.Open(id)
  settle()
end

-- ------------------------------------------------------------------ looking at the screen

local function parentOf(o) return M.data[o].parent end
local function within(o, top)
  while o do
    if o == top then return true end
    o = parentOf(o)
  end
  return false
end

--- The part of the screen a widget is cut to by what it sits in.
local function window(o)
  local l, b, r, t = 0, 0, M.width, M.height
  local at = o
  while at do
    local d = M.data[at]
    local by = d.scroller or d.parent and M.data[d.parent].clips and d.parent
    if by then
      local L, B, R, T = M.Rect(by)
      if L then l, b, r, t = math.max(l, L), math.max(b, B), math.min(r, R), math.min(t, T) end
    end
    at = d.parent
  end
  return l, b, r, t
end

--- Where the letters of a text are.
local function ink(o)
  local l, b, r, t = M.Rect(o)
  if not l then return nil end
  local lay, s = M.Laid(o), o:GetEffectiveScale()
  local w, h = lay.w * s, lay.h * s
  local j, v = o:GetJustifyH(), o:GetJustifyV()
  local x = j == "LEFT" and l or j == "RIGHT" and r - w or (l + r - w) / 2
  local y = v == "TOP" and t - h or v == "BOTTOM" and b or (b + t - h) / 2
  return x, y, x + w, y + h
end

local function texts(top)
  local out = {}
  for _, f in ipairs(M.frames) do
    if M.Visible(f) and within(f, top) then
      for _, o in ipairs(M.data[f].regions) do
        local d = M.data[o]
        if d.class.name == "FontString" and d.shown and (d.text or "") ~= "" then out[#out + 1] = o end
      end
    end
  end
  return out
end
local function plain(o) return (M.data[o].text:gsub("|T.-|t", "$"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

--- The game makes a scroll area longer when something hangs below its end. Hidden things may count there, so they do
--- here. The bar is there exactly when there is something to scroll, and the rows never lie under it.
local function ends(what, top)
  for _, f in ipairs(M.frames) do
    local s = M.data[f].scroller
    if s and M.Visible(f) and within(f, top) then
      local _, bottom, right = M.Rect(f)
      local function down(o)
        local _, b, _, t = M.Rect(o)
        local d = M.data[o]
        if d.class.name == "FontString" and (d.text or "") == "" then b = t end
        check(not b or b > bottom - 0.5, what .. ": below the end of the list", M.Name(o), d.text, bottom - (b or 0))
        for _, list in ipairs({ d.regions or {}, d.children or {} }) do
          for _, q in ipairs(list) do down(q) end
        end
      end
      down(f)
      local bar = s.ScrollBar
      check(bar:IsShown() == (s:GetVerticalScrollRange() > 0.5), what .. ": the scroll bar", s:GetVerticalScrollRange())
      check(not bar:IsShown() or M.Rect(bar) > right - 1, what .. ": the scroll bar is on the rows")
    end
  end
end

--- Everything has its place: no text is cut off, runs into another one or leaves its window.
local function look(what, top)
  ends(what, top)
  local list = {}
  for _, o in ipairs(texts(top)) do
    local l, b, r, t = ink(o)
    if check(l, what .. ": a text without a place", plain(o)) then
      local L, B, R, T = window(o)
      if r > L and l < R and t > B + 1 and b < T - 1 then
        check(not M.Laid(o).cut, what .. ": cut off", plain(o))
        -- Numbers may leave a map that is zoomed in.
        check(l > L - 1 and r < R + 1 or parentOf(o).no == o, what .. ": sticks out at the side", plain(o), l - L, R - r)
        list[#list + 1] = { o, l, math.max(b, B), r, math.min(t, T) }
      end
    end
  end
  for i = 1, #list - 1 do
    for j = i + 1, #list do
      local p, q = list[i], list[j]
      local w, h = math.min(p[4], q[4]) - math.max(p[2], q[2]), math.min(p[5], q[5]) - math.max(p[3], q[3])
      -- And they may lie under its button then.
      local under = parentOf(p[1]).no == p[1] and plain(q[1]) == "Whole route" or parentOf(q[1]).no == q[1] and plain(p[1]) == "Whole route"
      if w > 1.5 and h > 2 and not under then check(false, what .. ": two texts in one place", plain(p[1]), plain(q[1]), w, h) end
    end
  end
  local L, B, R, T = M.Rect(top)
  for _, q in ipairs(list) do check(q[2] > L - 1 and q[4] < R + 1 and q[3] > B - 1 and q[5] < T + 1, what .. ": outside the window", plain(q[1])) end
end

-- ------------------------------------------------------------------ using it

--- Everything that can be clicked, from the top left to the bottom right.
local function targets(top)
  local out = {}
  for _, f in ipairs(M.frames) do
    local d = M.data[f]
    if f ~= top and M.Visible(f) and within(f, top) and (d.scripts.OnClick or d.scripts.OnMouseDown or d.scripts.OnMouseUp or d.class.is.EditBox) and not d.disabled then
      out[#out + 1] = f
    end
  end
  return out
end

--- Scroll so that a widget can be seen. False if that is not possible.
local function reveal(o)
  local at = o
  while at do
    local s = M.data[at].scroller
    if s and s.child then
      local _, b, _, t = M.Rect(o)
      local _, B, _, T = M.Rect(s)
      local k = s:GetEffectiveScale()
      if t > T then s:SetVerticalScroll(s:GetVerticalScroll() - (t - T) / k) elseif b < B then
        s:SetVerticalScroll(math.min(s:GetVerticalScrollRange(), s:GetVerticalScroll() + (B - b) / k))
      end
    end
    at = parentOf(at)
  end
  local x, y = M.Middle(o)
  if not x then return false end
  local l, b, r, t = window(o)
  return x > l and x < r and y > b and y < t
end

--- Move the mouse to a widget and click it. It must not be hidden behind something else.
local function click(o, button, what)
  if not check(o, (what or "") .. ": nothing to click") then return false end
  if not reveal(o) then return check(false, (what or "") .. ": can't be reached", M.Name(o)) end
  local x, y = M.Middle(o)
  local on = M.At(x, y, "mouse")
  if not check(on and within(on, o), (what or "") .. ": something covers it", M.Name(o), on and M.Name(on)) then return false end
  M.Hover(o)
  M.Press(o, button)
  return true
end

--- The first visible widget with this text on it, or with one that belongs to it.
local function find(text, top)
  for _, f in ipairs(M.frames) do
    if M.Visible(f) and within(f, top or M.root) then
      local d = M.data[f]
      if d.label and d.label:GetText() == text then return f end
      for _, r in ipairs(d.regions) do
        if M.data[r].class.name == "FontString" and M.data[r].shown and M.data[r].text and plain(r) == text then return f end
      end
    end
  end
end

--- What the open menu offers: { text, frame }.
local function menu()
  local top = Menu.GetManager():GetOpenMenu()
  local out = {}
  if not top then return out end
  for _, f in ipairs(M.frames) do
    if M.Visible(f) and within(f, top) and M.data[f].scripts.OnMouseDown and f.fontString then
      out[#out + 1] = { text = plain(f.fontString), frame = f }
    end
  end
  return out, top
end
local function choose(text, what)
  local _, top = menu()
  -- A long menu only has frames for what can be seen: look at it page by page.
  for page = -1, 10 do
    if top and page >= 0 then
      top.ScrollBox:FullUpdate(true)
      top.ScrollBox:SetScrollPercentage(page / 10)
      M.Tick(0.02)
    end
    for _, q in ipairs((menu())) do
      local _, y = M.Middle(q.frame)
      local _, b, _, t = window(q.frame)
      if q.text == text and y > b and y < t then return click(q.frame, "LeftButton", what or text) end
    end
  end
  return check(false, (what or "menu") .. ": no entry", text)
end
local function shut()
  if Menu.GetManager():GetOpenMenu() then Menu.GetManager():CloseMenus() end
  M.Tick(0.05)
end

local function near(a, b, d) return math.abs(a - b) <= d end

-- ------------------------------------------------------------------ the tests: how it looks

local TABS = { "tour", "dungeons", "reals", "gold", "options" }

local GLOW = 131 -- the art of a picked row has a glow that ends here, seen from its left
--- The game stretches its art with a row. Its border must not get thicker with that, or run through the words, and the
--- light must be the same from left to right. `on` is what the art of a picked row has at the end of its name, "" is for
--- every row.
local function framed(what, on)
  local art, count = M.Atlas("common-button-list-mid" .. on), 0
  --- The part of the art that a texture shows, in pixels: left, right, top, bottom.
  local function part(o)
    local c, W, H = M.data[o].coords, art.width, art.height
    if M.data[o].file ~= art.file or not c then return end
    local u, v = W / (art.rightTexCoord - art.leftTexCoord), H / (art.bottomTexCoord - art.topTexCoord)
    local l, r = (c[1] - art.leftTexCoord) * u, (c[2] - art.leftTexCoord) * u
    local t, b = (c[3] - art.topTexCoord) * v, (c[4] - art.topTexCoord) * v
    if math.min(l, r) > -0.01 and math.max(l, r) < W + 0.01 and t > -0.01 and b < H + 0.01 then return math.min(l, r), math.max(l, r), t, b end
  end
  for _, f in ipairs(M.frames) do
    local parts, light = {}, nil
    for _, o in ipairs(M.Visible(f) and M.data[f].regions or {}) do
      local d = M.data[o]
      if d.shown and d.layer ~= "HIGHLIGHT" then
        if part(o) then parts[#parts + 1] = o end
        if d.fill and d.blend == "ADD" then light = o end
      end
    end
    if parts[1] then
      count = count + 1
      local k, area = f:GetEffectiveScale(), 0
      local L, B, R, T = M.Rect(f)
      for _, o in ipairs(parts) do
        local l, b, r, t = M.Rect(o)
        local x0, x1, y0, y1 = part(o)
        check(x0 > 5 and x1 < art.width - 5 or near(r - l, (x1 - x0) * k, 0.01), what .. ": a border that is stretched in width", r - l)
        check(y0 > 5 and y1 < art.height - 5 or near(t - b, (y1 - y0) * k, 0.01), what .. ": a border that is stretched in height", t - b)
        check(on == "" or x0 > GLOW, what .. ": a part with the glow in it", x0)
        area = area + (r - l) * (t - b)
      end
      check(near(area, (R - L) * (T - B), 0.1), what .. ": the art fills the row", area)
      if on ~= "" then
        local l, b, r, t = M.Rect(light)
        check(near(l - L, 4 * k, 0.01) and near(R - r, 4 * k, 0.01) and near(b - B, 4 * k, 0.01) and near(T - t, 4 * k, 0.01), what .. ": the light is inside the frame", l)
      end
      for _, o in ipairs(texts(f)) do
        local l, b, r, t = ink(o)
        check(l > L + 6 * k and r < R - 6 * k and b > B + 6 * k and t < T - 5 * k, what .. ": words on the border", plain(o), l - L, B - b, R - r, T - t)
      end
    end
  end
  return count
end

--- Every tab, every dungeon and every boss, with nothing cut off or on top of something else.
local function layout(more)
  return function()
    login(more)
    quiet("login")
    SlashCmdList.WOWFOREVERTOUR("")
    settle()
    local W = WoWForeverTourFrame
    for _, id in ipairs(TABS) do
      open(id)
      look(id, W)
      if more.art == "c60" and (id == "tour" or id == "dungeons" or id == "reals") then check(framed(id, "") > 5, id .. ": rows") end
      quiet(id)
    end
    for _, w in ipairs(ns.Data.wings) do
      ns.OpenWing(w.id)
      settle()
      look(w.id, W)
      for i = 1, #ns.plan.runs[w.id].steps do
        ns.OpenWing(w.id, i)
        settle()
        look(w.id .. " step " .. i, W)
        if more.art == "c60" then check(framed(w.id .. " step " .. i, "-selected") == 2, w.id .. ": the dungeon and the boss are picked") end
      end
      click(find("Notes"))
      settle()
      look(w.id .. " notes", W)
      quiet(w.id)
    end
  end
end
test("horde", layout({}))
test("alliance", layout({ faction = "Alliance", class = "PALADIN", bind = "Stormwind" }))
test("forever-art", layout({ art = "c60" }))
test("wide-font", layout({ stretch = 1.1 }))

-- ------------------------------------------------------------------ the tests: how it works

--- Click everything on a tab, with both buttons. Nothing may be covered, and nothing may fail.
for _, id in ipairs(TABS) do
  test("click-" .. id, function()
    login()
    open(id)
    M.Wait(1)
    settle()
    local W = WoWForeverTourFrame
    for _, f in ipairs(targets(W)) do
      for _, button in ipairs({ "LeftButton", "RightButton" }) do
        -- After a click on the map, some of its numbers are out of sight.
        if f ~= W.CloseButton and M.Visible(f) and (reveal(f) or not f.tick) then
          click(f, button, id)
          M.Tick(0.05)
          quiet(id .. " " .. button .. " " .. M.Name(f))
          shut()
          if M.focus then M.focus:ClearFocus() end
          check(W:IsShown(), id .. ": the window stays open", M.Name(f))
          open(id)
          quiet(id .. " after " .. M.Name(f))
        end
      end
    end
    look(id .. " after all clicks", W)
  end)
end

--- The mouse lights up a row a little. A picked row looks the same with it and without it.
test("rows", function()
  login({ art = "c60" })
  open("dungeons")
  ns.OpenWing("scholo", 3)
  settle()
  local function light(f)
    local all = 0
    for _, q in ipairs(M.Scene(f)) do
      if q.add then all = all + q.alpha end
    end
    return all
  end
  local picked, other = 0, 0
  for _, f in ipairs(M.frames) do
    if M.Visible(f) and f.Pick then
      M.Hover(nil)
      local calm = light(f)
      M.Hover(f)
      if calm > 0 then
        picked = picked + 1
        check(near(light(f), calm, 0.01), "a picked row stays as it is", calm, light(f))
      else
        other = other + 1
        check(light(f) > 0, "the mouse lights up a row", light(f))
      end
    end
  end
  M.Hover(nil)
  check(picked == 2 and other > 10, "the dungeon and the boss are picked", picked, other)
  quiet("rows")
end)

test("tour-tab", function()
  login({ class = "MAGE" })
  open("tour")
  local W, me = WoWForeverTourFrame, ns.me
  check(me.cfg.faction == "H" and me.cfg.group[1].cls == "mage", "you are the first of the five", me.cfg.group[1].cls)
  check(#ns.plan.stops == 7 and ns.plan.reals == 91, "every Real", #ns.plan.stops, ns.plan.reals)

  -- Goal and time.
  click(find("Every Real", W))
  choose("Most gold")
  settle()
  check(me.cfg.goal == "gold" and ns.plan.cfg.goal == "gold", "goal", me.cfg.goal)
  local slider
  for _, f in ipairs(M.frames) do
    if M.Visible(f) and f.Slider and f.Back and f.Forward then slider = f end
  end
  check(slider ~= nil, "the slider is there")
  M.SetValue(slider.Slider, 2.2, true)
  settle()
  check(me.cfg.hours == 2 and ns.plan.sec <= 2 * 3600, "two hours", me.cfg.hours, ns.plan.sec)
  click(slider.Forward)
  settle()
  check(me.cfg.hours == 2.5, "the arrow adds half an hour", me.cfg.hours)
  M.SetValue(slider.Slider, 1, true)
  me.cfg.pace = 1
  ns.Set("off", { sht = true, dme = true, dmn = true, ubrs = true })
  settle()
  look("short time", W)
  M.SetValue(slider.Slider, 13, true)
  settle()
  look("long time", W)

  -- Speed and start.
  click(find("Average", W))
  choose("Fast")
  settle()
  check(me.cfg.pace == 0.65, "pace", me.cfg.pace)
  click(find("Now", W))
  choose("7:30 pm")
  settle()
  check(me.clock == 19 * 60 + 30, "start at half past seven", me.clock)
  check(find("7:30 pm", W), "the start shows in the list")
  M.world.cvars.timeMgrUseMilitaryTime = "1"
  open("dungeons")
  open("tour")
  check(find("19:30", W), "24 hours if the clock of the game shows them")
  M.world.cvars.timeMgrUseMilitaryTime = "0"

  -- The five.
  local icons = {}
  for _, f in ipairs(targets(W)) do
    if f.slow and f.edge then icons[#icons + 1] = f end
  end
  check(#icons == 5, "five players", #icons)
  click(icons[4])
  choose("Druid")
  settle()
  check(me.cfg.group[4].cls == "druid" and ns.plan.cfg.group[4].cls == "druid", "a druid instead", me.cfg.group[4].cls)
  shut()
  click(icons[4])
  choose("100% mount")
  settle()
  check(me.cfg.group[4].mount == 60, "a slow mount", me.cfg.group[4].mount)
  shut()
  quiet("group")
  look("group", W)

  -- What the class is good for.
  M.Hover(icons[1])
  await(function() return ns.plan.roles end)
  local lines = {}
  for i, q in ipairs(M.data[GameTooltip].tip) do lines[i] = q.left end
  check(GameTooltip:IsShown() and #lines >= 5, "the tooltip tells what a mage saves", table.concat(lines, " / "))
  M.Hover(nil)
  check(not GameTooltip:IsShown(), "the tooltip goes away")
  quiet("roles")

  -- Leave a dungeon out and take it back.
  ns.Defaults()
  settle()
  local function row(id)
    for _, f in ipairs(M.frames) do
      if f.wing == id and f.pay and M.Visible(f) then return f end
    end
  end
  click(row("st"), "RightButton")
  choose("Leave it out of the tour")
  settle()
  shut()
  check(me.cfg.off.st and not row("st") and ns.plan.reals == 85, "Sunken Temple left out", ns.plan.reals)
  click(find("Put back", W))
  settle()
  check(not me.cfg.off.st and row("st") and ns.plan.reals == 91, "and put back", ns.plan.reals)
  click(row("st"), "RightButton")
  choose("Everything looted today")
  settle()
  shut()
  check(ns.Progress(ns.Wing("st")) == 6 and select(1, ns.Today()) == 6, "everything looted", (ns.Today()))
  check(WoWForeverTourTracker and WoWForeverTourTracker:IsShown(), "the tracker starts by itself")
  look("one dungeon done", W)
  click(row("st"), "RightButton")
  choose("Everything looted today")
  settle()
  shut()
  check(ns.Progress(ns.Wing("st")) == 0, "and nothing again")
  click(row("st"), "RightButton")
  choose("Set a waypoint")
  shut()
  check(M.world.waypoint and M.world.waypoint[1] == ns.Wing("st").way.map, "waypoint")
  click(row("st"), "RightButton")
  choose("Show the route")
  settle()
  check(find("Sunken Temple", W) and find("Atal'alarion", W), "the route opens")
  quiet("menu")

  -- Nothing to plan.
  open("tour")
  local off = {}
  for _, w in ipairs(ns.Data.wings) do off[w.id] = true end
  ns.Set("off", off)
  settle()
  check(ns.plan.empty == "nothing" and #ns.plan.stops == 0, "nothing left", ns.plan.empty)
  for _, id in ipairs(TABS) do
    open(id)
    look("empty " .. id, W)
    quiet("empty " .. id)
  end
  off.brd = nil
  me.cfg.goal, me.cfg.pace, me.cfg.off = "reals", 2, off
  ns.Set("hours", 1)
  open("tour")
  check(ns.plan.empty == "short", "too short", ns.plan.empty)
  for _, id in ipairs(TABS) do
    open(id)
    look("short " .. id, W)
    quiet("short " .. id)
  end
end)

--- The pictures of the continents fill their place, and every stop sits where the game says that it is.
for _, q in ipairs({
  { "classic", {} },
  { "large", { picture = { 3840, 2560 } } }, -- like most maps of today
  { "moved", { picture = { 2004, 1336 }, lands = { [1414] = { 1, 14100, 19500, 28000, 42000 }, [1415] = { 0, 11176.3, 18172, 27149.7, 40741.2 } } } },
}) do
  test("map-" .. q[1], function()
    login(q[2])
    open("tour")
    local W, T = WoWForeverTourFrame, ns.Data.travel
    local on = {} -- for each continent the corners of its picture on the screen
    for c, name in pairs({ [1] = "Kalimdor", [0] = "Azeroth" }) do
      local tiles = {}
      for _, f in ipairs(M.frames) do
        for _, o in ipairs(M.data[f].regions) do
          local no = tostring(M.data[o].file or ""):match("WorldMap\\" .. name .. "\\" .. name .. "(%d+)$")
          if no and within(f, W) then tiles[tonumber(no)] = o end
        end
      end
      local wide, tall = unpack(M.world.picture)
      local cols, rows = math.ceil(wide / 256), math.ceil(tall / 256)
      if not check(#tiles == cols * rows, name .. ": all tiles", #tiles) then return end
      local canvas = parentOf(tiles[1])
      local L, B, R, U = M.Rect(canvas)
      local l, _, _, t = M.Rect(tiles[1])
      local _, b, r = M.Rect(tiles[#tiles])
      -- The last tiles are only partly filled.
      check(near(l, L, 0.1) and near(t, U, 0.1), name .. ": the first tile", l, L, t, U)
      check(near(r, L + (R - L) * cols * 256 / wide, 0.1) and near(b, U - (U - B) * rows * 256 / tall, 0.1), name .. ": the last tile", r, b)
      on[c] = { L, U, R - L, U - B, { window(tiles[1]) } }
    end
    local count = 0
    for _, f in ipairs(M.frames) do
      if f.stop and f.no and M.Visible(f) and within(f, W) then
        local s = ns.plan.stops[f.stop].stop
        local at = T.hubs[s.entry] or T.doors[s.entry]
        local land, p = M.world.lands[at.c == 1 and 1414 or 1415], on[at.c]
        local x, y = M.Middle(f)
        local X, Y = p[1] + (land[3] - at.y) / land[5] * p[3], p[2] - (land[2] - at.x) / land[4] * p[4]
        check(near(x, X, 0.5) and near(y, Y, 0.5), "stop " .. f.stop .. " is where it belongs", x, X, y, Y)
        local l, b, r, t = unpack(p[5])
        check(x > l + 5 and x < r - 5 and y > b + 5 and y < t - 5, "and it is in sight", x, y)
        count = count + 1
      end
    end
    check(count == #ns.plan.stops, "every stop has a pin", count)
    look("tour", W)
    quiet("map")
  end)
end

test("dungeon-tab", function()
  login()
  open("dungeons")
  local W, me = WoWForeverTourFrame, ns.me
  local function steps()
    local out = {}
    for _, f in ipairs(M.frames) do
      if f.pin and f.box and M.Visible(f) then out[#out + 1] = f end
    end
    return out
  end
  click(find("LBRS", W))
  settle()
  check(find("Lower Blackrock Spire", W) and #steps() == 9, "LBRS has nine stops", #steps())
  -- Open a boss, close it again.
  click(steps()[5])
  settle()
  local urok = steps()[5]
  check(urok:GetHeight() > 60 and find("Whole route", W), "Urok Doomhowl is open", urok:GetHeight())
  local link
  for _, f in ipairs(targets(urok)) do
    if f.Set then link = f end
  end
  check(link and link.text:GetText():find("^Leave out, saves"), "he can be left out", link and link.text:GetText())
  click(link)
  settle()
  check(me.cfg.no["lbrs:" .. ns.Wing("lbrs").steps[5].group], "he is left out")
  check(find("Left out on this run", W) and #steps() == 8, "and moves to the end of the list", #steps())
  look("left out", W)
  click(find("Put back", W))
  settle()
  check(next(me.cfg.no) == nil and #steps() == 9, "and comes back")
  click(find("Whole route", W) or steps()[1])
  settle()
  -- Tick a boss.
  click(steps()[1].box)
  settle()
  check(ns.Looted("lbrs", ns.Wing("lbrs").steps[1].i) and (ns.Today()) == 1, "ticked by hand")
  look("ticked", W)
  click(steps()[1].box)
  settle()
  check((ns.Today()) == 0, "and not any more")
  -- The map.
  local pins, map = {}, nil
  for _, f in ipairs(M.frames) do
    if f.art and f.no and f.tick and M.Visible(f) then pins[#pins + 1] = f end
    if M.Visible(f) and f.Draw and M.data[f].class.name == "Frame" and M.data[f].children[2] and M.data[f].children[2] ~= f.edge then map = f end
  end
  check(#pins == 9, "nine numbers on the map", #pins)
  click(pins[3])
  settle()
  check(steps()[3]:GetHeight() > 50, "a click on the map opens the boss")
  local cut
  for _, f in ipairs(M.frames) do
    if M.Visible(f) and M.data[f].scripts.OnMouseWheel and within(f, map) then cut = f end
  end
  for _ = 1, 9 do
    M.Call(cut, "OnMouseWheel", 1)
    M.Wait(0.6)
  end
  look("zoomed in", W)
  for _ = 1, 18 do
    M.Call(cut, "OnMouseWheel", -1)
    M.Wait(0.6)
  end
  look("zoomed out", W)
  local x, y = M.Middle(cut)
  M.mouse = { x, y }
  M.Call(cut, "OnMouseDown", "LeftButton")
  M.mouse = { x + 80, y - 50 }
  M.Tick(0.02)
  M.Call(cut, "OnMouseUp", "LeftButton")
  look("dragged", W)
  quiet("map")
  -- Links between dungeons.
  local saw
  for _, w in ipairs(ns.Data.wings) do
    if w.see then
      saw = w
      ns.OpenWing(w.id)
      settle()
      click(find("Show the stop in " .. ns.Wing(w.see.wing).short, W))
      settle()
      check(find(ns.Wing(w.see.wing).name, W), "the link of " .. w.id)
    end
  end
  check(saw ~= nil, "some dungeon has a link to another one")
  -- Left out of the tour.
  ns.SetOff("scholo", true)
  ns.OpenWing("scholo")
  settle()
  local said
  for _, o in ipairs(texts(W)) do said = said or plain(o):find("Not on your tour: you left it out", 1, true) and o end
  check(said, "it says that it is not on the tour")
  look("not on the tour", W)
  quiet("dungeons")
end)

test("reals-tab", function()
  login({ held = 150 })
  open("reals")
  local W = WoWForeverTourFrame
  await(function() return ns.curves end)
  settle()
  check(ns.curves and #ns.curves.reals > 20, "the curves are there")
  check(find("150 of 165", W) and find("0 of 91", W), "both bars")
  check(find("91 bosses pay 91 Reals a day. Green is what you looted today.", W) == nil, "the count is not the same as the Reals")
  M.world.held = 160
  M.Event("CURRENCY_DISPLAY_UPDATE", ns.REAL, 160, 10)
  settle()
  check(find("160 of 165", W), "the purse follows")
  ns.SetLooted("brd", ns.Wing("brd").steps[1].i, true)
  settle()
  check(find("1 of 91", W), "one looted")
  look("one looted", W)
  click(find("Start over", W))
  settle()
  check(find("0 of 91", W) and next(ns.me.looted) == nil, "start over")
  click(find("Booty Bay, set a waypoint", W))
  check(M.world.waypoint and M.world.waypoint[1] == 1434, "the way to Pix Xizzix")
  M.world.held = 0
  open("tour")
  check(not find("You pass", W), "no warning with an empty purse")
  M.world.held = 100
  M.Event("CURRENCY_DISPLAY_UPDATE", ns.REAL, 100, 100)
  settle()
  local warned
  for _, o in ipairs(texts(W)) do warned = warned or plain(o):find("You pass 165 Reals at", 1, true) end
  check(warned, "a warning before the limit")
  look("warning", W)
  quiet("reals")
end)

--- Guides don't agree about the most Reals you can hold. The game knows it.
test("reals-cap", function()
  login({ held = 200, cap = 250 })
  open("reals")
  local W = WoWForeverTourFrame
  check(find("200 of 250", W), "the limit of the game")
  check(find("Yes. You can hold 250 Reals, and what you loot above that is lost.", W), "also in the rules")
  look("reals", W)
  open("tour")
  local warned
  for _, o in ipairs(texts(W)) do warned = warned or plain(o):find("You pass 250 Reals at [%w ]+%. You can't hold more, so spend some first") end
  check(warned, "a warning before it")
  look("tour", W)
  C_CurrencyInfo.GetCurrencyInfo = function() end
  open("reals")
  check(find("0 of 165", W), "the game doesn't know the currency", ns.Held(), ns.Cap())
  quiet("cap")
end)

test("gold-tab", function()
  login()
  open("gold")
  await(function() return ns.curves end)
  settle()
  local W, db = WoWForeverTourFrame, ns.db
  local function boxes()
    local out = {}
    for _, f in ipairs(targets(W)) do
      if M.data[f].class.is.EditBox then out[#out + 1] = f end
    end
    return out
  end
  local function type_(box, text)
    if not reveal(box) then check(false, "a box out of reach") end
    M.Press(box)
    M.Edit(box, text, true)
    M.Call(box, "OnEnterPressed")
    settle()
  end
  -- The chart.
  local bars = {}
  for _, f in ipairs(targets(W)) do
    if f.fill and f.hours then bars[#bars + 1] = f end
  end
  check(#bars > 15, "bars for every half hour", #bars)
  M.Hover(bars[8])
  check(GameTooltip:IsShown(), "a bar explains itself")
  click(bars[8])
  settle()
  check(ns.me.cfg.goal == "gold" and ns.me.cfg.hours == bars[8].hours, "a click plans it", ns.me.cfg.hours)
  click(find("Show Reals", W))
  settle()
  check(find("Most Reals, by how long you play", W), "the other chart")
  look("Reals", W)
  -- Prices.
  local all = boxes()
  local minute, good
  for _, b in ipairs(all) do
    local up = parentOf(b)
    if up.gold and up.reals then minute = minute or b
    elseif M.data[up].scripts.OnClick == nil and up:GetWidth() < 430 and up:GetHeight() < 40 then good = good or b
    end
  end
  check(minute and good, "boxes for minutes and prices")
  local id, before = parentOf(minute).wing, tonumber(minute:GetText())
  type_(minute, tostring(before + 11))
  check(db.mine[id] == before + 11, "own minutes", db.mine[id])
  local found
  for _, b in ipairs(boxes()) do
    if parentOf(b).wing == id then found = b end
  end
  check(found and tonumber(found:GetText()) == before + 11, "they stay in the box", found and found:GetText())
  type_(found, "2")
  check(db.mine[id] == nil, "two minutes are not possible", db.mine[id])
  type_(found, "abc")
  check(db.mine[id] == nil and tonumber(found:GetText()) == before, "letters are no minutes", found:GetText())
  type_(good, "12,5")
  local key = next(db.market)
  check(key and db.market[key] == 12.5, "a price with a comma", key and db.market[key])
  type_(good, "")
  check(next(db.market) == nil, "an empty box is the default again")
  type_(good, "33")
  click(find("Forget my prices and minutes", W))
  settle()
  check(next(db.market) == nil and next(db.mine) == nil, "forget everything")
  check(not find("Forget my prices and minutes", W), "then there is nothing to forget")
  -- What a Real is worth.
  check(not find("Use", W), "without prices there is nothing to use")
  for _, b in ipairs(boxes()) do
    if b:GetText() == "" then type_(b, "40") end
  end
  check(next(db.shop), "prices for what Pix Xizzix sells")
  look("shop prices", W)
  click(find("Use", W))
  settle()
  check(db.realGold ~= ns.Planner.DEFAULTS.realGold and near(ns.plan.cfg.realGold, db.realGold, 1e-9), "the price of a Real", db.realGold)
  look("own price", W)
  db.farm = 5000
  ns.Fire("settings")
  settle()
  look("farming wins", W)
  db.farm = 1
  ns.Fire("settings")
  settle()
  look("the tour wins", W)
  quiet("gold")
end)

test("options-tab", function()
  login({ party = { "PRIEST", "ROGUE", "MAGE", "DRUID" } })
  open("options")
  local W, me = WoWForeverTourFrame, ns.me
  -- Every check box changes something and changes it back.
  local n = 0
  for _, f in ipairs(targets(W)) do
    if M.data[f].class.name == "CheckButton" then
      local before, label = f:GetChecked(), plain(f.label)
      local was = ns.Planner.Key(me.cfg) .. tostring(me.party) .. tostring(ns.db.tracker) .. tostring(ns.db.lockTracker) .. tostring(ns.db.button)
      click(f, "LeftButton", label)
      settle()
      local now = ns.Planner.Key(me.cfg) .. tostring(me.party) .. tostring(ns.db.tracker) .. tostring(ns.db.lockTracker) .. tostring(ns.db.button)
      check(f:GetChecked() == not before and now ~= was, "check box", label)
      click(f, "LeftButton", label)
      settle()
      n = n + 1
      check(f:GetChecked() == before, "and back", label)
    end
  end
  check(n == 26, "all check boxes", n)
  -- Dropdowns.
  local function pick(from, to, test_)
    local d
    for _, f in ipairs(M.frames) do
      if M.Visible(f) and f.GenerateMenu and f.Text and f.Text:GetText() == from then d = f end
    end
    if not check(d, "no dropdown shows " .. from) then return end
    click(d, "LeftButton", from)
    choose(to)
    settle()
    shut()
    check(test_(), "dropdown", from, to)
    check(d.Text:GetText() == to, "it shows the choice", d.Text:GetText(), to)
    look(to, W)
  end
  pick("Orgrimmar", "Undercity", function() return me.cfg.start == "undercity" and ns.plan.start == "undercity" end)
  pick("Undercity", "At the first dungeon", function() return me.cfg.start == "door" end)
  open("tour")
  look("start at the door", W)
  open("options")
  pick("Best inn for the tour", "Gadgetzan", function() return me.cfg.bind == "gadgetzan" and ns.plan.bind == "gadgetzan" end)
  open("tour")
  look("own inn", W)
  open("options")
  pick("None", ns.Data.weekly[1].n, function() return me.cfg.weekly == ns.Data.weekly[1].id end)
  pick("Average", "Solid", function() return me.cfg.pace == 0.8 end)
  quiet("dropdowns")
  -- The party.
  click(find("Ask party", W))
  settle()
  local names = {}
  for i, m in ipairs(me.cfg.group) do names[i] = m.cls end
  check(table.concat(names, " ") == "warrior priest rogue mage druid", "the party", table.concat(names, " "))
  M.printed = {}
  click(find("Ask party", W))
  check(#M.printed == 1, "it says that nothing changed")
  -- Items.
  M.world.items[13704] = 1
  open("tour")
  open("options")
  check(find("you have it", W), "the key in your bags")
  look("key", W)
  click(find("Defaults", W))
  settle()
  check(me.cfg.pace == 1 and me.cfg.start == "" and me.cfg.group[3].cls == "rogue", "defaults keep the group")
  quiet("options")
end)

-- ------------------------------------------------------------------ the tests: what happens in the game

--- Walk into a dungeon, or out of it.
local function enter(id)
  local w = id and ns.Wing(id)
  M.world.instance = w and { w.name, "party", 1, "Normal", w.size, 0, false, w.instance, w.size } or { "", "none", 0, "", 5, 0, false, 0, 0 }
  M.Event("ZONE_CHANGED_NEW_AREA")
  M.Wait(0.3)
end
local function guid(npc) return ("Creature-0-3110-289-2817-%d-000075EE3A"):format(npc) end

--- Reals come into the purse.
local function pay(n)
  M.world.held = M.world.held + n
  M.Event("CURRENCY_DISPLAY_UPDATE", ns.REAL, M.world.held, n)
end

test("loot", function()
  login()
  open("tour")
  local W, me = WoWForeverTourFrame, ns.me
  -- Every boss that pays gets his tick by himself, in his own dungeon only.
  local other = { lbrs = "brd", ubrs = "brd" }
  for _, w in ipairs(ns.Data.wings) do
    for _, s in ipairs(w.steps) do
      if s.r > 0 then
        local name_ = w.id .. " " .. s.n
        if s.enc and s.enc[1] then
          enter(other[w.id] or "ubrs")
          M.Event("BOSS_KILL", s.enc[1], s.n)
          check(not ns.Looted(w.id, s.i), "not in another dungeon", name_)
          enter(w.id)
          M.Event("ENCOUNTER_END", s.enc[1], s.n, 1, 5, 0)
          check(not ns.Looted(w.id, s.i), "a wipe is no kill", name_)
          for _, event in ipairs({ "ENCOUNTER_END", "BOSS_KILL" }) do
            ns.SetLooted(w.id, s.i, false)
            for i, id in ipairs(s.enc) do
              if not s.all or i % 2 == 1 then M.Event(event, id, s.n, 1, 5, 1) end
            end
            check(not ns.Looted(w.id, s.i), "dead, but his Real is still in the corpse", name_)
            pay(s.r)
            check(ns.Looted(w.id, s.i), "by the Real after " .. event, name_)
          end
          ns.SetLooted(w.id, s.i, false)
        end
        if s.npc and s.npc[1] then
          enter(w.id)
          M.Event("UNIT_DIED", guid(s.npc[1]))
          if s.all and #s.npc > 1 then
            check(not ns.Looted(w.id, s.i), "one of several is not enough", name_)
            for i = 2, #s.npc do M.Event("UNIT_DIED", guid(s.npc[i])) end
          end
          check(not ns.Looted(w.id, s.i), "the mob is dead, the Real is not here", name_)
          pay(s.r)
          check(ns.Looted(w.id, s.i), "by the mob", name_)
          ns.SetLooted(w.id, s.i, false)
          M.world.loot = {}
          for i, npc in ipairs(s.npc) do M.world.loot[i] = guid(npc) end
          M.Event("LOOT_OPENED", true, false)
          check(not ns.Looted(w.id, s.i), "a look at the loot is not enough", name_)
          pay(s.r)
          check(ns.Looted(w.id, s.i), "by the loot", name_)
          M.world.loot = {}
          ns.SetLooted(w.id, s.i, false)
        end
        check(s.enc and s.enc[1] or s.npc and s.npc[1], "nothing tells that this one is dead", name_)
      end
    end
  end
  check((ns.Today()) == 0, "all unticked again")
  -- What the game keeps secret.
  enter("brd")
  M.Event("UNIT_DIED", M.Secret(guid(9016)))
  M.Event("PARTY_KILL", M.Secret("a"), M.Secret(guid(9016)))
  M.world.loot = { M.Secret(guid(9016)) }
  M.Event("LOOT_OPENED", true, false)
  M.world.loot = {}
  M.Event("UNIT_DIED", nil)
  M.Event("UNIT_DIED", "Player-1-00000001")
  M.Event("UNIT_DIED", "GameObject-0-3110-289-2817-181083-000075EE3A")
  check((ns.Today()) == 0, "secret kills stay unknown")
  quiet("kills")
  -- Two bosses and some others in one heap, looted at once.
  local brd = ns.Wing("brd")
  local two = {}
  for _, s in ipairs(brd.steps) do
    if s.r > 0 and s.npc and not s.all and #two < 2 then two[#two + 1] = s end
  end
  M.world.loot = { { guid(8901), guid(two[1].npc[1]), guid(two[2].npc[1]) }, guid(8902) }
  M.Event("LOOT_OPENED", true, false)
  M.world.loot = {}
  check((ns.Today()) == 0, "not before the Reals are here")
  pay(two[1].r + two[2].r)
  check(ns.Looted("brd", two[1].i) and ns.Looted("brd", two[2].i), "everything in the heap counts")
  for _, s in ipairs(two) do ns.SetLooted("brd", s.i, false) end

  -- The first corpse stays closed: the Real is from the second one.
  local a, b = two[1], two[2]
  local function die(s) M.Event("UNIT_DIED", guid(s.npc[1])) end
  local function open_(s)
    M.world.loot = { guid(s.npc[1]) }
    M.Event("LOOT_OPENED", true, false)
    M.world.loot = {}
  end
  die(a) die(b)
  pay(b.r)
  check(ns.Looted("brd", b.i) and not ns.Looted("brd", a.i), "only the one you looted")
  ns.SetLooted("brd", b.i, false)
  -- And back to the first one, although the second died later.
  die(b)
  open_(a)
  pay(a.r)
  check(ns.Looted("brd", a.i) and not ns.Looted("brd", b.i), "the corpse says whose Real it is")
  -- A Real somewhere else is not from him, and spending is no loot.
  enter()
  pay(1)
  check(not ns.Looted("brd", b.i), "not outside")
  enter("brd")
  pay(-5)
  check(not ns.Looted("brd", b.i), "not by spending")
  pay(b.r)
  check(ns.Looted("brd", b.i), "but by his own")
  ns.FreshStart()
  -- The Real is faster than the news.
  pay(a.r)
  die(a)
  check(ns.Looted("brd", a.i), "Real first")
  ns.FreshStart()
  pay(a.r)
  M.Wait(6)
  die(a)
  check(not ns.Looted("brd", a.i), "an old Real is not his")
  ns.FreshStart()
  -- A full purse takes no Reals.
  M.world.cap = M.world.held
  die(a)
  check(ns.Looted("brd", a.i), "no Real can come")
  ns.FreshStart()
  -- Room for one of three.
  local emperor
  for _, s in ipairs(brd.steps) do if s.r > 1 then emperor = s end end
  M.world.cap = M.world.held + 1
  M.Event("BOSS_KILL", emperor.enc[1], emperor.n)
  check(not ns.Looted("brd", emperor.i), "there is room")
  pay(1)
  check(ns.Looted("brd", emperor.i), "part of his Reals is enough")
  M.world.cap = 0
  ns.FreshStart()
  -- Who has no Real is done when he is dead.
  for _, w in ipairs(ns.Data.wings) do
    for _, s in ipairs(w.steps) do
      if s.r == 0 and s.npc and s.npc[1] then
        enter(w.id)
        for _, npc in ipairs(s.npc) do M.Event("UNIT_DIED", guid(npc)) end
        check(ns.Looted(w.id, s.i), "no Real to wait for", s.n)
      end
    end
  end
  ns.FreshStart()
  -- Two dragons, one Real: both have to die, whoever has it.
  enter("st")
  for _, s in ipairs(ns.Wing("st").steps) do
    if s.all and s.r > 0 then
      for _, first_ in ipairs({ 1, 3 }) do
        local second = 4 - first_
        for _, when in ipairs({ "first", "last" }) do
          M.Event("ENCOUNTER_END", s.enc[first_], s.n, 1, 5, 1)
          M.Event("BOSS_KILL", s.enc[first_ + 1], s.n)
          -- The mob may be the other one in our lists: that doesn't make two.
          M.Event("UNIT_DIED", guid(s.npc[second == 1 and 1 or 2]))
          if when == "first" then pay(s.r) end
          check(not ns.Looted("st", s.i), "one dragon is not two", s.n)
          M.Event("BOSS_KILL", s.enc[second], s.n)
          if when == "last" then
            check(not ns.Looted("st", s.i), "the Real is missing", s.n)
            pay(s.r)
          end
          check(ns.Looted("st", s.i), "both dragons", s.n, when)
          ns.SetLooted("st", s.i, false)
        end
      end
    end
  end
  quiet("reals and corpses")
  ns.FreshStart()
  settle()

  -- The clock follows the group.
  ns.Track(false)
  me.began = nil
  local first = ns.plan.stops[1]
  local run = first.stop.parts[1].run
  enter(run.id)
  M.world.hour = { 20, 40 }
  local step = run.steps[1].reals > 0 and run.steps[1] or run.steps[2]
  local due = first.arrive + first.stop.parts[1].at
  for _, q in ipairs(run.steps) do
    due = due + q.sec
    if q == step then break end
  end
  ns.SetLooted(run.id, step.id, true)
  check(ns.Clock(due) == "8:40 pm", "the boss was due when he died", ns.Clock(due))
  M.world.hour = { 21, 30 }
  check(ns.Clock(due) == "8:40 pm", "and that stays", ns.Clock(due))
  local last = run.steps[#run.steps]
  for _, q in ipairs(run.steps) do
    if q.reals > 0 then ns.SetLooted(run.id, q.id, true) end
  end
  check(ns.Clock(first.arrive + first.stop.sec) == "9:30 pm", "the dungeon ends now", ns.Clock(first.arrive + first.stop.sec), last.id)
  check(ns.NextStop() == 2, "on to the second stop", ns.NextStop())
  -- A dungeon out of order leaves the clock alone.
  local before = me.began
  local late = ns.plan.stops[5].stop.parts[1].run
  ns.SetLooted(late.id, late.steps[#late.steps].id, true)
  check(me.began == before, "out of order")
  settle()
  look("on the road", W)

  -- A new day.
  me.cfg.start, me.cfg.bind, me.clock = "undercity", "kargath", 1200
  me.morning = nil
  ns.FromHere()
  settle()
  check(me.cfg.start ~= "undercity" and me.clock == nil and next(me.cfg.done), "planned from here", me.cfg.start)
  M.Tick(M.world.reset + 10)
  M.Wait(1)
  settle()
  check(next(me.looted) == nil and next(me.cfg.done) == nil and me.began == nil, "the daily reset forgets everything")
  check(me.cfg.start == "undercity" and me.cfg.bind == "kargath" and me.clock == 1200, "and brings the morning back", me.cfg.start, me.cfg.bind, me.clock)
  check(ns.plan.start == "undercity" and ns.plan.reals == 91, "with a new plan", ns.plan.start, ns.plan.reals)
  quiet("day")
end)

test("next-login", function()
  -- Still the same day: the ticks are there. The next day they are not.
  local char = { cfg = {}, looted = { ["brd:lord-incendius"] = true, ["ghost:one"] = true }, last = "brd", party = true, resetAt = 1766700000 + 5000, met = true, track = true }
  login({ char = char })
  check(ns.me.looted["brd:lord-incendius"], "ticks stay")
  open("tour")
  check((ns.Today()) == 1, "one looted, and no ghosts", (ns.Today()))
  quiet("same day")
end)
test("slow-login", function()
  -- The game doesn't know the time of the reset yet: nothing is forgotten.
  local char = { cfg = {}, looted = { ["brd:lord-incendius"] = true }, last = "brd", resetAt = 1766700000 + 5000, met = true }
  login({ char = char, reset = 0 })
  check(ns.me.looted["brd:lord-incendius"], "ticks stay")
  M.world.reset = 4990
  M.Wait(6)
  check(ns.me.looted["brd:lord-incendius"], "and still do when the time is there")
  M.Tick(5000)
  M.Wait(1)
  check(next(ns.me.looted) == nil, "until the day is over")
  quiet("slow login")
end)
test("next-day", function()
  local char = { cfg = { start = "@brd", bind = "kargath", done = { ["brd:lord-incendius"] = true } }, looted = { ["brd:lord-incendius"] = true }, last = "brd", party = true, resetAt = 1766700000 - 5000, met = true,
    morning = { start = "", bind = "" }, shy = true, track = false }
  login({ char = char })
  open("tour")
  check(next(ns.me.looted) == nil and ns.me.cfg.start == "" and next(ns.me.cfg.done) == nil and ns.plan.reals == 91, "a new day", ns.me.cfg.start, ns.plan.reals)
  check(ns.me.shy == false, "the tracker may come back")
  quiet("next day")
end)

test("group", function()
  login({ class = "DRUID", party = {} })
  open("tour")
  local W, me = WoWForeverTourFrame, ns.me
  local function classes()
    local out = {}
    for i, m in ipairs(me.cfg.group) do out[i] = m.cls .. (m.mount == 60 and "60" or "") end
    return table.concat(out, " ")
  end
  local function joined(...)
    M.world.party = { ... }
    M.Event("GROUP_ROSTER_UPDATE")
    M.Wait(1.2)
    settle()
  end
  check(classes() == "druid priest shaman mage warlock", "the first login", classes())
  me.cfg.group[4].mount = 60
  joined("PRIEST", "MAGE")
  check(classes() == "druid priest shaman mage60 warlock", "three players are no plan yet", classes())
  joined("PRIEST", "MAGE", "ROGUE", "WARRIOR")
  check(classes() == "druid priest mage60 rogue warrior", "a full group is", classes())
  check(ns.plan.cfg.group[4].cls == "rogue", "and there is a new plan")
  M.world.combat = true
  joined("PRIEST", "MAGE", "ROGUE", "HUNTER")
  check(classes() == "druid priest mage60 rogue warrior", "nothing changes in a fight", classes())
  M.world.combat = false
  M.Event("PLAYER_REGEN_ENABLED")
  settle()
  check(classes() == "druid priest mage60 rogue hunter", "but after it", classes())
  joined("PRIEST", "MAGE", "ROGUE", M.Secret("SHAMAN"))
  check(classes() == "druid priest mage60 rogue hunter", "a class the game keeps secret", classes())
  me.party = false
  joined("PRIEST", "MAGE", "ROGUE", "PALADIN")
  check(classes() == "druid priest mage60 rogue hunter", "not if you don't want it", classes())
  check(ns.TakeParty() == true and classes() == "druid priest mage60 rogue paladin", "or when you ask", classes())
  settle()
  look("group", W)
  quiet("group")
end)

test("share", function()
  login()
  M.printed = {}
  ns.Share()
  check(#M.printed == 0 and #M.world.said == 0, "nothing to share before there is a plan")
  for _, side in ipairs({ "H", "A" }) do
    for _, goal in ipairs({ "all", "gold", "reals" }) do
      ns.me.cfg.faction, ns.me.cfg.goal = side, goal
      ns.Set("hours", 6)
      settle()
      M.world.party, M.world.raid, M.world.said, M.printed = {}, false, {}, {}
      ns.Share()
      check(#M.printed >= 3 and #M.world.said == 0, "alone, you see it yourself", #M.printed)
      M.world.party = { "MAGE" }
      ns.Share()
      check(#M.world.said >= 2 and M.world.said[1][1] == "PARTY", "party chat", #M.world.said)
      local text = ""
      for _, q in ipairs(M.world.said) do
        check(#q[2] <= 255 and not q[2]:find("|", 1, true), "fits into chat", #q[2], q[2])
        text = text .. q[2] .. " "
      end
      for i, s in ipairs(ns.plan.stops) do check(text:find(("%d) %s "):format(i, ns.Clock(s.arrive)), 1, true), "every stop is there", i, text) end
      M.world.raid, M.world.said = true, {}
      ns.Share()
      check(M.world.said[1][1] == "RAID", "raid chat")
    end
  end
  M.world.combat, M.world.said, M.printed = true, {}, {}
  ns.Share()
  check(#M.world.said == 0 and #M.printed == 1, "chat is closed for addons in a fight")
  quiet("share")
end)

test("waypoints", function()
  login()
  M.printed = {}
  ns.WaypointNext()
  check(#M.printed == 1 and not M.world.waypoint, "no tour yet", M.printed[1])
  open("tour")
  ns.WaypointNext()
  local w = ns.Wing(ns.plan.stops[1].stop.parts[1].run.id)
  local p = M.world.waypoint
  check(p and p[1] == w.way.map and near(p[2] * 100, w.way.x, 1e-6) and near(p[3] * 100, w.way.y, 1e-6), "the first dungeon", w.id)
  check(M.world.marker, "with a marker on the screen that points there")
  for _, s in ipairs(w.steps) do
    if s.r > 0 then ns.SetLooted(w.id, s.i, true) end
  end
  ns.WaypointNext()
  check(M.world.waypoint[1] == ns.Wing(ns.plan.stops[2].stop.parts[1].run.id).way.map, "then the second")
  M.world.noWaypoints, M.world.waypoint, M.printed = true, nil, {}
  ns.WaypointNext()
  check(not M.world.waypoint and #M.printed == 1 and M.printed[1]:find("%d%d%.%d, %d%d%.%d"), "in words where the map takes no waypoint", M.printed[1])
  local set = C_Map.SetUserWaypoint
  C_Map.SetUserWaypoint = function() return false end
  M.world.noWaypoints, M.world.marker, M.printed = nil, nil, {}
  ns.WaypointNext()
  check(not M.world.marker and #M.printed == 1 and not M.printed[1]:find("Waypoint set", 1, true), "and where the game turns it down", M.printed[1])
  C_Map.SetUserWaypoint = set
  local got
  TomTom = { AddWaypoint = function(_, map, x, y, more) got = { map, x, y, more.title } end }
  ns.WaypointNext()
  check(got and got[1] == ns.Wing(ns.plan.stops[2].stop.parts[1].run.id).way.map and got[2] < 1 and got[3] < 1, "TomTom")
  TomTom = nil
  for _, q in ipairs(ns.Data.wings) do
    check(q.way.x > 0 and q.way.x < 100 and q.way.y > 0 and q.way.y < 100 and q.way.map > 1400 and q.way.map < 1500, "a place on a map", q.id)
    for _, s in ipairs(q.steps) do
      if s.r > 0 then ns.SetLooted(q.id, s.i, true) end
    end
  end
  M.printed = {}
  ns.WaypointNext()
  check(#M.printed == 1 and M.printed[1]:find("done"), "every stop is done", M.printed[1])
  quiet("waypoints")
end)

test("from-here", function()
  login({ bind = "Kargath" })
  open("tour")
  local W, me = WoWForeverTourFrame, ns.me
  ns.Set("goal", "all")
  settle()
  -- In a dungeon, with two bosses down.
  enter("brd")
  M.world.hour = { 21, 0 }
  local brd = ns.Wing("brd")
  ns.SetLooted("brd", brd.steps[1].i, true)
  ns.SetLooted("brd", brd.steps[2].i, true)
  ns.FromHere()
  settle()
  check(me.cfg.start == "@brd" and ns.plan.start == "@brd" and me.cfg.bind == "kargath", "from inside", me.cfg.start, me.cfg.bind)
  check(ns.plan.stops[1].stop.parts[1].run.id == "brd" and ns.plan.reals == 91 - brd.steps[1].r - brd.steps[2].r, "the rest of the dungeon first", ns.plan.reals)
  check(ns.Clock(0) == "9:00 pm", "it starts now", ns.Clock(0))
  for _, id in ipairs(TABS) do
    open(id)
    look("inside " .. id, W)
  end
  ns.OpenWing("brd")
  settle()
  look("the rest of BRD", W)
  open("options")
  check(find("Inside BRD", W), "the start in the options")
  quiet("inside")
  -- Outside, near a town.
  enter(nil)
  M.world.spot = { 0, 230, 1550 } -- Tarren Mill is somewhere else
  ns.FromHere()
  settle()
  local hub = ns.Data.travel.hubs[me.cfg.start]
  check(hub and hub.c == 0 and hub.f ~= "A", "a town of your side", me.cfg.start)
  open("tour")
  look("from a town", W)
  -- Nobody knows where you are.
  M.world.at = nil
  local was = me.cfg.start
  ns.FromHere()
  settle()
  check(me.cfg.start == was, "no place on the map keeps the start", me.cfg.start)
  -- An inn the tour doesn't know.
  M.world.bind = "Some Farm"
  ns.FromHere()
  settle()
  check(ns.plan.stops[1], "an unknown inn")
  M.world.bind = nil
  M.world.map = nil
  ns.FromHere()
  settle()
  quiet("from here")
  ns.FreshStart()
  settle()
  check(me.cfg.start == "" and me.cfg.bind == "" and ns.plan.reals == 91, "start over", me.cfg.start, me.cfg.bind)
  -- Every dungeon as the place where you are.
  for _, w in ipairs(ns.Data.wings) do
    enter(w.id)
    ns.FromHere()
    settle()
    check(ns.plan.start == "@" .. (ns.HereWing() or {}).id or ns.plan.start:sub(1, 1) == "@", "from inside " .. w.id, ns.plan.start)
    quiet(w.id)
    look(w.id, W)
  end
end)

test("tracker", function()
  login({ bind = "Orgrimmar" })
  local db, me = ns.db, ns.me
  SlashCmdList.WOWFOREVERTOUR("track")
  M.Wait(0.2)
  local T = WoWForeverTourTracker
  check(T and T:IsShown() and me.track, "the tracker is there")
  look("planning", T)
  -- Where the game has the party, the raid and the target frame at first, from the left and from the top.
  for _, q in ipairs({ { "party", 22, 147, 142, 399 }, { "raid", 22, 145, 270, 419 }, { "target", 250, 4, 482, 150 } }) do
    local l, b, r, t = M.Rect(T)
    check(l >= q[4] or r <= q[2] or M.height - t >= q[5] or M.height - b <= q[3], "it doesn't cover the frames of the " .. q[1], l, M.height - t)
  end
  -- From here on at the edge of the screen: nothing of the window lies on top of it there.
  T:ClearAllPoints()
  T:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, -170)
  settle()
  local function lines()
    local out = {}
    for _, o in ipairs(texts(T)) do out[#out + 1] = plain(o) end
    return table.concat(out, " / ")
  end
  check(lines():find("Stop 1 of 7: ", 1, true) and lines():find("Set your hearthstone in Stonard / It points to Orgrimmar now", 1, true), "the way to the first stop", lines())
  look("outside", T)
  --- Set the hearthstone at a place of this name.
  local function bind(place, map, spot)
    M.world.bind, M.world.map, M.world.spot = place, map, spot
    M.Event("HEARTHSTONE_BOUND")
    M.Wait(1)
  end
  bind("Some Farm", 1435, { 0, -9900, -3300 })
  check(lines():find("Set your hearthstone in Stonard / It points to Some Farm now", 1, true) and not ns.MyInn(), "an inn that is in no town of the tour", lines())
  look("another inn", T)
  bind("Steinard", 1435, { 0, -10480, -3260 })
  check(not lines():find("Set your hearthstone", 1, true) and ns.MyInn() == "stonard", "the hearthstone is set, whatever the game calls the place", lines())
  M.world.bind = "Orgrimmar"
  check(ns.MyInn() == "orgrimmar", "the name counts if it was set elsewhere since", ns.MyInn())
  bind("Valley of Strength", 1454, { 1, 1630, -4440 })
  check(ns.MyInn() == "orgrimmar", "the inn of a city", ns.MyInn())
  bind("Hidden Path", 1454, { 1, 9999, 9999 })
  check(ns.MyInn() == "orgrimmar", "anywhere in the city", ns.MyInn())
  bind("", nil, { 1, 0, 0 })
  check(not ns.MyInn(), "nobody knows where you are", ns.MyInn())
  bind("Stonard", 1435, { 0, -10480, -3260 })
  for _, w in ipairs(ns.Data.wings) do
    enter(w.id)
    look("inside " .. w.id, T)
    local s = ns.HereWing()
    check(s and s.instance == w.instance and lines():find(s.name, 1, true), "inside " .. w.id, lines())
  end
  enter("scholo")
  check(lines():find("Blood Steward of Kirtonos (no Real)", 1, true) and lines():find("Kirtonos the Herald", 1, true), "the first one has no Real", lines())
  ns.SetLooted("scholo", ns.Wing("scholo").steps[2].i, true)
  M.Wait(0.3)
  look("one down", T)
  check(lines():find("1 of 13", 1, true), "one of thirteen", lines())
  check(not lines():find("(no Real)", 1, true), "and the one before is behind you", lines())
  -- Fold it.
  local tall = T:GetHeight()
  click(T.fold)
  check(T:GetHeight() < 40 and db.folded, "folded", T:GetHeight())
  look("folded", T)
  click(T.fold)
  check(T:GetHeight() == tall and not db.folded, "and open again", T:GetHeight(), tall)
  -- Click a boss and the headline.
  local row
  for _, f in ipairs(targets(T)) do
    if f.step == 3 then row = f end
  end
  click(row)
  settle()
  check(WoWForeverTourFrame:IsShown() and find("Whole route", WoWForeverTourFrame), "a boss opens his page")
  WoWForeverTourFrame:Hide()
  click(T.block)
  settle()
  check(WoWForeverTourFrame:IsShown(), "the headline opens the dungeon")
  WoWForeverTourFrame:Hide()
  local head = parentOf(T.fold)
  click(head)
  check(WoWForeverTourFrame:IsShown(), "the title opens the window")
  click(head)
  check(not WoWForeverTourFrame:IsShown(), "and closes it")
  -- Move it.
  local x = T:GetLeft()
  M.Call(head, "OnDragStart", "LeftButton")
  check(M.moving == T, "it moves")
  M.Call(head, "OnDragStop")
  check(db.trackerPlace and near(T:GetLeft(), x, 0.01), "it stays where it was dropped")
  click(head, "RightButton")
  choose("Lock its place")
  shut()
  M.Call(head, "OnDragStart", "LeftButton")
  check(db.lockTracker and not M.moving, "locked")
  M.Call(head, "OnDragStop")
  -- The menu.
  click(head, "RightButton")
  choose("Waypoint to the next dungeon")
  check(M.world.waypoint, "waypoint")
  click(head, "RightButton")
  choose("Plan the rest from here")
  settle()
  check(me.cfg.start == "@scholo", "plan from here", me.cfg.start)
  click(head, "RightButton")
  choose("Open the window")
  settle()
  check(WoWForeverTourFrame:IsShown(), "open the window")
  WoWForeverTourFrame:Hide()
  click(head, "RightButton")
  choose("Stop tracking")
  M.Wait(0.3)
  check(not T:IsShown() and not me.track, "stop tracking")
  ns.SetLooted("scholo", ns.Wing("scholo").steps[3].i, true)
  M.Wait(0.3)
  check(not T:IsShown(), "it doesn't come back on the same day")
  ns.FreshStart()
  settle()
  ns.SetLooted("scholo", ns.Wing("scholo").steps[2].i, true)
  M.Wait(0.3)
  check(T:IsShown(), "but on the next")
  -- Everything done.
  for _, w in ipairs(ns.Data.wings) do
    for _, s in ipairs(w.steps) do
      if s.r > 0 then ns.SetLooted(w.id, s.i, true) end
    end
  end
  enter(nil)
  check(lines():find("Every stop is done", 1, true) and lines():find("91 Reals looted today", 1, true), "all done", lines())
  look("all done", T)
  quiet("tracker")
end)

test("game-parts", function()
  login()
  -- Slash commands.
  local slash = SlashCmdList.WOWFOREVERTOUR
  check(SLASH_WOWFOREVERTOUR1 == "/wft" and not SLASH_WOWFOREVERTOUR2, "slash command")
  slash("")
  settle()
  local W = WoWForeverTourFrame
  check(W:IsShown(), "/wft opens the window")
  check(find("WoW Forever Tour", W), "with the name of the addon")
  slash("  ")
  check(not W:IsShown(), "and closes it")
  M.printed = {}
  slash("SHARE")
  check(#M.printed >= 3, "/wft share")
  slash("way")
  check(M.world.waypoint, "/wft way")
  slash("here")
  settle()
  check(ns.me.morning, "/wft here")
  slash("track")
  M.Wait(0.3)
  check(WoWForeverTourTracker:IsShown(), "/wft track")
  M.printed = {}
  slash("help me")
  check(#M.printed == 5, "help", #M.printed)
  -- Escape, the way the game does it.
  slash("")
  check(W:IsShown() and CloseSpecialWindows() and not W:IsShown(), "Escape closes the window")
  check(WoWForeverTourTracker:IsShown(), "but not the tracker")
  -- The key and the list of addons at the minimap.
  WoWForeverTour_Toggle()
  check(W:IsShown(), "the key opens it")
  click(W.CloseButton)
  check(not W:IsShown(), "the cross closes it")
  local button = CreateFrame("Button", nil, UIParent)
  button:SetSize(20, 20)
  button:SetPoint("TOPRIGHT")
  WoWForeverTour_OnAddonCompartmentEnter("WoWForeverTour", button)
  check(GameTooltip:IsShown() and GameTooltip:NumLines() == 3, "its tooltip", GameTooltip:NumLines())
  WoWForeverTour_OnAddonCompartmentLeave("WoWForeverTour", button)
  check(not GameTooltip:IsShown(), "goes away")
  WoWForeverTour_OnAddonCompartmentClick("WoWForeverTour", "LeftButton")
  check(W:IsShown(), "a click opens the window")
  WoWForeverTour_OnAddonCompartmentClick("WoWForeverTour", "RightButton")
  settle()
  check(find("Keys and quest items", W), "a right click opens the options")
  -- Move the window.
  local title = W.TitleContainer
  M.Call(title, "OnDragStart", "LeftButton")
  check(M.moving == W, "drag it by the title")
  M.Call(title, "OnDragStop")
  check(ns.db.place and ns.db.place[1], "it remembers the place")
  local x, y = M.Middle(title)
  check(M.At(x, y, "mouse") == title, "nothing covers the title")
  W:Hide()
  -- The page in the options of the game. Three things its window uses are not in the stand-in.
  SmartNavigation, UpdateMicroButtons = setmetatable({}, { __index = function() return function() end end }), function() end
  local tutorial = SettingsPanel:GetSettingsList().Header.TutorialButton
  function tutorial:SetShown(on) if on then self:Show() else self:Hide() end end
  local page
  for _, c in ipairs(SettingsPanel:GetAllCategories()) do
    if c:GetName() == "WoW Forever Tour" then page = c end
  end
  if check(page, "a page in the options") then
    SettingsPanel:Show()
    SettingsPanel:DisplayCategory(page)
    M.Wait(0.2)
    local button = find("Open WoW Forever Tour", SettingsPanel)
    check(button and M.Visible(button), "it is shown")
    M.world.combat = true
    click(button)
    check(W:IsShown() and SettingsPanel:IsShown(), "its button opens the window, also in a fight")
    W:Hide()
    M.world.combat = false
    click(button)
    check(W:IsShown() and not SettingsPanel:IsShown(), "and closes the options")
  end
  -- Only the names it should have in the world of all addons.
  for k in pairs(seen.made) do check(k:find("^WoWForeverTour") or k:find("WOWFOREVERTOUR"), "a global name", k) end
  for k in pairs(seen.read) do check(k == "WoWForeverTourDB" or k == "WoWForeverTourCharDB" or k == "TomTom" or k == "Auctionator" or k == "GetMinimapShape" or k == "SettingsPanel", "a global that doesn't exist", k) end
  quiet("parts")
end)

-- What Forever has around the map itself: distance to the right and up from its middle, width and height. From
-- EditModePresetLayoutConstants, Camelot/Minimap, Camelot/Diel and Mainline/Minimap.xml.
local TAKEN = {
  { "the eye of the group finder", -68, -68, 45, 45 }, { "the button for events", -101.5, 0.5, 42, 42 }, { "sun and moon", 55, 86, 42, 42 },
  { "the plus", 88, -68, 17, 17 }, { "the minus", 72, -84, 17, 9 }, { "the mail", -60, 121.5, 32, 24 }, { "the name of the zone", 0, 145, 152, 23 },
}
--- Where the button is: degrees from the right side of the minimap, against the clock, and how far from its middle.
local function at()
  local mx, my = M.Middle(Minimap)
  local x, y = M.Middle(WoWForeverTourMinimapButton)
  return math.deg(math.atan2(y - my, x - mx)) % 360, math.sqrt((x - mx) ^ 2 + (y - my) ^ 2)
end
local function box(text)
  for _, f in ipairs(targets(WoWForeverTourFrame)) do
    if M.data[f].class.name == "CheckButton" and plain(f.label) == text then return f end
  end
end
test("minimap", function()
  login()
  local b = WoWForeverTourMinimapButton
  if not check(b and M.Visible(b), "there is a button") then return end
  local mx, my = M.Middle(Minimap)
  local angle, far = at()
  check(near(angle, 155, 0.01) and near(far, 102, 0.01), "it sits on the border", angle, far)
  local size = 42 -- with its ring
  for _, q in ipairs(TAKEN) do
    local dx, dy = math.abs(far * math.cos(math.rad(angle)) - q[2]), math.abs(far * math.sin(math.rad(angle)) - q[3])
    local free = math.max(dx - (size + q[4]) / 2, dy - (size + q[5]) / 2) > 0 or q[4] == q[5] and math.sqrt(dx ^ 2 + dy ^ 2) > (size + q[4]) / 2
    check(free, "it lies on " .. q[1], dx, dy)
  end
  -- The mouse.
  click(b)
  settle()
  local W = WoWForeverTourFrame
  check(W and W:IsShown(), "a click opens the window")
  check(GameTooltip:IsShown() and GameTooltip:NumLines() == 4, "its tooltip", GameTooltip:NumLines())
  click(b)
  check(not W:IsShown(), "and closes it")
  click(b, "RightButton")
  settle()
  check(W:IsShown() and find("Keys and quest items", W), "a right click opens the options")
  M.Hover(nil)
  check(not GameTooltip:IsShown(), "the tooltip goes away")
  -- Drag it once around the map. It stays on the border, however far away the mouse is.
  M.Hover(b)
  M.Call(b, "OnDragStart", "LeftButton")
  check(not GameTooltip:IsShown(), "no tooltip in the way")
  for _, q in ipairs({ { 300, 0, 0 }, { 0, 40, 90 }, { -500, 0, 180 }, { -70, -70, 225 }, { 0, -400, 270 } }) do
    M.mouse = { mx + q[1], my + q[2] }
    M.Tick(0.02)
    angle, far = at()
    check(near(angle, q[3], 0.01) and near(far, 102, 0.01), "it follows the mouse", q[3], angle, far)
  end
  M.Call(b, "OnDragStop")
  M.mouse = { mx + 100, my }
  M.Tick(0.02)
  check(near(at(), 270, 0.01) and near(ns.db.angle % 360, 270, 0.01), "until it is dropped", at())
  -- Other addons make the map bigger, or square.
  Minimap:SetSize(300, 300)
  M.Wait(0.1)
  check(near(select(2, at()), 153, 0.01), "a bigger map", at())
  GetMinimapShape = function() return "SQUARE" end
  M.Hover(b)
  M.Call(b, "OnDragStart", "LeftButton")
  M.mouse = { mx + 40, my + 40 }
  M.Tick(0.02)
  M.Call(b, "OnDragStop")
  local x, y = M.Middle(b)
  check(near(x - mx, 153, 0.01) and near(y - my, 153, 0.01), "the corner of a square map", x - mx, y - my)
  M.Hover(nil)
  -- Without it.
  click(box("Button at the minimap"))
  check(not ns.db.button and not b:IsShown(), "it can be switched off")
  click(box("Button at the minimap"))
  check(ns.db.button and b:IsShown(), "and on")
  quiet("minimap")
end)
test("minimap-off", function()
  login({ db = { button = false, angle = 45 } })
  check(not WoWForeverTourMinimapButton, "it stays off after a login")
  open("options")
  click(box("Button at the minimap"))
  local b = WoWForeverTourMinimapButton
  check(b and b:IsShown() and near(at(), 45, 0.01), "until it is wanted again, in its old place", b and at())
  quiet("minimap off")
end)

--- Stands in for the addon: like the real one it raises an error for a bad call and says nil for what it never saw.
local function auctionator(prices)
  local told
  local function good(caller) if type(caller) ~= "string" or caller == "" then error("bad caller") end end
  Auctionator = { API = { v1 = {
    GetAuctionPriceByItemID = function(caller, id)
      good(caller)
      if type(id) ~= "number" then error("bad item") end
      if prices == "broken" then error("broken") end
      return prices[id]
    end,
    GetAuctionAgeByItemID = function(caller)
      good(caller)
      return 2
    end,
    RegisterForDBUpdate = function(caller, fn)
      good(caller)
      told = fn
    end,
  } } }
  return function() told() end
end
--- Some text in the window has these words in it.
local function says(words)
  for _, f in ipairs(M.frames) do
    for _, r in ipairs(M.data[f].regions) do
      local text = within(f, WoWForeverTourFrame) and M.data[r].text
      if text and text:find(words, 1, true) then return true end
    end
  end
end
test("auctionator", function()
  local prices = { [12811] = 71234, [13444] = 0, [12804] = 3 } -- Righteous Orb, Major Mana Potion, Powerful Mojo
  local scan = auctionator(prices)
  login({ db = { market = { rune = 7 } } })
  check(not ns.plan and not ns.busy, "no plan before somebody looks")
  open("gold")
  local W = WoWForeverTourFrame
  local function row(name)
    for _, f in ipairs(M.frames) do
      for _, r in ipairs(M.data[f].regions) do
        if M.data[r].text == name and within(f, W) and f:GetHeight() == 30 then return f end
      end
    end
  end
  local function price(name)
    for _, f in ipairs(M.frames) do
      if parentOf(f) == row(name) and M.data[f].class.is.EditBox then return f:GetText(), f end
    end
  end
  local market = ns.plan.cfg.market
  check(market.orb == 7.12, "a price from Auctionator", market.orb)
  check(market.mojo == 0.01, "never for nothing", market.mojo)
  check(market.rune == 7, "yours comes first", market.rune)
  check(market.living == nil and market.mana == nil and ns.Planner.PriceOf("living", market) == 6.1, "the website for the rest", market.living, market.mana)
  check(price("Righteous Orb") == "7.12" and price("Dark Rune") == "7" and price("Living Essence") == "6.1", "in the boxes", price("Righteous Orb"), price("Dark Rune"), price("Living Essence"))
  check(says("The prices are from Auctionator") and ns.db.market.orb == nil, "it says so, and saves nothing")
  look("Auctionator", W)
  -- Its tooltip.
  local orb = row("Righteous Orb")
  reveal(orb)
  M.Hover(orb)
  local tip = M.data[GameTooltip].tip
  check(GameTooltip:IsShown() and tip[2] and tip[2].left:find("Auctionator") and tip[2].left:find("2 days ago"), "how old it is", tip[2] and tip[2].left)
  M.Hover(nil)
  -- The website's price is one of your own now.
  local _, edit = price("Righteous Orb")
  local function put(text)
    reveal(edit)
    M.Press(edit)
    M.Edit(edit, text, true)
    M.Call(edit, "OnEnterPressed")
    settle()
  end
  put("3")
  check(ns.db.market.orb == 3 and ns.plan.cfg.market.orb == 3, "the website's price, typed", ns.db.market.orb)
  put("")
  check(ns.db.market.orb == nil and ns.plan.cfg.market.orb == 7.12 and price("Righteous Orb") == "7.12", "an empty box is Auctionator again", ns.plan.cfg.market.orb)
  -- After a scan.
  local plan = ns.plan
  scan()
  settle()
  check(ns.plan == plan, "nothing new, no new plan")
  prices[12803] = 123400
  scan()
  settle()
  check(ns.plan ~= plan and ns.plan.cfg.market.living == 12.34 and price("Living Essence") == "12.34", "a scan brings new prices", ns.plan.cfg.market.living)
  Auctionator = nil
  quiet("Auctionator")
end)
test("auctionator-late", function()
  local prices = {}
  auctionator(prices)
  login()
  prices[12811] = 50000
  M.Event("PLAYER_ENTERING_WORLD", false, true)
  open("gold")
  check(ns.plan.cfg.market.orb == 5, "prices that come later", ns.plan.cfg.market.orb)
  Auctionator = nil
  quiet("late")
end)
test("auctionator-broken", function()
  auctionator("broken")
  login()
  open("gold")
  check(next(ns.plan.cfg.market) == nil and says("The prices are from " .. ns.Words.Day(ns.Data.checked)), "errors of Auctionator are the website's prices")
  Auctionator = nil
  quiet("broken")
end)

test("old-settings", function()
  login({
    faction = "Alliance", bind = "Stormwind",
    db = { market = { orb = 3 }, realGold = 2 },
    char = { cfg = { goal = "win", hours = "4", pace = 99, group = { { cls = "tinker" }, { cls = "mage", mount = 60 }, 5 }, keys = 1, off = "none", start = "@nowhere", bind = "undercity", junk = 1, faction = "H" }, met = true },
  })
  open("tour")
  local cfg = ns.me.cfg
  check(cfg.goal == "all" and cfg.hours == 4 and cfg.pace == 2 and cfg.start == "" and cfg.bind == "" and cfg.junk == nil and cfg.faction == "A", "broken settings are repaired", cfg.goal, cfg.hours, cfg.pace, cfg.start, cfg.bind)
  check(#cfg.group == 5 and cfg.group[2].cls == "mage" and cfg.group[2].mount == 60 and cfg.group[1].cls == "warrior", "the group too")
  check(type(cfg.keys) == "table" and cfg.keys.seal and type(cfg.off) == "table", "and the keys")
  check(ns.db.farm == 80 and ns.plan.cfg.market.orb == 3 and ns.plan.cfg.realGold == 2, "prices are used")
  check(#ns.plan.stops == 7, "there is a plan")
  quiet("old settings")
end)
test("broken-settings", function()
  login({
    db = { market = 5, shop = { leather = "9" }, mine = { brd = true }, realGold = "much", farm = {}, tracker = 1, place = 7, trackerPlace = "left" },
    char = { cfg = "none", looted = 1, last = 5, party = "yes", resetAt = "soon", clock = "noon", began = true, morning = 3, track = true },
  })
  for _, id in ipairs(TABS) do
    open(id)
    look(id, WoWForeverTourFrame)
  end
  check(#ns.plan.stops == 7 and ns.plan.reals == 91, "there is a plan")
  check(ns.db.realGold == 1.06 and ns.db.farm == 80 and ns.db.tracker == true and next(ns.db.shop) == nil and next(ns.db.mine) == nil, "the defaults are back")
  check(WoWForeverTourTracker and WoWForeverTourTracker:IsShown(), "so is the tracker")
  enter("brd")
  ns.SetLooted("brd", ns.Wing("brd").steps[1].i, true)
  ns.FromHere()
  settle()
  M.Tick(M.world.reset + 10)
  settle()
  quiet("broken settings")
end)

--- Point at everything that has something to say.
for _, side in ipairs({ "Horde", "Alliance" }) do
  test("tooltips-" .. side:lower(), function()
    login({ faction = side, bind = side == "Horde" and "Orgrimmar" or "Stormwind" })
    ns.me.cfg.goal = "gold"
    local count = 0
    local function sweep(top, what)
      for _, f in ipairs(M.frames) do
        if M.Visible(f) and within(f, top) and M.data[f].scripts.OnEnter and (reveal(f) or not f.tick) then
          M.Hover(f)
          if GameTooltip:IsShown() then
            count = count + 1
            local lines = M.data[GameTooltip].tip
            check(lines[1] and lines[1].left ~= "", what .. ": a tooltip without a title", M.Name(f))
            for _, line in ipairs(lines) do
              local s = line.left .. " " .. (line.right or "")
              check(not (s:find("nil", 1, true) or s:find("table:", 1, true) or s:find("%%[sdg.]") or s:find("nan") or s:find("inf[^o]")), what .. ": strange words", s)
            end
            local l, b, r, t = M.Rect(GameTooltip)
            check(l and l > -1 and b > -1 and r < M.width + 1 and t < M.height + 1, what .. ": a tooltip off the screen", M.Name(f), l, b, r, t)
          end
          quiet(what .. " " .. M.Name(f))
          M.Hover(nil)
          check(not GameTooltip:IsShown(), what .. ": the tooltip stays", M.Name(f))
        end
      end
    end
    open("gold")
    local W = WoWForeverTourFrame
    await(function() return ns.curves end)
    for _, id in ipairs(TABS) do
      open(id)
      sweep(W, id)
    end
    for _, w in ipairs(ns.Data.wings) do
      ns.OpenWing(w.id)
      settle()
      sweep(W, w.id)
      ns.OpenWing(w.id, 1)
      settle()
      sweep(W, w.id .. " 1")
    end
    W:Hide()
    SlashCmdList.WOWFOREVERTOUR("track")
    enter("brd")
    sweep(WoWForeverTourTracker, "tracker")
    check(count > 150, "a lot to read", count)
  end)
end

--- On a small screen the window gets smaller.
for _, size in ipairs({ { 1024, 768 }, { 900, 640 } }) do
  test("screen-" .. size[1], function()
    login({ width = size[1], height = size[2] })
    open("tour")
    local W = WoWForeverTourFrame
    local l, b, r, t = M.Rect(W)
    check(l >= -1 and b >= -1 and t <= size[2] + 1, "the window fits", l, b, r, t)
    for _, f in ipairs(M.frames) do
      if M.Visible(f) and f.SelectedTexture and within(f, W) then
        local _, _, right = M.Rect(f)
        check(right <= size[1] + 1, "the tabs fit", right)
      end
    end
    for _, id in ipairs(TABS) do
      open(id)
      look(id, W)
    end
    quiet("small screen")
  end)
end

-- ------------------------------------------------------------------ the tests: anything at any time

local TYPED = { "", "5", "12.5", "7,25", "-3", "1e9", "abc", "0", "99999", " 45 " }
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
for seed = 1, MONKEYS or 4 do
  test("monkey-" .. seed, function()
    math.randomseed(seed * 7919)
    for _ = 1, 5 do math.random() end
    local function any(t) return t[math.random(#t)] end
    login({ faction = seed % 2 == 0 and "Alliance" or "Horde", class = any(CLASSES), art = seed > 2 and "c60" or "plain" })
    open("tour")
    local W = WoWForeverTourFrame
    local log = {}
    for n = 1, 160 do
      local dice, what = math.random(100), nil
      if dice <= 62 then
        local top = W
        if WoWForeverTourTracker and WoWForeverTourTracker:IsShown() and math.random(8) == 1 then
          top = WoWForeverTourTracker
          W:Hide() -- it can lie on top of the tracker
        end
        local f = any(targets(top))
        if f and f ~= W.CloseButton and M.Visible(f) and reveal(f) then
          local button = math.random(4) == 1 and "RightButton" or "LeftButton"
          what = button .. " " .. M.Name(f)
          click(f, button, what)
          if M.data[f].class.is.EditBox then
            local text = any(TYPED)
            what = what .. " " .. text
            M.Edit(f, text, true)
            if M.focus == f then M.Call(f, math.random(4) == 1 and "OnEscapePressed" or "OnEnterPressed") end
          end
          local entries = menu()
          if entries[1] and math.random(5) > 1 then
            local q = any(entries)
            if M.Visible(q.frame) and M.Middle(q.frame) then
              what = what .. " > " .. q.text
              M.Press(q.frame)
            end
          end
          shut()
        end
      elseif dice <= 72 then
        open(any(TABS))
        what = "tab"
      elseif dice <= 82 then
        local w = any(ns.Data.wings)
        enter(math.random(4) > 1 and w.id or nil)
        local s = any(w.steps)
        what = "kill " .. w.id .. " " .. s.i
        if s.enc and s.enc[1] then M.Event("BOSS_KILL", s.enc[1], s.n) elseif s.npc and s.npc[1] then M.Event("UNIT_DIED", guid(any(s.npc))) end
      elseif dice <= 86 then
        local party = {}
        for i = 1, math.random(0, 4) do party[i] = any(CLASSES) end
        M.world.party, M.world.raid = party, math.random(6) == 1
        M.Event("GROUP_ROSTER_UPDATE")
        what = "group " .. #party
      elseif dice <= 90 then
        M.world.hour = { math.random(0, 23), math.random(0, 59) }
        M.world.held, M.world.cap = math.random(0, 250), any({ 0, 250 })
        M.Event("CURRENCY_DISPLAY_UPDATE", ns.REAL, M.world.held, 1)
        what = "purse and time"
      elseif dice <= 93 then
        ns.FromHere()
        what = "from here"
      elseif dice <= 94 then
        local T = ns.Data.travel
        local hub = T.hubs[any(T.hubOrder)]
        M.world.bind, M.world.spot = any({ hub.n, "Somewhere" }), { hub.c, hub.x + 50, hub.y }
        M.Event("HEARTHSTONE_BOUND")
        what = "hearthstone " .. hub.n
      elseif dice <= 95 then
        M.Tick(M.world.reset + 10)
        what = "a new day"
      elseif dice <= 97 then
        W:Hide()
        what = "close"
      else
        SlashCmdList.WOWFOREVERTOUR(any({ "", "share", "way", "track", "track" }))
        what = "command"
      end
      log[#log + 1] = what
      M.Tick(0.02)
      if math.random(3) > 1 then settle() end
      if not W:IsShown() then ns.Open() end
      local bad = failed
      quiet("after " .. tostring(what))
      if not ns.busy then
        look("after " .. tostring(what), W)
        if WoWForeverTourTracker and WoWForeverTourTracker:IsShown() then look("tracker after " .. tostring(what), WoWForeverTourTracker) end
      end
      if failed > bad then say("  step " .. n .. ", before: " .. table.concat(log, "; ", math.max(1, #log - 4))) end
      if failed > 12 then return end
    end
    settle()
    quiet("at the end")
  end)
end

-- ------------------------------------------------------------------ go

if not name then
  for _, id in ipairs(order) do say(id) end
  return
end
assert(tests[name], "no test " .. name)()
if failed > 25 then say("and " .. failed - 25 .. " more") end
say(("%-14s %5d checks, %d failed"):format(name, checked, failed))
stop(failed == 0 and 0 or 1)
