local ADDON, ns = ...

-- The bug report: what the addon noticed, as text the player copies by hand. The
-- log stays in the player's own saved file; nothing here sends anything. No
-- names of players go into the log or the report.

local Style = ns.Style
local Report = {}
ns.Report = Report

local KEEP = 150 -- log lines in a report; the saved file has more
local WIDTH, HEIGHT = 620, 440

local window

--- Plain text: no colour codes, and no "|" the text box would read as one.
local function plain(text)
  return (tostring(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|", "/"))
end

function Report.Version()
  local get = C_AddOns and C_AddOns.GetAddOnMetadata
  return get and get(ADDON, "Version") or "?"
end

function Report.Text()
  local db, out = ns.db, {}
  local function line(fmt, ...) out[#out + 1] = plain(fmt:format(...)) end
  local version, build = GetBuildInfo()
  line("Steamy Healz %s, game %s (%s), %s", Report.Version(), tostring(version), tostring(build),
    GetLocale and GetLocale() or "?")
  line("%s, level %s, hold button %s, auto in dungeons %s", tostring((select(2, UnitClass("player")))), tostring(UnitLevel and UnitLevel("player") or "?"),
    tostring(db.hold), db.auto and "on" or "off")
  line("Display: %s", ns.Display.PlaceText())
  out[#out + 1] = ""
  for _, text in ipairs(ns.Lines()) do out[#out + 1] = plain(text) end
  out[#out + 1] = ""
  for _, text in ipairs(ns.KnownLines()) do out[#out + 1] = plain(text) end
  out[#out + 1] = ""
  for i = math.max(1, #db.log - KEEP + 1), #db.log do out[#out + 1] = plain(db.log[i]) end
  return table.concat(out, "\n")
end

local function select()
  window.edit:SetFocus()
  window.edit:HighlightText()
end

local function build()
  window = Style.Window("SteamyHealzReport", "Copy report", WIDTH, HEIGHT, function(self)
    self.text = Report.Text()
    self.edit:SetText(self.text)
    select()
  end)
  Style.Text(window, Style.PAD, -54, WIDTH - Style.PAD * 2):SetText(
    "Press Ctrl+C, then paste it into an issue on github.com/Ticalie/steamyhealz. No keyboard? After you log out, the same log is in the file "
      .. Style.HEX.accent .. "SavedVariables\\SteamyHealz.lua|r in your character's own WTF folder.")
  local box = CreateFrame("Frame", nil, window, "BackdropTemplate")
  box:SetPoint("TOPLEFT", Style.PAD, -106)
  box:SetPoint("BOTTOMRIGHT", -Style.PAD, 56)
  Style.Box(box, Style.C.strip)
  local scroll = CreateFrame("ScrollFrame", nil, box)
  scroll:SetPoint("TOPLEFT", 8, -8)
  scroll:SetPoint("BOTTOMRIGHT", -8, 8)
  local edit = CreateFrame("EditBox", nil, scroll)
  edit:SetMultiLine(true)
  edit:SetAutoFocus(false)
  edit:SetFontObject("GameFontHighlightSmall")
  edit:SetWidth(WIDTH - Style.PAD * 2 - 16)
  edit:SetScript("OnEscapePressed", function() window:Hide() end)
  edit:SetScript("OnTextChanged", function(self, typed) -- for copying, not for writing
    if not typed then return end
    self:SetText(window.text)
    self:HighlightText()
  end)
  scroll:SetScrollChild(edit)
  window.edit = edit
  window:HookScript("OnHide", function() edit:ClearFocus() end)
  local again = Style.Button(window, "Select all", 110, 28)
  again:SetPoint("BOTTOMLEFT", Style.PAD, 16)
  again:SetScript("OnClick", select)
  local close = Style.Button(window, "Close", 110, 28)
  close:SetPoint("LEFT", again, "RIGHT", 8, 0)
  close:SetScript("OnClick", function() window:Hide() end)
end

function Report.Show()
  if not window then build() end
  window:Show()
end
