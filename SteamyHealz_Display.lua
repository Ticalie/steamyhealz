local _, ns = ...

-- The Healing display (CONTEXT.md): the players in a cross like the D-pad, the
-- heals beside it in a diamond like the face buttons. This file makes the
-- frames, puts the two parts in place, each on its own, and moves them; SteamyHealz.lua fills them, with
-- hidden (secret) values too. Nothing here is secure, so it may change in a fight.

local Display = {}
ns.Display = Display

local WHITE = "Interface\\Buttons\\WHITE8X8"
local SIZES = { "small", "medium", "big" }

-- Dark enough for white text on top.
Display.COLOR = {
  small = { 0.13, 0.60, 0.30 }, medium = { 0.18, 0.44, 0.88 }, big = { 0.84, 0.18, 0.16 },
}
Display.REST = { 0.25, 0.29, 0.27 }

-- What can be taken off a player: the game's name for it and our colour. The
-- first covers the next when a player has more than one.
local DISPEL = {
  { key = "magic", type = "Magic", color = { 0.55, 0.20, 0.80 } },
  { key = "curse", type = "Curse", color = { 0.62, 0.14, 0.42 } },
  { key = "poison", type = "Poison", color = { 0.04, 0.42, 0.40 } },
  { key = "disease", type = "Disease", color = { 0.50, 0.36, 0.08 } },
}

local BOX_W, BOX_H = 156, 40
local PLACE = {
  up = { 0, 46 }, down = { 0, -46 }, left = { -164, 0 }, right = { 164, 0 }, self = { 0, 0 },
}
-- The Casting buttons, placed like the pad's.
local HEALS = {
  { key = "Y", x = 0, y = 63 },
  { key = "X", x = -51, y = 21 },
  { key = "B", x = 51, y = 21 },
  { key = "A", x = 0, y = -21 },
  { key = "L1", x = 0, y = -63 },
  { key = "L3", x = -51, y = -105 },
  { key = "View", x = 51, y = -105 },
}
-- The two parts a player can place and size, and their sizes at 100%.
local PARTS = { players = { 484, 210 }, heals = { 200, 250 } }
local GAP = 22

local Style, db, root
local parts = {}

-- A button's sign: the Deck's and Xbox's letters as the game draws them (its own
-- names for the buttons are 1 to 4), and plain text for the other buttons.
local function glyph(parent, side)
  local g = { image = parent:CreateTexture(nil, "OVERLAY"),
    text = parent:CreateFontString(nil, "OVERLAY", side > 30 and "GameFontHighlightHuge" or "GameFontHighlightLarge") }
  g.image:SetSize(side, side)
  g.shown = g.text
  function g:SetPoint(...)
    self.image:SetPoint(...)
    self.text:SetPoint(...)
  end
  --- @param label string "A", or "L1"
  function g:SetButton(label)
    if self.label == label then return end
    self.label = label
    local atlas = #label == 1 and "Gamepad_Ltr_" .. label .. "_64"
    local drawn = atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
    if drawn then self.image:SetAtlas(atlas) end
    self.text:SetText(label)
    self.shown = drawn and self.image or self.text
    self.image:SetShown(self.shown == self.image)
    self.text:SetShown(self.shown == self.text)
  end
  --- The values may be hidden (secret).
  function g:SetVertexColor(...) self.shown:SetVertexColor(...) end
  return g
end

local function bar(w, h, x, y, color)
  local b = CreateFrame("StatusBar", nil, parts.players)
  b:SetSize(w, h)
  b:SetPoint("CENTER", x, y)
  b:SetStatusBarTexture(WHITE)
  b:SetStatusBarColor(color[1], color[2], color[3])
  Style.Rect(b, Style.C.strip):SetAllPoints()
  return b
end

-- The mark of a debuff you can remove: over the class icon, with its button.
local function fillMark(mark, box, d)
  mark:SetPoint("TOPLEFT", box, "TOPLEFT")
  mark:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT")
  mark:SetWidth(36)
  Style.Rect(mark, d.color):SetAllPoints()
  local text = mark:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  text:SetPoint("CENTER")
  box.markTexts[d.key][#box.markTexts[d.key] + 1] = text
end

-- A fight hides debuffs from addons, so the game's own aura container shows and
-- hides the marks: it puts a button on screen while the player has a debuff of
-- that type, and never tells us. Everything on the button is made up front; in a
-- fight we may not touch it.
local function makeMarks(f)
  f.markTexts, f.madeUp = {}, {}
  for _, d in ipairs(DISPEL) do f.markTexts[d.key] = {} end
  f.real = CreateFrame("Frame", nil, f.top)
  f.real:SetAllPoints()
  for _, d in ipairs(DISPEL) do -- for Practice, where nothing is hidden
    local m = CreateFrame("Frame", nil, f.top)
    fillMark(m, f, d)
    m:Hide()
    f.madeUp[d.key] = m
  end
  local ok, err = pcall(function()
    local c = CreateFrame("AuraContainer", nil, f.real, "CustomAuraContainerTemplate")
    c:SetPoint("CENTER")
    for i, d in ipairs(DISPEL) do
      local made
      c:AddAuraSlot(d.key, "HARMFUL", {
        candidateFilters = { includeDispelTypes = { [d.type] = true } },
        initializeFrame = function(b)
          fillMark(b, f, d)
          b:SetFrameLevel(f.top:GetFrameLevel() + #DISPEL + 1 - i)
          pcall(b.EnableMouse, b, false)
          made = true
        end,
      })
      assert(made, "the game did not make the " .. d.key .. " mark")
    end
    f.auras = c
  end)
  if not ok then Display.markError = err end
  --- Outside a fight only. labels: kind -> "L3", only the kinds a button takes off
  function f:SetDispels(unit, labels)
    for key, texts in pairs(self.markTexts) do
      for _, text in ipairs(texts) do text:SetText(labels[key] or "") end
    end
    if not self.auras then return end
    for _, d in ipairs(DISPEL) do self.auras:SetAuraSlotEnabled(d.key, labels[d.key] ~= nil) end
    self.auras:SetUnit(unit)
    self.auras:UpdateAllAuras() -- someone else may have this unit now
  end
  --- @param key string|nil|false a made-up debuff, nil for none; false: the real ones
  function f:SetMadeUp(key)
    self.real:SetShown(key == false)
    for name, mark in pairs(self.madeUp) do mark:SetShown(name == key) end
  end
end

local function makeBox(slot)
  local f = CreateFrame("Frame", nil, parts.players)
  f:SetSize(BOX_W, BOX_H)
  f:SetPoint("CENTER", PLACE[slot][1], PLACE[slot][2])
  f.edge = Style.Rect(f, Style.C.border)
  f.bar = CreateFrame("StatusBar", nil, f)
  f.bar:SetAllPoints()
  f.bar:SetStatusBarTexture(WHITE)
  Style.Rect(f.bar, Style.C.strip):SetAllPoints()
  f.top = CreateFrame("Frame", nil, f.bar)
  f.top:SetAllPoints()
  f.name = f.top:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  f.name:SetPoint("TOPLEFT", 38, -4)
  f.name:SetWidth(80)
  f.name:SetJustifyH("LEFT")
  f.name:SetWordWrap(false)
  -- What runs on this player: at most two, side by side.
  f.timers = {}
  for i = 1, 2 do
    local t = f.top:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    if i == 1 then t:SetPoint("BOTTOMLEFT", 38, 3) else t:SetPoint("LEFT", f.timers[1], "RIGHT", 7, 0) end
    f.timers[i] = t
  end
  --- @param list table { { text, shield } }; a shield's wait has its own colour
  function f:SetTimers(list)
    for i, t in ipairs(self.timers) do
      local e = list[i]
      t:SetText(e and e.text or "")
      if e and e.shield then t:SetTextColor(1, 0.82, 0.3) else t:SetTextColor(0.65, 1, 0.75) end
    end
  end
  makeMarks(f)
  f.class = f.top:CreateTexture(nil, "ARTWORK")
  f.class:SetSize(28, 28)
  f.class:SetPoint("LEFT", 7, 0)
  f.class:Hide()
  --- @param file string|nil "WARRIOR"; the icon hides when it isn't known
  function f:SetClass(file)
    if self.classFile == file then return end
    self.classFile = file
    local atlas = file and "classicon-" .. file:lower()
    local known = atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
    if known then self.class:SetAtlas(atlas) end
    self.class:SetShown(known and true or false)
  end
  if slot == "self" then -- the D-pad has no button for you: say which one does it
    f.hint = f.top:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.hint:SetPoint("BOTTOM", f.class, "BOTTOM", 0, -4)
    local back = Style.Rect(f.top, { 0, 0, 0, 0.8 }, "ARTWORK", 2)
    back:SetPoint("TOPLEFT", f.hint, "TOPLEFT", -2, 1)
    back:SetPoint("BOTTOMRIGHT", f.hint, "BOTTOMRIGHT", 2, -1)
  end
  f.glyphs = {}
  for _, size in ipairs(SIZES) do
    local g = glyph(f.top, 34)
    g:SetPoint("RIGHT", -3, 0)
    g:SetVertexColor(1, 1, 1, 0)
    f.glyphs[size] = g
  end
  -- Too far away to heal: the box goes dark and FAR stands where the letter was.
  -- Two frames, because a hidden range comes as two hidden answers (see SetRange).
  f.far = CreateFrame("Frame", nil, f.top)
  f.far:SetAllPoints()
  f.far:SetFrameLevel(f.top:GetFrameLevel() + 10) -- over the debuff marks
  f.far:Hide()
  f.farMark = CreateFrame("Frame", nil, f.far)
  f.farMark:SetAllPoints()
  Style.Rect(f.farMark, { 0, 0, 0, 0.55 }):SetAllPoints()
  local spot = Style.Rect(f.farMark, { 0.08, 0.08, 0.08, 1 }, "ARTWORK")
  spot:SetPoint("TOPRIGHT")
  spot:SetPoint("BOTTOMRIGHT")
  spot:SetWidth(42)
  local word = f.farMark:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  word:SetPoint("CENTER", spot, "CENTER")
  word:SetText("FAR")
  word:SetTextColor(1, 0.5, 0.2)
  --- @param far boolean a plain answer
  function f:SetFar(far)
    self.far:SetAlpha(1)
    self.farMark:SetAlpha(1)
    self.far:SetShown(far)
  end
  --- Both may be hidden (secret): marked when the game checked and it is not in range.
  function f:SetRange(inRange, checked)
    self.far:SetAlphaFromBoolean(checked, 1, 0)
    self.farMark:SetAlphaFromBoolean(inRange, 0, 1)
    self.far:Show()
  end
  --- The picked player has a thick white frame, the others a thin dark one.
  function f:SetPicked(on)
    if self.picked == on then return end
    self.picked = on
    local c, w = on and { 1, 1, 1, 1 } or Style.C.border, on and 3 or 1
    self.edge:SetColorTexture(c[1], c[2], c[3], c[4])
    self.edge:ClearAllPoints()
    self.edge:SetPoint("TOPLEFT", -w, w)
    self.edge:SetPoint("BOTTOMRIGHT", w, -w)
  end
  f:SetPicked(false)
  return f
end

local function makeHeal(parent, e)
  local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  f:SetSize(96, 36)
  f:SetPoint("CENTER", e.x, e.y)
  Style.Box(f, Style.C.card, Style.C.border)
  -- White frame when the picked player needs this heal: `lit` shows by its colour
  -- alone (a hidden value may not set alpha), and `inner` covers its middle.
  f.lit = f:CreateTexture(nil, "BORDER")
  f.lit:SetAllPoints()
  f.lit:SetColorTexture(1, 1, 1, 1)
  f.lit:SetVertexColor(1, 1, 1, 0)
  local inner = Style.Rect(f, Style.C.card, "ARTWORK")
  inner:SetPoint("TOPLEFT", 3, -3)
  inner:SetPoint("BOTTOMRIGHT", -3, 3)
  f.line = f:CreateTexture(nil, "ARTWORK", nil, 1)
  f.line:SetPoint("BOTTOMLEFT", 3, 3)
  f.line:SetPoint("BOTTOMRIGHT", -3, 3)
  f.line:SetHeight(3)
  f.button = glyph(f, 26)
  f.button:SetPoint("LEFT", 6, 0)
  f.label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  f.label:SetPoint("RIGHT", -4, 0)
  f.label:SetWidth(58)
  f.label:SetJustifyH("LEFT")
  f.label:SetWordWrap(false)
  --- @param label string the button to press; `text` what it casts; `size` of a Sized heal
  function f:SetSpell(label, text, size)
    self.button:SetButton(label)
    if #label > 1 then self.button:SetVertexColor(1, 0.82, 0.3) end
    self.label:SetWidth(#label > 2 and 46 or 58)
    self.text = text
    local color = size and Display.COLOR[size]
    if color then self.line:SetColorTexture(color[1], color[2], color[3], 1) end
    self.line:SetShown(color ~= nil)
  end
  f.cooldown = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
  f.cooldown:SetPoint("TOPLEFT", 1, -1)
  f.cooldown:SetPoint("BOTTOMRIGHT", -1, 1)
  f.cooldown:SetDrawEdge(false)
  f.cooldown:SetDrawBling(false)
  return f
end

--- Make the display once. Returns its root: boxes, panel, heals, mana, rule, cast, info.
function Display.Build(saved)
  Style, db = ns.Style, saved
  root = CreateFrame("Frame", nil, UIParent)
  root:SetAllPoints(UIParent)
  for name, size in pairs(PARTS) do
    parts[name] = CreateFrame("Frame", nil, root)
    parts[name]:SetSize(size[1], size[2])
  end
  root.boxes = {}
  for slot in pairs(PLACE) do root.boxes[slot] = makeBox(slot) end
  root.panel = parts.heals
  root.heals = {}
  for _, e in ipairs(HEALS) do root.heals[e.key] = makeHeal(root.panel, e) end
  -- Your mana, and under it the wait until mana comes back by itself.
  root.mana = bar(BOX_W, 8, 0, -76, Display.COLOR.medium)
  root.rule = bar(BOX_W, 4, 0, -85, { 1, 0.8, 0 })
  root.rule:SetMinMaxValues(0, 5)
  root.rule:Hide()
  root.cast = bar(BOX_W, 8, 0, 76, Style.C.accent)
  root.cast:Hide()
  root.info = parts.players:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  root.info:SetPoint("BOTTOM", parts.players, "CENTER", 0, 86)
  root.info:SetWidth(484)
  if type(db.places) ~= "table" then db.places = {} end
  Display.Place()
  return root
end

-- Place and size --------------------------------------------------------------------

local function screen()
  return UIParent:GetWidth() or 1230, UIParent:GetHeight() or 768
end

--- A place that keeps something of w x h on a screen of sw x sh. Pure.
function Display.Clamp(x, y, w, h, sw, sh)
  local mx, my = math.max(0, (sw - w) / 2), math.max(0, (sh - h) / 2)
  return math.max(-mx, math.min(mx, x)), math.max(-my, math.min(my, y))
end

local function put(name, p)
  local size, sw, sh = PARTS[name], screen()
  p.x, p.y = Display.Clamp(p.x, p.y, size[1] * p.scale, size[2] * p.scale, sw, sh)
  parts[name]:SetScale(p.scale)
  parts[name]:ClearAllPoints()
  parts[name]:SetPoint("CENTER", UIParent, "CENTER", p.x / p.scale, p.y / p.scale)
end

--- @param places table|nil { players, heals }, each { x, y, scale } from the
--- screen's centre; nil: the saved ones. Players without a place stand above the
--- game's bar; heals without one stand beside the players, at their size.
function Display.Place(places)
  places = places or db.places
  local players, heals = parts.players, parts.heals
  local scale = places.players and places.players.scale or 1
  if places.players then
    put("players", places.players)
  else
    local gameBar = _G.GamepadMainActionBarFrame
    players:SetScale(1)
    players:ClearAllPoints()
    if gameBar then players:SetPoint("BOTTOM", gameBar, "TOP", -110, 50)
    else players:SetPoint("BOTTOM", UIParent, "BOTTOM", -110, 265) end
  end
  if places.heals then
    put("heals", places.heals)
    return
  end
  heals:SetScale(scale)
  heals:ClearAllPoints()
  local right = (places.players and places.players.x or -110) + (PARTS.players[1] / 2 + GAP + PARTS.heals[1]) * scale
  if right > screen() / 2 then
    heals:SetPoint("RIGHT", players, "LEFT", -GAP, -21) -- X and B level with your own box
  else
    heals:SetPoint("LEFT", players, "RIGHT", GAP, -21)
  end
end

-- While moving, the pad's buttons are bound to buttons of ours, as the healing
-- buttons are: a frame that asks for the pad's presses itself got none on a
-- Steam Deck.
local STEP = { UP = { 0, 1 }, DOWN = { 0, -1 }, LEFT = { -1, 0 }, RIGHT = { 1, 0 } }
local SIZE = { SMALLER = -0.05, BIGGER = 0.05 }
local KEYS = {
  PADDUP = "UP", PADDDOWN = "DOWN", PADDLEFT = "LEFT", PADDRIGHT = "RIGHT",
  UP = "UP", DOWN = "DOWN", LEFT = "LEFT", RIGHT = "RIGHT",
  PADLSHOULDER = "SMALLER", PADRSHOULDER = "BIGGER",
  PAD4 = "OTHER", TAB = "OTHER", PAD3 = "RESET",
  PAD1 = "SAVE", ENTER = "SAVE", PAD2 = "CANCEL", ESCAPE = "CANCEL",
}
local NAMES = { players = "Players", heals = "Heals" }

local mover -- the panel with the buttons; mover.grips are the frames round the parts

--- The place of the part being moved; made from where it stands when it has none.
local function current()
  local name = mover.part
  local p = mover.places[name]
  if not p then
    local x, y = parts[name]:GetCenter()
    local ux, uy = UIParent:GetCenter()
    local scale = parts[name]:GetScale() or 1
    p = { x = (x or 0) * scale - (ux or 0), y = (y or 0) * scale - (uy or 0), scale = scale }
    mover.places[name] = p
  end
  return p
end

local function refresh()
  Display.Place(mover.places)
  for name, grip in pairs(mover.grips) do
    local on = name == mover.part
    local c = on and Style.C.accent or Style.C.muted
    grip:SetBackdropBorderColor(c[1], c[2], c[3], on and 1 or 0.5)
    mover.tabs[name]:SetTone(on and "go" or "normal")
  end
  local p = mover.places[mover.part] or mover.part == "heals" and mover.places.players
  mover.size:SetText(("%d%%"):format((p and p.scale or 1) * 100 + 0.5))
end

--- Work on a part. The panel goes to the other half of the screen.
local function choose(name)
  mover.part, mover.way = name, nil
  refresh()
  local _, y = parts[name]:GetCenter()
  local _, uy = UIParent:GetCenter()
  local high = (y or 0) * (parts[name]:GetScale() or 1) > (uy or 0)
  mover:ClearAllPoints()
  mover:SetPoint(high and "BOTTOM" or "TOP", UIParent, high and "BOTTOM" or "TOP", 0, high and 90 or -90)
end

local function step(way)
  local p = current()
  p.x, p.y = p.x + STEP[way][1] * 10, p.y + STEP[way][2] * 10
  refresh()
end

local function bindMover()
  if InCombatLockdown() then return end
  ClearOverrideBindings(mover)
  for key, does in pairs(KEYS) do
    SetOverrideBindingClick(mover, true, key, "SteamyHealz_Move" .. does, "LeftButton")
  end
end

local function stopDrag()
  if mover.dragging then parts[mover.dragging]:StopMovingOrSizing() end
  mover.dragging = nil
end

local function finish(save, quiet)
  if not (mover and mover:IsShown()) then return end
  stopDrag()
  if save then db.places = mover.places end
  if not InCombatLockdown() then ClearOverrideBindings(mover) end
  mover.way = nil
  mover:Hide()
  for _, grip in pairs(mover.grips) do grip:Hide() end
  Display.Place()
  mover.done(save, quiet, mover.presses)
end

local function act(does)
  mover.presses, mover.till = mover.presses + 1, GetTime() + 60
  if does == "SAVE" then finish(true)
  elseif does == "CANCEL" then finish(false)
  elseif does == "OTHER" then choose(mover.part == "players" and "heals" or "players")
  elseif does == "RESET" then
    mover.places[mover.part] = nil
    choose(mover.part)
  elseif SIZE[does] then
    local p = current()
    p.scale = math.max(0.6, math.min(2, p.scale + SIZE[does]))
    refresh()
  else
    step(does)
  end
end

local function press(does, down)
  if not mover:IsShown() then return end
  if not down then
    if mover.way == does then mover.way = nil end
    return
  end
  -- The A that pressed Move must not save at once.
  if GetTime() < mover.from then return end
  if STEP[does] or SIZE[does] then mover.way, mover.again = does, GetTime() + 0.35 end
  act(does)
end

local function makeGrip(name)
  local grip = CreateFrame("Frame", nil, root, "BackdropTemplate")
  grip:SetPoint("TOPLEFT", parts[name], "TOPLEFT", -6, 6)
  grip:SetPoint("BOTTOMRIGHT", parts[name], "BOTTOMRIGHT", 6, -6)
  grip:SetFrameStrata("DIALOG")
  Style.Box(grip, { 0, 0, 0, 0 }, Style.C.accent)
  grip:Hide()
  -- The trackpad, a mouse or a finger drags a part.
  parts[name]:SetMovable(true)
  grip:EnableMouse(true)
  grip:RegisterForDrag("LeftButton")
  grip:SetScript("OnMouseDown", function() if mover.part ~= name then choose(name) end end)
  grip:SetScript("OnDragStart", function()
    current()
    mover.dragging, mover.way = name, nil
    parts[name]:StartMoving()
  end)
  grip:SetScript("OnDragStop", function()
    if mover.dragging ~= name then return end
    stopDrag()
    mover.presses, mover.till = mover.presses + 1, GetTime() + 60
    mover.places[name] = nil
    current()
    refresh()
  end)
  return grip
end

local function makeMover()
  mover = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
  mover:SetSize(420, 172)
  mover:SetFrameStrata("FULLSCREEN_DIALOG")
  mover:EnableMouse(true)
  Style.Box(mover, Style.C.bg, Style.C.accent)
  mover:Hide()
  for _, does in pairs(KEYS) do
    if not _G["SteamyHealz_Move" .. does] then
      local b = CreateFrame("Button", "SteamyHealz_Move" .. does, UIParent)
      b:RegisterForClicks("AnyDown", "AnyUp")
      b:SetScript("OnClick", function(_, _, down) press(does, down) end)
    end
  end
  mover.grips = { players = makeGrip("players"), heals = makeGrip("heals") }

  local function text(font, y, value)
    local fs = mover:CreateFontString(nil, "OVERLAY", font)
    fs:SetPoint("TOP", 0, y)
    fs:SetText(value)
    return fs
  end
  local function button(label, x, y, width, fn)
    local b = Style.Button(mover, label, width, 28)
    b.label:SetFontObject("GameFontHighlight")
    b:SetPoint("TOPLEFT", x, y)
    b:SetScript("OnClick", fn)
    return b
  end
  local function does(what) return function() act(what) end end
  text("GameFontHighlightLarge", -12, "Place and size")
  mover.tabs = {
    players = button(NAMES.players, 16, -40, 90, function() choose("players") end),
    heals = button(NAMES.heals, 112, -40, 90, function() choose("heals") end),
  }
  button("-", 250, -40, 36, does("SMALLER"))
  mover.size = mover:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  mover.size:SetPoint("CENTER", mover, "TOPLEFT", 327, -54)
  button("+", 368, -40, 36, does("BIGGER"))
  button("Save", 16, -78, 124, does("SAVE")):SetTone("go")
  button("Cancel", 148, -78, 124, does("CANCEL"))
  button("Reset", 280, -78, 124, does("RESET"))
  local hint = text("GameFontHighlight", -118,
    "D-pad: move    L1 / R1: size    Y: players or heals\nA: save    B: cancel    X: reset")
  hint:SetSpacing(4)

  mover:SetScript("OnUpdate", function(self)
    local now = GetTime()
    if now > self.till then return finish(false) end
    if now >= self.check then -- a closing window puts the game's own bindings back
      self.check = now + 0.2
      for key, what in pairs(KEYS) do
        if not (GetBindingAction(key, true) or ""):find("SteamyHealz_Move" .. what, 1, true) then
          bindMover()
          break
        end
      end
    end
    if self.way and now >= self.again then -- held down: keep going
      self.again = now + (SIZE[self.way] and 0.1 or 0.03)
      act(self.way)
    end
  end)
end

local function copy(p) return p and { x = p.x, y = p.y, scale = p.scale } or nil end

--- Let the pad move and size both parts. done(saved, quiet, presses) runs once.
function Display.StartMove(done)
  if not mover then makeMover() end
  mover.places = { players = copy(db.places.players), heals = copy(db.places.heals) }
  mover.done, mover.presses = done, 0
  local now = GetTime()
  mover.from, mover.till, mover.check = now + 0.3, now + 60, now + 0.2
  mover:Show()
  for _, grip in pairs(mover.grips) do grip:Show() end
  choose("players")
  bindMover()
end

--- `quiet` when a fight starts: no window opens afterwards.
function Display.CancelMove(quiet)
  finish(false, quiet)
end

--- The saved places in words, for the log.
function Display.PlaceText()
  local out = {}
  for _, name in ipairs({ "players", "heals" }) do
    local p = db.places[name]
    out[#out + 1] = p and ("%s at %d, %d, %d%%"):format(name, p.x, p.y, p.scale * 100 + 0.5) or name .. " at the default"
  end
  return table.concat(out, "; ")
end
