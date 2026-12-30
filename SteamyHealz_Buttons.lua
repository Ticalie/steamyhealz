local _, ns = ...

-- The Buttons window: which spell each Casting button casts. Three pages in one
-- window, all of plain buttons, so the pad can do everything: the pad itself, the
-- spells for one button, and the ranks of one spell.

local Windows, Style, Spells = ns.Windows, ns.Style, ns.Spells
local WIDTH, PAD = 600, Style.PAD
local INNER = WIDTH - PAD * 2
local GAP = 6
local THIRD = (INNER - GAP * 2) / 3

-- Where a button stands on the first page: column 0-2, row 0-4, like the pad.
local PLACE = { Y = { 1, 0 }, X = { 0, 1 }, B = { 2, 1 }, A = { 1, 2 }, L1 = { 1, 3 }, L3 = { 0, 4 }, View = { 2, 4 } }
local TILE = 48

local window
local buttons, texts = {}, {}
local usedButtons, usedTexts = 0, 0
local slot, spell -- the button and the spell being chosen; nil: an earlier page

local function text(value, y, font)
  usedTexts = usedTexts + 1
  local t = texts[usedTexts]
  if not t then
    t = Style.Text(window, PAD, 0, INNER)
    texts[usedTexts] = t
  end
  t:SetFontObject(font or "GameFontHighlight")
  t:SetText(value)
  t:ClearAllPoints()
  t:SetPoint("TOPLEFT", PAD, -y)
  t:Show()
  return y + math.ceil(t:GetStringHeight() or 14)
end

local function button(label, x, y, w, h, on, press)
  usedButtons = usedButtons + 1
  local b = buttons[usedButtons]
  if not b then
    b = Style.Button(window, "", w, h)
    b:SetScript("OnClick", function(self) self.press() end)
    buttons[usedButtons] = b
  end
  b:SetSize(w, h)
  b.label:SetWidth(w - 10)
  b.label:SetWordWrap(h == TILE) -- a tile has two lines
  b.label:SetMaxLines(h == TILE and 2 or 1)
  b:SetText(label)
  b:SetTone(on and "go" or "normal")
  b:ClearAllPoints()
  b:SetPoint("TOPLEFT", PAD + x, -y)
  b.press = press
  b:Show()
  return b
end

--- Buttons three on a row. items: { { label, on, press } }. Returns the next y.
local function grid(items, y)
  for i, item in ipairs(items) do
    local column = (i - 1) % 3
    button(item[1], column * (THIRD + GAP), y + math.floor((i - 1) / 3) * 34, THIRD, 28, item[2], item[3])
  end
  return y + math.ceil(#items / 3) * 34
end

--- Go to a page. Hidden and shown again, so the pad starts on the new buttons.
local function go(toSlot, toSpell)
  window:Hide()
  slot, spell = toSlot, toSpell
  window:Show()
end

local function padPage(y)
  y = text("Choose a button to change its spell. The D-pad and R1 pick players and stay as they are.", y) + 10
  local setup = ns.db.setup
  if not setup then return text("Your spells are still being read. Open this window again in a moment.", y) + 10 end
  for _, key in ipairs(Spells.SLOTS) do
    local e, at = setup[key], PLACE[key]
    button(Style.HEX.accent .. ns.SlotLabel(key) .. "|r" .. (e and e.own and Style.HEX.muted .. "  your choice|r" or "")
      .. "\n" .. ns.SpellText(e), at[1] * (THIRD + GAP), y + at[2] * (TILE + GAP), THIRD, TILE, false, function() go(key) end)
  end
  y = y + 5 * (TILE + GAP) + 8
  local offer = ns.Offer()
  if #offer > 0 then
    y = text(Style.HEX.warn .. "A better setup is ready|r", y, "GameFontHighlightLarge") + 4
    local lines = {}
    for i, change in ipairs(offer) do
      lines[i] = ns.SlotLabel(change.slot) .. ": " .. ns.SpellText(change.from) .. ", becomes " .. ns.SpellText(change.to)
    end
    y = text(table.concat(lines, "\n"), y) + 4
    y = text(Style.HEX.muted .. "Buttons you chose yourself stay as they are.|r", y) + 8
    button("Use the better setup", 0, y, THIRD, 30, true, function()
      ns.AcceptOffer()
      go()
    end)
    y = y + 38
  end
  button("Back to Settings", 0, y, THIRD, 30, false, function()
    window:Hide()
    Windows.ShowSettings()
  end)
  button("Reset to recommended", THIRD + GAP, y, THIRD, 30, false, function()
    ns.UseRecommended()
    go()
  end)
  return y + 30
end

local function choose(id, exact)
  ns.Assign(slot, id, exact)
  go()
end

local function spellPage(y)
  local now = ns.db.setup[slot]
  y = text("What should " .. Style.HEX.accent .. ns.SlotLabel(slot) .. "|r cast?", y, "GameFontHighlightLarge") + 8
  y = grid({
    { "Back", false, function() go() end },
    { "Recommended", now ~= nil and not now.own, function()
      ns.UseRecommended(slot)
      go()
    end },
    { "Empty: the game's button", now ~= nil and now.own and not now.id, function() choose(nil) end },
  }, y) + 4
  for _, list in ipairs(ns.SpellLists()) do
    y = text(Style.HEX.muted .. list.title .. "|r", y) + 4
    local items = {}
    for i, s in ipairs(list.spells) do
      items[i] = { s.name, now ~= nil and now.id == s.id, function()
        if #s.ranks > 1 then go(slot, s) else choose(s.id) end
      end }
    end
    y = grid(items, y) + 2
  end
  return y
end

local function rankPage(y)
  local now = ns.db.setup[slot]
  local mine = now and now.id == spell.id
  local best = spell.ranks[#spell.ranks]
  y = text(Style.HEX.accent .. ns.SlotLabel(slot) .. "|r: " .. spell.name, y, "GameFontHighlightLarge") + 4
  y = text("Highest rank gets better as you learn new ranks. A rank you choose stays; a lower one costs less mana.", y) + 8
  y = grid({
    { "Back", false, function() go(slot) end },
    { "Highest rank", mine and not now.exact, function() choose(spell.id) end },
  }, y) + 4
  local items = {}
  for i, r in ipairs(spell.ranks) do
    local name = r.rank ~= "" and r.rank or "Rank " .. i
    items[i] = { name .. (r.amount and (" (%d)"):format(r.amount) or "") .. (r == best and ", highest" or ""),
      mine and now.exact == r.id, function() choose(spell.id, r.id) end }
  end
  return grid(items, y)
end

local function render()
  usedButtons, usedTexts = 0, 0
  local y = Style.HEADER + 14
  y = spell and rankPage(y) or slot and spellPage(y) or padPage(y)
  for i = usedButtons + 1, #buttons do buttons[i]:Hide() end
  for i = usedTexts + 1, #texts do texts[i]:Hide() end
  window:SetHeight(y + 16)
end

function Windows.ShowButtons()
  if not window then window = Style.Window("SteamyHealzButtons", "Buttons", WIDTH, 480, render) end
  go()
end
