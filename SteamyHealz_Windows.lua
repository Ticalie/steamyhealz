local _, ns = ...

-- Practice (/steamy), the box that waits for the Hold button to be pressed, and
-- the minimap icon. The Settings window is SteamyHealz_Settings.lua.

local Windows = {}
ns.Windows = Windows

local LEVELS = { { "easy", "Easy" }, { "normal", "Normal" }, { "hard", "Hard" } }
local ROWS = {
  { "right", "Right heal" }, { "wasted", "Wasted healing" }, { "mana", "Mana left" }, { "deaths", "Deaths" },
}
local WIDTH, PAD = 460, ns.Style.PAD
local ICON_NAME = "SteamyHealz"

local practice, asker

--- Give a frame the pad's and keyboard's next presses, or give them back. The
--- game allows this outside a fight only.
function ns.Capture(frame, on)
  if InCombatLockdown() then return end
  frame:EnableKeyboard(on)
  if on then frame:SetPropagateKeyboardInput(false) end
  frame:EnableGamePadButton(on)
end

-- Practice window ---------------------------------------------------------------------

--- The score's rows as coloured text. Pure.
--- @param r table a Sim:Result()
--- @param hex table Style.HEX
function Windows.ScoreText(r, hex)
  local function paint(good, fair, fmt, ...)
    return hex[good and "gain" or fair and "warn" or "loss"] .. fmt:format(...) .. "|r"
  end
  return {
    right = paint(r.share >= 80, r.share >= 50, "%d of %d   %d%%", r.right, r.presses, r.share),
    wasted = paint(r.wasted <= 10, r.wasted <= 25, "%d%%", r.wasted),
    mana = paint(r.mana >= 20, r.mana >= 5, "%d%%", r.mana),
    deaths = paint(r.deaths == 0, false, "%d", r.deaths),
  }
end

local function render()
  local w, db, HEX = practice, ns.db, ns.Style.HEX
  for _, l in ipairs(LEVELS) do
    local best = db.best[l[1]]
    w.best[l[1]]:SetText(HEX.muted .. (best and ("Best %d%%"):format(best) or "Not played") .. "|r")
  end
  local hold = ns.HoldName()
  w.how:SetText(hold
    and ("Hold %s%s|r, pick a player with the D-pad, then press the letter on their bar. Leave grey bars alone.")
      :format(HEX.accent, hold)
    or HEX.warn .. "No Hold button yet: choose one in Settings.|r Until then, practice has the healing buttons on by themselves.")
  local last = db.last
  local level = last and last.level:sub(1, 1):upper() .. last.level:sub(2)
  w.lastTitle:SetText(last and "Last run: " .. level .. (last.early and ", stopped early" or "") or "No run yet")
  local text = last and Windows.ScoreText(last, HEX)
  for _, row in ipairs(ROWS) do
    w.rows[row[1]]:SetText(text and text[row[1]] or HEX.dim .. "-|r")
  end
  w.tip:SetText(w.notice or last and last.tip or "Start with Easy. A run takes a minute and a half.")
end

local function build()
  local Style = ns.Style
  local w = Style.Window("SteamyHealzPractice", "Steamy Healz", WIDTH, 372, render)
  local settings = Style.Button(w.header, "Settings", 80, 26)
  settings:SetPoint("RIGHT", w.CloseButton, "LEFT", -8, 0)
  settings:SetScript("OnClick", function()
    w:Hide()
    Windows.ShowSettings()
  end)

  local function text(font, y) return Style.Text(w, PAD, y, WIDTH - PAD * 2, font) end
  text("GameFontHighlightLarge", -58):SetText("Practice")
  w.how = text("GameFontHighlight", -80)
  w.best = {}
  local bw = (WIDTH - PAD * 2 - 20) / 3
  for i, l in ipairs(LEVELS) do
    local b = Style.Button(w, l[2], bw, 34)
    b.label:SetFontObject("GameFontHighlightLarge")
    b:SetTone("go")
    b:SetPoint("TOPLEFT", PAD + (i - 1) * (bw + 10), -120)
    b:SetScript("OnClick", function() ns.StartPractice(l[1]) end)
    local best = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    best:SetPoint("TOP", b, "BOTTOM", 0, -4)
    w.best[l[1]] = best
  end
  w.lastTitle = text("GameFontHighlightLarge", -186)
  local card = CreateFrame("Frame", nil, w, "BackdropTemplate")
  card:SetPoint("TOPLEFT", PAD, -208)
  card:SetPoint("TOPRIGHT", -PAD, -208)
  card:SetHeight(#ROWS * 24 + 8)
  Style.Box(card, Style.C.card, Style.C.border)
  w.rows = {}
  for i, row in ipairs(ROWS) do
    local y = -8 - (i - 1) * 24
    local label = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("TOPLEFT", 12, y)
    label:SetText(Style.HEX.muted .. row[2] .. "|r")
    local value = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    value:SetPoint("TOPRIGHT", -12, y)
    w.rows[row[1]] = value
  end
  w.tip = text("GameFontHighlight", -324)
  w:HookScript("OnHide", function(self) self.notice = nil end)
  practice = w
end

--- @param notice string|nil a line in place of the last run's tip
function Windows.ShowPractice(notice)
  if not practice then build() end
  practice.notice = notice
  if practice:IsShown() then render() else practice:Show() end
end

function Windows.HidePractice()
  if practice then practice:Hide() end
end

function Windows.TogglePractice()
  if practice and practice:IsShown() then practice:Hide() else Windows.ShowPractice() end
end

-- Do you heal on this character? ----------------------------------------------------------
local question

--- Asked once per character, at login; /steamy asks again where the answer was no.
function Windows.AskHealer()
  if not question then
    local Style = ns.Style
    question = Style.Window("SteamyHealzQuestion", "Steamy Healz", WIDTH, 206)
    Style.Text(question, PAD, -58, WIDTH - PAD * 2, "GameFontHighlightLarge"):SetText("Do you heal on this character?")
    Style.Text(question, PAD, -84, WIDTH - PAD * 2):SetText("Yes gives your gamepad healing buttons for dungeons, with spells that fit "
      .. "your class and level. No keeps Steamy Healz off here; type /steamy if you change your mind.")
    for i, answer in ipairs({ { "Yes, I heal", true }, { "No", false } }) do
      local b = Style.Button(question, answer[1], 140, 32)
      b:SetTone(answer[2] and "go" or "normal")
      b:SetPoint("BOTTOMLEFT", PAD + (i - 1) * 150, 18)
      b:SetScript("OnClick", function()
        question:Hide()
        ns.SetHealer(answer[2])
      end)
    end
  end
  question:Show()
end

-- Choosing the Hold button by pressing it -----------------------------------------------
local function buildAsker()
  local Style = ns.Style
  asker = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
  asker:SetSize(420, 120)
  asker:SetPoint("CENTER", 0, 80)
  asker:SetFrameStrata("FULLSCREEN_DIALOG")
  Style.Box(asker, Style.C.bg, Style.C.accent)
  local title = asker:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  title:SetPoint("TOP", 0, -18)
  title:SetText("Press the button you want to hold")
  asker.note = asker:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  asker.note:SetPoint("TOP", 0, -46)
  asker.note:SetWidth(390)
  asker:Hide()
  -- false: the press goes no further.
  local function pressed(self, key)
    if GetTime() < self.from then return false end
    if key == "ESCAPE" or key == "PAD2" then self:Hide() return false end
    if ns.SetHold(key) then self:Hide() return false end
    self.note:SetText(Style.HEX.warn .. (GetBindingText and GetBindingText(key) or key)
      .. " can't be the Hold button.|r Press another, or B to cancel.")
    return false
  end
  asker:SetScript("OnKeyDown", pressed)
  asker:SetScript("OnGamePadButtonDown", pressed)
  asker:SetScript("OnUpdate", function(self)
    if InCombatLockdown() or GetTime() > self.till then self:Hide() end
  end)
  asker:SetScript("OnHide", function(self)
    ns.Capture(self, false)
    Windows.RefreshSettings()
  end)
end

function Windows.HideAsker()
  if asker then asker:Hide() end
end

function Windows.AskHold()
  if InCombatLockdown() then return end
  if not asker then buildAsker() end
  asker.from, asker.till = GetTime() + 0.3, GetTime() + 15
  asker.note:SetText("A back grip such as R5 needs a keyboard key in Steam's controller layout first, for example F10. B cancels.")
  ns.Capture(asker, true) -- before it shows: the pad's presses go to it from the start
  asker:Show()
end

-- Minimap icon (LibDBIcon) ----------------------------------------------------------------
local function iconTooltip(tt)
  tt:AddLine(ns.Style.HEX.accent .. "Steamy Healz|r")
  local hold = ns.HoldName()
  tt:AddLine(hold and "Hold button: " .. hold or "No Hold button yet", 1, 1, 1)
  tt:AddLine(" ")
  tt:AddLine("|cff9d9d9dClick:|r Practice window")
  tt:AddLine("|cff9d9d9dDrag:|r move icon")
end

function Windows.MakeMinimapIcon()
  local LibStub = _G.LibStub
  local ldb = LibStub and LibStub("LibDataBroker-1.1", true)
  local dbicon = LibStub and LibStub("LibDBIcon-1.0", true)
  if not ldb or not dbicon or dbicon:IsRegistered(ICON_NAME) then return end
  local launcher = ldb:NewDataObject(ICON_NAME, {
    type = "launcher",
    text = "Steamy Healz",
    icon = ns.Style.LOGO,
    OnClick = function() _G.SteamyHealz_Toggle() end,
    OnTooltipShow = iconTooltip,
  })
  if launcher then dbicon:Register(ICON_NAME, launcher, ns.db.minimap) end
end

function Windows.SetMinimapIcon(on)
  ns.db.minimap.hide = not on
  local dbicon = _G.LibStub and _G.LibStub("LibDBIcon-1.0", true)
  if not dbicon or not dbicon:IsRegistered(ICON_NAME) then return end
  if on then dbicon:Show(ICON_NAME) else dbicon:Hide(ICON_NAME) end
end
