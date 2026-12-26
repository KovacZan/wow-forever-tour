-- Ways to open the window: slash commands, the addon button at the minimap, a key, and the options of the game.
local _, ns = ...
local U, W = ns.UI, ns.Words

local NAME = "WoW Forever Tour" -- like in the list of addons
local HELP = {
  { "/tour", "opens or closes the window" },
  { "/tour share", "sends the tour to your group" },
  { "/tour way", "sets a waypoint to the next dungeon" },
  { "/tour here", "plans the rest of the day from where you are" },
  { "/tour track", "turns the tracker on or off" },
}

SLASH_WOWFOREVERTOUR1 = "/tour"
SLASH_WOWFOREVERTOUR2 = "/wft"
SlashCmdList.WOWFOREVERTOUR = function(text)
  local word = text:lower():match("^%s*(%S*)")
  if word == "" then ns.Toggle()
  elseif word == "share" then ns.Share()
  elseif word == "way" then ns.WaypointNext()
  elseif word == "here" then ns.FromHere()
  elseif word == "track" then ns.Track(not ns.me.track)
  else
    for _, q in ipairs(HELP) do ns.Print(("|cffffffff%s|r %s"):format(q[1], q[2])) end
  end
end

-- The list of addons at the minimap, see the TOC file.
function WoWForeverTour_OnAddonCompartmentClick() ns.Toggle() end
function WoWForeverTour_OnAddonCompartmentEnter(_, button)
  local got, all = ns.Today()
  GameTooltip:SetOwner(button, "ANCHOR_LEFT")
  GameTooltip_SetTitle(GameTooltip, NAME)
  GameTooltip_AddNormalLine(GameTooltip, ("%d of %s looted today, %d in your purse."):format(got, W.Reals(all), ns.Held()))
  GameTooltip_AddInstructionLine(GameTooltip, "Click to open")
  GameTooltip:Show()
end
function WoWForeverTour_OnAddonCompartmentLeave() GameTooltip:Hide() end

-- A key of your choice, see Bindings.xml.
BINDING_HEADER_WOWFOREVERTOUR = NAME
BINDING_NAME_WOWFOREVERTOUR_TOGGLE = "Open or close the window"
function WoWForeverTour_Toggle() ns.Toggle() end

ns.On("ready", function()
  local page = CreateFrame("Frame")
  page:Hide()
  local title = U.Text(page, "GameFontHighlightHuge")
  title:SetPoint("TOPLEFT", 14, -18)
  title:SetText(NAME)
  local text = U.Text(page, "GameFontHighlight", 560)
  text:SetPoint("TOPLEFT", 14, -56)
  text:SetSpacing(3)
  text:SetText("Plans the fastest way to every dungeon boss that drops Tarnished Undermine Reals. All its options are in its own window.")
  U.Button(page, "Open World Tour", 160, function()
    if not InCombatLockdown() then HideUIPanel(SettingsPanel) end -- addons can't close it in a fight
    ns.Open()
  end):SetPoint("TOPLEFT", 14, -104)
  local y = 150
  for _, q in ipairs(HELP) do
    local t = U.Text(page, "GameFontHighlight")
    t:SetPoint("TOPLEFT", 16, -y)
    t:SetText(("|cffffd100%s|r  %s"):format(q[1], q[2]))
    y = y + 20
  end
  Settings.RegisterAddOnCategory((Settings.RegisterCanvasLayoutCategory(page, NAME)))
end)
