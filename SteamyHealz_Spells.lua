local _, ns = ...
-- What each class can put on a Casting button, and what the addon recommends.
-- Pure rules: no game calls, tested outside the game.
--
-- Every ID comes from the game's own tables, build 1.60.1.71619 (wago.tools/db2:
-- SkillLineAbility, SpellName, SpellEffect). Check new ones there too: some
-- spells of Classic are not in Forever.
local Rules = ns.Rules
local Spells = {}
ns.Spells = Spells

--- The Casting buttons (CONTEXT.md), in the order that decides who goes first.
Spells.SLOTS = { "A", "X", "B", "Y", "L1", "L3", "View" }

-- kind: what the spell does, which also decides how Practice plays it.
--   heal    a direct heal on one player: the only kind a bar asks for (Sized heal)
--   hot     a heal over time; shield: absorbs, then can't be repeated for a while
--   burst   a heal with a cooldown; party: heals several players
--   dispel  takes `removes` off; other: anything else, no effect in Practice
-- timer: seconds it runs on a player. self: cast on yourself. ranks: every rank,
-- because the spell book may show only the highest.
local function heal(id, name, ranks, o)
  local e = { id = id, name = name, kind = "heal", short = "Heal", list = "Heals", ranks = ranks }
  for k, v in pairs(o or {}) do e[k] = v end
  return e
end
local function spell(kind, list, id, name, short, o)
  local e = { id = id, name = name, kind = kind, short = short, list = list }
  for k, v in pairs(o or {}) do e[k] = v end
  return e
end
local TIMED, PARTY, OFF, HELP, YOU = "Over time and shields", "Party heals", "Debuffs", "Help a player", "Yourself and totems"
Spells.LISTS = { "Heals", TIMED, PARTY, OFF, HELP, YOU }
local SELF = { self = true }

local CLASS = {
  PRIEST = {
    heal(2050, "Lesser Heal", { 2050, 2052, 2053 }),
    heal(2054, "Heal", { 2054, 2055, 6063, 6064 }),
    heal(2060, "Greater Heal", { 2060, 10963, 10964, 10965, 25314 }),
    heal(2061, "Flash Heal", { 2061, 9472, 9473, 9474, 10915, 10916, 10917 }),
    heal(401937, "Binding Heal", { 401937, 1240770, 1240771, 1240772, 1240773, 1240774 }),
    spell("burst", "Heals", 402174, "Penance", "Penance", { cooldown = 12 }),
    spell("hot", TIMED, 139, "Renew", "Renew", { timer = 15, every = 3,
      ranks = { 139, 6074, 6075, 6076, 6077, 6078, 10927, 10928, 10929, 25315 } }),
    -- The wait is Weakened Soul: the shield can't be repeated until it ends.
    spell("shield", TIMED, 17, "Power Word: Shield", "Shield", { timer = 15, aura = 6788,
      ranks = { 17, 592, 600, 3747, 6065, 6066, 10898, 10899, 10900, 10901 } }),
    spell("party", PARTY, 596, "Prayer of Healing", "Prayer", { ranks = { 596, 996, 10960, 10961, 25316 } }),
    spell("party", PARTY, 401946, "Circle of Healing", "Circle", { cooldown = 6 }),
    spell("party", PARTY, 15237, "Holy Nova", "Nova", SELF),
    spell("other", PARTY, 401859, "Prayer of Mending", "Mending"),
    spell("dispel", OFF, 527, "Dispel Magic", "Magic", { removes = { "magic" } }),
    spell("dispel", OFF, 528, "Cure Disease", "Disease", { removes = { "disease" } }),
    spell("dispel", OFF, 552, "Abolish Disease", "Disease", { removes = { "disease" } }),
    spell("other", HELP, 1243, "Power Word: Fortitude", "Fortitude"),
    spell("other", HELP, 21562, "Prayer of Fortitude", "Fortitude"),
    spell("other", HELP, 14752, "Divine Spirit", "Spirit"),
    spell("other", HELP, 27681, "Prayer of Spirit", "Spirit"),
    spell("other", HELP, 976, "Shadow Protection", "Shadow"),
    spell("other", HELP, 27683, "Prayer of Shadow Protection", "Shadow"),
    spell("other", HELP, 10060, "Power Infusion", "Infusion"),
    spell("other", HELP, 6346, "Fear Ward", "Ward"),
    spell("other", YOU, 13908, "Desperate Prayer", "Desperate", SELF),
    spell("other", YOU, 588, "Inner Fire", "Inner Fire", SELF),
    spell("other", YOU, 14751, "Inner Focus", "Focus", SELF),
    spell("other", YOU, 586, "Fade", "Fade", SELF),
    spell("other", YOU, 724, "Lightwell", "Lightwell", SELF),
  },
  PALADIN = {
    heal(635, "Holy Light", { 635, 639, 647, 1026, 3472, 10328, 10329, 25292 }),
    heal(19750, "Flash of Light", { 19750, 19939, 19940, 19941, 19942, 19943 }),
    spell("burst", "Heals", 1311606, "Holy Shock", "Shock", { cooldown = 10, lights = true }),
    spell("burst", "Heals", 633, "Lay on Hands", "Lay Hands", { cooldown = 1200, full = true }),
    -- Marks a player; the next Holy Shock on them heals the whole party.
    spell("vigil", PARTY, 1310911, "Light's Vigil", "Vigil", { cooldown = 6 }),
    spell("dispel", OFF, 1152, "Purify", "Purify", { removes = { "disease", "poison" } }),
    spell("dispel", OFF, 4987, "Cleanse", "Cleanse", { removes = { "magic", "disease", "poison" } }),
    spell("other", HELP, 19742, "Blessing of Wisdom", "Wisdom"),
    spell("other", HELP, 19740, "Blessing of Might", "Might"),
    spell("other", HELP, 20217, "Blessing of Kings", "Kings"),
    spell("other", HELP, 25894, "Greater Blessing of Wisdom", "Wisdom"),
    spell("other", HELP, 25782, "Greater Blessing of Might", "Might"),
    spell("other", HELP, 25898, "Greater Blessing of Kings", "Kings"),
    spell("other", HELP, 1022, "Blessing of Protection", "Protect"),
    spell("other", HELP, 1044, "Blessing of Freedom", "Freedom"),
    spell("other", HELP, 6940, "Blessing of Sacrifice", "Sacrifice"),
    spell("other", HELP, 1328548, "Oath of Light", "Oath"),
    spell("other", YOU, 20216, "Divine Favor", "Favor", SELF),
    spell("other", YOU, 498, "Divine Protection", "Protection", SELF),
    spell("other", YOU, 642, "Divine Shield", "Immune", SELF),
    spell("other", YOU, 1311015, "Templar's Bulwark", "Bulwark", SELF),
  },
  SHAMAN = {
    heal(331, "Healing Wave", { 331, 332, 547, 913, 939, 959, 8005, 10395, 10396, 25357 }),
    heal(8004, "Lesser Healing Wave", { 8004, 8008, 8010, 10466, 10467, 10468 }),
    spell("hot", TIMED, 408521, "Riptide", "Riptide", { timer = 15, every = 3, cooldown = 8, ranks = { 408521, 1239242, 1239243 } }),
    spell("party", PARTY, 1064, "Chain Heal", "Chain", { jumps = true, ranks = { 1064, 10622, 10623 } }),
    spell("dispel", OFF, 526, "Cure Poison", "Poison", { removes = { "poison" } }),
    spell("dispel", OFF, 2870, "Cure Disease", "Disease", { removes = { "disease" } }),
    spell("other", HELP, 408514, "Earth Shield", "Earth"),
    spell("other", YOU, 408510, "Water Shield", "Water", SELF),
    spell("other", YOU, 324, "Lightning Shield", "Lightning", SELF),
    spell("other", YOU, 16188, "Nature's Swiftness", "Swiftness", SELF),
    spell("other", YOU, 5394, "Healing Stream Totem", "Healing", SELF),
    spell("other", YOU, 5675, "Mana Spring Totem", "Mana", SELF),
    spell("other", YOU, 16190, "Mana Tide Totem", "Mana Tide", SELF),
    spell("other", YOU, 8166, "Poison Cleansing Totem", "Poison", SELF),
    spell("other", YOU, 8170, "Disease Cleansing Totem", "Disease", SELF),
    spell("other", YOU, 8143, "Tremor Totem", "Tremor", SELF),
    spell("other", YOU, 8177, "Grounding Totem", "Grounding", SELF),
    spell("other", YOU, 8512, "Windfury Totem", "Windfury", SELF),
    spell("other", YOU, 8835, "Grace of Air Totem", "Grace", SELF),
    spell("other", YOU, 15107, "Windwall Totem", "Windwall", SELF),
    spell("other", YOU, 8075, "Strength of Earth Totem", "Strength", SELF),
    spell("other", YOU, 8071, "Stoneskin Totem", "Stoneskin", SELF),
    spell("other", YOU, 2484, "Earthbind Totem", "Earthbind", SELF),
    spell("other", YOU, 5730, "Stoneclaw Totem", "Stoneclaw", SELF),
    spell("other", YOU, 8184, "Fire Resistance Totem", "Fire", SELF),
    spell("other", YOU, 8181, "Frost Resistance Totem", "Frost", SELF),
    spell("other", YOU, 10595, "Nature Resistance Totem", "Nature", SELF),
  },
  DRUID = {
    heal(5185, "Healing Touch", { 5185, 5186, 5187, 5188, 5189, 6778, 8903, 9758, 9888, 9889, 25297 }),
    heal(8936, "Regrowth", { 8936, 8938, 8939, 8940, 8941, 9750, 9856, 9857, 9858 }, { timer = 21, every = 3 }),
    spell("burst", "Heals", 18562, "Swiftmend", "Swiftmend", { cooldown = 15, needsTimer = true }),
    spell("hot", TIMED, 774, "Rejuvenation", "Rejuv", { timer = 12, every = 3,
      ranks = { 774, 1058, 1430, 2090, 2091, 3627, 8910, 9839, 9840, 9841, 25299 } }),
    spell("party", PARTY, 408120, "Wild Growth", "Growth", { cooldown = 6, ranks = { 408120, 1238214, 1238215 } }),
    spell("other", PARTY, 740, "Tranquility", "Tranquil", SELF),
    spell("dispel", OFF, 2782, "Remove Curse", "Curse", { removes = { "curse" } }),
    spell("dispel", OFF, 8946, "Cure Poison", "Poison", { removes = { "poison" } }),
    spell("dispel", OFF, 2893, "Abolish Poison", "Poison", { removes = { "poison" } }),
    spell("other", HELP, 1126, "Mark of the Wild", "Mark"),
    spell("other", HELP, 21849, "Gift of the Wild", "Gift"),
    spell("other", HELP, 467, "Thorns", "Thorns"),
    spell("other", HELP, 29166, "Innervate", "Innervate"),
    spell("other", YOU, 17116, "Nature's Swiftness", "Swiftness", SELF),
    spell("other", YOU, 22812, "Barkskin", "Barkskin", SELF),
  },
}
Spells.CLASS = CLASS

--- The buffs the Ready check looks for: `each` on every player, `you` on yourself.
--- Asked for once you know one of `ids`; one of `also` counts as well.
Spells.READY = {
  PRIEST = { each = { label = "Fortitude", ids = { 1243 }, also = { 21562 } }, you = { label = "Inner Fire", ids = { 588 } } },
  PALADIN = { each = { label = "Blessing", ids = { 19742, 19740, 20217 }, also = { 25894, 25782, 25898 } } },
  SHAMAN = { you = { label = "Water Shield", ids = { 408510 }, also = { 324 } } },
  DRUID = { each = { label = "Mark of the Wild", ids = { 1126 }, also = { 21849 } } },
}

function Spells.Find(class, id)
  for _, e in ipairs(CLASS[class] or {}) do if e.id == id then return e end end
end

-- Recommended setup ---------------------------------------------------------------------
-- known: spell's first ID -> its known ranks, lowest first: { { id, rank, amount, cost } }

local function top(known, id) return known[id] and { id = id } or nil end
local function first(known, ...)
  for _, id in ipairs({ ... }) do if known[id] then return { id = id } end end
end

--- Small, medium and big out of the ranks of some spells, on A, X and B. B holds
--- the spell, so it grows with new ranks; A and X hold the exact rank.
local function threeSizes(known, ids)
  local all = {}
  for _, id in ipairs(ids) do
    for _, r in ipairs(known[id] or {}) do all[#all + 1] = { id = r.id, amount = r.amount, of = id } end
  end
  local sizes = Rules.Sizes(all)
  if not sizes then return {} end
  local ranks = known[sizes.big.of]
  return {
    A = sizes.small and { id = sizes.small.of, exact = sizes.small.id },
    X = sizes.medium and { id = sizes.medium.of, exact = sizes.medium.id },
    B = { id = sizes.big.of, exact = sizes.big.id ~= ranks[#ranks].id and sizes.big.id or nil },
  }
end

local RECOMMEND = {
  PRIEST = function(known)
    local out = threeSizes(known, { 2050, 2054, 2060, 2061 })
    out.Y, out.L1 = top(known, 139), top(known, 17)
    out.L3, out.View = top(known, 527), first(known, 552, 528)
    return out
  end,
  PALADIN = function(known)
    local out = threeSizes(known, { 635 })
    out.A = top(known, 19750) or out.A
    out.Y, out.L1 = top(known, 1311606), top(known, 1310911)
    out.L3, out.View = first(known, 4987, 1152), top(known, 633)
    return out
  end,
  SHAMAN = function(known)
    local out = threeSizes(known, { 331 })
    out.A = top(known, 8004) or out.A
    out.Y, out.L1 = first(known, 408521, 5394), top(known, 1064)
    out.L3, out.View = top(known, 526), top(known, 2870)
    return out
  end,
  DRUID = function(known)
    return { A = top(known, 774), X = top(known, 8936), B = top(known, 5185), Y = top(known, 18562),
      L1 = top(known, 408120), L3 = top(known, 2782), View = first(known, 2893, 8946) }
  end,
}

--- @return table slot -> { id, exact }; a slot left out stays the game's
function Spells.Recommend(class, known) return RECOMMEND[class](known) end

local function same(a, b)
  return (a and a.id) == (b and b.id) and (a and a.exact) == (b and b.exact)
end

--- What accepting the recommendation would change: never a button the player chose.
--- @return table { { slot, from, to } } in button order
function Spells.Offer(setup, recommended)
  local out = {}
  for _, slot in ipairs(Spells.SLOTS) do
    local now = setup[slot]
    if not (now and now.own) and not same(now, recommended[slot]) then
      out[#out + 1] = { slot = slot, from = now, to = recommended[slot] }
    end
  end
  return out
end

--- A setup's own copy of a recommended entry.
function Spells.Copy(e) return e and { id = e.id, exact = e.exact } or nil end

-- The buttons as they work now ------------------------------------------------------------

--- The rank a setup entry casts: the exact one, else the highest. nil: not known.
function Spells.Rank(entry, known)
  local ranks = entry and entry.id and known[entry.id]
  if not ranks then return nil end
  if not entry.exact then return ranks[#ranks] end
  for _, r in ipairs(ranks) do if r.id == entry.exact then return r end end
end

--- What each button casts. Only spells the character knows are in it.
--- @return table slots slot -> { slot, spell, rank, size }
--- @return table|nil sizes small/medium/big -> { id, amount, slot }; nil: no Sized heal
function Spells.Resolve(class, setup, known)
  local slots, heals, seen, unread = {}, {}, {}, false
  for _, slot in ipairs(Spells.SLOTS) do
    local entry = setup[slot]
    local e, rank = entry and Spells.Find(class, entry.id), Spells.Rank(entry, known)
    if e and rank then
      slots[slot] = { slot = slot, spell = e, rank = rank }
      if e.kind == "heal" and not seen[rank.id] then
        seen[rank.id] = true
        unread = unread or not rank.amount
        heals[#heals + 1] = { id = rank.id, amount = rank.amount, cost = rank.cost, slot = slot }
      end
    end
  end
  -- Texts not read yet: the cost still tells which is the bigger one.
  if unread then for _, h in ipairs(heals) do h.amount = h.cost or h.id end end
  local sizes = Rules.Sizes(heals)
  if sizes then
    for size, h in pairs(sizes) do slots[h.slot].size = size end
    sizes.unread = unread or nil
  end
  return slots, sizes
end

--- Which button takes each kind of debuff off: kind -> slot, the first that can.
function Spells.Removes(slots)
  local out = {}
  for _, slot in ipairs(Spells.SLOTS) do
    for _, kind in ipairs(slots[slot] and slots[slot].spell.removes or {}) do out[kind] = out[kind] or slot end
  end
  return out
end
