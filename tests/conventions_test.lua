-- Rules every file of the addon keeps.
local files = T.files()

T.test("every window works with only a gamepad", function()
  T.ok(#files >= 9, "the .toc lists too few files")
  for _, file in ipairs(files) do
    local src = T.read(file)
    if file ~= "SteamyHealz_Style.lua" then -- a named frame is a window: Style.Window registers it
      T.ok(not src:find('CreateFrame%("Frame",%s*"'), file .. " makes a window without Style.Window")
    end
    T.ok(not src:find("RightButton", 1, true), file .. " needs a right-click")
    T.ok(not src:find("OnMouseWheel", 1, true), file .. " needs a mouse wheel")
  end
  local style = T.read("SteamyHealz_Style.lua")
  T.ok(style:find("w.CloseButton =", 1, true) and style:find("registerPad(w)", 1, true), "Style.Window lost its gamepad part")
end)

T.test("a pad button can open the Practice window", function()
  T.ok(T.read("Bindings.xml"):find('name="STEAMYHEALZ_TOGGLE"', 1, true), "no binding")
  T.ok(T.read("SteamyHealz.lua"):find("SteamyHealz_Toggle =", 1, true), "the binding calls nothing")
end)

-- Lua allows 200 local variables at the top level of a file.
T.test("files have room for 20 more top-level locals", function()
  local extra = {}
  for i = 1, 20 do extra[i] = "local spare" .. i .. " = 1" end
  for _, file in ipairs(files) do
    T.ok(loadstring(T.read(file) .. "\n" .. table.concat(extra, "\n")), file .. " is close to the limit: split it")
  end
end)

T.test("needs no other addon", function()
  local toc = T.read("SteamyHealz.toc")
  T.ok(not toc:find("Dependencies") and not toc:find("RequiredDeps"), "the .toc has a dependency")
  for _, file in ipairs(files) do
    T.ok(not T.read(file):find("GoingGoblin", 1, true), file .. " uses Going Goblin")
  end
end)

T.test("the changelog has the version in the .toc", function()
  local version = T.read("SteamyHealz.toc"):match("## Version: ([%d%.]+)")
  T.ok(T.read("CHANGELOG.md"):find("## " .. version, 1, true), "nothing about " .. tostring(version))
end)
