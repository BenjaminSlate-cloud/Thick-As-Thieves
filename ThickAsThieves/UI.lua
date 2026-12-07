-- Thick as Thieves: shared look and windows
-- UI building blocks for modules, the stats window (module tabs), the Options
-- page (one subpage per module) and the minimap button.

local TAT = ThickAsThieves
local UI = {}
TAT.UI = UI

local NONE = "|cff999999--|r"
UI.NONE = NONE

---------------------------------------------------------------------------
-- Look
---------------------------------------------------------------------------
-- Tooltip-style border and background, so suite frames match the default UI.
local BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

-- A movable frame with the suite's backdrop. Saves its position in posTable.
function UI.Panel(name, parent, posTable)
    local f = CreateFrame("Frame", name, parent or UIParent, "BackdropTemplate")
    f:SetBackdrop(BACKDROP)
    f:SetBackdropColor(0.05, 0.05, 0.06, 0.88)
    f:SetBackdropBorderColor(0.45, 0.45, 0.45, 1)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) GameTooltip:Hide(); self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        self:SetUserPlaced(false)
        if posTable then
            local point, _, rel, x, y = self:GetPoint()
            posTable[1], posTable[2], posTable[3], posTable[4] = point, rel, x, y
        end
    end)
    if posTable then f:SetPoint(posTable[1], UIParent, posTable[2], posTable[3], posTable[4]) end
    return f
end

-- Dim a frame while the mouse isn't over it; full opacity on hover.
function UI.FadeOnHover(frame, idleAlpha)
    idleAlpha = idleAlpha or 0.55
    local function Check(self)
        if self:IsMouseOver() then self:SetAlpha(1) else self:SetAlpha(idleAlpha) end
    end
    frame:HookScript("OnEnter", Check)
    frame:HookScript("OnLeave", Check)
    frame:HookScript("OnShow", Check)
    -- child buttons pass through here as well
    for _, child in ipairs({ frame:GetChildren() }) do
        if child.HookScript then
            child:HookScript("OnEnter", function() frame:SetAlpha(1) end)
            child:HookScript("OnLeave", function() Check(frame) end)
        end
    end
    frame:SetAlpha(idleAlpha)
end

-- Short floating text above a region, e.g. "+47s" when gold comes in.
local floatPool = {}
function UI.FloatText(region, text)
    local fs
    for _, f in ipairs(floatPool) do
        if not f.anim:IsPlaying() then fs = f break end
    end
    if not fs then
        fs = UIParent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        local ag = fs:CreateAnimationGroup()
        local move = ag:CreateAnimation("Translation")
        move:SetOffset(0, 18)
        move:SetDuration(1.2)
        move:SetSmoothing("OUT")
        local fade = ag:CreateAnimation("Alpha")
        fade:SetFromAlpha(1)
        fade:SetToAlpha(0)
        fade:SetDuration(1.2)
        ag:SetScript("OnFinished", function() fs:Hide() end)
        fs.anim = ag
        floatPool[#floatPool + 1] = fs
    end
    fs:ClearAllPoints()
    fs:SetPoint("BOTTOM", region, "TOP", 0, 2)
    fs:SetText(text)
    fs:Show()
    fs.anim:Stop()
    fs.anim:Play()
end

---------------------------------------------------------------------------
-- Page building blocks (used by module tabs and settings pages)
---------------------------------------------------------------------------
function UI.Label(parent, text, x, y, font)
    local fs = parent:CreateFontString(nil, "ARTWORK", font or "GameFontHighlight")
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetJustifyH("LEFT")
    if text then fs:SetText(text) end
    return fs
end

-- Right-aligned value whose right edge sits `x` pixels from the parent's left.
function UI.Value(parent, x, y)
    local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fs:SetPoint("TOPRIGHT", parent, "TOPLEFT", x, y)
    fs:SetJustifyH("RIGHT")
    return fs
end

-- Gold section header with a divider line. Returns the y for the next row.
function UI.Header(parent, text, y, width)
    UI.Label(parent, text, 12, y, "GameFontNormal")
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetTexture("Interface\\Common\\UI-TooltipDivider-Transparent")
    line:SetPoint("TOPLEFT", 10, y - 16)
    line:SetPoint("TOPRIGHT", parent, "TOPLEFT", (width or 400) - 10, y - 16)
    line:SetHeight(8)
    return y - 26
end

-- Standard checkbox for a setting { label, tooltip, get, set }. Returns it and its height.
function UI.Check(parent, def, x, y)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(26, 26)
    cb:SetPoint("TOPLEFT", x, y + 5)
    local fs = cb.Text or cb.text
    if fs then fs:SetText(def.label); fs:SetFontObject("GameFontHighlight") end
    cb:SetScript("OnClick", function(self)
        PlaySound(self:GetChecked() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON
                                     or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
        def.set(self:GetChecked() and true or false)
    end)
    if def.tooltip then
        cb:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(def.label)
            GameTooltip:AddLine(def.tooltip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        cb:SetScript("OnLeave", GameTooltip_Hide)
    end
    cb.def = def
    cb.Refresh = function(self) self:SetChecked(self.def.get()) end
    return cb, 26
end

-- Standard button with an optional tooltip.
function UI.Button(parent, text, width, onClick, tooltip)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 160, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    if tooltip then
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(text)
            GameTooltip:AddLine(tooltip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", GameTooltip_Hide)
    end
    return b
end

---------------------------------------------------------------------------
-- Stats window: Blizzard portrait frame, inset, tabs along the bottom.
-- Tab 1 is the suite Overview; each module adds its own tabs after it.
---------------------------------------------------------------------------
local WIN_W, WIN_H = 440, 500
UI.PAGE_W = WIN_W - 28                  -- usable width inside the inset

local win, tabs, curTab
local overviewRows = {}

local function AllTabs()
    local list = { { key = "overview", title = "Overview", build = UI.BuildOverview, update = UI.UpdateOverview } }
    for m in TAT.EachModule() do
        for _, t in ipairs(m.tabs) do list[#list + 1] = t end
    end
    return list
end

function TAT.UpdateWindow()
    if not win or not win:IsShown() then return end
    for _, t in ipairs(tabs) do
        if t.key == curTab and t.update then t.update() end
    end
end

local function SelectTab(key)
    local found
    for i, t in ipairs(tabs) do
        if t.key == key then found = i end
    end
    found = found or 1
    curTab = tabs[found].key
    TAT.db.winTab = curTab
    for i, t in ipairs(tabs) do t.page:SetShown(i == found) end
    PanelTemplates_SetTab(win, found)
    TAT.UpdateWindow()
end

local function CreateWindow()
    win = CreateFrame("Frame", "ThickAsThievesWindow", UIParent, "PortraitFrameTemplate")
    win:SetSize(WIN_W, WIN_H)
    win:SetFrameStrata("DIALOG")
    win:SetToplevel(true)
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        self:SetUserPlaced(false)
        local point, _, rel, x, y = self:GetPoint()
        TAT.db.winPos = { point, rel, x, y }
    end)
    tinsert(UISpecialFrames, "ThickAsThievesWindow")     -- Escape closes it

    if win.SetTitle then win:SetTitle(TAT.name) elseif win.TitleText then win.TitleText:SetText(TAT.name) end
    if win.SetPortraitToAsset then
        win:SetPortraitToAsset(TAT.icon)
    elseif win.PortraitContainer and win.PortraitContainer.portrait then
        win.PortraitContainer.portrait:SetTexture(TAT.icon)
    end

    local inset = CreateFrame("Frame", nil, win, "InsetFrameTemplate")
    inset:SetPoint("TOPLEFT", 8, -60)
    inset:SetPoint("BOTTOMRIGHT", -6, 8)

    local version = win:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    version:SetPoint("TOPRIGHT", -12, -38)
    version:SetText("v" .. TAT.version)

    tabs = AllTabs()
    win.Tabs = {}
    for i, t in ipairs(tabs) do
        local page = CreateFrame("Frame", nil, inset)
        page:SetPoint("TOPLEFT", 6, -6)
        page:SetPoint("BOTTOMRIGHT", -6, 6)
        page:Hide()
        t.build(page)
        t.page = page

        local tab = CreateFrame("Button", "ThickAsThievesWindowTab" .. i, win, "PanelTabButtonTemplate")
        tab:SetID(i)
        tab:SetText(t.title)
        PanelTemplates_TabResize(tab, 0)
        if i == 1 then
            tab:SetPoint("TOPLEFT", win, "BOTTOMLEFT", 12, 2)
        else
            tab:SetPoint("TOPLEFT", win.Tabs[i - 1], "TOPRIGHT", 3, 0)
        end
        tab:SetScript("OnClick", function()
            PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
            SelectTab(t.key)
        end)
        win.Tabs[i] = tab
    end
    PanelTemplates_SetNumTabs(win, #tabs)

    local p = TAT.db.winPos
    win:ClearAllPoints()
    win:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    win:SetScript("OnShow", function(self)
        PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN)
        TAT.UpdateWindow()
        -- times on module tabs keep ticking while the window is open
        self.ticker = self.ticker or C_Timer.NewTicker(2, TAT.UpdateWindow)
    end)
    win:SetScript("OnHide", function(self)
        PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE)
        if self.ticker then self.ticker:Cancel(); self.ticker = nil end
    end)
    win:Hide()
end

-- Open on a tab (by key), or toggle when no tab is given.
function TAT.OpenWindow(tab)
    if not win then CreateWindow() end
    if tab == nil and win:IsShown() then win:Hide(); return end
    win:Show()
    SelectTab(tab or TAT.db.winTab or "overview")
end

-- Overview tab: which modules are installed, with a short description of each.
function UI.BuildOverview(page)
    local W = UI.PAGE_W
    local y = UI.Header(page, "Modules", -10, W)
    for i, known in ipairs(TAT.KNOWN) do
        local icon = page:CreateTexture(nil, "ARTWORK")
        icon:SetSize(28, 28)
        icon:SetPoint("TOPLEFT", 14, y)
        local title = UI.Label(page, known.title, 50, y)
        title:SetFontObject("GameFontNormal")
        local status = UI.Value(page, W - 12, y)
        local desc = UI.Label(page, known.description, 50, y - 16, "GameFontHighlightSmall")
        desc:SetWidth(W - 70)
        overviewRows[i] = { icon = icon, status = status, known = known }
        y = y - 52
    end
    y = UI.Header(page, "Getting started", y - 4, W)
    local help = UI.Label(page,
        "Click the minimap button or type /tat to open this window.\n" ..
        "Settings are in Options > AddOns > " .. TAT.name .. " (/tat config).\n" ..
        "Type /tat help for all commands.", 16, y, "GameFontHighlightSmall")
    help:SetWidth(W - 32)
    help:SetSpacing(3)
    local open = UI.Button(page, "Open settings", 140, function() TAT.OpenSettings() end)
    open:SetPoint("TOPLEFT", 14, y - 56)
end

function UI.UpdateOverview()
    for _, row in ipairs(overviewRows) do
        local m
        for mod in TAT.EachModule() do
            if mod.title == row.known.title then m = mod end
        end
        local loaded = m ~= nil
        row.icon:SetTexture(m and m.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        row.icon:SetDesaturated(not loaded)
        if loaded then
            row.status:SetText("|cff40ff40Enabled|r")
        else
            local exists = C_AddOns and C_AddOns.DoesAddOnExist and C_AddOns.DoesAddOnExist(row.known.addon)
            row.status:SetText(exists and "|cffffaa00Disabled|r" or "|cff999999Not installed|r")
        end
    end
end

---------------------------------------------------------------------------
-- Options > AddOns > Thick as Thieves, with a subpage per module
---------------------------------------------------------------------------
local mainCategory

local function SettingsPage(title, subtitle)
    local panel = CreateFrame("Frame")
    local t = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    t:SetPoint("TOPLEFT", 16, -16)
    t:SetText(title)
    local s = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    s:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -8)
    s:SetWidth(560)
    s:SetJustifyH("LEFT")
    s:SetText(subtitle)
    panel.checks = {}
    panel:SetScript("OnShow", function(self)
        for _, cb in ipairs(self.checks) do cb:Refresh() end
    end)
    return panel
end

-- Lay out checkboxes for `settings` from y; returns the y below them.
local function AddChecks(panel, settings, y)
    for _, def in ipairs(settings) do
        local cb, h = UI.Check(panel, def, 16, y)
        panel.checks[#panel.checks + 1] = cb
        y = y - h - 4
    end
    return y
end

local CORE_SETTINGS = {
    { label = "Show minimap button",
      tooltip = "When hidden, use the AddOns button next to the minimap or type /tat.",
      get = function() return not TAT.db.hideMinimap end,
      set = function(v)
          TAT.db.hideMinimap = not v
          if TAT.minimapButton then TAT.minimapButton:SetShown(v) end
      end },
}

function TAT.RegisterSettings()
    if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
    local panel = SettingsPage(TAT.name, "A rogue's toolkit: pickpocketing, gold tracking, coffers and poisons.")
    local y = AddChecks(panel, CORE_SETTINGS, -70)
    local open = UI.Button(panel, "Open stats window", 180, function()
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
        TAT.OpenWindow("overview")
    end)
    open:SetPoint("TOPLEFT", 20, y - 10)
    local hint = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", open, "BOTTOMLEFT", 0, -12)
    hint:SetText("Each module has its own page below. Type /tat help in chat to see all commands.")

    mainCategory = Settings.RegisterCanvasLayoutCategory(panel, TAT.name)
    Settings.RegisterAddOnCategory(mainCategory)

    for m in TAT.EachModule() do
        if #m.settings > 0 or m.buildSettings then
            local sub = SettingsPage(m.title, m.description or "")
            local sy = AddChecks(sub, m.settings, -70)
            if m.buildSettings then m.buildSettings(sub, sy) end
            Settings.RegisterCanvasLayoutSubcategory(mainCategory, sub, m.title)
        end
    end
end

function TAT.OpenSettings()
    if mainCategory and Settings and Settings.OpenToCategory then
        Settings.OpenToCategory(mainCategory:GetID())
    else
        TAT.OpenWindow("overview")
    end
end

---------------------------------------------------------------------------
-- Minimap button (one for the whole suite)
---------------------------------------------------------------------------
local function PositionButton(btn, angle)
    local r = math.rad(angle)
    local radius = (Minimap:GetWidth() / 2) + 5
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(r) * radius, math.sin(r) * radius)
end

function TAT.CreateMinimapButton()
    local btn = CreateFrame("Button", "ThickAsThievesMinimapButton", Minimap)
    TAT.minimapButton = btn
    btn:SetSize(31, 31)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(20, 20)
    bg:SetPoint("CENTER")

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(TAT.icon)
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local mask = btn:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask",
        "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(icon)
    icon:AddMaskTexture(mask)

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")

    btn:SetScript("OnClick", function(_, button)
        if button == "RightButton" then TAT.OpenSettings() else TAT.OpenWindow() end
    end)
    btn:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            TAT.db.angle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
            PositionButton(self, TAT.db.angle)
        end)
    end)
    btn:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(TAT.Accent(TAT.name))
        for m in TAT.EachModule() do
            if m.minimapTooltip then
                GameTooltip:AddLine(" ")
                m.minimapTooltip(GameTooltip)
            end
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Click to open the stats window", 1, 1, 1)
        GameTooltip:AddLine("Right-click to open settings", 1, 1, 1)
        GameTooltip:AddLine("Drag to move", 1, 1, 1)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", GameTooltip_Hide)

    PositionButton(btn, TAT.db.angle)
    btn:SetShown(not TAT.db.hideMinimap)
end
