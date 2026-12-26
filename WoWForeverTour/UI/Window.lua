-- The window: Blizzard's portrait frame with the tabs on its right side, as in the client's own windows.
local _, ns = ...
local U = ns.UI

local WIDTH, HEIGHT = 920, 592
local tabs, byId = {}, {}
local frame, current

--- A tab is { id, name, icon, build = function(frame), refresh = function(why) }. It is built when somebody opens it.
function ns.AddTab(tab)
  tabs[#tabs + 1] = tab
  byId[tab.id] = tab
end

local function show(tab, why)
  if not tab.frame then
    tab.frame = CreateFrame("Frame", nil, frame)
    tab.frame:SetPoint("TOPLEFT", 8, -28)
    tab.frame:SetPoint("BOTTOMRIGHT", -8, 8)
    tab.build(tab.frame)
  end
  tab.frame:Show()
  tab.refresh(why or "open")
end

local function pick(id)
  current = byId[id]
  for _, tab in ipairs(tabs) do
    tab.button:SetChecked(tab == current)
    if tab ~= current and tab.frame then tab.frame:Hide() end
  end
  if frame:IsShown() then show(current) end
end

local function create()
  frame = CreateFrame("Frame", "WoWForeverTourFrame", UIParent, "PortraitFrameTemplate")
  frame:Hide()
  frame:SetSize(WIDTH, HEIGHT)
  local place = ns.db.place
  if place then frame:SetPoint(place[1], UIParent, place[2], place[3], place[4]) else frame:SetPoint("CENTER", -20, 20) end
  frame:SetToplevel(true)
  frame:SetTitle("World Tour")
  frame:SetPortraitToAsset("Interface\\Icons\\INV_Misc_Coin_16")
  -- Move it by the title.
  frame:EnableMouse(true)
  U.Movable(frame, frame.TitleContainer, "place")
  -- Our own Hide: the panel manager of the game doesn't know this window.
  frame.CloseButton:SetScript("OnClick", function() frame:Hide() end)
  table.insert(UISpecialFrames, frame:GetName()) -- Escape closes it

  for i, tab in ipairs(tabs) do
    local b = CreateFrame("Frame", nil, frame, "LargeSideTabButtonTemplate")
    if i == 1 then b:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, -60) else b:SetPoint("TOPLEFT", tabs[i - 1].button, "BOTTOMLEFT", 0, -2) end
    b.Icon:SetTexture("Interface\\Icons\\" .. tab.icon)
    b:SetFillToInterior(true)
    b.tooltipText = tab.name
    b:SetCustomOnMouseUpHandler(function(_, button, inside)
      if button == "LeftButton" and inside then pick(tab.id) end
    end)
    b:SetChecked(false)
    tab.button = b
  end

  frame:HookScript("OnShow", function()
    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN)
    -- On a small screen the window gets smaller too.
    local room = math.min(UIParent:GetWidth() / (WIDTH + 90), UIParent:GetHeight() / (HEIGHT + 30))
    frame:SetScale(math.min(1, room))
    ns.NeedPlan()
    show(current)
  end)
  frame:HookScript("OnHide", function() PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE) end)
end

--- Open the window, on a certain tab if you like.
function ns.Open(id)
  if not frame then
    create()
    pick(id or tabs[1].id)
  elseif id and byId[id] ~= current then
    pick(id)
  end
  frame:Show()
end
function ns.Toggle()
  if frame and frame:IsShown() then frame:Hide() else ns.Open() end
end

--- Something changed: draw the open tab again.
local function redraw(why)
  if frame and frame:IsShown() then show(current, why) end
end
ns.On("plan", function() redraw("plan") end)
ns.On("curves", function() redraw("curves") end)
ns.On("settings", function() redraw("settings") end)
ns.On("loot", function() redraw("loot") end)
ns.On("reals", function() redraw("loot") end)
