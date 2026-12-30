local _, ns = ...
-- Practice: a fake group taking fake damage. Pure, no game calls. Its health is
-- ours, not the game's hidden one, so presses can be judged and scored.
local Rules = ns.Rules
local Sim = {}
ns.Sim = Sim
Sim.__index = Sim

Sim.LEVELS = { easy = 0.45, normal = 0.65, hard = 0.85 } -- damage as a share of the medium heal's output
local GCD, LENGTH = 1.5, 90

--- o.players { { slot, name, max, tank } }, o.level, o.random() -> 0..1
--- o.spells button -> { kind, amount, cost, cast } with kind as in
--- SteamyHealz_Spells.lua, and where it has one: size, cooldown, removes (a list),
--- over { amount, ticks, every } for what heals over time.
function Sim.New(o)
  local self = setmetatable({ spells = o.spells, random = o.random or math.random, players = {}, order = {} }, Sim)
  local sizes
  for key, spell in pairs(o.spells) do
    if spell.size then
      sizes = sizes or {}
      sizes[spell.size] = { id = key, amount = spell.amount }
    end
  end
  self.sizes, self.ready = sizes, {}
  local by = {}
  for _, spell in pairs(o.spells) do if spell.size then by[spell.size] = spell end end
  -- Without any direct heal the damage follows a made-up one.
  local m = by.medium or by.big or { amount = o.players[1].max * 0.2, cost = 100, cast = 2.5 }
  self.damage = (Sim.LEVELS[o.level] or Sim.LEVELS.normal) * m.amount / math.max(GCD, m.cast)
  for _, p in ipairs(o.players) do
    local q = { slot = p.slot, name = p.name, max = p.max, hp = p.max, tank = p.tank, absorb = 0, shieldAt = 0, hots = {},
      limits = Rules.Limits(sizes, p.max, p.tank) }
    self.players[p.slot] = q
    self.order[#self.order + 1] = q
  end
  -- Enough mana for clean healing with some to spare, whatever the level.
  self.maxMana = math.max(1, self.damage * LENGTH / m.amount * m.cost * 1.4)
  self.mana = self.maxMana
  self.time, self.free, self.lastCost = 0, 0, -10
  self.nextTank, self.nextOther, self.nextSpike = 1, 3, 15
  -- Debuffs to take off, of the kinds the player has a spell for.
  self.kinds, self.nextDebuff = {}, 10
  local can = {}
  for _, spell in pairs(o.spells) do for _, kind in ipairs(spell.removes or {}) do can[kind] = true end end
  for _, kind in ipairs({ "magic", "curse", "poison", "disease" }) do
    if can[kind] then self.kinds[#self.kinds + 1] = kind end
  end
  self.score = { debuffs = 0, removed = 0, right = 0, size = 0, early = 0, healed = 0, wasted = 0, deaths = 0, cancelled = 0 }
  return self
end

function Sim:Asks(slot)
  local p = self.players[slot]
  return Rules.Pick(p.limits, p.hp / p.max)
end

function Sim:Pick(slot) if self.players[slot] then self.picked = slot end end

local function heal(self, p, amount)
  if p.hp <= 0 then return end
  local real = math.min(amount, p.max - p.hp)
  p.hp = p.hp + real
  self.score.healed = self.score.healed + real
  self.score.wasted = self.score.wasted + amount - real
end

local function hit(self, p, amount)
  if p.hp <= 0 then return end
  amount = math.min(amount, p.max * 0.45)
  local soaked = math.min(p.absorb, amount)
  p.absorb = p.absorb - soaked
  p.hp = math.max(0, p.hp - amount + soaked)
  if p.hp <= 0 then
    p.hots, p.debuff, p.vigil = {}, nil, nil
    self.score.deaths = self.score.deaths + 1
  end
end

local function pay(self, spell)
  self.mana = self.mana - spell.cost
  self.lastCost = self.time
  self.paid = true
end

local function overTime(self, p, key)
  local over = self.spells[key].over
  if over and p.hp > 0 then p.hots[key] = { left = over.ticks, at = self.time + over.every, every = over.every, amount = over.amount / over.ticks } end
end

--- Heals the picked player and the others; a heal that jumps halves twice and stops.
local function party(self, p, spell)
  heal(self, p, spell.amount)
  local share, jumps = spell.jumps and 0.5 or 1, 0
  for _, q in ipairs(self.order) do
    if q ~= p and q.hp > 0 and not (spell.jumps and (jumps == 2 or q.hp >= q.max)) then
      heal(self, q, spell.amount * share)
      jumps = jumps + 1
      if spell.jumps then share = share / 2 end
    end
  end
end

--- A spell lands: at once, or when its cast ends.
local function land(self, key, p)
  local spell = self.spells[key]
  pay(self, spell)
  if spell.kind == "heal" then
    heal(self, p, spell.amount)
    overTime(self, p, key)
  elseif spell.kind == "hot" then
    overTime(self, p, key)
  elseif spell.kind == "party" then
    party(self, p, spell)
  elseif spell.kind == "vigil" then
    p.vigil = spell
  elseif spell.kind == "shield" then
    p.absorb, p.shieldAt = spell.amount, self.time + 15
  elseif spell.kind == "dispel" then
    p.debuff = nil
    self.score.removed = self.score.removed + 1
  elseif spell.kind == "burst" then
    if spell.full then self.mana = 0 end
    if spell.lights and p.vigil then -- Light's Vigil: for the whole party, and ready again
      party(self, p, p.vigil)
      p.vigil, self.ready[key] = nil, nil
    end
    heal(self, p, spell.full and p.max or spell.amount)
  end
end

local function removable(spell, p)
  for _, kind in ipairs(spell.removes) do if p.debuff and p.debuff.kind == kind then return true end end
  return false
end

--- Press a button on the picked player. Returns why nothing happened, or nil.
function Sim:Press(key, moving)
  local p, spell = self.players[self.picked or ""], self.spells[key]
  if not p then return "pick someone first" end
  if not spell then return "you don't know that spell yet" end
  if spell.kind == "other" then return "no effect in Practice" end
  if self.cast or self.time < self.free or self.time < (self.ready[key] or 0) then return "not ready yet" end
  if p.hp <= 0 then return p.name .. " is dead" end
  if self.mana < spell.cost then return "out of mana" end
  if moving and spell.cast > 0 then return "stand still to cast" end
  if spell.kind == "shield" and self.time < p.shieldAt then return "shielded too recently" end
  if spell.kind == "dispel" and not removable(spell, p) then
    return "no " .. table.concat(spell.removes, " or ") .. " to remove on " .. p.name
  end
  if spell.needsTimer then -- heals what is left to come of a heal over time
    local best
    for k in pairs(p.hots) do
      local over = self.spells[k].over
      if not best or over.amount > best then best = over.amount end
    end
    if not best then return "needs a heal over time on " .. p.name end
    spell.amount = best
  end
  if spell.kind == "heal" then
    local asks, s = self:Asks(p.slot), self.score
    if asks and asks == spell.size then s.right = s.right + 1
    elseif asks then s.size = s.size + 1 else s.early = s.early + 1 end
  end
  self.free = self.time + GCD
  if spell.cooldown then self.ready[key] = self.time + spell.cast + spell.cooldown end
  if spell.cast > 0 or spell.kind == "heal" then
    self.cast = { key = key, p = p, from = self.time, till = self.time + spell.cast }
  else
    land(self, key, p)
  end
end

function Sim:Step(dt, moving)
  if self.over then return end
  self.time = self.time + dt
  local t, rnd = self.time, self.random
  if self.cast then
    local c = self.cast
    if c.p.hp <= 0 or (moving and t < c.till) then
      self.cast = nil
      self.free, self.ready[c.key] = t, nil
      if c.p.hp > 0 then self.score.cancelled = self.score.cancelled + 1 end
    elseif t >= c.till then
      self.cast = nil
      land(self, c.key, c.p)
    end
  end
  local tank, others, alive = nil, {}, 0
  for _, p in ipairs(self.order) do
    if p.hp > 0 then
      alive = alive + 1
      if p.tank then tank = p else others[#others + 1] = p end
      for key, hot in pairs(p.hots) do
        if t >= hot.at then
          heal(self, p, hot.amount)
          hot.left, hot.at = hot.left - 1, hot.at + hot.every
          if hot.left <= 0 then p.hots[key] = nil end
        end
      end
    end
  end
  if t >= self.nextTank then
    self.nextTank = t + 2
    if tank then hit(self, tank, self.damage * 0.65 * 2 * (0.7 + 0.6 * rnd())) end
  end
  if t >= self.nextOther then
    self.nextOther = t + 4
    if #others > 0 then
      hit(self, others[math.min(#others, 1 + math.floor(rnd() * #others))], self.damage * 0.35 * 4 * (0.7 + 0.6 * rnd()))
    end
  end
  if t >= self.nextSpike then -- now and then a hard hit
    self.nextSpike = t + 18 + 8 * rnd()
    if tank then hit(self, tank, tank.max * 0.3) end
  end
  for _, p in ipairs(self.order) do
    local d = p.debuff
    if d and t >= d.at then
      d.at = t + 2
      hit(self, p, p.max * 0.02)
    end
    if d and t >= d.till then p.debuff = nil end
  end
  if #self.kinds > 0 and t >= self.nextDebuff then
    self.nextDebuff = t + 12 + 6 * rnd()
    local p = self.order[math.min(#self.order, 1 + math.floor(rnd() * #self.order))]
    if p.hp > 0 and not p.debuff then
      p.debuff = { kind = self.kinds[math.min(#self.kinds, 1 + math.floor(rnd() * #self.kinds))], at = t + 2, till = t + 14 }
      self.score.debuffs = self.score.debuffs + 1
    end
  end
  if t - self.lastCost >= 5 then self.mana = math.min(self.maxMana, self.mana + self.maxMana * 0.01 * dt) end
  if t >= LENGTH or alive == 0 or (tank == nil and self.score.deaths > 0) then self.over = true end
end

--- Seconds until a heal over time ends, or a shield works again; may be below 0.
function Sim:Wait(slot, key)
  local p, spell = self.players[slot], self.spells[key]
  if spell and spell.kind == "shield" then return p.shieldAt - self.time end
  local hot = p.hots[key]
  return hot and hot.at - self.time + (hot.left - 1) * hot.every or 0
end

function Sim:Left() return math.max(0, LENGTH - self.time) end

--- The score: right of presses, share, wasted and mana in percent, deaths, and a tip.
function Sim:Result()
  local s = self.score
  local presses = s.right + s.size + s.early
  local function share(part, whole) return whole > 0 and math.floor(part / whole * 100 + 0.5) or 0 end
  local out = { right = s.right, presses = presses, share = share(s.right, presses),
    wasted = share(s.wasted, s.healed + s.wasted), mana = share(math.max(0, self.mana), self.maxMana), deaths = s.deaths }
  local tip
  if presses == 0 and self.sizes then tip = "Pick a player with the D-pad, then press the letter on their bar."
  elseif s.deaths > 0 then tip = "Someone died. Red bars go first, and the tank before the others."
  elseif s.removed * 2 < s.debuffs then tip = "Take off debuffs: press the button on the coloured mark."
  elseif not self.sizes then tip = "No direct heal on your buttons, so no bar can ask for one."
  elseif s.early >= s.size and share(s.early, presses) > 15 then tip = "You often healed grey bars. Grey means wait and save mana."
  elseif share(s.size, presses) > 15 then tip = "You often used another size than shown. Match the letter on the bar."
  else tip = "Clean healing. Try a harder level." end
  out.tip, out.removed, out.debuffs = tip, s.removed, s.debuffs
  return out
end

--- The score as lines of text, for the log.
function Sim:Report()
  local r = self:Result()
  local out = {
    string.format("Right button: %d of %d heals (%d%%)", r.right, r.presses, r.share),
    string.format("Wasted healing: %d%%", r.wasted),
    string.format("Mana left: %d%%", r.mana),
    string.format("Deaths: %d", r.deaths),
    "Tip: " .. r.tip,
  }
  if r.debuffs > 0 then table.insert(out, 5, string.format("Debuffs removed: %d of %d", r.removed, r.debuffs)) end
  return out
end
