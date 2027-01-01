local ADDON, ns = ...
local Rules, Spells = ns.Rules, ns.Spells

-- Steamy Healz: a held button makes the pad heal, for the classes that can. What
-- it notices on the way goes into its own log, for the report (SteamyHealz_Report.lua).

-- Every binding and secure attribute is set outside combat and never changes in
-- it. Hidden (secret) values only ever go straight into widgets.

local SIZES = { "small", "medium", "big" }
local SIZE_NAME = { small = "Small", medium = "Medium", big = "Big" }
local COLOR, GREY = ns.Display.COLOR, ns.Display.REST
local SLOTS = Spells.SLOTS
local KEY = { A = "PAD1", X = "PAD3", B = "PAD2", Y = "PAD4", L1 = "PADLSHOULDER", L3 = "PADLSTICK", View = "PADBACK" }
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
local SPARE = "PADRSTICK" -- takes over from R1, L1 or L3 when that is held
-- Never the hold button: they heal, open the window, or are modifiers (the game
-- turns L2 and R2 into Shift and Ctrl, so a binding on them never fires).
local NOT_HOLD = { PAD1 = true, PAD2 = true, PAD3 = true, PAD4 = true, PADDUP = true, PADDDOWN = true,
  PADDLEFT = true, PADDRIGHT = true, PADFORWARD = true, PADBACK = true, PADLTRIGGER = true, PADRTRIGGER = true, LALT = true, RALT = true, LSHIFT = true, RSHIFT = true,
  LCTRL = true, RCTRL = true, LMETA = true, RMETA = true, ENTER = true, UNKNOWN = true }
local db
local C = {} -- counters for the result lines
local classOf = {} -- slot -> "WARRIOR"
local unitOf = { self = "player" }
local buttons, limits, curves, maxSeen = {}, {}, {}, {}
local lastMax = {} -- name -> max health, for when the game hides it
local class -- "PRIEST"
local known = {} -- a spell's first ID -> the ranks this character has, lowest first
local slots, sizes = {}, nil -- what each button casts (Spells.Resolve)
local spellIDs = {} -- button -> spell ID
local removes = {} -- kind of debuff -> button
local bookSays -- the known spells as one text, to notice a change
local textsFrom -- when we began to wait for the spells' texts
local offered = 0 -- how many buttons the Recommended setup would change
local selected
local dirty = true
local manaFrom
local display -- the Healing display
local sim, simCurves, simSpells, simNote = nil, {}, nil, nil
local startSim, stopSim
local demo = false -- the display is being moved: a made-up group that stands still
local ready = {} -- the buffs the Ready check looks for: each, you
local held = false -- the hold button is down
local autoOn -- the healing buttons are there without holding

-- When a heal over time ends on a player, and when they can be shielded again
-- (Weakened Soul). Kept on our own clock from the casts: a fight hides buffs.
local ends = {} -- player's slot -> { spell's first ID -> time }
local sentTo -- the slot the last cast went to; nil when it was not one of our buttons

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

-- The picked player can be healed: a friend, and alive.
local CAN_HEAL = "[@focus,help,nodead] 1"

-- The trail: the last picks, presses and casts, kept in memory and written to the
-- log only when a heal went to someone else. Spots on the display, never names.
local Trail = { lines = {}, seats = {} }
function Trail.Note(fmt, ...)
  local t = Trail.lines
  t[#t + 1] = { at = GetTime(), text = string.format(fmt, ...) }
  if #t > 12 then table.remove(t, 1) end
end
--- The spot of the player a unit like "focus" is.
function Trail.Spot(unit)
  if not UnitExists(unit) then return "nobody" end
  local hidden
  for _, p in ipairs(PICK) do
    local ok, same = pcall(UnitIsUnit, unit, unitOf[p.slot])
    if not ok or not readable(same) then hidden = true elseif same then return p.slot end
  end
  return hidden and "hidden" or "outside the group"
end
--- Every spot with this name: two players can share a first name.
function Trail.Named(name)
  local out = {}
  for _, p in ipairs(PICK) do
    local other = UnitName(unitOf[p.slot])
    if not readable(other) then return "hidden" end
    if other and other:match("^[^%s%-]+") == name:match("^[^%s%-]+") then out[#out + 1] = p.slot end
  end
  return #out > 0 and table.concat(out, " or ") or "outside the group"
end
function Trail.Guid(unit)
  local guid = UnitGUID(unit)
  return readable(guid) and guid or nil
end
local function ago(at) return at and string.format("%.1f s before", GetTime() - at) or "never" end
function Trail.Picked(slot)
  Trail.pick = { slot = slot, at = GetTime(), guid = Trail.Guid(unitOf[slot]) }
  Trail.Note("pick %s, focus is %s", slot, Trail.Spot("focus"))
end
--- Why the picked player can't get a heal: "dead", "can't be healed" or "hidden";
--- nil when they can. "can't be healed, dead or not is hidden": the game won't say.
function Trail.Unfit()
  local can = SecureCmdOptionParse(CAN_HEAL)
  if not readable(can) then return "hidden" end
  if can then return nil end
  local dead = UnitIsDeadOrGhost("focus")
  if not readable(dead) then return "can't be healed, dead or not is hidden" end
  return dead and "dead" or "can't be healed"
end
function Trail.Pressed(key)
  Trail.press = { key = key, at = GetTime() }
  local unfit = buttons["Cast" .. key]:GetAttribute("unit") == "focus" and Trail.Unfit() or nil
  Trail.Note("press %s, focus is %s%s", key, Trail.Spot("focus"), unfit and ", " .. unfit or "")
  if not unfit or unfit == "hidden" or not fighting() then return end
  add("heldBack")
  -- Once for each pick, however often the button is pressed.
  if Trail.pick and not Trail.pick.held then
    Trail.pick.held = true
    log("%s held back: %s, %s", key, tostring(selected), unfit)
  end
end
--- Whether someone else sits on a spot now than when it was picked.
function Trail.SamePlayer()
  local pick = Trail.pick
  local now = pick and Trail.Guid(unitOf[pick.slot])
  if not pick or not pick.guid or not now then return "unknown" end
  return pick.guid == now and "yes" or "no"
end
--- Logs when another player sits on a spot, a fight included.
function Trail.Seats(why)
  local changed = {}
  for _, p in ipairs(PICK) do
    local unit = unitOf[p.slot]
    local guid = unit and Trail.Guid(unit) or false
    if Trail.seats[p.slot] ~= nil and Trail.seats[p.slot] ~= guid then
      changed[#changed + 1] = p.slot .. (guid and "" or " (empty)")
    end
    Trail.seats[p.slot] = guid
  end
  if #changed == 0 then return end
  Trail.moved = GetTime()
  log("%s: someone else on %s; picked %s, focus is %s", why, table.concat(changed, ", "), tostring(selected), Trail.Spot("focus"))
end
function Trail.Wrong(target, spellID)
  local press, pick = Trail.press, Trail.pick
  log("heal meant for %s went to %s: spell %d, focus is %s, target is %s", selected, Trail.Named(target), spellID,
    Trail.Spot("focus"), Trail.Spot("target"))
  log("  last press %s %s; picked %s %s, same player there: %s; group moved %s; hold %s, auto %s", press and press.key or "none",
    ago(press and press.at), pick and pick.slot or "none", ago(pick and pick.at), Trail.SamePlayer(), ago(Trail.moved),
    held and "down" or "up", autoOn and "on" or "off")
  log("  the picked player: %s", Trail.Unfit() or "alive and can be healed")
  for _, line in ipairs(Trail.lines) do log("  %s: %s", ago(line.at), line.text) end
  Trail.lines = {}
end
--- The trail must never stop a heal or the display.
function Trail.Try(what, ...)
  local ok, err = pcall(Trail[what], ...)
  if not ok then problem("trailError", err) end
end

-- Spells ----------------------------------------------------------------------
local function has(id)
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

local function readRank(id, rank)
  local text = C_Spell.GetSpellDescription(id)
  if (not text or text == "") and C_Spell.RequestLoadSpellData then C_Spell.RequestLoadSpellData(id) end
  local costs, info = C_Spell.GetSpellPowerCost(id), C_Spell.GetSpellInfo(id)
  return { id = id, rank = rank or "", number = tonumber((rank or ""):match("%d+")) or 0, text = text,
    amount = Rules.Amount(text), cost = costs and costs[1] and costs[1].cost, cast = info and info.castTime or nil }
end

--- Which of the class's spells this character has, by name in the client's language.
local function readKnown()
  local book, out = bookSpells(), {}
  for _, e in ipairs(Spells.CLASS[class]) do
    local ranks, seen = {}, {}
    local function take(id, rank)
      if not id or seen[id] then return end
      seen[id] = true
      ranks[#ranks + 1] = readRank(id, rank)
    end
    local name = C_Spell.GetSpellName(e.id)
    for _, s in ipairs(book) do
      if s.name and (s.name == name or s.name == e.name) then take(s.id, s.rank) end
    end
    -- The spell book may show only the highest rank.
    for _, id in ipairs(e.ranks or {}) do
      if not seen[id] and has(id) then take(id, C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(id)) end
    end
    local order = {}
    for i, id in ipairs(e.ranks or {}) do order[id] = i end
    for i, one in ipairs(ranks) do one.place = order[one.id] or one.number > 0 and one.number or i end
    table.sort(ranks, function(a, b)
      if a.place ~= b.place then return a.place < b.place end
      return a.id < b.id
    end)
    if #ranks > 0 then out[e.id] = ranks end
  end
  return out
end

--- One text for the known spells: a changed one means a spell or rank was learned.
local function bookText()
  local ids = {}
  for _, ranks in pairs(known) do for _, one in ipairs(ranks) do ids[#ids + 1] = one.id end end
  table.sort(ids)
  return table.concat(ids, " ")
end

--- The recommendation compares amounts, so it waits until every heal's text is
--- in; after ten seconds the costs have to do.
--- @return table|nil the known spells to compare
local function comparable()
  local missing = false
  for id, ranks in pairs(known) do
    if Spells.Find(class, id).kind == "heal" then
      for _, one in ipairs(ranks) do missing = missing or not one.amount end
    end
  end
  if not missing then textsFrom = nil return known end
  textsFrom = textsFrom or GetTime()
  if GetTime() - textsFrom < 10 then return nil end
  textsFrom = nil
  local out = {}
  for id, ranks in pairs(known) do
    out[id] = {}
    for i, one in ipairs(ranks) do out[id][i] = { id = one.id, amount = one.cost or one.id } end
  end
  return out
end

local function countOffer() offered = db.setup and db.recommended and #Spells.Offer(db.setup, db.recommended) or 0 end

--- The first setup is the recommended one. After that a better one is only offered.
local function recommend()
  local says = bookText()
  if says == "" or says == bookSays and db.setup then return end
  local from = comparable()
  if not from then return end
  bookSays = says
  if db.book == says and db.setup then return countOffer() end
  db.book, db.recommended = says, Spells.Recommend(class, from)
  if not db.setup then
    db.setup = {}
    for _, slot in ipairs(SLOTS) do db.setup[slot] = Spells.Copy(db.recommended[slot]) end
    log("recommended setup taken")
  end
  countOffer()
  if offered > 0 then
    log("better setup offered: %d buttons", offered)
    ns.Chat("a better setup is ready for you. See Settings, Buttons.")
  end
end

local function readSpells()
  known = readKnown()
  recommend()
  slots, sizes = Spells.Resolve(class, db.setup or {}, known)
  removes, spellIDs = Spells.Removes(slots), {}
  for slot, s in pairs(slots) do spellIDs[slot] = s.rank.id end
  ready = {}
  for part, buff in pairs(Spells.READY[class]) do
    local names, asked = {}, false
    for _, id in ipairs(buff.ids) do
      names[#names + 1] = C_Spell.GetSpellName(id)
      asked = asked or known[id] ~= nil
    end
    for _, id in ipairs(buff.also or {}) do names[#names + 1] = C_Spell.GetSpellName(id) end
    ready[part] = asked and { label = buff.label, names = names } or nil
  end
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
  Trail.Try("Seats", "set up")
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
local holdButton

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

-- The game can cast a heal on you when its player is dead. This snippet, run by the
-- game on each press, a fight included, drops the press instead.
local HOLD_BACK = string.format([[
  if self:GetAttribute("unit") == "focus" and not SecureCmdOptionParse("%s") then return false end
]], CAN_HEAL)

local function makeButtons()
  for _, p in ipairs(PICK) do
    local slot = p.slot
    local b = makeButton("Pick" .. slot)
    b:SetAttribute("type", "focus")
    b:SetScript("PreClick", function(self, _, down) if down then self.before, self.hidden = targetGuid() end end)
    b:SetScript("PostClick", function(self, _, down)
      if not down then return end
      selected = slot
      Trail.Try("Picked", slot)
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
    SecureHandlerWrapScript(b, "OnClick", holdButton, HOLD_BACK)
    b:SetScript("PostClick", function(_, _, down)
      if not down then return end
      add((fighting() and "press_" or "calm_") .. key)
      Trail.Try("Pressed", key)
    end)
  end
end

local function toggleWindow()
  if demo then return ns.Display.CancelMove() end
  if sim then return stopSim() end
  if display then return ns.Windows.TogglePractice() end
  if ns.Takeover.waiting then return ns.Takeover.Show() end
  if class and Spells.CLASS[class] then return ns.Windows.AskHealer() end
  ns.Chat("this addon is for priests, paladins, shamans and druids, so it is off on this character.")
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
--- What to press for a Casting button: its own name, or R3 when it is the Hold button.
local function labelOf(slot) return padFor(KEY[slot]) == SPARE and "R3" or slot end

-- The Buttons window's side: every change goes into the saved setup and reaches
-- the buttons outside a fight.
ns.SlotLabel = labelOf

--- @param e table|nil a setup entry
function ns.SpellText(e)
  if not (e and e.id) then return "Empty" end
  local found = Spells.Find(class, e.id)
  local name = C_Spell.GetSpellName(e.id) or found and found.name or "?"
  local rank = Spells.Rank(e, known)
  if not rank then return name .. " (not known)" end
  return e.exact and rank.rank ~= "" and name .. " (" .. rank.rank .. ")" or name
end

--- The spells this character can put on a button: { { title, spells } }, each
--- spell { id, name, ranks }.
function ns.SpellLists()
  local out = {}
  for _, title in ipairs(Spells.LISTS) do
    local list = {}
    for _, e in ipairs(Spells.CLASS[class]) do
      if e.list == title and known[e.id] then
        list[#list + 1] = { id = e.id, name = C_Spell.GetSpellName(e.id) or e.name, ranks = known[e.id] }
      end
    end
    if #list > 0 then out[#out + 1] = { title = title, spells = list } end
  end
  return out
end

function ns.Offer() return db.setup and db.recommended and Spells.Offer(db.setup, db.recommended) or {} end

local function setupChanged(what)
  dirty = true
  countOffer()
  log("buttons: %s", what)
end

--- @param id number|nil the spell's first ID; nil: empty
--- @param exact number|nil a rank's ID; nil: always the highest
function ns.Assign(slot, id, exact)
  if not db.setup then return end
  db.setup[slot] = { id = id, exact = exact, own = true }
  setupChanged(string.format("%s = %s %s", slot, tostring(id or "empty"), exact and tostring(exact) or ""))
end

--- @param slot string|nil one button back to recommended; nil: all of them
function ns.UseRecommended(slot)
  if not (db.setup and db.recommended) then return end
  for _, s in ipairs(SLOTS) do
    if not slot or s == slot then db.setup[s] = Spells.Copy(db.recommended[s]) end
  end
  setupChanged((slot or "all") .. " as recommended")
end

function ns.AcceptOffer()
  for _, change in ipairs(ns.Offer()) do db.setup[change.slot] = Spells.Copy(change.to) end
  setupChanged("offer accepted")
end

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

local function inDungeonGroup()
  return select(2, IsInInstance()) == "party" and IsInGroup() and true or false
end
--- Whether only the game's own HUD buttons are bound. Each game version keeps this
--- somewhere else: 1.60.1 in a global, 1.60.2 behind `import`.
local function onlyHudBound()
  local old = GamepadSharedUtility and GamepadSharedUtility.InputBindingManager
  if old then return old:IsOnlyCoreBindingSetActive() end
  local ok, new = pcall(function() return import("Blizzard_GamepadInputStack").IsOnlyCoreBindingSetActive end)
  if ok and new then return new() end
  local windows = GamepadMode and GamepadMode.FrameControlsManager
  return not (windows and windows.isUIFocused)
end
--- False while a window has the D-pad and A/B (Gamepad UI): those stay the window's.
local function noWindowOpen()
  if not (InputUtil and InputUtil.IsGamepadUIEnabled()) then return true end
  local ok, core = pcall(onlyHudBound)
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
    -- An empty button stays the game's.
    if can[key] then bind(pad, (sim and "SteamyHealz_SimCast" or "SteamyHealz_Cast") .. key) end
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
  return autoOn and not ours("PADDUP") or false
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

--- What to press for each kind of debuff, for the marks.
local function dispelLabels(from)
  local out = {}
  for kind, slot in pairs(from) do out[kind] = labelOf(slot) end
  return out
end

--- The signs on the display: the button of each size, and what each button casts.
local function drawSetup()
  local now = sim and simSpells or slots
  local bySize = {}
  for slot, s in pairs(now) do if s.size then bySize[s.size] = slot end end
  for _, p in ipairs(PICK) do
    for size, g in pairs(display.boxes[p.slot].glyphs) do g:SetButton(bySize[size] and labelOf(bySize[size]) or "") end
  end
  for slot, f in pairs(display.heals) do
    local s = now[slot]
    f:SetShown(s ~= nil)
    if s then f:SetSpell(labelOf(slot), s.size and SIZE_NAME[s.size] or s.spell.short, s.size) end
  end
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
    ok, err = pcall(box.SetDispels, box, unitOf[p.slot], dispelLabels(removes))
    if not ok then problem("dispelError", err) end
  end
  for key in pairs(KEY) do
    local b, s = buttons["Cast" .. key], slots[key]
    b:SetAttribute("spell", s and s.rank.id or nil)
    b:SetAttribute("unit", s and s.spell.self and "player" or "focus")
  end
  drawSetup()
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
--- Seconds until what this button put on a player ends (or can be repeated), or nil.
local function secondsLeft(slot, key)
  local left
  if sim then
    left = sim:Wait(slot, key)
  elseif slots[key] and ends[slot] and ends[slot][slots[key].spell.id] then
    left = ends[slot][slots[key].spell.id] - GetTime()
  end
  return left and left > 0 and math.ceil(left) or nil
end

--- Outside a fight the game tells the real end; it also teaches how long it lasts.
local function checkEnds()
  for slot, e in pairs(ends) do
    if e.check and GetTime() > e.check then
      for _, s in pairs(slots) do
        local id = s.spell.id
        if e[id] then
          local aura = C_UnitAuras.GetUnitAuraBySpellID(unitOf[slot], s.spell.aura or s.rank.id)
          if aura and readable(aura.expirationTime) and readable(aura.duration) and aura.duration > 0 then
            e[id] = aura.expirationTime
            if db.lasts[id] ~= aura.duration then
              db.lasts[id] = aura.duration
              log("%s lasts %s s", s.spell.name, tostring(aura.duration))
            end
          end
        end
      end
      e.check = nil
    end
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
  local now = sim and simSpells or slots
  for key, f in pairs(legend) do
    if now[key] and now[key].spell.timer then -- on the picked player
      local left = selected and secondsLeft(selected, key)
      f.label:SetText(left and left .. " s" or f.text)
      f.label:SetTextColor(1, left and 0.82 or 1, left and 0 or 1)
    else
      f.label:SetText(f.text)
      f.label:SetTextColor(1, 1, 1)
    end
  end
  local bySize = {}
  for key, s in pairs(now) do
    if s.size then bySize[s.size] = key else legend[key].lit:SetVertexColor(1, 1, 1, 0) end
  end
  local set = selected and (sim and simCurves or curves)[selected]
  local unit = selected and unitOf[selected]
  for _, size in ipairs(SIZES) do
    local lit = bySize[size] and legend[bySize[size]].lit
    if not lit then -- no button for this size
    elseif not set or not (sim or UnitExists(unit)) then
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
  local list, now = {}, sim and simSpells or slots
  for _, key in ipairs(SLOTS) do
    local left = #list < 2 and now[key] and now[key].spell.timer and secondsLeft(slot, key)
    if left then list[#list + 1] = { text = labelOf(key) .. " " .. left, shield = now[key].spell.kind == "shield" } end
  end
  display.boxes[slot]:SetTimers(list)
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
  local spell, reach
  for _, key in ipairs(SLOTS) do
    if not spell and slots[key] and not slots[key].spell.self then spell = spellIDs[key] end
  end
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
      local s = simSpells[key]
      local running = s and s.kind == "hot" and sim.picked and secondsLeft(sim.picked, key)
      simNote = sim:Press(key, moving())
      if not simNote then
        local wait = math.max(1.5, s.cast)
        for k, f in pairs(display.heals) do
          f.cooldown:SetCooldown(GetTime(), k == key and s.cooldown and s.cast + s.cooldown or wait)
        end
        if running then simNote = "|cffffd040" .. s.spell.name .. " still had " .. running .. " s left|r" end
      end
      if simNote or s.kind ~= "heal" then return end
      local right
      for k, other in pairs(simSpells) do if asks and other.size == asks then right = labelOf(k) end end
      simNote = asks and asks == s.size and "|cff40e060Right!|r"
        or right and "|cffffd040" .. right .. " was the right one|r"
        or "|cffffd040Grey bar: no heal needed yet|r"
    end)
  end
end

--- The buttons' own spells as plain numbers; stand-ins for what can't be read.
local function practiceSpells()
  local out = {}
  local stand = { small = { 150, 60 }, medium = { 300, 120 }, big = { 450, 190 } }
  for key, s in pairs(slots) do
    local e, guess = s.spell, stand[s.size or "medium"]
    local over = Rules.OverTime(s.rank.text) or guess[1]
    out[key] = { spell = e, size = s.size, kind = e.kind, cost = s.rank.cost or guess[2],
      cast = s.rank.cast and s.rank.cast / 1000 or e.kind == "heal" and 2.5 or 0,
      amount = s.rank.amount or guess[1], cooldown = e.cooldown, removes = e.removes, jumps = e.jumps,
      full = e.full, lights = e.lights, needsTimer = e.needsTimer }
    if e.every then
      local ticks = math.floor((db.lasts[e.id] or e.timer) / e.every)
      out[key].over = { amount = over, ticks = math.max(1, ticks), every = e.every }
    end
  end
  return out
end

local function newSim(level)
  local max = UnitHealthMax("player")
  if not readable(max) or max <= 0 then max = 2000 end
  simSpells = practiceSpells()
  local who = { up = { "Brakka", "WARRIOR" }, right = { "Shivs", "ROGUE" }, down = { "Zulrik", "HUNTER" },
    left = { "Ember", "MAGE" }, self = { shortName("player") or "You", class } }
  local players = {}
  for _, p in ipairs(PICK) do
    players[#players + 1] = { slot = p.slot, name = who[p.slot][1], tank = p.slot == "up", max = p.slot == "up" and max * 1.5 or max }
  end
  sim = ns.Sim.New({ players = players, spells = simSpells, level = level })
  sim.level = level
  simCurves = {}
  drawSetup()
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
  sim.players.down.debuff = { kind = removes.magic and "magic" or next(removes) or "magic" }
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
    drawSetup()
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
  drawSetup()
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
  local o, each = { names = {} }, ready.each
  o.each = each and each.label
  for _, p in ipairs(PICK) do
    local unit = unitOf[p.slot]
    if each and UnitExists(unit) and UnitIsConnected(unit) and UnitIsVisible(unit)
      and not UnitIsDeadOrGhost(unit) and lacks(unit, each.names) then
      o.names[#o.names + 1] = p.slot == "self" and "you" or UnitName(unit)
    end
  end
  o.you = ready.you and lacks("player", ready.you.names) and ready.you.label or nil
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

  local missing, casts, off, taken = {}, {}, {}, 0
  for _, key in ipairs(SLOTS) do
    local s = slots[key]
    if s and s.size then
      casts[#casts + 1] = key .. " " .. n("cast_" .. key)
      if n("cast_" .. key) == 0 then missing[#missing + 1] = key end
    elseif s and s.spell.removes then
      off[#off + 1] = string.format("%s (%s) %d", s.spell.name, table.concat(s.spell.removes, ", "), n("cast_" .. key))
      taken = taken + n("cast_" .. key)
    end
  end
  if n("healWrong") > 0 then line(BAD .. string.format("4 Heals: %d went to someone else", n("healWrong")))
  elseif #casts == 0 then line(INFO .. "4 Heals: no direct heal on a button")
  elseif #missing == 0 then line(OK .. "4 Heals landed in fights: " .. table.concat(casts, ", "))
  else line(WAIT .. "4 Heals: still to cast in a fight: " .. table.concat(missing, ", ")) end

  if n("heldBack") > 0 then
    line(INFO .. string.format("Held back: %d presses on a player who was dead or can't be healed", n("heldBack")))
  end

  local hold = holdName()
  if not hold then line(WAIT .. "5 Hold button: none chosen yet")
  elseif C.holdTaken then line(BAD .. "5 Hold button: the game keeps " .. hold .. " for itself, choose another")
  elseif C.layerLost then line(BAD .. "5 Hold button: seen, but the D-pad stays the game's")
  elseif C.padLost then line(BAD .. "5 Hold button: it switches the game out of gamepad mode")
  elseif C.holdSeen then line(OK .. "5 Hold button " .. hold .. " works")
  else line(WAIT .. "5 Hold button: hold " .. hold .. " once with this window closed") end

  if C.dispelError then line(BAD .. "6 Dispel marker: " .. C.dispelError)
  elseif #off == 0 then line(INFO .. "6 Dispel marker: no spell that removes a debuff on a button")
  else line((taken > 0 and OK or WAIT) .. "6 Dispels cast in fights: " .. table.concat(off, ", ")) end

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
  if C.spellError then line(BAD .. "Spells: " .. C.spellError) end
  if sizes and sizes.unread then line(BAD .. "Heal sizes: the amounts can't be read") end
  if not db.setup then line(WAIT .. "Buttons: no setup yet") end
  for _, key in ipairs(SLOTS) do
    local e, s = db.setup and db.setup[key], slots[key]
    if s then
      line(INFO .. string.format("%s = %s %s (%d)%s%s", key, s.spell.name, s.rank.rank, s.rank.id,
        s.size and string.format(", %s, heals %s", s.size, tostring(s.rank.amount)) or "", e.own and ", own choice" or ""))
    elseif e and e.id then
      line(INFO .. string.format("%s = %d, not known", key, e.id))
    end
  end
  return out
end

--- The class's spells this character has, with IDs, for the report.
function ns.KnownLines()
  local out = {}
  for _, e in ipairs(Spells.CLASS[class]) do
    local t = {}
    for _, one in ipairs(known[e.id] or {}) do t[#t + 1] = one.id .. (one.amount and "=" .. one.amount or "") end
    if #t > 0 then out[#out + 1] = e.name .. ": " .. table.concat(t, " ") end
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
  if textsFrom and GetTime() - textsFrom >= 10 then dirty = true end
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

local function slotOf(spellID)
  for key, id in pairs(spellIDs) do if id == spellID then return key end end
end

--- Whether a cast came from one of our buttons: pressed just now, with this spell on
--- it. The same spell can be cast from the normal action bar too.
local function fromButton(spellID)
  local press = Trail.press
  return press ~= nil and readable(spellID) and spellIDs[press.key] == spellID and GetTime() - press.at < 1
end

local events = {}
function events.UNIT_SPELLCAST_SENT(_, target, _, spellID)
  local mine = fromButton(spellID)
  sentTo = mine and selected or nil
  if not fighting() or not selected then return end
  if not (readable(spellID) and readable(target)) then Trail.Try("Note", "cast, its player hidden") return end
  if not slotOf(spellID) then Trail.Try("Note", "cast %d, not on a button", spellID) return end
  if slots[slotOf(spellID)].spell.self then return end
  if not mine then Trail.Try("Note", "cast %d, not from a healing button", spellID) return end
  local want = UnitName(unitOf[selected])
  if not readable(want) or not want or not target or target == "" then return end
  -- One name can come with a surname or realm the other lacks: "Zorin", "Zorin Hellsinger".
  if target:match("^[^%s%-]+") ~= want:match("^[^%s%-]+") then
    add("healWrong")
    Trail.Try("Wrong", target, spellID)
  else
    Trail.Try("Note", "cast %d on %s, right", spellID, selected)
  end
end
function events.UNIT_SPELLCAST_SUCCEEDED(_, _, spellID)
  if not readable(spellID) then
    if fighting() then problem("manaError", "your own casts are hidden") end
    return
  end
  local key = slotOf(spellID)
  local spell = key and slots[key].spell
  if key and fighting() then add("cast_" .. key) end
  if spell and spell.timer and sentTo then
    local guid = UnitGUID(unitOf[sentTo])
    if not readable(guid) then guid = nil end
    local e = ends[sentTo] or {}
    ends[sentTo] = e
    e.guid, e.check = guid, GetTime() + 0.5
    e[spell.id] = GetTime() + (db.lasts[spell.id] or spell.timer)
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
function events.GROUP_ROSTER_UPDATE()
  dirty = true
  Trail.Try("Seats", "group changed")
end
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

-- Start --------------------------------------------------------------------------------
local f = CreateFrame("Frame")

--- What an earlier version kept for the whole account, once for each character.
--- The scores were a priest's.
local SHARED = { "hold", "auto", "tank", "places", "minimap" }
local function takeShared()
  local shared = SteamyHealzDB
  if db.started or type(shared) ~= "table" then return end
  for _, key in ipairs(SHARED) do db[key] = ns.Takeover.CopyOf(shared[key]) end
  if class == "PRIEST" then db.best, db.last = ns.Takeover.CopyOf(shared.best) or {}, ns.Takeover.CopyOf(shared.last) end
end

local function start()
  takeShared()
  if type(db.minimap) ~= "table" then db.minimap = { hide = false } end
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
  log("the game's Self Cast: auto %s, key %s", tostring(C_CVar.GetCVar("autoSelfCast")),
    tostring(GetModifiedClick and GetModifiedClick("SELFCAST")))
  for name in pairs(events) do
    if name:find("^UNIT_") then f:RegisterUnitEvent(name, "player") else f:RegisterEvent(name) end
  end
  f:SetScript("OnUpdate", tick)
  -- By itself only the first time; after that Hold + Menu, the key binding or /steamy.
  if not db.shown then
    db.shown = true
    ns.Windows.ShowPractice()
  end
end

--- The answer to "do you heal on this character?". On starts at once, or after the
--- fight: secure buttons can't be made in one. Off needs a reload to undo them.
function ns.SetHealer(on)
  db.on = on
  if not on then
    if display then ReloadUI() end
    return
  end
  if display then return end
  if ns.Takeover.Needed() then
    ns.Takeover.waiting = true
    return ns.Takeover.Start()
  end
  if fighting() then
    ns.Chat("starts when this fight is over.")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
  else
    start()
  end
end

f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(_, event, ...)
  if event ~= "PLAYER_LOGIN" then
    if display then return events[event](...) end
    if event == "PLAYER_REGEN_ENABLED" and db.on then start() end
    return
  end
  class = select(2, UnitClass("player"))
  if not Spells.CLASS[class] then return end
  SteamyHealzCharDB = SteamyHealzCharDB or {}
  db = SteamyHealzCharDB
  db.log = db.log or {}
  db.lasts, db.best = db.lasts or {}, db.best or {}
  ns.db = db
  if db.on == false then return end
  if ns.Takeover.Needed() then
    ns.Takeover.waiting = true
    return ns.Takeover.Start()
  end
  if db.on then start() else ns.Windows.AskHealer() end
end)

SLASH_STEAMYHEALZ1 = "/steamy"
SlashCmdList.STEAMYHEALZ = toggleWindow
