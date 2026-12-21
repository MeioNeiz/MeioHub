-- One minimap button (and data broker launcher) for the whole Meio family: hover for a line
-- per addon, left-click for the MeioHub list, right-click for any addon's Settings.
-- Other addons add their own hover line without depending on MeioHub:
--   MeioHubSummaries = MeioHubSummaries or {}
--   MeioHubSummaries.MyAddon = function() return "3 shards" end
-- Their data broker texts show too, and their LibDBIcon buttons hide unless asked for.
local ADDON, ns = ...

local PREFIX = "|cffb090ffMeioHub:|r "
local ICON = "Interface\\Icons\\Trade_Engineering"
local MUTED = "|cff999999"
local GOOD, BAD = "|cff80ff80", "|cffff8080"
local DEFAULTS = { minimap = false, angle = 200, ownButtons = false }
local MENU_H = 420

_G.MeioHubSummaries = _G.MeioHubSummaries or {}

local db, button, broker
local L = {}
ns.Launcher = L

local function Print(msg) print(PREFIX .. msg) end

local function Plain(v)
  if canaccessvalue and not canaccessvalue(v) then return nil end
  if type(v) ~= "string" and type(v) ~= "number" then return nil end
  return tostring(v)
end

local function LDB() return LibStub and LibStub("LibDataBroker-1.1", true) end
local function DBIcon() return LibStub and LibStub("LibDBIcon-1.0", true) end

------------------------------------------------------------------------------ summary

-- A data object belongs to the addon whose folder name starts its name ("MeioShards",
-- "MeioFlightTimes Boats"); the longest folder wins
local function OwnerOf(objName, byName)
  local best
  for name in pairs(byName) do
    if objName:sub(1, #name) == name and (not best or #name > #best) then best = name end
  end
  return best
end

local function BrokerLines(byName)
  local ldb, out = LDB(), {}
  if not ldb then return out end
  for objName, obj in ldb:DataObjectIterator() do
    local owner = objName ~= ADDON and OwnerOf(objName, byName)
    local text = owner and Plain(obj.text)
    if text and text ~= "" and text ~= obj.label then
      local label = Plain(obj.label)
      local line = (label and label ~= "" and label ~= text) and (label .. " " .. text) or text
      out[owner] = out[owner] and (out[owner] .. ", " .. line) or line
    end
  end
  return out
end

local function HookLine(name)
  local fn = MeioHubSummaries[name]
  if type(fn) ~= "function" then return end
  local ok, text = xpcall(fn, geterrorhandler())
  return ok and Plain(text) or nil
end

-- One entry per installed addon: what it says about itself, else what is wrong with it
function L.Summary()
  local list = ns.Collect()
  local byName = {}
  for _, a in ipairs(list) do byName[a.name] = a end
  local brokers = BrokerLines(byName)
  local loaded = 0
  for _, a in ipairs(list) do
    if a.loaded then loaded = loaded + 1 end
    local errs = ns.Errors and ns.Errors(a)
    local newer = ns.Newer and ns.Newer(a)
    a.say = a.loaded and (HookLine(a.name) or brokers[a.name]) or nil
    if errs then
      a.flag = BAD .. errs.count .. (errs.count == 1 and " error|r" or " errors|r")
    elseif newer then
      a.flag = GOOD .. newer.version .. " out|r"
    end
  end
  return list, loaded
end

------------------------------------------------------------------------------ tooltip

local function Line(tt, a, all)
  local right = a.say
  if a.flag then right = right and (right .. "  " .. a.flag) or a.flag end
  if not right and all and a.loaded then right = MUTED .. (a.version or "") .. "|r" end
  if not right then return false end
  local r, g, b = NORMAL_FONT_COLOR:GetRGB()
  tt:AddDoubleLine(a.title, right, r, g, b, 1, 1, 1)
  return true
end

function L.Tooltip(tt, compartment)
  local all = IsShiftKeyDown()
  local list, loaded = L.Summary()
  tt:AddDoubleLine("Meio addons", ("%d of %d loaded"):format(loaded, #list), 1, 1, 1,
    0.6, 0.6, 0.6)
  local shown = 0
  for _, a in ipairs(list) do
    if Line(tt, a, all) then shown = shown + 1 end
  end
  if all and loaded < #list then
    tt:AddLine(("%s%d more installed, not loaded: the list says why|r")
      :format(MUTED, #list - loaded), nil, nil, nil, true)
  elseif shown == 0 and #list > 0 then
    tt:AddLine(MUTED .. "Nothing to report|r")
  elseif #list == 0 then
    tt:AddLine(MUTED .. "No other Meio addons installed yet|r")
  end
  tt:AddLine(" ")
  tt:AddLine(MUTED .. "Click: Meio addons list|r")
  -- the compartment's click always opens the list
  if not compartment then tt:AddLine(MUTED .. "Right-click: an addon's settings|r") end
  if button and tt:GetOwner() == button and button:GetParent() == Minimap then
    tt:AddLine(MUTED .. "Drag: move|r")
  end
  if not all then tt:AddLine(MUTED .. "Shift: more|r") end
end

local tipOwner, tipCompartment
local function ShowTip(owner, compartment)
  tipOwner, tipCompartment = owner, compartment == true
  GameTooltip:SetOwner(owner, "ANCHOR_NONE")
  GameTooltip:SetPoint("TOPRIGHT", owner, "BOTTOMLEFT", 0, 0)
  L.Tooltip(GameTooltip, tipCompartment)
  GameTooltip:Show()
end

local function HideTip()
  tipOwner = nil
  GameTooltip_Hide()
end

------------------------------------------------------------------------------ clicks

local function OpenList()
  if MeioHub_OnAddonCompartmentClick then MeioHub_OnAddonCompartmentClick() end
end

local function OpenCategory(cat)
  if MeioHubFrame and MeioHubFrame:IsShown() then MeioHubFrame:Hide() end
  Settings.OpenToCategory(cat:GetID())
end

function L.Menu(owner)
  if not (MenuUtil and MenuUtil.CreateContextMenu) then return OpenList() end
  HideTip()
  MenuUtil.CreateContextMenu(owner, function(_, root)
    if root.SetScrollMode then root:SetScrollMode(MENU_H) end
    root:CreateTitle("Settings")
    for _, a in ipairs(ns.Collect()) do
      if a.category then
        root:CreateButton(a.title, function() OpenCategory(a.category) end)
      end
    end
    root:CreateDivider()
    root:CreateButton("Meio addons list", OpenList)
    root:CreateButton("MeioHub settings", function() SlashCmdList.MEIOHUB("settings") end)
    if button and button:IsShown() then
      root:CreateButton("Hide the minimap button", function() L.SetMinimap(false) end)
    end
  end)
end

local function OnClick(owner, which)
  if which == "RightButton" then L.Menu(owner) else OpenList() end
end

------------------------------------------------------------------------------ broker

local function RegisterBroker()
  local ldb = LDB()
  if not ldb or ldb:GetDataObjectByName(ADDON) then return end
  broker = ldb:NewDataObject(ADDON, {
    type = "launcher",
    label = "Meio addons",
    icon = ICON,
    OnClick = OnClick,
    OnTooltipShow = L.Tooltip,
  })
end

------------------------------------------------------------------------------ minimap

-- On the minimap's rim, or its edge when another addon made it square (GetMinimapShape)
local function Place()
  if not button or button:GetParent() ~= Minimap then return end
  local rad = math.rad(db.angle or DEFAULTS.angle)
  local x, y = math.cos(rad), math.sin(rad)
  local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
  local w, h = Minimap:GetWidth() / 2, Minimap:GetHeight() / 2
  if shape == "ROUND" then
    x, y = x * (w + 10), y * (h + 10)
  else
    local m = math.max(math.abs(x), math.abs(y))
    x, y = x / m * (w + 5), y / m * (h + 5)
  end
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function Dragging()
  local mx, my = Minimap:GetCenter()
  local cx, cy = GetCursorPosition()
  local scale = Minimap:GetEffectiveScale()
  db.angle = math.deg(math.atan2(cy / scale - my, cx / scale - mx)) % 360
  Place()
end

-- Named like LibDBIcon's buttons so minimap drawers (FlareUI, MeioUI) gather it as one
local function CreateButton()
  local b = CreateFrame("Button", "LibDBIcon10_MeioHub", Minimap)
  b:SetSize(31, 31)
  b:SetFrameStrata("MEDIUM")
  b:SetFrameLevel(8)
  b:RegisterForClicks("AnyUp")
  b:RegisterForDrag("LeftButton")
  b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  local back = b:CreateTexture(nil, "BACKGROUND")
  back:SetSize(20, 20)
  back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  back:SetPoint("TOPLEFT", 7, -5)
  local icon = b:CreateTexture(nil, "ARTWORK")
  icon:SetSize(17, 17)
  icon:SetTexture(ICON)
  icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
  icon:SetPoint("TOPLEFT", 7, -6)
  b.icon = icon
  local border = b:CreateTexture(nil, "OVERLAY")
  border:SetSize(53, 53)
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetPoint("TOPLEFT")
  b:SetScript("OnClick", OnClick)
  b:SetScript("OnEnter", function(self) ShowTip(self) end)
  b:SetScript("OnLeave", HideTip)
  b:SetScript("OnDragStart", function(self)
    if self:GetParent() ~= Minimap then return end
    HideTip()
    self:SetScript("OnUpdate", Dragging)
  end)
  b:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
    Place()
  end)
  b.dataObject = broker
  button = b
  Place()
end

function L.SetMinimap(on)
  db.minimap = on
  if on then RegisterBroker() end
  if on and not button then CreateButton() end
  if button then button:SetShown(on) end
  if L.check then L.check:SetChecked(on) end
  L.SyncOwnButtons()
end

-- Meio addons' LibDBIcon buttons hide while the Meio button stands for them, unless asked for
local function OwnButtons(show)
  local lib = DBIcon()
  if not (lib and lib.GetButtonList) then return end
  local byName = {}
  for _, a in ipairs(ns.Collect()) do byName[a.name] = true end
  ---@type string[]
  local names = lib:GetButtonList() or {}
  for _, name in ipairs(names) do
    if name ~= ADDON and OwnerOf(name, byName) then
      local b = lib:GetMinimapButton(name)
      -- one its own addon hid stays hidden
      if not show then
        lib:Hide(name)
      elseif b and not (b.db and b.db.hide) then
        lib:Show(name)
      end
    end
  end
end

local function OwnShown() return not db.minimap or db.ownButtons end

-- at login and when a button appears: hide only, so one never shows that was never hidden
local function HideOwnButtons()
  if not OwnShown() then OwnButtons(false) end
end

function L.SyncOwnButtons() OwnButtons(OwnShown()) end

function L.SetOwnButtons(on)
  db.ownButtons = on
  L.SyncOwnButtons()
end

------------------------------------------------------------------------------ settings

-- Two checkboxes on the heading row of MeioHub's own Settings page
local function Checkbox(panel, text, tip, get, set)
  local c = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
  c:SetSize(24, 24)
  local label = c.Text or c:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  c.Text = label
  label:ClearAllPoints()
  label:SetPoint("RIGHT", c, "LEFT", -2, 0)
  label:SetText(text)
  c:SetChecked(get())
  c:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
  c:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(text)
    GameTooltip:AddLine(tip, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  c:SetScript("OnLeave", GameTooltip_Hide)
  c:SetScript("OnShow", function(self) self:SetChecked(get()) end)
  return c
end

local function AddSettings()
  if not (SettingsPanel and SettingsPanel.GetAllCategories) then return end
  local cat
  for _, c in ipairs(SettingsPanel:GetAllCategories() or {}) do
    if c:GetName() == ADDON then cat = c end
  end
  local layout = cat and SettingsPanel:GetLayout(cat)
  local panel = layout and layout.GetFrame and layout:GetFrame()
  if not panel or L.check then return end
  L.check = Checkbox(panel, "Minimap button",
    "One button on the minimap for every Meio addon: hover for what each has to say "
      .. "(Shift: all of them), click for this list, right-click for an addon's settings. /meiohub minimap on||off",
    function() return db.minimap end, L.SetMinimap)
  L.own = Checkbox(panel, "Each addon's own button",
    "Also show the minimap buttons some Meio addons make themselves (MeioFlightTimes "
      .. "boats) while the Meio button is on; it stands for them otherwise. /meiohub "
      .. "buttons on||off",
    function() return db.ownButtons end, L.SetOwnButtons)
  L.own:SetPoint("TOPRIGHT", -10, -18)
  L.check:SetPoint("RIGHT", L.own.Text or L.own, "LEFT", -16, 0)
end

------------------------------------------------------------------------------ slash

-- From MeioHub's /meiohub handler; true when the command was ours
function L.Slash(cmd)
  if cmd == "minimap on" or cmd == "minimap off" then
    L.SetMinimap(cmd == "minimap on")
    Print("minimap button " .. (db.minimap and GOOD .. "on|r" or BAD .. "off|r"))
  elseif cmd == "minimap reset" then
    db.angle = DEFAULTS.angle
    L.SetMinimap(true)
    Place()
    Print(button:GetParent() == Minimap and "minimap button back in its place"
      or "minimap button's place reset; another addon's drawer is holding it")
  elseif cmd == "buttons on" or cmd == "buttons off" then
    L.SetOwnButtons(cmd == "buttons on")
    Print("each addon's own minimap button " .. (db.ownButtons and GOOD .. "on|r"
      or BAD .. "off|r"))
  else
    return false
  end
  return true
end

------------------------------------------------------------------------------ compartment

function MeioHub_OnAddonCompartmentEnter(_, frame) ShowTip(frame, true) end
function MeioHub_OnAddonCompartmentLeave() HideTip() end

------------------------------------------------------------------------------ events

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("MODIFIER_STATE_CHANGED")
events:SetScript("OnEvent", function(_, event, key)
  if event == "MODIFIER_STATE_CHANGED" then
    if tipOwner and key:find("SHIFT") and GameTooltip:IsOwned(tipOwner) then
      ShowTip(tipOwner, tipCompartment)
    end
    return
  end
  db = ns.db
  db.launcher = db.launcher or {}
  db = db.launcher
  for k, v in pairs(DEFAULTS) do
    if db[k] == nil then db[k] = v end
  end
  if db.minimap then
    RegisterBroker()
    CreateButton()
  end
  -- after MeioHub registers its page and other addons their LibDBIcon buttons
  C_Timer.After(0, function()
    local ok, err = pcall(AddSettings)
    if not ok then geterrorhandler()(err) end
    HideOwnButtons()
  end)
  C_Timer.After(5, HideOwnButtons)
  local lib = DBIcon()
  if lib and lib.RegisterCallback then
    lib.RegisterCallback(L, "LibDBIcon_IconCreated", HideOwnButtons)
  end
end)
