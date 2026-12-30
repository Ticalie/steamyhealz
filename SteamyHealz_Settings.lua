local _, ns = ...

-- The Settings window: every set-and-forget choice, on one page. Each change is
-- saved at once.

local Windows, Style = ns.Windows, ns.Style
local WIDTH, PAD, SIDE = 600, Style.PAD, 110

local window
local rows = {}

local function holdItem()
  local options, known = {}, false
  for _, h in ipairs(ns.HOLDS) do
    options[#options + 1] = { key = h.key, label = h.label }
    known = known or h.key == ns.db.hold
  end
  if ns.db.hold and not known then
    table.insert(options, 1, { key = ns.db.hold, label = ns.HoldName() })
  end
  options[#options + 1] = { key = "ask", label = "Press another" }
  local problem = ns.HoldProblem()
  return {
    kind = "pick",
    label = "Hold button",
    note = problem and Style.HEX.warn .. problem .. "|r"
      or "While you hold it, the D-pad picks a player and your other buttons cast on them. It works in fights too.",
    options = options,
    get = function() return ns.db.hold end,
    set = function(key)
      if key == "ask" then Windows.AskHold() else ns.SetHold(key) end
    end,
  }
end

local function tankItem()
  local options = { { key = "auto", label = "Automatic" } }
  local found = not ns.db.tank
  for _, name in ipairs(ns.PartyNames()) do
    options[#options + 1] = { key = name, label = name }
    found = found or name == ns.db.tank
  end
  if not found then options[#options + 1] = { key = ns.db.tank, label = ns.db.tank .. " (away)" } end
  return {
    kind = "pick",
    label = "Tank",
    note = "The tank is always D-pad up, and their bar asks for heals a little earlier. Automatic takes the group's tank role, else a warrior, paladin or druid.",
    options = options,
    get = function() return ns.db.tank or "auto" end,
    set = function(key) ns.SetTank(key ~= "auto" and key or nil) end,
  }
end

--- What the window shows, in order. The number and kinds never change.
function Windows.Items()
  return {
    holdItem(),
    {
      kind = "action",
      label = "Buttons",
      note = #ns.Offer() > 0 and Style.HEX.warn .. "A better setup is ready for you.|r"
        or "Choose which spell each button casts, or use the recommended ones.",
      button = "Change",
      run = function()
        Windows.HideSettings()
        Windows.ShowButtons()
      end,
    },
    tankItem(),
    {
      kind = "check",
      label = "Auto in dungeons",
      note = "In a dungeon group the healing buttons are on by themselves. Hold your button to get the normal ones back.",
      get = function() return ns.db.auto and true or false end,
      set = function(on) ns.SetAuto(on) end,
    },
    {
      kind = "check",
      label = "Minimap icon",
      note = "Off: type /steamy, hold your button and press Menu, or bind a key.",
      get = function() return not ns.db.minimap.hide end,
      set = function(on) Windows.SetMinimapIcon(on) end,
    },
    {
      kind = "action",
      label = "Place and size",
      note = "Move and size the players and the heals, each on their own. With the pad, or by dragging them.",
      button = "Move",
      run = function() ns.StartMove() end,
    },
    {
      kind = "action",
      label = "Practice",
      note = "Heal a made-up group and get a score. Nothing real is cast.",
      button = "Open",
      run = function()
        Windows.HideSettings()
        Windows.ShowPractice()
      end,
    },
    {
      kind = "action",
      label = "Something wrong?",
      note = "Shows a report you can copy into a bug report. Nothing is sent anywhere by itself.",
      button = "Copy report",
      run = function()
        Windows.HideSettings()
        ns.Report.Show()
      end,
    },
    {
      kind = "action",
      label = "Not healing on this character?",
      note = "Turns Steamy Healz off here only, and the game's interface reloads. Type /steamy to turn it on again.",
      button = "Turn off",
      run = function() ns.SetHealer(false) end,
    },
  }
end

local function makeRow(i)
  local row = CreateFrame("Frame", nil, window)
  row:SetWidth(WIDTH - PAD * 2)
  if i > 1 then
    local line = Style.Rect(row, Style.C.tile)
    line:SetPoint("TOPLEFT")
    line:SetPoint("TOPRIGHT")
    line:SetHeight(1)
  end
  row.label = Style.Text(row, 0, -9, WIDTH - PAD * 2 - SIDE - 12, "GameFontHighlightLarge")
  row.note = Style.Text(row, 0, -28, WIDTH - PAD * 2 - SIDE - 12)
  row.note:SetTextColor(Style.C.muted[1], Style.C.muted[2], Style.C.muted[3])
  row.buttons = {}
  return row
end

local function rowButton(row, i)
  local b = row.buttons[i]
  if not b then
    b = Style.Button(row, "", SIDE, 28)
    b:SetScript("OnClick", function(self)
      self.press()
      Windows.RefreshSettings()
    end)
    row.buttons[i] = b
  end
  b:Show()
  return b
end

--- One option after the other, on a new line when the row is full. Returns the height.
local function placeOptions(row, item, y)
  local x, width, chosen = 0, WIDTH - PAD * 2, item.get()
  for i, o in ipairs(item.options) do
    local b = rowButton(row, i)
    b:SetText(o.label)
    b:SetTone(o.key == chosen and "go" or "normal")
    b.press = function() item.set(o.key) end
    local w = math.max(52, math.ceil(b.label:GetStringWidth() or 0) + 24)
    if x > 0 and x + w > width then x, y = 0, y + 34 end
    b:SetWidth(w)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", x, -y)
    x = x + w + 6
  end
  for i = #item.options + 1, #row.buttons do row.buttons[i]:Hide() end
  return y + 28
end

local function render()
  local y = Style.HEADER + 6
  for i, item in ipairs(Windows.Items()) do
    local row = rows[i] or makeRow(i)
    rows[i] = row
    row.label:SetText(item.label)
    if item.kind == "pick" then row.note:SetWidth(WIDTH - PAD * 2) end
    row.note:SetText(item.note)
    local height = 28 + math.ceil(row.note:GetStringHeight() or 14)
    if item.kind == "pick" then
      height = placeOptions(row, item, height + 7)
    else
      local b = rowButton(row, 1)
      b:ClearAllPoints()
      b:SetPoint("RIGHT")
      if item.kind == "check" then
        local on = item.get()
        b:SetText(on and "On" or "Off")
        b:SetTone(on and "go" or "normal")
        b.press = function() item.set(not item.get()) end
      else
        b:SetText(item.button)
        b.press = item.run
      end
    end
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", PAD, -y)
    row:SetHeight(height + 10)
    y = y + height + 10
  end
  window:SetHeight(y + 8)
end

function Windows.ShowSettings()
  if not window then window = Style.Window("SteamyHealzSettings", "Settings", WIDTH, 540, render) end
  window:Show()
end

function Windows.HideSettings()
  if window then window:Hide() end
end

--- Draw it again after a change, if it is open.
function Windows.RefreshSettings()
  if window and window:IsShown() then render() end
end
