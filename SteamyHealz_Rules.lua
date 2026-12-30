local _, ns = ...
-- Pure rules: no game calls, tested outside the game.
local Rules = {}
ns.Rules = Rules

--- The average heal in a spell description: the first "a ... b" pair that looks
--- like a range (b between a and 1.6a), else the largest number.
function Rules.Amount(text)
  if type(text) ~= "string" then return nil end
  text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("(%d)[,.](%d%d%d)", "%1%2")
  local nums = {}
  for n in text:gmatch("%d+%.?%d*") do nums[#nums + 1] = tonumber(n) end
  for i = 1, #nums - 1 do
    local a, b = nums[i], nums[i + 1]
    if a >= 10 and b >= a and b <= a * 1.6 then return (a + b) / 2 end
  end
  local best
  for _, n in ipairs(nums) do if not best or n > best then best = n end end
  return best and best >= 10 and best or nil
end

--- What a heal over time heals in all: the number before "over", else like Amount.
function Rules.OverTime(text)
  if type(text) ~= "string" then return nil end
  local n = text:gsub("(%d)[,.](%d%d%d)", "%1%2"):match("(%d+)[%a%s]* over ")
  return tonumber(n) or Rules.Amount(text)
end

--- Small, medium and big out of some heals: big is the largest, medium and small
--- the ones nearest 2/3 and 1/3 of it. Two heals are a big and a medium one, and
--- one is big.
function Rules.Sizes(heals)
  local list = {}
  for _, h in ipairs(heals) do if h.amount then list[#list + 1] = h end end
  if #list == 0 then return nil end
  table.sort(list, function(a, b)
    if a.amount ~= b.amount then return a.amount < b.amount end
    return a.id < b.id
  end)
  local big = table.remove(list)
  if #list < 2 then return { big = big, medium = list[1] } end
  local function nearest(want, notThis)
    local best
    for _, h in ipairs(list) do
      if h ~= notThis and (not best or math.abs(h.amount - want) < math.abs(best.amount - want)) then best = h end
    end
    return best
  end
  local small = nearest(big.amount / 3)
  local medium = nearest(big.amount * 2 / 3, small)
  if medium.amount < small.amount then small, medium = medium, small end
  return { small = small, medium = medium, big = big }
end

local function clamp(v) return math.max(0.02, math.min(0.97, v)) end
local GUESS = { big = 0.35, medium = 0.65, small = 0.85 } -- a size or health not known yet

--- Health shares (0-1) under which each heal lights up. A size without a heal
--- gets the limit of the next bigger one, so it never shows.
function Rules.Limits(sizes, maxHealth, early)
  if not sizes then return { big = 0, medium = 0, small = 0 } end
  local function under(size)
    if not sizes[size] then return 0 end
    if sizes.unread or not maxHealth or maxHealth <= 0 then return GUESS[size] end
    return clamp(1 - sizes[size].amount / maxHealth)
  end
  local big = math.max(0.35, under("big"))
  local medium = math.max(big, under("medium"))
  local small = early and math.max(medium, under("small")) or medium
  return { big = big, medium = medium, small = small }
end

--- Which heal a health share asks for: nil (none; also when dead).
function Rules.Pick(limits, share)
  if share < 0.001 then return nil end
  if share < limits.big then return "big" end
  if share < limits.medium then return "medium" end
  if share < limits.small then return "small" end
end

--- Step points {x, size or false}, rising in x, no two at the same x.
function Rules.Points(limits)
  local out = { { 0, false } }
  local from = 0.001
  for _, size in ipairs({ "big", "medium", "small" }) do
    if limits[size] > from then
      out[#out + 1] = { from, size }
      from = limits[size]
    end
  end
  out[#out + 1] = { from, false }
  return out
end

--- The Ready check line, or nil when all is well.
--- o.each: a buff's label, o.names: who misses it; o.you: the label of a buff you
--- miss yourself; o.mana: share 0-1
function Rules.Ready(o)
  local parts = {}
  if o.names and #o.names > 0 then parts[#parts + 1] = o.each .. ": " .. table.concat(o.names, ", ") end
  if o.you then parts[#parts + 1] = o.you end
  if o.mana and o.mana < 0.6 then parts[#parts + 1] = string.format("Drink (%d%% mana)", o.mana * 100) end
  return #parts > 0 and table.concat(parts, "  \194\183  ") or nil
end

local TANKS = { WARRIOR = 3, PALADIN = 2, DRUID = 1 }

--- Who the tank is: the player's own choice, else the group's tank role, its main
--- tank, or a guess: the class that tanks most, then the most health.
--- @param list table { { name, role, main, class, max } } in party order
--- @return number|nil index, string how
function Rules.Tank(list, chosen)
  for i, p in ipairs(list) do if chosen and p.name == chosen then return i, "chosen" end end
  for i, p in ipairs(list) do if p.role == "TANK" then return i, "role" end end
  for i, p in ipairs(list) do if p.main then return i, "main tank" end end
  local best
  for i, p in ipairs(list) do
    local rank, most = TANKS[p.class or ""], best and TANKS[list[best].class]
    if rank and (not best or rank > most or rank == most and (p.max or 0) > (list[best].max or 0)) then best = i end
  end
  return best, best and "class" or "unknown"
end
