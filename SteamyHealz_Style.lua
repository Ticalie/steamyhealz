local _, ns = ...

-- Steamy Healz's look: a boiler room in dark iron, with brass edges, rivets and
-- warm copper for what you can press. The colours that show heal sizes are not
-- here: they belong to the Healing display (SteamyHealz_Display.lua).

local Style = {}
ns.Style = Style

local WHITE = "Interface\\Buttons\\WHITE8X8"
local MEDIA = "Interface\\AddOns\\SteamyHealz\\Media\\"
Style.LOGO = MEDIA .. "logo"

Style.C = {
  bg = { 0.098, 0.075, 0.063, 0.97 }, -- #191310
  header = { 0.180, 0.122, 0.090, 1 }, -- #2e1f17
  strip = { 0.063, 0.047, 0.039, 1 }, -- #100c0a
  card = { 0.141, 0.106, 0.086, 1 }, -- #241b16
  tile = { 0.231, 0.165, 0.125, 1 }, -- #3b2a20
  border = { 0.478, 0.361, 0.184, 1 }, -- #7a5c2f, brass
  accent = { 0.949, 0.643, 0.427, 1 }, -- #f2a46d, copper
  text = { 1.000, 0.965, 0.914, 1 }, -- #fff6e9, steam
  muted = { 0.808, 0.725, 0.616, 1 }, -- #ceb99d
  dim = { 0.580, 0.510, 0.427, 1 }, -- #94826d
}

Style.HEX = {
  accent = "|cfff2a46d",
  muted = "|cffceb99d",
  dim = "|cff94826d",
  gain = "|cff5fe38a",
  warn = "|cffffd24d",
  loss = "|cffff6b57",
}

local function unpackColor(c)
  return c[1], c[2], c[3], c[4] or 1
end

function ns.Chat(text) print(Style.HEX.accent .. "Steamy Healz:|r " .. text) end

--- A solid-colour texture on `parent`.
function Style.Rect(parent, color, layer, sublevel)
  local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel or 0)
  t:SetColorTexture(unpackColor(color))
  return t
end

--- Give a frame (BackdropTemplate) a flat fill and a thin edge.
function Style.Box(frame, bg, border)
  frame:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  frame:SetBackdropColor(unpackColor(bg or Style.C.bg))
  frame:SetBackdropBorderColor(unpackColor(border or Style.C.border))
end

local TONES = {
  normal = { bg = Style.C.tile, edge = Style.C.border, text = Style.C.text },
  -- Filled copper: the button that moves things on, or the choice that is on.
  go = { bg = Style.C.accent, edge = Style.C.accent, text = Style.C.strip },
}

local function paintButton(self)
  local tone = TONES[self.tone]
  self:SetBackdropColor(unpackColor(tone.bg))
  self:SetBackdropBorderColor(unpackColor(self:IsMouseOver() and Style.C.text or tone.edge))
  self.label:SetTextColor(unpackColor(tone.text))
end

--- A flat button. button:SetTone("normal" | "go").
function Style.Button(parent, text, width, height)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetSize(width, height)
  Style.Box(b)
  b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  b.label:SetPoint("CENTER")
  b:SetFontString(b.label)
  b:SetText(text or "")
  b.tone = "normal"
  function b:SetTone(tone)
    self.tone = tone
    paintButton(self)
  end
  b:HookScript("OnEnter", paintButton)
  b:HookScript("OnLeave", paintButton)
  b:SetScript("OnMouseDown", function(self) self.label:SetPoint("CENTER", 0, -1) end)
  b:SetScript("OnMouseUp", function(self) self.label:SetPoint("CENTER", 0, 0) end)
  paintButton(b)
  return b
end

--- A small drawn X that hides `target`.
function Style.CloseButton(parent, target)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(24, 24)
  local lines = {}
  for i, angle in ipairs({ math.pi / 4, -math.pi / 4 }) do
    local t = Style.Rect(b, Style.C.muted, "ARTWORK")
    t:SetSize(14, 2)
    t:SetPoint("CENTER")
    t:SetRotation(angle)
    lines[i] = t
  end
  local function tint(color)
    for _, t in ipairs(lines) do t:SetColorTexture(unpackColor(color)) end
  end
  b:SetScript("OnEnter", function() tint(Style.C.text) end)
  b:SetScript("OnLeave", function() tint(Style.C.muted) end)
  b:SetScript("OnClick", function() target:Hide() end)
  return b
end

--- Forever's Gamepad UI: the D-pad moves between the buttons, A clicks, B closes.
local function registerPad(frame)
  local function tell(method)
    local m = GamepadMode and GamepadMode.FrameControlsManager
    if m and m[method] then pcall(m[method], m, frame) end
  end
  frame:HookScript("OnShow", function()
    if InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() then tell("FrameShown") end
  end)
  frame:HookScript("OnHide", function() tell("FrameHidden") end)
end

Style.HEADER, Style.PAD = 42, 18

--- A window of ours, hidden: header with logo, title and close button, dragged by
--- the mouse, closed by Esc, and usable with only a gamepad. Every window is made
--- here. `onShow` runs each time it opens.
--- @return Frame window with .header and .CloseButton
function Style.Window(name, title, width, height, onShow)
  local w = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
  w:SetSize(width, height)
  w:SetPoint("CENTER", 0, 40)
  w:SetFrameStrata("HIGH")
  w:SetToplevel(true)
  w:SetMovable(true)
  w:EnableMouse(true)
  w:RegisterForDrag("LeftButton")
  w:SetScript("OnDragStart", w.StartMoving)
  w:SetScript("OnDragStop", w.StopMovingOrSizing)
  w:SetClampedToScreen(true)
  Style.Box(w)
  if UISpecialFrames then table.insert(UISpecialFrames, name) end

  local header = CreateFrame("Frame", nil, w)
  header:SetPoint("TOPLEFT", 1, -1)
  header:SetPoint("TOPRIGHT", -1, -1)
  header:SetHeight(Style.HEADER)
  Style.Rect(header, Style.C.header):SetAllPoints()
  local pipe = Style.Rect(header, Style.C.border, "ARTWORK")
  pipe:SetPoint("BOTTOMLEFT")
  pipe:SetPoint("BOTTOMRIGHT")
  pipe:SetHeight(2)
  for _, corner in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
    local rivet = w:CreateTexture(nil, "OVERLAY")
    rivet:SetTexture(MEDIA .. "rivet")
    rivet:SetSize(7, 7)
    rivet:SetPoint(corner, corner:find("LEFT") and 4 or -4, corner:find("TOP") and -4 or 4)
  end
  local logo = header:CreateTexture(nil, "ARTWORK")
  logo:SetSize(30, 30)
  logo:SetPoint("LEFT", 14, 1)
  logo:SetTexture(Style.LOGO)
  local text = header:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  text:SetPoint("LEFT", 52, 1)
  text:SetText(Style.HEX.accent .. title .. "|r")

  w.header = header
  w.CloseButton = Style.CloseButton(header, w)
  w.CloseButton:SetPoint("RIGHT", -14, 1)
  w:Hide()
  w:SetScript("OnShow", function(self)
    if onShow then onShow(self) end
    if UIFrameFadeIn then UIFrameFadeIn(self, 0.15, 0, 1) end
  end)
  registerPad(w)
  return w
end

--- A left-aligned text that wraps at `width`, placed from the parent's top left.
function Style.Text(parent, x, y, width, font)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
  fs:SetPoint("TOPLEFT", x, y)
  fs:SetWidth(width)
  fs:SetJustifyH("LEFT")
  fs:SetSpacing(2)
  return fs
end
