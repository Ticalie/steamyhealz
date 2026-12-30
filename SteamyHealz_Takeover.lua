local _, ns = ...

-- Steamy Healz was called Going Graceful, a part of Going Goblin. With both on,
-- the two would fight over the same pad buttons, so Steamy Healz stays off until
-- the player turns the old one off here. The old settings come along, once.

local Style = ns.Style
local Takeover = {}
ns.Takeover = Takeover

local OLD = "GoingGraceful"
local KEYS = { "hold", "auto", "tank", "places", "best", "last", "minimap", "shown" }

local window

local function copy(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = copy(x) end
  return out
end

Takeover.CopyOf = copy

--- Take the old addon's settings over the new one's. Pure.
function Takeover.Copy(old, new)
  for _, key in ipairs(KEYS) do new[key] = copy(old[key]) end
end

--- The old addon is on: this one must not start.
function Takeover.Needed()
  return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(OLD) and true or false
end

--- Only until Steamy Healz has run once: after that its own settings count. They
--- go where every character takes its first settings from.
local function copySettings()
  SteamyHealzDB = SteamyHealzDB or {}
  if not SteamyHealzDB.started and not ns.db.started and type(_G.GoingGracefulDB) == "table" then
    Takeover.Copy(_G.GoingGracefulDB, SteamyHealzDB)
  end
end

function Takeover.Show()
  if not window then
    window = Style.Window("SteamyHealzTakeover", "Steamy Healz", 460, 206)
    Style.Text(window, Style.PAD, -58, 424, "GameFontHighlightLarge"):SetText("Going Graceful is now Steamy Healz")
    Style.Text(window, Style.PAD, -84, 424):SetText("Only one of them can use your buttons, so Steamy Healz is waiting. "
      .. "Turn Going Graceful off to start it. Your settings and best scores come along, and the game's interface reloads.")
    local go = Style.Button(window, "Turn off and reload", 200, 32)
    go:SetTone("go")
    go:SetPoint("BOTTOMLEFT", Style.PAD, 18)
    go:SetScript("OnClick", function()
      copySettings()
      C_AddOns.DisableAddOn(OLD)
      ReloadUI()
    end)
    local later = Style.Button(window, "Not now", 110, 32)
    later:SetPoint("LEFT", go, "RIGHT", 10, 0)
    later:SetScript("OnClick", function() window:Hide() end)
  end
  window:Show()
end

--- At login, instead of starting. Copies here too, in case the player turns the
--- old addon off in the game's own addon list.
function Takeover.Start()
  copySettings()
  Takeover.Show()
end
