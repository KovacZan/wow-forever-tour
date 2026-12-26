-- More ways to open the window: slash commands, a key, and the options of the game.
local _, ns = ...
local U = ns.UI

local HELP = {
  { "/wft", "opens or closes the window" },
  { "/wft share", "sends the tour to your group" },
  { "/wft way", "sets a waypoint to the next dungeon" },
  { "/wft here", "plans the rest of the day from where you are" },
  { "/wft track", "turns the tracker on or off" },
}

SLASH_WOWFOREVERTOUR1 = "/wft"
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

-- A key of your choice, see Bindings.xml.
BINDING_HEADER_WOWFOREVERTOUR = ns.NAME
BINDING_NAME_WOWFOREVERTOUR_TOGGLE = "Open or close the window"
function WoWForeverTour_Toggle() ns.Toggle() end

ns.On("ready", function()
  local page = CreateFrame("Frame")
  page:Hide()
  local title = U.Text(page, "GameFontHighlightHuge")
  title:SetPoint("TOPLEFT", 14, -18)
  title:SetText(ns.NAME)
  local text = U.Text(page, "GameFontHighlight", 560)
  text:SetPoint("TOPLEFT", 14, -56)
  text:SetSpacing(3)
  text:SetText("Plans the fastest way to every dungeon boss that drops Tarnished Undermine Reals. All its options are in its own window.")
  U.Button(page, "Open " .. ns.NAME, 190, function()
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
  Settings.RegisterAddOnCategory((Settings.RegisterCanvasLayoutCategory(page, ns.NAME)))
end)
