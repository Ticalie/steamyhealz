-- Plain-Lua test harness (LuaJIT: Lua 5.1, like WoW). Run all tests with
-- `sh tests/run.sh`. Each test file gets a global `T`: T.test, T.eq, T.ok, T.load.

local addonDir = assert(arg[1], "usage: harness.lua <addonDir> <testFile>...")

local T = { dir = addonDir }
local results = { passed = 0, failed = 0, failures = {} }
local currentFile = "?"

local function show(v)
  if type(v) == "string" then
    return string.format("%q", v)
  end
  return tostring(v)
end

--- Load an addon module file with a fake `ns`, the way WoW passes `addonName, ns`.
--- @param fileName string e.g. "SteamyHealz_Rules.lua"
--- @param ns table|nil shared namespace (a fresh one when nil)
--- @return table ns
function T.load(fileName, ns)
  ns = ns or {}
  local chunk, err = loadfile(addonDir .. "/" .. fileName)
  if not chunk then
    error("cannot load " .. fileName .. ": " .. tostring(err), 2)
  end
  chunk("SteamyHealz", ns)
  return ns
end

--- A file of the addon as text.
function T.read(name)
  local f = assert(io.open(addonDir .. "/" .. name, "rb"), "cannot open " .. name)
  local text = f:read("*a")
  f:close()
  return text
end

--- The addon's own Lua files, in the order the game loads them.
function T.files()
  local out = {}
  for line in T.read("SteamyHealz.toc"):gmatch("[^\r\n]+") do
    out[#out + 1] = line:match("^%s*([%w_]+%.lua)%s*$")
  end
  return out
end

function T.eq(actual, expected, msg)
  if actual ~= expected then
    error(
      string.format("%sexpected %s, got %s", msg and (msg .. ": ") or "", show(expected), show(actual)),
      2
    )
  end
end

function T.ok(value, msg)
  if not value then
    error((msg or "expected a truthy value") .. ", got " .. show(value), 2)
  end
end

function T.test(name, fn)
  local ok, err = pcall(fn)
  if ok then
    results.passed = results.passed + 1
    io.write("  ok   ", name, "\n")
  else
    results.failed = results.failed + 1
    local line = string.format("%s > %s\n       %s", currentFile, name, tostring(err))
    results.failures[#results.failures + 1] = line
    io.write("  FAIL ", name, "\n       ", tostring(err), "\n")
  end
end

_G.T = T

for i = 2, #arg do
  local file = arg[i]
  currentFile = file:match("[^/\\]+$") or file
  io.write(currentFile, "\n")
  local chunk, err = loadfile(file)
  if not chunk then
    results.failed = results.failed + 1
    results.failures[#results.failures + 1] = currentFile .. " > (load)\n       " .. tostring(err)
    io.write("  FAIL (load) ", tostring(err), "\n")
  else
    local ok, runErr = pcall(chunk)
    if not ok then
      results.failed = results.failed + 1
      results.failures[#results.failures + 1] = currentFile .. " > (top level)\n       " .. tostring(runErr)
      io.write("  FAIL (top level) ", tostring(runErr), "\n")
    end
  end
end

io.write(string.format("\n%d passed, %d failed\n", results.passed, results.failed))
if results.failed > 0 then
  io.write("\nFailures:\n")
  for _, f in ipairs(results.failures) do
    io.write("  ", f, "\n")
  end
  os.exit(1)
end
os.exit(0)
