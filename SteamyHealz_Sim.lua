local _, ns = ...
-- Practice: a fake group taking fake damage. Pure, no game calls. Its health is
-- ours, not the game's hidden one, so presses can be judged and scored.
local Rules = ns.Rules
local Sim = {}
ns.Sim = Sim
Sim.__index = Sim

Sim.LEVELS = { easy = 0.45, normal = 0.65, hard = 0.85 } -- damage as a share of the medium heal's output
local GCD, LENGTH = 1.5, 90
local HEAL = { small = true, medium = true, big = true }

--- o.players { { slot, name, max, tank } }, o.spells small/medium/big/renew/shield
--- { amount, cost, cast }, o.level, o.random() -> 0..1
function Sim.New(o)
  local self = setmetatable({ spells = o.spells, random = o.random or math.random, players = {}, order = {} }, Sim)
  local m = o.spells.medium
  self.damage = (Sim.LEVELS[o.level] or Sim.LEVELS.normal) * m.amount / math.max(GCD, m.cast)
  for _, p in ipairs(o.players) do
    local q = { slot = p.slot, name = p.name, max = p.max, hp = p.max, tank = p.tank, absorb = 0, shieldAt = 0,
      limits = Rules.Limits(o.spells, p.max, p.tank) }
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
  for _, kind in ipairs({ "magic", "disease" }) do
    if o.spells[kind] then self.kinds[#self.kinds + 1] = kind end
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
    p.renew, p.debuff = nil, nil
    self.score.deaths = self.score.deaths + 1
  end
end

local function pay(self, spell)
  self.mana = self.mana - spell.cost
  self.lastCost = self.time
  self.paid = true
end

--- Press a spell on the picked player. Returns why nothing happened, or nil.
function Sim:Press(key, moving)
  local p, spell = self.players[self.picked or ""], self.spells[key]
  if not p then return "pick someone first" end
  if not spell then return "you don't know that spell yet" end
  if self.cast or self.time < self.free then return "not ready yet" end
  if p.hp <= 0 then return p.name .. " is dead" end
  if self.mana < spell.cost then return "out of mana" end
  if HEAL[key] then
    if moving and spell.cast > 0 then return "stand still to cast" end
    local asks, s = self:Asks(p.slot), self.score
    if asks == key then s.right = s.right + 1 elseif asks then s.size = s.size + 1 else s.early = s.early + 1 end
    self.free = self.time + GCD
    self.cast = { key = key, p = p, from = self.time, till = self.time + spell.cast }
    return
  end
  if key == "shield" then
    if self.time < p.shieldAt then return "shielded too recently" end
    p.absorb, p.shieldAt = spell.amount, self.time + 15
  elseif key == "magic" or key == "disease" then
    if not (p.debuff and p.debuff.kind == key) then return "no " .. key .. " to remove on " .. p.name end
    p.debuff = nil
    self.score.removed = self.score.removed + 1
  else
    p.renew = { left = 5, at = self.time + 3 }
  end
  pay(self, spell)
  self.free = self.time + GCD
end

function Sim:Step(dt, moving)
  if self.over then return end
  self.time = self.time + dt
  local t, rnd = self.time, self.random
  if self.cast then
    local c = self.cast
    if c.p.hp <= 0 or (moving and t < c.till) then
      self.cast = nil
      self.free = t
      if c.p.hp > 0 then self.score.cancelled = self.score.cancelled + 1 end
    elseif t >= c.till then
      self.cast = nil
      pay(self, self.spells[c.key])
      heal(self, c.p, self.spells[c.key].amount)
    end
  end
  local tank, others, alive = nil, {}, 0
  for _, p in ipairs(self.order) do
    if p.hp > 0 then
      alive = alive + 1
      if p.tank then tank = p else others[#others + 1] = p end
      if p.renew and t >= p.renew.at then
        heal(self, p, self.spells.renew.amount / 5)
        p.renew.left, p.renew.at = p.renew.left - 1, p.renew.at + 3
        if p.renew.left <= 0 then p.renew = nil end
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

function Sim:Left() return math.max(0, LENGTH - self.time) end

--- The score: right of presses, share, wasted and mana in percent, deaths, and a tip.
function Sim:Result()
  local s = self.score
  local presses = s.right + s.size + s.early
  local function share(part, whole) return whole > 0 and math.floor(part / whole * 100 + 0.5) or 0 end
  local out = { right = s.right, presses = presses, share = share(s.right, presses),
    wasted = share(s.wasted, s.healed + s.wasted), mana = share(math.max(0, self.mana), self.maxMana), deaths = s.deaths }
  local tip
  if presses == 0 then tip = "Pick a player with the D-pad, then press the letter on their bar."
  elseif s.deaths > 0 then tip = "Someone died. Red bars go first, and the tank before the others."
  elseif s.removed * 2 < s.debuffs then tip = "Take off debuffs: press the button on the purple or brown mark."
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
