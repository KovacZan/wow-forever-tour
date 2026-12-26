-- Building blocks of the window. They are made from the client's own templates, fonts and art.
local _, ns = ...

local U = {}
ns.UI = U

U.MEDIA = "Interface\\AddOns\\WoWForeverTour\\Media\\"
-- The coin of the currency itself, for the middle of a text.
U.COIN = "|TInterface\\Icons\\INV_Misc_Coin_16:13:13:0:-1:64:64:5:59:5:59|t"

--- Forever has frames that other versions of the game don't have. Ask before using one.
function U.Has(atlas) return C_Texture.GetAtlasInfo(atlas) ~= nil end

function U.Click() PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) end

-- ------------------------------------------------------------------ text and pictures

--- With a width the text wraps, without one it stays on one line.
function U.Text(parent, font, width, justify)
  local t = parent:CreateFontString(nil, "ARTWORK", font or "GameFontHighlight")
  t:SetJustifyH(justify or "LEFT")
  if width then t:SetWidth(width) else t:SetWordWrap(false) end
  return t
end

--- An icon without the frame that is painted into it.
function U.Icon(parent, size, texture)
  local t = parent:CreateTexture(nil, "ARTWORK")
  t:SetSize(size, size)
  t:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  if texture then t:SetTexture(texture) end
  return t
end

--- A color, a gradient or a line: a texture in one flat color.
function U.Fill(parent, layer, r, g, b, a)
  local t = parent:CreateTexture(nil, layer)
  t:SetColorTexture(r, g, b, a or 1)
  return t
end

-- Pictures of the Encounter Journal. They sit in the corner of a bigger file and have round corners, so take the inside.
local JOURNAL = {
  lbrs = "BlackrockSpire", ubrs = "UpperBlackrockSpire", brd = "BlackrockDepths", live = "Stratholme", ud = "Stratholme",
  scholo = "Scholomance", dme = "DireMaul", dmw = "DireMaul", dmn = "DireMaul", st = "SunkenTemple",
}
--- The picture of a dungeon. The two new ones have none in the game, so they bring their own.
function U.SetPicture(texture, wing)
  if JOURNAL[wing] then
    texture:SetTexture("Interface\\EncounterJournal\\UI-EJ-DUNGEONBUTTON-" .. JOURNAL[wing])
    texture:SetTexCoord(0.025, 0.658, 0.047, 0.688)
  else
    texture:SetTexture(U.MEDIA .. "Art\\" .. wing)
    texture:SetTexCoord(0, 1, 0, 1)
  end
end
--- A dungeon picture with a thin dark frame.
function U.Picture(parent, width, height)
  local edge = U.Fill(parent, "BORDER", 0, 0, 0, 0.9)
  edge:SetSize(width + 2, height + 2)
  local t = parent:CreateTexture(nil, "ARTWORK")
  t:SetSize(width, height)
  t:SetPoint("CENTER", edge)
  t.edge = edge
  return t
end

local FACTION = {
  H = { fly = "Ability_Mount_Wyvern_01", ride = "Ability_Mount_BlackDireWolf", boat = "INV_HordeZeppelinMount" },
  A = { fly = "Ability_Mount_Gryphon_01", ride = "Ability_Mount_RidingHorse", boat = "INV_AllianceShipMount" },
}
local PORTAL = {
  orgrimmar = "Orgrimmar", undercity = "UnderCity", thunderbluff = "ThunderBluff", stormwind = "StormWind", ironforge = "IronForge",
  darnassus = "Darnassus",
}
local TRAVEL = {
  walk = "Ability_Rogue_Sprint", hearth = "INV_Misc_Rune_01", bind = "INV_Misc_Rune_01", recall = "Spell_Nature_AstralRecal",
  moonglade = "Spell_Arcane_TeleportMoonglade", leave = "Spell_Shadow_Teleport", summon = "Spell_Shadow_Twilight",
  zeppelin = "INV_HordeZeppelinMount", tram = "INV_Misc_Gear_01", rest = "INV_Drink_07",
}
--- The icon for one piece of a journey, as { k = kind, b = where to }.
function U.TravelIcon(q)
  local name
  if q.k == "portal" then name = PORTAL[q.b] and "Spell_Arcane_Portal" .. PORTAL[q.b] or "Spell_Arcane_PortalOrgrimmar"
  else name = FACTION[ns.me.cfg.faction][q.k] or TRAVEL[q.k] or "INV_Misc_Map02" end
  return "Interface\\Icons\\" .. name
end

--- A numbered pin like those of the quest log: gold for the one that counts now, dark red for the others,
--- and grey for what pays nothing.
function U.SetPin(art, number, text, now, grey)
  art:SetAtlas(now and "UI-QuestPoi-QuestNumber-SuperTracked" or "UI-QuestPoi-QuestNumber")
  art:SetDesaturated(grey or false)
  number:SetText(text)
  if now then number:SetTextColor(0.15, 0.06, 0) elseif grey then number:SetTextColor(0.85, 0.85, 0.85)
  else number:SetTextColor(NORMAL_FONT_COLOR:GetRGB()) end
end

--- One line of text with a fixed width. A long one gets the smaller font.
function U.SetLine(text, words, font, small)
  text:SetText(words)
  for _, f in ipairs({ font, small }) do
    text:SetFontObject(f)
    text:SetJustifyH("LEFT") -- a font can bring its own
    if text:GetUnboundedStringWidth() <= text:GetWidth() then return end
  end
end

--- The full name of a dungeon if there is room for it, or the short one.
function U.SetName(text, wing, room)
  text:SetText(wing.name)
  if text:GetUnboundedStringWidth() > room then text:SetText(wing.short) end
end

--- The class as an icon.
function U.SetClass(texture, cls)
  texture:SetAtlas("classicon-" .. cls)
end
function U.ClassColor(cls) return RAID_CLASS_COLORS[cls:upper()] end

-- ------------------------------------------------------------------ frames

--- A sunken panel like the ones in the group finder. A `bare` one leaves the background to you.
function U.Panel(parent, width, height, bare)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(width, height)
  f.bg = f:CreateTexture(nil, "BACKGROUND")
  f.bg:SetPoint("TOPLEFT", 3, -3)
  f.bg:SetPoint("BOTTOMRIGHT", -3, 3)
  -- The border is a frame of its own, so that it covers what is in the panel.
  f.edge = CreateFrame("Frame", nil, f)
  f.edge:SetAllPoints()
  f.edge:SetFrameLevel(f:GetFrameLevel() + 20)
  local new = U.Has("common-insideframe")
  if new then
    local border = f.edge:CreateTexture(nil, "BORDER")
    border:SetAtlas("common-insideframe", true)
    border:SetPoint("TOPLEFT", 0, 2)
    border:SetPoint("BOTTOMRIGHT")
  else
    NineSliceUtil.ApplyLayoutByName(f.edge, "InsetFrameTemplate")
  end
  if new and not bare then
    f.bg:SetAtlas("groupfinder-background")
  elseif not bare then
    f.bg:SetTexture("Interface\\FrameGeneral\\UI-Background-Marble", "REPEAT", "REPEAT")
    f.bg:SetHorizTile(true)
    f.bg:SetVertTile(true)
  end
  return f
end

--- Let the player drag `frame` by `handle`. Its place is kept in the account settings under `key`.
--- It stays where it is while `locked` says so.
function U.Movable(frame, handle, key, locked)
  frame:SetMovable(true)
  frame:SetClampedToScreen(true)
  handle:EnableMouse(true)
  handle:RegisterForDrag("LeftButton")
  handle:SetScript("OnDragStart", function()
    if not (locked and locked()) then frame:StartMoving() end
  end)
  handle:SetScript("OnDragStop", function()
    frame:StopMovingOrSizing()
    frame:SetUserPlaced(false) -- the game doesn't have to remember it too
    local point, _, to, x, y = frame:GetPoint()
    ns.db[key] = { point, to, x, y }
  end)
end

--- Headline of a section with a thin line below. Anchor it by its top left corner.
function U.Headline(parent, text, width)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(width, 22)
  f.text = U.Text(f, "GameFontNormalMed3")
  f.text:SetPoint("TOPLEFT")
  f.text:SetText(text)
  local line = f:CreateTexture(nil, "ARTWORK")
  line:SetAtlas("Options_HorizontalDivider")
  line:SetPoint("BOTTOMLEFT")
  line:SetPoint("BOTTOMRIGHT")
  line:SetHeight(1)
  return f
end

--- An area that scrolls. Put things into `child` and call Fit with their height. As long as there is nothing to scroll,
--- `child` also gets the room of the scroll bar: rows that are anchored on both sides fill the panel then.
function U.Scroll(parent, width, height)
  local s = CreateFrame("ScrollFrame", nil, parent, "ScrollFrameTemplate")
  s:SetSize(width, height)
  s.ScrollBar:SetHideIfUnscrollable(false) -- Fit knows it, and the rows depend on it
  s.child = CreateFrame("Frame", nil, s)
  s.child:SetSize(width, 1)
  s:SetScrollChild(s.child)
  function s:Fit(tall)
    local long = tall > height
    local wide = long and width or width + 18
    self.ScrollBar:SetShown(long)
    self:SetWidth(wide)
    self.child:SetSize(wide, math.max(1, tall))
    self:UpdateScrollChildRect()
    local most = math.max(0, tall - self:GetHeight())
    if self:GetVerticalScroll() > most then self:SetVerticalScroll(most) end
  end
  --- Move so that the part from `top` to `bottom` can be seen.
  function s:Reveal(top, bottom)
    local at, page = self:GetVerticalScroll(), self:GetHeight()
    local most = math.max(0, self.child:GetHeight() - page)
    if top < at then at = top elseif bottom > at + page then at = math.min(top, bottom - page) end
    self:SetVerticalScroll(math.min(most, math.max(0, at)))
  end
  return s
end

-- ------------------------------------------------------------------ rows

local ROW = "common-button-list-mid" -- the art of the group finder for its lists
local CORNER = 12 -- of that art, in its own pixels
local FIRST, LAST = { 0, CORNER, -CORNER }, { CORNER, -CORNER, 0 }

--- An atlas in nine pieces: the corners keep their shape at any height, and only what is between them stretches.
--- The game has rules of its own for this art. They are made for rows of one height, and break the light of a picked row
--- apart in others. The file behind the atlas has none, so take the pieces from there.
--- A picked row also has a glow on its left, which would end somewhere in the middle of a wide row. So take the right side
--- only, where the light is even: mirrored it is the left side too, and the part next to the corners is the middle.
local function pieces(parent, layer, atlas)
  local info = C_Texture.GetAtlasInfo(atlas)
  local r, t, b = info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
  local x, y = CORNER / info.width * (r - info.leftTexCoord), CORNER / info.height * (b - t)
  local from, to = { r, r - 2 * x, r - x }, { r - x, r - x, r }
  local v = { t, t + y, b - y, b }
  local out = {}
  for row = 1, 3 do
    for col = 1, 3 do
      local p = parent:CreateTexture(nil, layer)
      p:SetTexture(info.file or info.filename)
      p:SetTexCoord(from[col], to[col], v[row], v[row + 1])
      p:SetPoint("TOPLEFT", parent, (row < 3 and "TOP" or "BOTTOM") .. (col < 3 and "LEFT" or "RIGHT"), FIRST[col], -FIRST[row])
      p:SetPoint("BOTTOMRIGHT", parent, (row < 2 and "TOP" or "BOTTOM") .. (col < 2 and "LEFT" or "RIGHT"), LAST[col], -LAST[row])
      out[#out + 1] = p
    end
  end
  return out
end

--- A row of a list, in the style of the group finder. It can have any height. `row:Pick(on)` lights it up, and the mouse
--- does the same a little, but not to a picked row.
function U.Row(parent, width, height)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(width, height)
  local new = U.Has(ROW)
  if new then pieces(b, "BACKGROUND", ROW) else U.Fill(b, "BACKGROUND", 0, 0, 0, 0.35):SetAllPoints() end
  --- The golden frame of the game, and inside of it the same light everywhere.
  local function light(layer, alpha)
    local parts = new and pieces(b, layer, ROW .. "-selected") or {}
    local inside, edge = U.Fill(b, layer, 1, 0.83, 0.03, new and 0.08 or 0.2), new and 4 or 0
    inside:SetPoint("TOPLEFT", edge, -edge)
    inside:SetPoint("BOTTOMRIGHT", -edge, edge)
    parts[#parts + 1] = inside
    for _, t in ipairs(parts) do
      t:SetBlendMode("ADD")
      t:SetAlpha(alpha)
    end
    return parts
  end
  local on, over = light("BORDER", 1), light("HIGHLIGHT", 0.4)
  function b:Pick(now)
    for i, t in ipairs(on) do
      t:SetShown(now)
      over[i]:SetShown(not now)
    end
  end
  b:Pick(false)
  return b
end

--- Rows that are used again and again: Begin, then Next for each one, then Finish hides the rest.
function U.Pool(create)
  local pool = { all = {}, n = 0 }
  function pool:Begin() self.n = 0 end
  function pool:Next()
    self.n = self.n + 1
    local row = self.all[self.n]
    if not row then
      row = create(self.n)
      self.all[self.n] = row
    end
    row:Show()
    return row
  end
  function pool:Finish()
    for i = self.n + 1, #self.all do
      self.all[i]:Hide()
      self.all[i]:ClearAllPoints() -- so that it doesn't make a scroll area longer
    end
  end
  return pool
end

-- ------------------------------------------------------------------ tooltips

--- A tooltip while the mouse is over the frame. `fill` is a title, or a function that gets the tooltip.
--- Gives back what draws it, for tooltips that learn something new while they are open.
function U.Tip(frame, fill, body)
  local function show(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if type(fill) == "function" then
      if fill(GameTooltip, self) == false then return GameTooltip:Hide() end
    else
      GameTooltip_SetTitle(GameTooltip, fill)
      if body then GameTooltip_AddNormalLine(GameTooltip, body) end
    end
    GameTooltip:Show()
  end
  frame:HookScript("OnEnter", show)
  frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
  return show
end

--- A menu at the mouse. The tooltip makes room for it.
function U.Menu(owner, fill)
  GameTooltip:Hide()
  MenuUtil.CreateContextMenu(owner, function(_, root) fill(root) end)
end

-- ------------------------------------------------------------------ things to click

function U.Button(parent, text, width, click)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, 22)
  b:SetText(text)
  b:SetScript("OnClick", function(self)
    U.Click()
    click(self)
  end)
  return b
end

--- A text that can be clicked, like the names in the quest log.
function U.Link(parent, font, click)
  local b = CreateFrame("Button", nil, parent)
  b.text = U.Text(b, font or "GameFontNormalSmall")
  b.text:SetPoint("LEFT")
  b:SetHeight(14)
  b:SetScript("OnEnter", function(self) self.text:SetTextColor(HIGHLIGHT_FONT_COLOR:GetRGB()) end)
  b:SetScript("OnLeave", function(self) self.text:SetTextColor(NORMAL_FONT_COLOR:GetRGB()) end)
  b:SetScript("OnClick", function(self)
    U.Click()
    click(self)
  end)
  function b:Set(text)
    self.text:SetText(text)
    self:SetWidth(self.text:GetStringWidth())
  end
  return b
end

--- A check box with its name. `get` tells if it is checked, `set` gets the new state.
function U.Check(parent, text, get, set, tip)
  local c = CreateFrame("CheckButton", nil, parent, "MinimalCheckboxTemplate")
  c:SetScale(0.75)
  c.label = U.Text(parent, "GameFontHighlight")
  c.label:SetPoint("LEFT", c, "RIGHT", 3, 0)
  c.label:SetText(text)
  c:SetHitRectInsets(0, -(c.label:GetStringWidth() + 6) / 0.75, 0, 0)
  c:SetScript("OnClick", function(self)
    local on = self:GetChecked() and true or false
    PlaySound(on and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    set(on)
  end)
  function c:Refresh() self:SetChecked(get()) end
  if tip then U.Tip(c, text, tip) end
  return c
end

--- A dropdown. `list` gives { value, text } for each choice, `get` the current value.
function U.Dropdown(parent, width, list, get, set)
  local d = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
  d:SetWidth(width)
  d:SetupMenu(function(_, root)
    local all = list()
    if #all > 16 then root:SetScrollMode(330) end
    for _, q in ipairs(all) do root:CreateRadio(q[2], function(v) return get() == v end, set, q[1]) end
  end)
  function d:Refresh() self:GenerateMenu() end
  return d
end

--- A slider with arrows. `say` turns the value into the text on its right.
function U.Slider(parent, width, low, high, step, say, set)
  local s = CreateFrame("Frame", nil, parent, "MinimalSliderWithSteppersTemplate")
  s:SetWidth(width)
  local M = MinimalSliderWithSteppersMixin
  local quiet = false
  s:Init(low, low, high, (high - low) / step, { [M.Label.Right] = CreateMinimalSliderFormatter(M.Label.Right, say) })
  s:RegisterCallback(M.Event.OnValueChanged, function(_, v)
    if not quiet then set(v) end
  end, s)
  function s:Refresh(v)
    quiet = true
    self:SetValue(v)
    quiet = false
  end
  return s
end

--- A small box for a number. An empty box gives nil to `set`.
function U.Number(parent, width, set)
  local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  e:SetSize(width, 20)
  e:SetAutoFocus(false)
  e:SetMaxLetters(7)
  e:SetJustifyH("RIGHT")
  e:SetTextInsets(0, 6, 0, 0)
  e:SetFontObject("GameFontHighlight")
  e.was = ""
  function e:Refresh(v)
    if self:HasFocus() then return end
    self.was = v and ("%.6g"):format(v) or ""
    self:SetText(self.was)
    self:SetCursorPosition(0)
  end
  e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEscapePressed", function(self)
    self:SetText(self.was)
    self:ClearFocus()
  end)
  e:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
  e:SetScript("OnEditFocusLost", function(self)
    self:HighlightText(0, 0)
    local text = self:GetText():gsub(",", "."):gsub("%s", "")
    if text == self.was then return end
    local v = tonumber(text)
    if text ~= "" and (not v or v < 0 or v > 1e6) then return self:SetText(self.was) end
    self.was = text
    set(v)
  end)
  return e
end

--- A bar that fills up, with a text on it.
function U.Bar(parent, width, height)
  local b = CreateFrame("StatusBar", nil, parent)
  b:SetSize(width, height)
  b:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
  b:SetMinMaxValues(0, 1)
  U.Fill(b, "BACKGROUND", 0, 0, 0, 0.55):SetAllPoints()
  for _, side in ipairs({ "TOP", "BOTTOM" }) do
    local line = U.Fill(b, "OVERLAY", 0.42, 0.34, 0.2, 1)
    line:SetHeight(1)
    line:SetPoint(side .. "LEFT")
    line:SetPoint(side .. "RIGHT")
  end
  for _, side in ipairs({ "LEFT", "RIGHT" }) do
    local line = U.Fill(b, "OVERLAY", 0.42, 0.34, 0.2, 1)
    line:SetWidth(1)
    line:SetPoint("TOP" .. side)
    line:SetPoint("BOTTOM" .. side)
  end
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.text:SetPoint("CENTER", 0, 1)
  return b
end
