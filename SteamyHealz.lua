local ADDON, ns = ...
local Rules = ns.Rules

-- Steamy Healz: a held button makes the pad heal. Priests only. What it notices
-- on the way goes into its own log, for the report (SteamyHealz_Report.lua).

-- Every binding and secure attribute is set outside combat and never changes in
-- it. Hidden (secret) values only ever go straight into widgets.

local SIZES = { "small", "medium", "big" }
local COLOR, GREY, LETTER = ns.Display.COLOR, ns.Display.REST, ns.Display.LETTER
local KEY = { small = "PAD1", medium = "PAD3", big = "PAD2", renew = "PAD4", shield = "PADLSHOULDER",
  magic = "PADLSTICK", disease = "PADBACK" }
local DISPELS = { "magic", "disease" }
local PICK = {
  { slot = "up", key = "PADDUP" },
  { slot = "right", key = "PADDRIGHT" },
  { slot = "down", key = "PADDDOWN" },
  { slot = "left", key = "PADDLEFT" },
  { slot = "self", key = "PADRSHOULDER" },
}
-- Ready-made hold buttons; any other button or key is learned by pressing it. A
-- Steam Deck grip (R5) reaches WoW only as the keyboard key Steam Input gives it.
local HOLDS = {
  { key = "PADLSHOULDER", label = "L1" }, { key = "PADRSHOULDER", label = "R1" },
  { key = "PADLSTICK", label = "L3" }, { key = "PADRSTICK", label = "R3" },
}
local SPARE = "PADRSTICK" -- takes over from yourself (R1) or Shield (L1) when that is held
-- Never the hold button: they heal, open the window, or are modifiers (the game
-- turns L2 and R2 into Shift and Ctrl, so a binding on them never fires).
local NOT_HOLD = { PAD1 = true, PAD2 = true, PAD3 = true, PAD4 = true, PADDUP = true, PADDDOWN = true,
  PADDLEFT = true, PADDRIGHT = true, PADFORWARD = true, PADBACK = true, PADLTRIGGER = true, PADRTRIGGER = true, LALT = true, RALT = true, LSHIFT = true, RSHIFT = true,
  LCTRL = true, RCTRL = true, LMETA = true, RMETA = true, ENTER = true, UNKNOWN = true }
-- A spell ID per heal, only to get its name in the client's language; every rank
-- is checked against what the character knows.
local HEAL_IDS = { 2050, 2052, 2053, 2054, 2055, 6063, 6064, 2060, 10963, 10964, 10965, 25314,
  2061, 9472, 9473, 9474, 10915, 10916, 10917 }
local HEAL_NAMES = { 2050, 2054, 2060, 2061 }
local ENGLISH = { ["Lesser Heal"] = true, ["Heal"] = true, ["Greater Heal"] = true, ["Flash Heal"] = true }

local db
local C = {} -- counters for the result lines
local classOf = {} -- slot -> "WARRIOR"
local unitOf = { self = "player" }
local buttons, limits, curves, maxSeen = {}, {}, {}, {}
local lastMax = {} -- name -> max health, for when the game hides it
local sizes, spellIDs = nil, {}
local selected
local dirty = true
local manaFrom
local display -- the Healing display
local sim, simCurves, simSpells, simNote = nil, {}, nil, nil
local startSim, stopSim
local demo = false -- the display is being moved: a made-up group that stands still
local knows = {} -- the buffs the Ready check looks for: fortitude, innerFire
local held = false -- the hold button is down
local autoOn -- the healing buttons are there without holding

-- When Renew ends on a player, and when they can be shielded again (Weakened
-- Soul). Kept on our own clock from the casts: a fight hides buffs from addons.
local ends = {} -- slot -> { renew = time, shield = time }
local sentTo -- the slot the last cast went to
local LASTS = { renew = 15, shield = 15 }
local WEAKENED_SOUL = 6788

local function fighting() return InCombatLockdown() and true or false end
local function readable(v)
  if issecretvalue then
    local ok, secret = pcall(issecretvalue, v)
    return ok and not secret
  end
  return true
end
local function add(key) C[key] = (C[key] or 0) + 1 end
local function log(fmt, ...)
  if not db then return end
  db.log[#db.log + 1] = date("%H:%M:%S ") .. (fighting() and "[fight] " or "") .. string.format(fmt, ...)
  if #db.log > 600 then table.remove(db.log, 1) end
end
local function problem(key, err)
  if not C[key] then
    C[key] = readable(err) and tostring(err) or "hidden error"
    log("%s: %s", key, C[key])
  end
end

-- Spells ----------------------------------------------------------------------
local function known(id)
  if C_SpellBook and C_SpellBook.IsSpellKnown then
    local ok, yes = pcall(C_SpellBook.IsSpellKnown, id)
    return ok and yes
  end
  return IsPlayerSpell and IsPlayerSpell(id)
end

local function bookSpells()
  local out = {}
  local bank = Enum.SpellBookSpellBank.Player
  for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
    local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
    if info and not info.offSpecID then
      for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
        local item = C_SpellBook.GetSpellBookItemInfo(slot, bank)
        if item and item.itemType == Enum.SpellBookItemType.Spell and not item.isPassive then
          out[#out + 1] = { id = item.spellID or item.actionID, name = item.name, rank = item.subName }
        end
      end
    end
  end
  return out
end

local function readSpells()
  local names, heals, seen = {}, {}, {}
  for name in pairs(ENGLISH) do names[name] = true end
  for _, id in ipairs(HEAL_NAMES) do
    local n = C_Spell.GetSpellName(id)
    if n then names[n] = true end
  end
  local function take(id, name, rank)
    if seen[id] or not names[name or ""] then return end
    seen[id] = true
    local text = C_Spell.GetSpellDescription(id)
    if (not text or text == "") and C_Spell.RequestLoadSpellData then C_Spell.RequestLoadSpellData(id) end
    local costs, info = C_Spell.GetSpellPowerCost(id), C_Spell.GetSpellInfo(id)
    heals[#heals + 1] = { id = id, name = name, rank = rank or "", amount = Rules.Amount(text),
      cost = costs and costs[1] and costs[1].cost, text = text, cast = info and info.castTime or nil }
  end
  local book = bookSpells()
  for _, s in ipairs(book) do take(s.id, s.name, s.rank) end
  for _, id in ipairs(HEAL_IDS) do
    if known(id) then take(id, C_Spell.GetSpellName(id), C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(id)) end
  end
  sizes = Rules.Sizes(heals)
  local renew, shield = C_Spell.GetSpellName(139) or "Renew", C_Spell.GetSpellName(17) or "Power Word: Shield"
  local fortitude, innerFire = C_Spell.GetSpellName(1243), C_Spell.GetSpellName(588)
  knows = {}
  for _, s in ipairs(book) do
    if fortitude and s.name == fortitude then
      knows.fortitude = { fortitude, C_Spell.GetSpellName(21562) } -- or the Prayer
    end
    if innerFire and s.name == innerFire then knows.innerFire = { innerFire } end
  end
  spellIDs = {}
  for _, s in ipairs(book) do -- the last one in the book is the highest rank
    if s.name == renew or s.name == "Renew" then spellIDs.renew = s.id end
    if s.name == shield or s.name == "Power Word: Shield" then spellIDs.shield = s.id end
  end
  -- What takes a debuff off a player; Abolish Disease, when known, comes later in the list.
  local removes = { { "magic", 527, "Dispel Magic" }, { "disease", 528, "Cure Disease" }, { "disease", 552, "Abolish Disease" } }
  for _, r in ipairs(removes) do
    local name = C_Spell.GetSpellName(r[2])
    for _, s in ipairs(book) do
      if s.name and (s.name == name or s.name == r[3]) then spellIDs[r[1]] = s.id end
    end
  end
  if sizes then for _, k in ipairs(SIZES) do spellIDs[k] = sizes[k].id end end
  C.heals = #heals
  db.heals = heals
end

-- Players and colours -----------------------------------------------------------
--- A player's name without realm or surname, or nil while the game hides it.
local function shortName(unit)
  local name = UnitName(unit)
  return name and readable(name) and (name:match("^[^%s%-]+") or name) or nil
end

local function assign()
  local list, order = {}, {}
  for i = 1, 4 do
    local unit = "party" .. i
    if UnitExists(unit) then
      local role, max, _, class = UnitGroupRolesAssigned(unit), UnitHealthMax(unit), UnitClass(unit)
      list[#list + 1] = { unit = unit, name = shortName(unit), role = readable(role) and role or nil,
        main = GetPartyAssignment and GetPartyAssignment("MAINTANK", unit) or nil,
        class = readable(class) and class or nil, max = readable(max) and max or nil }
    end
  end
  local tank, how = Rules.Tank(list, db.tank)
  if tank then order[1] = list[tank].unit end
  for i = 1, 4 do
    if "party" .. i ~= order[1] or not tank then order[#order + 1] = "party" .. i end
  end
  if #list > 0 and C.tank ~= how then log("tank on Up: %s", how) end
  C.tank = how
  for i, p in ipairs(PICK) do
    if p.slot ~= "self" then unitOf[p.slot] = order[i] end
    local guid = UnitGUID(unitOf[p.slot])
    if not readable(guid) then guid = nil end
    local e = ends[p.slot]
    if e and guid and e.guid ~= guid then ends[p.slot] = nil end -- someone else sits here now
    local _, class = UnitClass(unitOf[p.slot])
    classOf[p.slot] = readable(class) and class or nil
  end
end

local function makeCurves(lim)
  local set = {}
  local function curve(colorFor)
    local c = C_CurveUtil.CreateColorCurve()
    c:SetType(Enum.LuaCurveType.Step)
    for _, p in ipairs(Rules.Points(lim)) do
      local r, g, b, a = colorFor(p[2])
      c:AddPoint(p[1], CreateColor(r, g, b, a))
    end
    return c
  end
  set.bar = curve(function(size) local k = size and COLOR[size] or GREY return k[1], k[2], k[3], 1 end)
  for _, want in ipairs(SIZES) do
    set[want] = curve(function(size) return 1, 1, 1, size == want and 1 or 0 end)
  end
  return set
end

local function buildCurves(slot)
  local unit = unitOf[slot]
  if not UnitExists(unit) then curves[slot] = nil return end
  local max = UnitHealthMax(unit)
  local canRead = readable(max)
  if fighting() then
    C[canRead and "maxFightOk" or "maxFightHidden"] = true
  else
    C[canRead and "maxCalmOk" or "maxCalmHidden"] = true
  end
  local name = shortName(unit)
  if not canRead then max = name and lastMax[name] or nil elseif name then lastMax[name] = max end
  if curves[slot] and (max == nil or maxSeen[slot] == max) then return end
  maxSeen[slot] = max
  -- No tank role set: the player on Up counts as the tank.
  limits[slot] = Rules.Limits(sizes, max, slot == "up")
  local set = makeCurves(limits[slot])
  curves[slot] = set
  -- The game must agree with our rules on plain numbers.
  for share = 0.0137, 1, 0.05 do -- off the limits themselves, where rounding decides
    local want = Rules.Pick(limits[slot], share)
    local k = want and COLOR[want] or GREY
    local got = set.bar:Evaluate(share)
    if readable(got) and readable(got.r) and math.abs(got.r - k[1]) > 0.01 then
      problem("curveWrong", string.format("%s at %d%%: wrong colour", slot, share * 100))
    end
  end
end

-- Secure buttons ------------------------------------------------------------------
local function targetGuid()
  local g = UnitGUID("target")
  if not readable(g) then return nil, true end
  return g
end

local function makeButton(key)
  local b = CreateFrame("Button", "SteamyHealz_" .. key, UIParent, "SecureActionButtonTemplate")
  b:SetSize(1, 1)
  b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
  b:EnableMouse(false)
  b:RegisterForClicks("AnyDown", "AnyUp")
  b:SetAttribute("useOnKeyDown", true)
  buttons[key] = b
  return b
end

local function makeButtons()
  for _, p in ipairs(PICK) do
    local slot = p.slot
    local b = makeButton("Pick" .. slot)
    b:SetAttribute("type", "focus")
    b:SetScript("PreClick", function(self, _, down) if down then self.before, self.hidden = targetGuid() end end)
    b:SetScript("PostClick", function(self, _, down)
      if not down then return end
      selected = slot
      if autoOn and not held then add("autoPick") end
      if not fighting() then add("pickCalm") return end
      add("pick")
      local now, hidden = targetGuid()
      if not hidden and not self.hidden and now ~= self.before then add("targetMoved") end
      local ok, same = pcall(UnitIsUnit, "focus", unitOf[slot])
      if not ok or not readable(same) then add("pickHidden") elseif same then add("pickRight") elseif UnitExists(unitOf[slot]) then add("pickWrong") end
    end)
  end
  for key in pairs(KEY) do
    local b = makeButton("Cast" .. key)
    b:SetAttribute("type", "spell")
    b:SetAttribute("unit", "focus")
    b:SetScript("PostClick", function(_, _, down)
      if down then add((fighting() and "press_" or "calm_") .. key) end
    end)
  end
end

local function toggleWindow()
  if demo then return ns.Display.CancelMove() end
  if sim then return stopSim() end
  if display then return ns.Windows.TogglePractice() end
  if ns.Takeover.waiting then return ns.Takeover.Show() end
  ns.Chat("this addon is for priests, so it is off on this character.")
end
BINDING_HEADER_STEAMYHEALZ = "Steamy Healz"
BINDING_NAME_STEAMYHEALZ_TOGGLE = "Practice window"
SteamyHealz_Toggle = toggleWindow

local function holdName()
  for _, h in ipairs(HOLDS) do if h.key == db.hold then return h.label end end
  return db.hold and ((GetBindingText and GetBindingText(db.hold)) or db.hold) or nil
end
ns.HOLDS, ns.HoldName = HOLDS, holdName
--- False when the button can't be the Hold button.
function ns.SetHold(key)
  if NOT_HOLD[key] then return false end
  db.hold = key
  C.holdSeen, C.padLost, C.holdTaken, C.layerLost = nil, nil, nil, nil
  dirty = true -- set up again outside combat
  log("hold button: %s", key)
  return true
end
function ns.SetAuto(on)
  db.auto = on or nil
  log("auto in dungeons: %s", on and "yes" or "no")
end
--- @param name string|nil the player who tanks; nil: work it out
function ns.SetTank(name)
  db.tank = name
  dirty = true
  log("tank: %s", name and "picked by the player" or "automatic")
end
function ns.PartyNames()
  local out = {}
  for i = 1, 4 do out[#out + 1] = UnitExists("party" .. i) and shortName("party" .. i) or nil end
  return out
end
--- What is wrong with the chosen Hold button, for the Settings page.
function ns.HoldProblem()
  if C.holdTaken then return "The game keeps this button for itself. Choose another." end
  if C.layerLost then return "The game sees this button but keeps the D-pad. Choose another." end
  if C.padLost then return "This button switches the game out of gamepad mode. Choose another." end
end
local function padFor(key) return key == db.hold and SPARE or key end

-- The hold button is a secure button whose snippet, run by the game itself, puts
-- the healing buttons on the pad while it is down, in a fight too. Letting go
-- clears them, and the game's own bindings below are back.
-- Auto (db.auto): the other way round in a dungeon group.
local bindOwner = CreateFrame("Frame")
local OTHER_MODS = { "SHIFT-", "CTRL-", "CTRL-SHIFT-" } -- the game's own trigger combinations
local APPLY = [[
  self:ClearBindings()
  local held, auto = self:GetAttribute("held"), self:GetAttribute("auto")
  if held == 1 then
    self:SetBindingClick(true, "PADFORWARD", "SteamyHealz_Window", "LeftButton")
  end
  if held == auto then return end
  for i = 1, self:GetAttribute("n") do
    local key = self:GetAttribute("key" .. i)
    self:SetBindingClick(true, key, self:GetAttribute("click" .. i), "LeftButton")
    if auto == 1 then
      for m = 1, 3 do
        local action = self:GetAttribute("mod" .. i .. "x" .. m)
        if action then self:SetBinding(true, self:GetAttribute("pre" .. m) .. key, action) end
      end
    end
  end
]]
local ON_CLICK = [[
  self:SetAttribute("held", down and 1 or 0)
  self:RunAttribute("apply")
]]
local holdButton

local function inDungeonGroup()
  return select(2, IsInInstance()) == "party" and IsInGroup() and true or false
end
--- False while a window has the D-pad and A/B (Gamepad UI): those stay the window's.
local function noWindowOpen()
  local m = GamepadSharedUtility and GamepadSharedUtility.InputBindingManager
  if not (m and InputUtil and InputUtil.IsGamepadUIEnabled()) then return true end
  local ok, core = pcall(m.IsOnlyCoreBindingSetActive, m)
  return not ok or core and true or false
end
local function wantAuto()
  return (db.auto or (sim and not db.hold)) and (sim ~= nil or inDungeonGroup()) and noWindowOpen() and true or false
end

local function actionOf(key) return GetBindingAction(key, true) or "" end
local function ours(key) return actionOf(key):find("SteamyHealz_", 1, true) ~= nil end

local function bindAll(auto)
  holdButton:Execute([[ self:ClearBindings() ]])
  local free = noWindowOpen()
  local n = 0
  local function bind(key, button)
    key, n = padFor(key), n + 1
    holdButton:SetAttribute("key" .. n, key)
    holdButton:SetAttribute("click" .. n, button)
    if free then -- L2/R2 + this button keeps doing what it does now
      local was = actionOf(key)
      for m, mod in ipairs(OTHER_MODS) do
        local own = actionOf(mod .. key)
        own = own ~= "" and own or was
        holdButton:SetAttribute("mod" .. n .. "x" .. m, own ~= "" and own or nil)
      end
    end
  end
  for _, p in ipairs(PICK) do bind(p.key, (sim and "SteamyHealz_SimPick" or "SteamyHealz_Pick") .. p.slot) end
  local can = sim and simSpells or spellIDs
  for key, pad in pairs(KEY) do
    -- A dispel you don't know leaves its button alone.
    if can[key] or not (key == "magic" or key == "disease") then bind(pad, (sim and "SteamyHealz_SimCast" or "SteamyHealz_Cast") .. key) end
  end
  holdButton:SetAttribute("n", n)
  holdButton:SetAttribute("auto", auto and 1 or 0)
  holdButton:SetAttribute("held", held and 1 or 0)
  -- Not while it is down: letting go would then never reach the button.
  if not held then ClearOverrideBindings(bindOwner) end
  if db.hold and not held then
    SetOverrideBindingClick(bindOwner, true, db.hold, "SteamyHealz_Hold", "LeftButton")
    -- Steam can send a grip's key together with a trigger's modifier.
    for _, mod in ipairs(OTHER_MODS) do
      SetOverrideBindingClick(bindOwner, true, mod .. db.hold, "SteamyHealz_Hold", "LeftButton")
    end
    if free and not ours(db.hold) and not C.holdTaken then
      C.holdTaken = true
      log("the game keeps %s for %s", db.hold, actionOf(db.hold))
    end
  end
  holdButton:Execute([[ self:RunAttribute("apply") ]])
  if autoOn ~= auto then log("healing buttons: %s", auto and "on by themselves" or "while holding") end
  autoOn = auto
end

--- The game sets its own pad bindings again when a window closes, over ours.
local function lostBindings()
  if held or not noWindowOpen() then return false end
  if db.hold and not C.holdTaken and not ours(db.hold) then return true end
  return autoOn and not ours("PAD1") or false
end

local function makeHoldButton()
  local b = CreateFrame("Button", "SteamyHealz_Hold", UIParent, "SecureHandlerClickTemplate")
  b:SetSize(1, 1)
  b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
  b:EnableMouse(false)
  b:RegisterForClicks("AnyDown", "AnyUp")
  b:SetAttribute("apply", APPLY)
  b:SetAttribute("_onclick", ON_CLICK)
  for m, mod in ipairs(OTHER_MODS) do b:SetAttribute("pre" .. m, mod) end
  b:HookScript("OnClick", function(_, _, down)
    held = down and true or false
    if not down then return end
    if not C.holdSeen then
      C.holdSeen = true
      log("hold button %s works, D-pad up is now: %s", tostring(db.hold), actionOf("PADDUP"))
    end
    if not autoOn and noWindowOpen() and not ours("PADDUP") then C.layerLost = true end
  end)
  holdButton = b
end

--- The button of a dispel, as written on the marks and in the list of heals.
local function dispelLabels()
  return { magic = db.hold == "PADLSTICK" and "R3" or "L3", disease = "View" }
end

local function setUp()
  if fighting() then dirty = true return end
  dirty = false
  local ok, err = pcall(readSpells)
  if not ok then problem("spellError", err) end
  assign()
  for _, p in ipairs(PICK) do
    buttons["Pick" .. p.slot]:SetAttribute("unit", unitOf[p.slot])
    curves[p.slot] = nil
    ok, err = pcall(buildCurves, p.slot)
    if not ok then problem("colourError", err) end
    local box = display.boxes[p.slot]
    ok, err = pcall(box.SetDispels, box, unitOf[p.slot], spellIDs, dispelLabels())
    if not ok then problem("dispelError", err) end
  end
  for key in pairs(KEY) do buttons["Cast" .. key]:SetAttribute("spell", spellIDs[key]) end
  bindAll(wantAuto())
end

-- Does the game's system for scripted secure buttons work? Not needed; good to know.
local function trySnippet()
  local ok, err = pcall(function()
    local h = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
    h:Execute([[ self:SetAttribute("steamytest", 1) ]])
    assert(h:GetAttribute("steamytest") == 1, "snippet did not run")
  end)
  log("secure snippets: %s", ok and "work" or tostring(err))
  C.snippet = ok and "works" or ("broken: " .. (readable(err) and tostring(err) or "?"))
end

-- The cross ---------------------------------------------------------------------
--- Seconds until Renew ends / Shield works again on a player, or nil.
local function secondsLeft(slot, key)
  local left
  if sim then
    local p = sim.players[slot]
    if key == "shield" then left = p.shieldAt - sim.time
    elseif p.renew then left = p.renew.at - sim.time + (p.renew.left - 1) * 3 end
  elseif ends[slot] and ends[slot][key] then
    left = ends[slot][key] - GetTime()
  end
  return left and left > 0 and math.ceil(left) or nil
end

--- Outside a fight the game tells the real end; it also teaches how long it lasts.
local function checkEnds()
  for slot, e in pairs(ends) do
    for key, id in pairs({ renew = spellIDs.renew, shield = WEAKENED_SOUL }) do
      if e[key] and e.check and GetTime() > e.check then
        local aura = C_UnitAuras.GetUnitAuraBySpellID(unitOf[slot], id)
        if aura and readable(aura.expirationTime) and readable(aura.duration) and aura.duration > 0 then
          e[key] = aura.expirationTime
          if db.lasts[key] ~= aura.duration then
            db.lasts[key] = aura.duration
            log("%s lasts %s s", key, tostring(aura.duration))
          end
        end
      end
    end
    if e.check and GetTime() > e.check then e.check = nil end
  end
end

local function drawCooldowns()
  if sim then return end
  for key, f in pairs(display.heals) do
    local duration = spellIDs[key] and C_Spell.GetSpellCooldownDuration(spellIDs[key])
    if duration then f.cooldown:SetCooldownFromDurationObject(duration) else f.cooldown:Clear() end
  end
end

local function drawHeals()
  local legend = display.heals
  display.boxes.self.hint:SetText(db.hold == "PADRSHOULDER" and "R3" or "R1")
  -- Bright while the healing buttons are on the pad.
  display.panel:SetAlpha((demo or held ~= (autoOn or false)) and 1 or 0.4)
  legend.shield.button:SetText(db.hold == "PADLSHOULDER" and "R3" or "L1")
  local known = sim and simSpells or spellIDs
  for key, f in pairs(legend) do f:SetAlpha(known[key] and 1 or 0.35) end
  local labels = dispelLabels()
  for _, key in ipairs(DISPELS) do -- only there once you know the spell
    legend[key]:SetShown(known[key] ~= nil or demo)
    legend[key].button:SetText(labels[key])
  end
  for _, key in ipairs({ "renew", "shield" }) do -- on the picked player
    local left = selected and secondsLeft(selected, key)
    legend[key].label:SetText(left and left .. " s" or legend[key].text)
    legend[key].label:SetTextColor(1, left and 0.82 or 1, left and 0 or 1)
  end
  local set = selected and (sim and simCurves or curves)[selected]
  local unit = selected and unitOf[selected]
  for _, size in ipairs(SIZES) do
    local lit = legend[size].lit
    if not set or not (sim or UnitExists(unit)) then
      lit:SetVertexColor(1, 1, 1, 0)
    elseif sim then
      local p = sim.players[selected]
      lit:SetVertexColor(set[size]:Evaluate(p.hp / p.max):GetRGBA())
    else
      lit:SetVertexColor(UnitHealthPercent(unit, true, set[size]):GetRGBA())
    end
  end
end

--- "Y 12": Renew runs 12 more seconds. "L1 9": Shield works again in 9.
local function drawTimers(slot)
  local renew, shield = secondsLeft(slot, "renew"), secondsLeft(slot, "shield")
  display.boxes[slot].renew:SetText(renew and "Y " .. renew or "")
  display.boxes[slot].shield:SetText(shield and (db.hold == "PADLSHOULDER" and "R3 " or "L1 ") .. shield or "")
end

local function drawBox(slot)
  local f, unit, set = display.boxes[slot], unitOf[slot], curves[slot]
  local exists = UnitExists(unit)
  f:SetShown(exists)
  if not exists then return end
  f.name:SetText(shortName(unit) or UnitName(unit))
  f:SetClass(classOf[slot])
  f:SetMadeUp(false)
  f.bar:SetMinMaxValues(0, UnitHealthMax(unit))
  f.bar:SetValue(UnitHealth(unit))
  f:SetPicked(selected == slot)
  drawTimers(slot)
  if not set then return end
  f.bar:GetStatusBarTexture():SetVertexColor(UnitHealthPercent(unit, true, set.bar):GetRGBA())
  for _, size in ipairs(SIZES) do
    f.glyphs[size]:SetVertexColor(UnitHealthPercent(unit, true, set[size]):GetRGBA())
  end
end

--- FAR on a player your heals can't reach. The range of the heal itself when the
--- game tells it, else the group's range, which a fight hides from us.
local function drawRange(slot)
  local f, unit = display.boxes[slot], unitOf[slot]
  if slot == "self" or not UnitExists(unit) then return f:SetFar(false) end
  local spell = spellIDs.small or spellIDs.renew or spellIDs.shield
  local reach
  if spell then reach = C_Spell.IsSpellInRange(spell, unit) end
  if readable(reach) and reach ~= nil then
    f:SetFar(not reach)
    if fighting() then C.rangeSpell = true end
    if not reach then C.farSeen = true end
    return
  end
  local inRange, checked = UnitInRange(unit)
  f:SetRange(inRange, checked)
  if fighting() then C.rangeGroup = true end
end

-- Practice --------------------------------------------------------------------------
local function moving()
  local ok, speed = pcall(GetUnitSpeed, "player")
  return ok and readable(speed) and (speed or 0) > 0 or false
end

local function makeSimButtons()
  local function button(name, fn)
    local b = CreateFrame("Button", "SteamyHealz_Sim" .. name, UIParent)
    b:RegisterForClicks("AnyDown")
    b:SetScript("OnClick", function() if sim then fn() end end)
  end
  for _, p in ipairs(PICK) do
    button("Pick" .. p.slot, function() sim:Pick(p.slot) selected = p.slot end)
  end
  for key in pairs(KEY) do
    button("Cast" .. key, function()
      local asks = sim.picked and sim:Asks(sim.picked)
      local running = key == "renew" and sim.picked and secondsLeft(sim.picked, "renew")
      simNote = sim:Press(key, moving())
      if not simNote then
        local wait = math.max(1.5, simSpells[key].cast)
        for _, f in pairs(display.heals) do f.cooldown:SetCooldown(GetTime(), wait) end
        if running then simNote = "|cffffd040Renew still had " .. running .. " s left|r" end
      end
      if simNote or not COLOR[key] then return end
      simNote = asks == key and "|cff40e060Right!|r"
        or asks and "|cffffd040" .. LETTER[asks] .. " was the right one|r"
        or "|cffffd040Grey bar: no heal needed yet|r"
    end)
  end
end

--- The character's own spells as plain numbers; stand-ins for what is missing.
local function practiceSpells()
  local out = {}
  local stand = { small = { 150, 60 }, medium = { 300, 120 }, big = { 450, 190 } }
  for _, k in ipairs(SIZES) do
    local s = sizes and sizes[k]
    out[k] = { amount = s and s.amount or stand[k][1], cost = s and s.cost or stand[k][2],
      cast = s and s.cast and s.cast / 1000 or 2.5 }
  end
  for _, k in ipairs({ "renew", "shield", "magic", "disease" }) do
    local id = spellIDs[k]
    if id then
      local costs = C_Spell.GetSpellPowerCost(id)
      out[k] = { amount = Rules.Amount(C_Spell.GetSpellDescription(id)) or out.medium.amount,
        cost = costs and costs[1] and costs[1].cost or out.medium.cost, cast = 0 }
    end
  end
  return out
end

local function newSim(level)
  local max = UnitHealthMax("player")
  if not readable(max) or max <= 0 then max = 2000 end
  simSpells = practiceSpells()
  local who = { up = { "Brakka", "WARRIOR" }, right = { "Shivs", "ROGUE" }, down = { "Zulrik", "HUNTER" },
    left = { "Ember", "MAGE" }, self = { shortName("player") or "You", "PRIEST" } }
  local players = {}
  for _, p in ipairs(PICK) do
    players[#players + 1] = { slot = p.slot, name = who[p.slot][1], tank = p.slot == "up", max = p.slot == "up" and max * 1.5 or max }
  end
  sim = ns.Sim.New({ players = players, spells = simSpells, level = level })
  sim.level = level
  simCurves = {}
  for slot, p in pairs(sim.players) do p.class = who[slot][2] end
  for slot, p in pairs(sim.players) do simCurves[slot] = makeCurves(p.limits) end
  selected, simNote, manaFrom = nil, nil, nil
  display.rule:Hide()
  for _, f in pairs(display.heals) do f.cooldown:Clear() end
end

function startSim(level)
  if fighting() or sim then return end
  newSim(level)
  ns.Windows.HidePractice() -- an open window would keep the D-pad for itself
  bindAll(wantAuto())
end
ns.StartPractice = startSim

--- Move and size the display, filled with a made-up group.
function ns.StartMove()
  if fighting() or sim then return end
  newSim("easy")
  demo, selected = true, "up"
  for slot, share in pairs({ up = 0.25, right = 0.6 }) do
    sim.players[slot].hp = sim.players[slot].max * share
  end
  sim.players.left.far = true -- show what that looks like
  sim.players.down.debuff = { kind = "magic" }
  ns.Windows.HideSettings()
  display.info:SetText("")
  -- L1 or R1 may be the Hold button: our own bindings step aside.
  ClearOverrideBindings(bindOwner)
  holdButton:Execute([[ self:ClearBindings() ]])
  held = false
  ns.Display.StartMove(function(saved, quiet, presses)
    log("display %s after %d presses", saved and "saved: " .. ns.Display.PlaceText() or "not moved", presses)
    sim, demo, selected = nil, false, nil
    display.info:SetText("")
    if fighting() then return end
    bindAll(wantAuto())
    if not quiet then ns.Windows.ShowSettings() end
  end)
end

--- `quiet` when a real fight starts: no window in the way.
function stopSim(quiet)
  if not sim then return end
  log("Practice (%s)%s", sim.level, sim.over and "" or ", stopped early")
  for _, text in ipairs(sim:Report()) do log("%s", text) end
  local result, notice = sim:Result(), nil
  if result.presses > 0 then
    result.level, result.early = sim.level, not sim.over or nil
    db.last = result
    if sim.over and result.presses >= 5 then
      db.best[sim.level] = math.max(db.best[sim.level] or 0, result.share)
    end
  else
    notice = result.tip
  end
  sim, selected, manaFrom = nil, nil, nil
  display.cast:Hide()
  display.rule:Hide()
  display.info:SetText("")
  if not fighting() then bindAll(wantAuto()) end
  if not quiet then ns.Windows.ShowPractice(notice) end
end

local function drawSim(slot)
  local f, p, set = display.boxes[slot], sim.players[slot], simCurves[slot]
  local share = p.hp / p.max
  f:Show()
  f:SetMadeUp(p.debuff and p.debuff.kind)
  f.name:SetText(p.hp > 0 and p.name or "Dead")
  f:SetClass(p.class)
  f:SetFar(p.far or false)
  f.bar:SetMinMaxValues(0, p.max)
  f.bar:SetValue(p.hp)
  drawTimers(slot)
  f:SetPicked(selected == slot)
  f.bar:GetStatusBarTexture():SetVertexColor(set.bar:Evaluate(share):GetRGBA())
  for _, size in ipairs(SIZES) do f.glyphs[size]:SetVertexColor(set[size]:Evaluate(share):GetRGBA()) end
end

local function stepSim(elapsed)
  if demo then return end
  if not sim.picked then -- the clock starts at the first pick
    local name = holdName()
    sim.waited = (sim.waited or 0) + elapsed
    if sim.waited > 60 then
      log("practice: no player picked in 60 s, hold button %s %s", tostring(name), C.holdSeen and "seen" or "never seen")
      return stopSim()
    end
    display.info:SetText("PRACTICE\n" .. (autoOn and "Pick a player with the D-pad to start"
      or held and "Good! Keep holding and press the D-pad" or "Hold " .. tostring(name) .. " and press the D-pad to start"))
    return
  end
  sim:Step(elapsed, moving())
  if sim.paid then
    sim.paid = nil
    manaFrom = GetTime()
    display.rule:Show()
  end
  local c = sim.cast
  display.cast:SetShown(c ~= nil)
  if c then
    display.cast:SetMinMaxValues(0, math.max(0.01, c.till - c.from))
    display.cast:SetValue(sim.time - c.from)
  end
  display.info:SetText(string.format("PRACTICE  %d s   Mana %d%%%s", math.ceil(sim:Left()),
    math.max(0, sim.mana / sim.maxMana * 100), simNote and "\n" .. simNote or ""))
  if sim.over then stopSim() end
end

-- Ready check, and your mana -------------------------------------------------------------
local function lacks(unit, names)
  for _, name in pairs(names) do
    if C_UnitAuras.GetAuraDataBySpellName(unit, name, "HELPFUL") then return false end
  end
  return true
end

local function readyLine()
  if fighting() or not IsInGroup() then return nil end
  -- Hidden buffs would all look missing.
  if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then return nil end
  local o = { fortitude = {} }
  for _, p in ipairs(PICK) do
    local unit = unitOf[p.slot]
    if knows.fortitude and UnitExists(unit) and UnitIsConnected(unit) and UnitIsVisible(unit)
      and not UnitIsDeadOrGhost(unit) and lacks(unit, knows.fortitude) then
      o.fortitude[#o.fortitude + 1] = p.slot == "self" and "you" or UnitName(unit)
    end
  end
  o.innerFire = knows.innerFire and lacks("player", knows.innerFire) or nil
  local mana, max = UnitPower("player", Enum.PowerType.Mana), UnitPowerMax("player", Enum.PowerType.Mana)
  if readable(mana) and readable(max) and max > 0 then o.mana = mana / max end
  return Rules.Ready(o)
end

local function drawReady()
  if sim then return end
  local line = readyLine()
  display.info:SetText(line and ns.Style.HEX.warn .. line .. "|r" or "")
end

local function drawMana()
  if sim then
    display.mana:SetMinMaxValues(0, sim.maxMana)
    display.mana:SetValue(sim.mana)
  else
    display.mana:SetMinMaxValues(0, UnitPowerMax("player", Enum.PowerType.Mana))
    display.mana:SetValue(UnitPower("player", Enum.PowerType.Mana))
  end
end

-- Checks, for the report ------------------------------------------------------------------
local OK, BAD, WAIT, INFO = "|cff40e060PASS|r  ", "|cffff5040FAIL|r  ", "|cffffd040TODO|r  ", "|cff80c0ffINFO|r  "
local function n(key) return C[key] or 0 end

function ns.Lines()
  local out = {}
  local function line(s) out[#out + 1] = s end
  if C.curveWrong or C.colourError then line(BAD .. "1 Colours: " .. (C.curveWrong or C.colourError))
  elseif C.colourFight then line(OK .. "1 Colours: drawn in a fight. Did they match the health?")
  else line(WAIT .. "1 Colours: get hurt in a fight") end

  if C.maxCalmHidden and C.maxCalmOk then line(INFO .. "2 Max health: hidden now and then, the last known one is used")
  elseif C.maxCalmHidden then line(BAD .. "2 Max health: hidden even outside a fight")
  elseif C.maxCalmOk then line(OK .. "2 Max health: readable" .. (C.maxFightHidden and ", hidden in a fight" or C.maxFightOk and ", in a fight too" or ""))
  else line(WAIT .. "2 Max health") end

  if n("pickWrong") > 0 or n("targetMoved") > 0 then
    line(BAD .. string.format("3 Picking: %d wrong, enemy target changed %d times", n("pickWrong"), n("targetMoved")))
  elseif n("pickRight") >= 5 then line(OK .. string.format("3 Picking: %d right in fights", n("pickRight")))
  elseif n("pickHidden") >= 5 then line(INFO .. "3 Picking: the game hides the answer. Was it the right player?")
  else line(WAIT .. string.format("3 Picking: %d of 5 picks in a fight", n("pick"))) end

  local missing, casts = {}, {}
  for _, k in ipairs(SIZES) do
    casts[#casts + 1] = LETTER[k] .. " " .. n("cast_" .. k)
    if n("cast_" .. k) == 0 then missing[#missing + 1] = LETTER[k] end
  end
  if n("healWrong") > 0 then line(BAD .. string.format("4 Heals: %d went to someone else", n("healWrong")))
  elseif #missing == 0 then line(OK .. "4 Heals landed in fights: " .. table.concat(casts, ", "))
  else line(WAIT .. "4 Heals: still to cast in a fight: " .. table.concat(missing, ", ")) end

  local hold = holdName()
  if not hold then line(WAIT .. "5 Hold button: none chosen yet")
  elseif C.holdTaken then line(BAD .. "5 Hold button: the game keeps " .. hold .. " for itself, choose another")
  elseif C.layerLost then line(BAD .. "5 Hold button: seen, but the D-pad stays the game's")
  elseif C.padLost then line(BAD .. "5 Hold button: it switches the game out of gamepad mode")
  elseif C.holdSeen then line(OK .. "5 Hold button " .. hold .. " works")
  else line(WAIT .. "5 Hold button: hold " .. hold .. " once with this window closed") end

  if C.dispelError then line(BAD .. "6 Dispel marker: " .. C.dispelError)
  elseif not (spellIDs.magic or spellIDs.disease) then line(INFO .. "6 Dispel marker: no spell that removes Magic or Disease yet")
  else
    local t = {}
    for _, k in ipairs(DISPELS) do
      if spellIDs[k] then t[#t + 1] = string.format("%s (%s) %d", tostring(C_Spell.GetSpellName(spellIDs[k])), k, n("cast_" .. k)) end
    end
    line((n("cast_magic") + n("cast_disease") > 0 and OK or WAIT) .. "6 Dispels cast in fights: " .. table.concat(t, ", "))
  end

  if C.manaError then line(BAD .. "7 Mana cue: " .. C.manaError)
  elseif C.manaFight then line(OK .. "7 Mana cue: your casts are seen in a fight")
  else line(WAIT .. "7 Mana cue: cast in a fight") end

  if C.cooldownError or C.timerError then line(BAD .. "Cooldowns: " .. (C.cooldownError or C.timerError))
  elseif C.cooldowns then line(OK .. "Cooldowns: drawn") end
  if db.auto then
    line((n("autoPick") > 0 and OK or WAIT) .. string.format("Auto in dungeons: %d picks without holding", n("autoPick")))
  end
  if C.rangeError then line(BAD .. "Range: " .. C.rangeError)
  elseif C.rangeSpell or C.rangeGroup then
    line((C.farSeen and OK or INFO) .. "Range in a fight: " .. (C.rangeSpell and "the heal's own" or "")
      .. (C.rangeSpell and C.rangeGroup and " and " or "") .. (C.rangeGroup and "the group's" or "")
      .. (C.farSeen and ", FAR was shown" or ""))
  else line(WAIT .. "Range: needs a fight in a group") end
  if C.readyError then line(BAD .. "Ready check: " .. C.readyError)
  elseif C.readySeen then line(OK .. "Ready check: worked out") end
  line(C.blocked and (BAD .. "8 Blocked by the game: " .. C.blocked) or (OK .. "8 Nothing blocked by the game so far"))
  line(INFO .. "Secure snippets: " .. (C.snippet or "?"))
  if sizes then
    local t = {}
    for _, k in ipairs(SIZES) do
      local s = sizes[k]
      t[#t + 1] = string.format("%s = %s %s (%d)", LETTER[k], s.name, s.rank, s.amount)
    end
    line(INFO .. table.concat(t, ",  "))
  else
    line(BAD .. string.format("No heal sizes: %d heals found, no amounts read", n("heals")) .. (C.spellError and (" - " .. C.spellError) or ""))
  end
  return out
end

local function makeWindowButton() -- Hold + Menu
  local t = CreateFrame("Button", "SteamyHealz_Window", UIParent)
  t:RegisterForClicks("AnyDown")
  t:SetScript("OnClick", toggleWindow)
end

-- Loop and events ----------------------------------------------------------------------
local since, slow = 0, 0
local function tick(_, elapsed)
  if sim then stepSim(elapsed) end
  since, slow = since + elapsed, slow + elapsed
  local pad = InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled()
  if held then
    if C.padUI and not pad then C.padLost = true end
  elseif pad then
    C.padUI = true
  end
  if manaFrom then
    local left = 5 - (GetTime() - manaFrom)
    if left <= 0 then manaFrom = nil display.rule:Hide() else display.rule:SetValue(left) end
  end
  if since < 0.1 then return end
  since = 0
  if not fighting() then
    local ok, err = pcall(checkEnds)
    if not ok then problem("timerError", err) end
  end
  display:SetShown(sim ~= nil or held or IsInGroup() and true or false)
  local drawn, why = pcall(drawHeals)
  if not drawn then problem("colourError", why) end
  drawn, why = pcall(drawMana)
  if not drawn then problem("manaError", why) end
  for _, p in ipairs(PICK) do
    local ok, err = pcall(sim and drawSim or drawBox, p.slot)
    if not ok then problem("colourError", err) elseif fighting() and curves[p.slot] then C.colourFight = true end
    if not sim then
      ok, err = pcall(drawRange, p.slot)
      if not ok then
        problem("rangeError", err)
        display.boxes[p.slot]:SetFar(false) -- no answer is better than a wrong one
      end
    end
  end
  if not dirty and not demo and not fighting() and wantAuto() ~= autoOn then bindAll(wantAuto()) end
  if slow < 0.5 then return end
  if not dirty and not demo and not fighting() and lostBindings() then bindAll(wantAuto()) end
  slow = 0
  if dirty and not demo and not fighting() then
    local ok, err = pcall(setUp)
    if not ok then problem("colourError", "setup: " .. tostring(err)) end
  end
  for _, p in ipairs(PICK) do
    local ok, err = pcall(buildCurves, p.slot)
    if not ok then problem("colourError", err) end
  end
  local ok, err = pcall(drawReady)
  if not ok then problem("readyError", err) elseif not fighting() and IsInGroup() then C.readySeen = true end
end

local function sizeOf(spellID)
  for key, id in pairs(spellIDs) do if id == spellID then return key end end
end

local events = {}
function events.UNIT_SPELLCAST_SENT(_, target, _, spellID)
  sentTo = selected
  if not fighting() or not selected then return end
  if not (readable(spellID) and readable(target)) or not sizeOf(spellID) then return end
  local want = UnitName(unitOf[selected])
  if not readable(want) or not want or not target or target == "" then return end
  -- One name can come with a surname or realm the other lacks: "Zorin", "Zorin Hellsinger".
  if target:match("^[^%s%-]+") ~= want:match("^[^%s%-]+") then
    add("healWrong")
    log("heal meant for %s went to someone else", selected)
  end
end
function events.UNIT_SPELLCAST_SUCCEEDED(_, _, spellID)
  if not readable(spellID) then
    if fighting() then problem("manaError", "your own casts are hidden") end
    return
  end
  local key = sizeOf(spellID)
  if key and fighting() then add("cast_" .. key) end
  if LASTS[key or ""] and sentTo then
    local guid = UnitGUID(unitOf[sentTo])
    if not readable(guid) then guid = nil end
    local e = ends[sentTo] or {}
    ends[sentTo] = e
    e.guid, e.check = guid, GetTime() + 0.5
    e[key] = GetTime() + (db.lasts[key] or LASTS[key])
  end
  local costs = C_Spell.GetSpellPowerCost(spellID)
  local cost = costs and costs[1]
  if cost and cost.type == Enum.PowerType.Mana and readable(cost.cost) and cost.cost > 0 then
    manaFrom = GetTime()
    display.rule:Show()
    if fighting() then C.manaFight = true end
  end
end
local function blocked(addon, what)
  if addon ~= ADDON then return end
  problem("blocked", what)
end
function events.SPELL_UPDATE_COOLDOWN()
  local ok, err = pcall(drawCooldowns)
  if ok then C.cooldowns = true else problem("cooldownError", err) end
end
events.ADDON_ACTION_BLOCKED = blocked
events.ADDON_ACTION_FORBIDDEN = blocked
local function again() dirty = true end
events.GROUP_ROSTER_UPDATE = again
function events.PLAYER_ENTERING_WORLD() held, dirty = false, true end
-- Fires just before the fight locks bindings: a window open right then must not
-- leave the whole fight without healing buttons.
function events.PLAYER_REGEN_DISABLED()
  ns.Windows.HideAsker()
  if demo then ns.Display.CancelMove(true) end
  if not sim then display.info:SetText("") end
  if sim then -- a real fight: the real buttons back, before they lock
    stopSim(true)
    bindAll(db.auto and inDungeonGroup() or false)
  end
  if not dirty and not fighting() and db.auto and inDungeonGroup() and not autoOn then bindAll(true) end
end
events.PLAYER_ROLES_ASSIGNED = again
events.SPELLS_CHANGED = again
events.SPELL_TEXT_UPDATE = again
events.PLAYER_EQUIPMENT_CHANGED = again
-- The result lines that changed since they were last logged.
local logged = {}
local function logResults()
  for i, text in ipairs(ns.Lines()) do
    if logged[i] ~= text then
      logged[i] = text
      log("%s", (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
    end
  end
end
function events.PLAYER_REGEN_ENABLED()
  dirty = true
  logResults()
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(self, event, ...)
  if event ~= "PLAYER_LOGIN" then return events[event](...) end
  SteamyHealzDB = SteamyHealzDB or {}
  db = SteamyHealzDB
  db.log = db.log or {}
  db.lasts, db.best = db.lasts or {}, db.best or {}
  ns.db = db
  if type(db.minimap) ~= "table" then db.minimap = { hide = false } end
  if select(2, UnitClass("player")) ~= "PRIEST" then return end
  if ns.Takeover.Needed() then
    ns.Takeover.waiting = true
    return ns.Takeover.Start()
  end
  db.started = true
  log("login on %s, version %s, build %s", date("%Y-%m-%d"), ns.Report.Version(), tostring((select(2, GetBuildInfo()))))
  makeHoldButton()
  makeButtons()
  makeSimButtons()
  display = ns.Display.Build(db)
  ns.display = display
  if ns.Display.markError then problem("dispelError", ns.Display.markError) end
  makeWindowButton()
  ns.Windows.MakeMinimapIcon()
  trySnippet()
  for name in pairs(events) do
    if name:find("^UNIT_") then self:RegisterUnitEvent(name, "player") else self:RegisterEvent(name) end
  end
  self:SetScript("OnUpdate", tick)
  -- By itself only the first time; after that Hold + Menu, the key binding or /steamy.
  if not db.shown then
    db.shown = true
    ns.Windows.ShowPractice()
  end
end)

SLASH_STEAMYHEALZ1 = "/steamy"
SlashCmdList.STEAMYHEALZ = toggleWindow
