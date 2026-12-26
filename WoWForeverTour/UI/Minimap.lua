-- The minimap: a button on its border with the icon of the website, and a line in the game's list of addons.
local _, ns = ...
local U, W = ns.UI, ns.Words

-- Degrees from the right side, against the clock. Forever leaves this place free: the mail is above it, and the eye of
-- the group finder sits further down.
local START = 155
local BEYOND = 3 -- from the edge of the map to the middle of its border

local button

-- ------------------------------------------------------------------ what both of them do

local function click(which)
  if which == "RightButton" then ns.Open("options") else ns.Toggle() end
end
local function tip(owner, more)
  local got, all = ns.Today()
  GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
  GameTooltip_SetTitle(GameTooltip, ns.NAME)
  GameTooltip_AddNormalLine(GameTooltip, ("%d of %s looted today, %d in your purse"):format(got, W.Reals(all), ns.Held()), false)
  GameTooltip_AddInstructionLine(GameTooltip, "Click to open, right click for the options", false)
  if more then GameTooltip_AddInstructionLine(GameTooltip, more, false) end
  GameTooltip:Show()
end

-- The list of addons, see the TOC file.
function WoWForeverTour_OnAddonCompartmentClick(_, which) click(which) end
function WoWForeverTour_OnAddonCompartmentEnter(_, line) tip(line) end
function WoWForeverTour_OnAddonCompartmentLeave() GameTooltip:Hide() end

-- ------------------------------------------------------------------ the button

local function place()
  local a = math.rad(ns.db.angle or START)
  local x, y = math.cos(a), math.sin(a)
  if GetMinimapShape and GetMinimapShape() ~= "ROUND" then -- other addons can make the map square
    local far = math.max(math.abs(x), math.abs(y))
    x, y = x / far, y / far
  end
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER", x * (Minimap:GetWidth() / 2 + BEYOND), y * (Minimap:GetHeight() / 2 + BEYOND))
end

--- While it is dragged: stay on the border, on the side of the mouse.
local function follow()
  local x, y = Minimap:GetCenter()
  local mx, my = GetCursorPosition()
  local s = Minimap:GetEffectiveScale()
  ns.db.angle = math.deg(math.atan2(my / s - y, mx / s - x))
  place()
end

--- Sizes and ring are those of the button that Blizzard has there for events (ExternalEventURLMinimapButtonTemplate).
local function create()
  button = CreateFrame("Button", "WoWForeverTourMinimapButton", Minimap)
  button:SetSize(32, 32)
  button:SetFrameLevel(Minimap:GetFrameLevel() + 7) -- above the border of the map
  button:RegisterForClicks("AnyUp")
  button:RegisterForDrag("LeftButton")

  -- The icon is square, so there is a dot in the same black behind it, and a mask cuts its corners off.
  local back = button:CreateTexture(nil, "BACKGROUND")
  back:SetTexture(U.MEDIA .. "Art\\Dot")
  back:SetVertexColor(0.075, 0.051, 0.047)
  back:SetSize(39, 39)
  back:SetPoint("CENTER")
  local round = button:CreateMaskTexture()
  round:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  round:SetAllPoints()
  local function icon(layer)
    local t = button:CreateTexture(nil, layer)
    t:SetTexture(U.MEDIA .. "Art\\Icon")
    t:SetSize(28, 28)
    t:SetPoint("CENTER")
    t:AddMaskTexture(round)
    return t
  end
  local function ring(layer)
    local t = button:CreateTexture(nil, layer)
    t:SetAtlas("UI-HUD-Minimap-Frame-Cycle")
    t:SetSize(42, 42)
    t:SetPoint("CENTER")
    return t
  end
  local mark = icon("ARTWORK")
  ring("OVERLAY")
  for _, t in ipairs({ icon("HIGHLIGHT"), ring("HIGHLIGHT") }) do
    t:SetBlendMode("ADD")
    t:SetAlpha(0.3)
  end

  local function drop(self)
    self:SetScript("OnUpdate", nil)
    self:UnlockHighlight()
    mark:SetPoint("CENTER")
  end
  button:SetScript("OnClick", function(_, which) click(which) end)
  button:SetScript("OnEnter", function(self)
    if not self:GetScript("OnUpdate") then tip(self, "Drag to move") end
  end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  button:SetScript("OnMouseDown", function() mark:SetPoint("CENTER", 1, -1) end)
  button:SetScript("OnMouseUp", function() mark:SetPoint("CENTER") end)
  button:SetScript("OnDragStart", function(self)
    GameTooltip:Hide()
    self:LockHighlight()
    self:SetScript("OnUpdate", follow)
  end)
  button:SetScript("OnDragStop", drop)
  button:SetScript("OnHide", drop)
  Minimap:HookScript("OnSizeChanged", place)
  place()
end

local function refresh()
  if ns.db.button and not button then create() end
  if button then button:SetShown(ns.db.button) end
end
ns.On("ready", refresh)
ns.On("settings", refresh)
