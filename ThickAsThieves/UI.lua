-- Thick as Thieves: shared look and windows
-- UI building blocks for modules, the stats window (module tabs), the Options
-- page (one subpage per module) and the minimap button.
-- Look: "Shadow and steel" from the design system. Near-black frames, steel
-- hairlines, square corners with the top-right corner cut at 45 degrees, and
-- one accent: a rogue-yellow blade edge along the top. Type is Fira Sans.

local TAT = ThickAsThieves
local UI = {}
TAT.UI = UI

local NONE = "|cff999999--|r"
UI.NONE = NONE

---------------------------------------------------------------------------
-- Colours and fonts (design tokens)
---------------------------------------------------------------------------
local function RGB(hex)
    return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 }
end
local C = {
    ground950   = RGB("08080a"),   -- window bodies
    ground900   = RGB("0d0d0f"),   -- title bars, tab strips, banner, popup
    ground800   = RGB("141416"),   -- hover and pressed fills, checkbox insides
    steel       = RGB("2a2a30"),   -- hairlines
    steelStrong = RGB("626270"),   -- edges of things you click
    rogue       = RGB("fff569"),   -- the one accent
    onRogue     = RGB("0d0d0f"),   -- text on a rogue fill
    text        = RGB("ffffff"),
    muted       = RGB("999999"),
    hint        = RGB("808080"),
}
UI.C = C
UI.PANEL_ALPHA = 0.88
local CUT, BLADE = 10, 56            -- cut corner size, blade edge length

-- Fira Sans (SIL Open Font License, see Fonts/FiraSans-OFL.txt), bundled
-- because it stays crisp at small sizes. Falls back to the game's Arial Narrow.
local FONT_DIR = "Interface\\AddOns\\ThickAsThieves\\Fonts\\"
local REGULAR, MEDIUM = FONT_DIR .. "FiraSans-Regular.ttf", FONT_DIR .. "FiraSans-Medium.ttf"
local function NewFont(name, file, size, color)
    local f = CreateFont(name)
    if not f:SetFont(file, size, "") then f:SetFont("Fonts\\ARIALN.TTF", size + 1, "") end
    f:SetTextColor(color[1], color[2], color[3])
    f:SetShadowColor(0, 0, 0, 0.5)
    f:SetShadowOffset(1, -1)
    f:SetJustifyH("LEFT")
    return name
end
UI.FONT_TITLE   = NewFont("ThickAsThievesFontTitle",   MEDIUM,  17, C.rogue)
UI.FONT_EYEBROW = NewFont("ThickAsThievesFontEyebrow", MEDIUM,  11, C.muted)
UI.FONT_TAB     = NewFont("ThickAsThievesFontTab",     MEDIUM,  12, C.muted)
UI.FONT_BODY    = NewFont("ThickAsThievesFontBody",    REGULAR, 14, C.text)
UI.FONT_SMALL   = NewFont("ThickAsThievesFontSmall",   REGULAR, 12, C.text)
UI.FONT_HINT    = NewFont("ThickAsThievesFontHint",    REGULAR, 11, C.hint)

local function Fill(region, layer, color, alpha, sub)
    local t = region:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    t:SetColorTexture(color[1], color[2], color[3], alpha or 1)
    return t
end
UI.Fill = Fill

local function SetColor(t, color, alpha)
    t:SetColorTexture(color[1], color[2], color[3], alpha or 1)
end

-- Four 1px edges around a region; returns them so their colour can change.
local function Edges(region, color, layer)
    local e = {}
    local function Edge(p1, p2, w, h)
        local t = Fill(region, layer or "BORDER", color)
        t:SetPoint(p1); t:SetPoint(p2)
        if w then t:SetWidth(w) else t:SetHeight(h) end
        e[#e + 1] = t
    end
    Edge("TOPLEFT", "TOPRIGHT", nil, 1)
    Edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
    Edge("TOPLEFT", "BOTTOMLEFT", 1)
    Edge("TOPRIGHT", "BOTTOMRIGHT", 1)
    function e:SetColor(color2) for _, t in ipairs(self) do SetColor(t, color2) end end
    return e
end
UI.Edges = Edges

-- The suite frame: body, steel hairline, cut top-right corner, rogue blade
-- edge and a shadow. opts = { bg, alpha, top, topHeight, shadow }: `top` colours
-- a band `topHeight` tall across the top (the title bar and tab strip).
function UI.Chrome(f, opts)
    opts = opts or {}
    local bg, a = opts.bg or C.ground950, opts.alpha or 1
    local top = opts.top or bg

    -- shadow, kept clear of the cut corner: soft and wide for windows and the
    -- popup, a tight 1-2px edge for the banner (opts.shadow = "small")
    local layers = opts.shadow == "small"
        and { { 1, 2, 0.25 }, { 2, 3, 0.12 } }               -- spread, drop, alpha
        or  { { 2, 4, 0.2 }, { 5, 7, 0.2 }, { 9, 11, 0.2 } }
    for _, l in ipairs(layers) do
        local sh = f:CreateTexture(nil, "BACKGROUND", nil, -8)
        sh:SetColorTexture(0, 0, 0, l[3] * a)
        sh:SetPoint("TOPLEFT", -l[1], -CUT)
        sh:SetPoint("BOTTOMRIGHT", l[1], -l[2])
    end

    -- body below the corner, then the top rows, each 1px shorter, to cut the corner
    local body = Fill(f, "BACKGROUND", bg, a, -7)
    body:SetPoint("TOPLEFT", 0, -CUT)
    body:SetPoint("BOTTOMRIGHT")
    for i = 0, CUT - 1 do
        local r = Fill(f, "BACKGROUND", top, a, -7)
        r:SetPoint("TOPLEFT", 0, -i)
        r:SetPoint("TOPRIGHT", -(CUT - i), -i)
        r:SetHeight(1)
    end
    if opts.topHeight and opts.topHeight > CUT and top ~= bg then
        local band = Fill(f, "BACKGROUND", top, a, -6)
        band:SetPoint("TOPLEFT", 0, -CUT)
        band:SetPoint("TOPRIGHT", 0, -CUT)
        band:SetHeight(opts.topHeight - CUT)
    end

    -- steel hairline, following the cut
    local function Line(p1, x1, y1, p2, x2, y2, w, h)
        local t = Fill(f, "BORDER", C.steel)
        t:SetPoint(p1, x1, y1)
        if p2 then t:SetPoint(p2, x2, y2) end
        if w then t:SetWidth(w) end
        if h then t:SetHeight(h) end
    end
    Line("TOPLEFT", 0, 0, "TOPRIGHT", -CUT, 0, nil, 1)
    Line("BOTTOMLEFT", 0, 0, "BOTTOMRIGHT", 0, 0, nil, 1)
    Line("TOPLEFT", 0, 0, "BOTTOMLEFT", 0, 0, 1)
    Line("TOPRIGHT", 0, -CUT, "BOTTOMRIGHT", 0, 0, 1)
    for i = 0, CUT - 1 do
        Line("TOPRIGHT", -(CUT - i - 1), -i, nil, nil, nil, 1, 1)
    end

    -- the blade: solid rogue for two thirds, fading to steel
    local solid = math.floor(BLADE * 2 / 3)
    local blade = Fill(f, "ARTWORK", C.rogue, 1, 7)
    blade:SetPoint("TOPLEFT")
    blade:SetSize(solid, 2)
    local fade = Fill(f, "ARTWORK", C.rogue, 1, 7)
    fade:SetPoint("TOPLEFT", solid, 0)
    fade:SetSize(BLADE - solid, 2)
    if fade.SetGradient and CreateColor then
        pcall(fade.SetGradient, fade, "HORIZONTAL",
            CreateColor(C.rogue[1], C.rogue[2], C.rogue[3], 1),
            CreateColor(C.steel[1], C.steel[2], C.steel[3], 1))
    end
    return f
end

-- A movable frame in the suite's frame. Saves its position in posTable.
function UI.Panel(name, parent, posTable)
    local f = CreateFrame("Frame", name, parent or UIParent)
    UI.Chrome(f, { bg = C.ground900, alpha = UI.PANEL_ALPHA, shadow = "small" })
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

-- Resize grip for a frame whose contents have a fixed layout (the banner):
-- dragging the bottom-right corner scales the whole frame, keeping its top-left
-- corner in place. Shown only while the mouse is over the frame.
-- opts = { min, max, get() -> scale, set(scale), posTable }; double-click resets to 1.
function UI.ScaleGrip(frame, opts)
    local minS, maxS = opts.min or 0.6, opts.max or 2
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(12, 12)
    grip:SetPoint("BOTTOMRIGHT", -1, 1)
    grip:SetFrameLevel(frame:GetFrameLevel() + 5)
    local strokes = {}
    if grip.CreateLine then
        for _, d in ipairs({ 3, 6, 9 }) do              -- three short diagonals in the corner
            local l = grip:CreateLine(nil, "OVERLAY")
            l:SetThickness(1)
            l:SetStartPoint("BOTTOMRIGHT", -d, 1)
            l:SetEndPoint("BOTTOMRIGHT", -1, d)
            strokes[#strokes + 1] = l
        end
    end
    local function Paint(c) for _, l in ipairs(strokes) do l:SetColorTexture(c[1], c[2], c[3], 1) end end
    Paint(C.steelStrong)
    grip:Hide()

    local function Apply(scale)
        -- keep the top-left corner where it is on screen while the scale changes
        local eff = frame:GetEffectiveScale()
        local left, top = frame:GetLeft() * eff, frame:GetTop() * eff
        frame:SetScale(scale)
        eff = frame:GetEffectiveScale()
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left / eff, top / eff)
        local p = opts.posTable
        if p then p[1], p[2], p[3], p[4] = "TOPLEFT", "BOTTOMLEFT", left / eff, top / eff end
        opts.set(scale)
    end

    grip:SetScript("OnMouseDown", function(self)
        local startX = GetCursorPosition()
        local startW = frame:GetWidth() * frame:GetEffectiveScale()
        local startS = frame:GetScale()
        self.sizing = true
        GameTooltip:Hide()
        self:SetScript("OnUpdate", function()
            local x = GetCursorPosition()
            local s = startS * (startW + (x - startX)) / startW
            s = math.max(minS, math.min(maxS, math.floor(s * 100 + 0.5) / 100))
            if math.abs(s - frame:GetScale()) >= 0.01 then Apply(s) end
        end)
    end)
    grip:SetScript("OnMouseUp", function(self)
        self.sizing = false
        self:SetScript("OnUpdate", nil)
        if not frame:IsMouseOver() then self:Hide() end
    end)
    grip:SetScript("OnDoubleClick", function() Apply(1) end)
    grip:SetScript("OnEnter", function(self)
        Paint(C.rogue)
        if self.sizing then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:AddLine("Resize")
        GameTooltip:AddLine(("Drag to resize (now %d%%). Double-click to reset."):format(math.floor(frame:GetScale() * 100 + 0.5)), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function(self)
        Paint(C.steelStrong)
        GameTooltip:Hide()
        if not self.sizing and not frame:IsMouseOver() then self:Hide() end
    end)
    frame:HookScript("OnEnter", function() grip:Show() end)
    frame:HookScript("OnLeave", function()
        if not grip.sizing and not frame:IsMouseOver() then grip:Hide() end
    end)

    frame:SetScale(math.max(minS, math.min(maxS, opts.get() or 1)))
    return grip
end

-- Short floating text above a region, e.g. "+47s" when gold comes in.
local floatPool = {}
function UI.FloatText(region, text)
    local fs
    for _, f in ipairs(floatPool) do
        if not f.anim:IsPlaying() then fs = f break end
    end
    if not fs then
        fs = UIParent:CreateFontString(nil, "OVERLAY", UI.FONT_SMALL)
        fs:SetTextColor(C.rogue[1], C.rogue[2], C.rogue[3])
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
    local fs = parent:CreateFontString(nil, "ARTWORK", font or UI.FONT_BODY)
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetJustifyH("LEFT")
    if text then fs:SetText(text) end
    return fs
end

-- Right-aligned value whose right edge sits `x` pixels from the parent's left.
function UI.Value(parent, x, y, font)
    local fs = parent:CreateFontString(nil, "ARTWORK", font or UI.FONT_BODY)
    fs:SetPoint("TOPRIGHT", parent, "TOPLEFT", x, y)
    fs:SetJustifyH("RIGHT")
    return fs
end

-- Section label in small capitals with a steel hairline. Returns the y for the next row.
function UI.Header(parent, text, y, width)
    UI.Label(parent, text:upper(), 16, y, UI.FONT_EYEBROW)
    local line = Fill(parent, "ARTWORK", C.steel)
    line:SetPoint("TOPLEFT", 16, y - 15)
    line:SetPoint("TOPRIGHT", parent, "TOPLEFT", (width or 400) - 12, y - 15)
    line:SetHeight(1)
    return y - 24
end

local function ShowTooltip(self, title, tooltip)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if type(tooltip) == "function" then
        tooltip(GameTooltip, self)
    else
        GameTooltip:AddLine(title)
        GameTooltip:AddLine(tooltip, 1, 1, 1, true)
    end
    GameTooltip:Show()
end

-- Checkbox for a setting { label, tooltip, get, set }: a small steel square that
-- fills with rogue yellow when checked. The label is clickable too.
-- Returns it and its row height.
function UI.Check(parent, def, x, y)
    local cb = CreateFrame("CheckButton", nil, parent)
    cb:SetSize(12, 12)
    cb:SetPoint("TOPLEFT", x + 2, y - 3)
    local edge = Edges(cb, C.steelStrong)
    local inside = Fill(cb, "BACKGROUND", C.ground800)
    inside:SetPoint("TOPLEFT", 1, -1)
    inside:SetPoint("BOTTOMRIGHT", -1, 1)
    local mark = Fill(cb, "ARTWORK", C.rogue)
    mark:SetSize(6, 6)
    mark:SetPoint("CENTER")
    local fs = cb:CreateFontString(nil, "ARTWORK", UI.FONT_BODY)
    fs:SetPoint("LEFT", cb, "RIGHT", 6, 0)
    fs:SetText(def.label)
    cb.Text = fs
    cb:SetHitRectInsets(-3, -(fs:GetStringWidth() + 10), -5, -5)

    local function Show() mark:SetShown(cb:GetChecked() and true or false) end
    cb:SetScript("OnClick", function(self)
        PlaySound(self:GetChecked() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON
                                     or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
        Show()
        def.set(self:GetChecked() and true or false)
    end)
    cb:SetScript("OnEnter", function(self)
        edge:SetColor(C.rogue)
        if def.tooltip then ShowTooltip(self, def.label, def.tooltip) end
    end)
    cb:SetScript("OnLeave", function()
        edge:SetColor(C.steelStrong)
        GameTooltip:Hide()
    end)
    cb.def = def
    cb.Refresh = function(self) self:SetChecked(self.def.get()); Show() end
    Show()
    return cb, 24
end

-- Button: steel outline that turns rogue on hover, or a solid rogue `primary`
-- button (one per page at most). tooltip is a string or function(tooltip, button).
function UI.Button(parent, text, width, onClick, tooltip, primary)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or 160, 22)
    local fill = Fill(b, "BACKGROUND", primary and C.rogue or C.ground800)
    fill:SetAllPoints()
    fill:SetShown(primary and true or false)
    local edge = not primary and Edges(b, C.steelStrong) or nil
    local fs = b:CreateFontString(nil, "ARTWORK", UI.FONT_BODY)
    fs:SetPoint("CENTER", 0, 0)
    b:SetFontString(fs)
    b:SetText(text)
    local base = primary and C.onRogue or C.text
    fs:SetTextColor(base[1], base[2], base[3])

    local function Lit(on)
        if primary then
            fill:SetAlpha(on and 0.82 or 1)
        else
            edge:SetColor(on and C.rogue or C.steelStrong)
            local c = on and C.rogue or C.text
            fs:SetTextColor(c[1], c[2], c[3])
        end
    end
    b:SetScript("OnEnter", function(self)
        Lit(true)
        if tooltip then ShowTooltip(self, self:GetText(), tooltip) end
    end)
    b:SetScript("OnLeave", function() Lit(false); GameTooltip:Hide() end)
    b:SetScript("OnMouseDown", function() if not primary then fill:Show() end end)
    b:SetScript("OnMouseUp", function() if not primary then fill:Hide() end end)
    b:SetScript("OnClick", onClick)
    return b
end

-- Icon button: a square icon with a 1px steel edge that turns rogue on hover.
-- tooltip is a string or function(tooltip, button), like UI.Button.
function UI.IconButton(parent, texture, size, onClick, tooltip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    local edge = Edges(b, C.steelStrong)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetTexture(texture)
    b.icon = icon
    local glow = Fill(b, "HIGHLIGHT", C.rogue, 0.12)
    glow:SetPoint("TOPLEFT", 1, -1)
    glow:SetPoint("BOTTOMRIGHT", -1, 1)
    b:SetScript("OnEnter", function(self)
        edge:SetColor(C.rogue)
        if tooltip then ShowTooltip(self, "", tooltip) end
    end)
    b:SetScript("OnLeave", function() edge:SetColor(C.steelStrong); GameTooltip:Hide() end)
    b:SetScript("OnMouseDown", function() icon:SetPoint("TOPLEFT", 2, -2) end)
    b:SetScript("OnMouseUp", function() icon:SetPoint("TOPLEFT", 1, -1) end)
    b:SetScript("OnClick", onClick)
    return b
end

-- Number stepper: [-] value [+]. Right edge at x; returns the value text.
-- get() -> number, set(number); fmt formats the value (default: the number).
function UI.Stepper(parent, x, y, get, set, step, min, max, fmt)
    local value = UI.Value(parent, x - 30, y)
    local function Show() value:SetText((fmt or tostring)(get())) end
    local function Step(d)
        set(math.max(min, math.min(max, get() + d)))
        Show()
    end
    local minus = UI.Button(parent, "-", 22, function() Step(-step) end)
    minus:SetPoint("TOPRIGHT", parent, "TOPLEFT", x - 30 - 52, y + 3)
    local plus = UI.Button(parent, "+", 22, function() Step(step) end)
    plus:SetPoint("TOPRIGHT", parent, "TOPLEFT", x, y + 3)
    value.Refresh = Show
    value.parts = { value, minus, plus }
    Show()
    return value
end

-- Small square icon with a steel edge.
function UI.Icon(parent, size, layer)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(size + 2, size + 2)
    Edges(holder, C.steel)
    local icon = holder:CreateTexture(nil, layer or "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon.holder = holder
    return icon
end

-- The close mark: a thin steel x that turns rogue on hover.
function UI.CloseButton(parent, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(16, 16)
    local strokes = {}
    if b.CreateLine then
        for _, p in ipairs({ { "TOPLEFT", 3, -3, "BOTTOMRIGHT", -3, 3 }, { "TOPRIGHT", -3, -3, "BOTTOMLEFT", 3, 3 } }) do
            local l = b:CreateLine(nil, "ARTWORK")
            l:SetThickness(1.5)
            l:SetStartPoint(p[1], p[2], p[3])
            l:SetEndPoint(p[4], p[5], p[6])
            strokes[#strokes + 1] = l
        end
    else
        local fs = b:CreateFontString(nil, "ARTWORK", UI.FONT_BODY)
        fs:SetPoint("CENTER")
        fs:SetText("x")
        strokes[1] = fs
    end
    local function Paint(c)
        for _, s in ipairs(strokes) do
            if s.SetColorTexture then s:SetColorTexture(c[1], c[2], c[3], 1) else s:SetTextColor(c[1], c[2], c[3]) end
        end
    end
    Paint(C.steelStrong)
    b:SetScript("OnEnter", function() Paint(C.rogue) end)
    b:SetScript("OnLeave", function() Paint(C.steelStrong) end)
    b:SetScript("OnClick", onClick or function() parent:Hide() end)
    return b
end

-- The settings gear: steel, rogue on hover.
function UI.GearButton(parent, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(16, 16)
    local t = b:CreateTexture(nil, "ARTWORK")
    t:SetTexture("Interface\\Buttons\\UI-OptionsButton")
    t:SetDesaturated(true)
    t:SetAllPoints()
    local function Paint(c) t:SetVertexColor(c[1], c[2], c[3]) end
    Paint({ 0.75, 0.75, 0.82 })
    b:SetScript("OnEnter", function(self)
        Paint(C.rogue)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Settings")
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() Paint({ 0.75, 0.75, 0.82 }); GameTooltip:Hide() end)
    b:SetScript("OnClick", onClick)
    return b
end

-- Text link: muted text that turns rogue on hover (the back link).
function UI.Link(parent, text, onClick)
    local b = CreateFrame("Button", nil, parent)
    local fs = b:CreateFontString(nil, "ARTWORK", UI.FONT_SMALL)
    fs:SetPoint("RIGHT")
    b:SetFontString(fs)
    b:SetText(text)
    fs:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
    b:SetSize(fs:GetStringWidth() + 2, 16)
    b:SetScript("OnEnter", function() fs:SetTextColor(C.rogue[1], C.rogue[2], C.rogue[3]) end)
    b:SetScript("OnLeave", function() fs:SetTextColor(C.muted[1], C.muted[2], C.muted[3]) end)
    b:SetScript("OnClick", onClick)
    return b
end

-- Key binding button: click it, then press a key (with Shift, Ctrl or Alt if
-- you like) or a side mouse button. Escape cancels; right-click clears.
-- get() returns the key ("SHIFT-E") or nil; set(key or nil) saves it.
local MODIFIER_KEYS = { LSHIFT = 1, RSHIFT = 1, LCTRL = 1, RCTRL = 1, LALT = 1, RALT = 1, LMETA = 1, RMETA = 1 }
local MOUSE_KEYS = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }

function UI.KeyText(key)
    if not key then return nil end
    return (GetBindingText and GetBindingText(key)) or key
end

function UI.KeyButton(parent, width, get, set)
    local b = UI.Button(parent, "", width or 140, nil, function(tt)
        tt:AddLine("Set key")
        tt:AddLine("Click, then press a key within 10 seconds. Shift, Ctrl and Alt combinations work. Escape cancels.", 1, 1, 1, true)
        tt:AddLine("Right-click to clear it.", 0.6, 0.6, 0.6, true)
    end)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local function Show()
        local key = get()
        if b.listening then
            b:SetText("Press a key...")
        else
            b:SetText(key and UI.KeyText(key) or "|cff999999Not set|r")
        end
    end
    -- The key handler is only attached while listening: any frame with an
    -- OnKeyDown script takes the keyboard, which would block all your keys.
    local function Stop()
        b.listening = false
        b:SetScript("OnKeyDown", nil)
        b:EnableKeyboard(false)
        Show()
    end
    local function Save(key)
        local mods = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
            .. (IsShiftKeyDown() and "SHIFT-" or "")
        set(mods .. key)
        Stop()
    end
    b:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            set(nil)
            Stop()
        elseif not InCombatLockdown() then
            self.listening = true
            self:SetScript("OnKeyDown", function(_, key)
                if MODIFIER_KEYS[key] then return end
                if key == "ESCAPE" then Stop() else Save(key) end
            end)
            self:EnableKeyboard(true)
            if self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(false) end
            Show()
            -- give the keyboard back if no key is pressed within 10 seconds
            local token = {}
            self.token = token
            C_Timer.After(10, function() if b.listening and b.token == token then Stop() end end)
        end
    end)
    b:HookScript("OnMouseDown", function(_, button)
        if b.listening and MOUSE_KEYS[button] then Save(MOUSE_KEYS[button]) end
    end)
    b:HookScript("OnHide", Stop)
    b.Refresh = Show
    b:EnableKeyboard(false)
    Show()
    return b
end

-- A small movable window in the suite frame with a title and close mark
-- (e.g. the poison picker). Content starts 34px from the top.
function UI.SmallWindow(name, w, h, title)
    local f = CreateFrame("Frame", name, UIParent)
    UI.Chrome(f, { bg = C.ground900 })
    f:SetSize(w, h)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    local t = f:CreateFontString(nil, "ARTWORK", UI.FONT_TITLE)
    t:SetPoint("TOPLEFT", 12, -11)
    t:SetText(title:upper())
    local close = UI.CloseButton(f)
    close:SetPoint("TOPRIGHT", -16, -9)
    if name then tinsert(UISpecialFrames, name) end
    f:Hide()
    return f
end

-- The suite's own question popup: a statement and a question, Yes and No.
-- No, Escape and closing all count as No.
local ask
function UI.Ask(text, onYes, onNo)
    if not ask then
        ask = CreateFrame("Frame", "ThickAsThievesAsk", UIParent)
        UI.Chrome(ask, { bg = C.ground900 })
        ask:SetWidth(400)
        ask:SetFrameStrata("DIALOG")
        ask:SetToplevel(true)
        ask:SetClampedToScreen(true)
        ask:EnableMouse(true)
        ask:SetPoint("TOP", 0, -160)
        local eb = ask:CreateFontString(nil, "ARTWORK", UI.FONT_EYEBROW)
        eb:SetPoint("TOPLEFT", 18, -14)
        eb:SetText(TAT.name:upper())
        ask.text = ask:CreateFontString(nil, "ARTWORK", UI.FONT_BODY)
        ask.text:SetPoint("TOPLEFT", 18, -32)
        ask.text:SetWidth(364)
        ask.text:SetSpacing(3)
        ask.yes = UI.Button(ask, YES, 80, function()
            ask.answered = true
            ask:Hide()
            if ask.onYes then ask.onYes() end
        end, nil, true)
        ask.yes:SetPoint("BOTTOMLEFT", 18, 16)
        ask.no = UI.Button(ask, NO, 80, function() ask:Hide() end)
        ask.no:SetPoint("LEFT", ask.yes, "RIGHT", 8, 0)
        tinsert(UISpecialFrames, "ThickAsThievesAsk")
        ask:SetScript("OnShow", function() PlaySound(SOUNDKIT.IG_MAINMENU_OPEN) end)
        ask:SetScript("OnHide", function(self)
            PlaySound(SOUNDKIT.IG_MAINMENU_CLOSE)
            if not self.answered and self.onNo then self.onNo() end
        end)
        ask:Hide()
    end
    ask.answered = false
    ask.onYes, ask.onNo = onYes, onNo
    ask.text:SetText(text)
    ask:SetHeight(32 + ask.text:GetStringHeight() + 16 + 22 + 16)
    ask:Show()
end

---------------------------------------------------------------------------
-- Stats windows: the suite frame, a title bar, tabs along the top and a page.
-- UI.NewTabWindow builds one; the suite's main window and module windows
-- (like BRD Buddy) all use it. TAT.UpdateWindow refreshes every open one.
---------------------------------------------------------------------------
local WIN_W, WIN_H = 500, 610
local TITLE_H, TABS_H = 52, 28
UI.PAGE_W = WIN_W - 28                  -- usable page width

local windows = {}

-- opts = {
--   name, title,                     frame name, title text
--   eyebrow = "Thick as Thieves",    optional small text above the title
--   tabs = function() -> list,       { key, title, build(page), update() }
--   state = function() -> table,     saved { pos = {point, rel, x, y}, tab = key }
--   back = { text, onClick },        optional link in the title bar
--   settings = function(),           optional: shows the gear, which runs this
--   version = "v1.2",                optional text in the title bar
-- }
function UI.NewTabWindow(opts)
    local w = { opts = opts }

    function w:Update()
        local f = self.frame
        if not f or not f:IsShown() then return end
        for _, t in ipairs(self.tabs) do
            if t.key == self.cur and t.update then t.update() end
        end
    end

    function w:Select(key)
        local found = 1
        for i, t in ipairs(self.tabs) do
            if t.key == key then found = i end
        end
        self.cur = self.tabs[found].key
        opts.state().tab = self.cur
        for i, t in ipairs(self.tabs) do
            local on = i == found
            t.page:SetShown(on)
            t.button.on = on
            t.button:Paint()
        end
        self:Update()
    end

    function w:Build()
        local f = CreateFrame("Frame", opts.name, UIParent)
        self.frame = f
        f:SetSize(WIN_W, WIN_H)
        f:SetFrameStrata("DIALOG")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", function(frame)
            frame:StopMovingOrSizing()
            frame:SetUserPlaced(false)
            local point, _, rel, x, y = frame:GetPoint()
            opts.state().pos = { point, rel, x, y }
        end)
        tinsert(UISpecialFrames, opts.name)              -- Escape closes it
        UI.Chrome(f, { bg = C.ground950, top = C.ground900, topHeight = TITLE_H + TABS_H })

        -- title bar
        local title = f:CreateFontString(nil, "ARTWORK", UI.FONT_TITLE)
        title:SetText(opts.title:upper())
        if opts.eyebrow then
            local eb = f:CreateFontString(nil, "ARTWORK", UI.FONT_EYEBROW)
            eb:SetPoint("TOPLEFT", 16, -11)
            eb:SetText(opts.eyebrow:upper())
            title:SetPoint("TOPLEFT", 16, -25)
        else
            title:SetPoint("TOPLEFT", 16, -19)
        end
        local close = UI.CloseButton(f)
        close:SetPoint("TOPRIGHT", -18, -18)
        local rightOf = close
        if opts.settings then
            local gear = UI.GearButton(f, function()
                f:Hide()
                opts.settings()
            end)
            gear:SetPoint("RIGHT", close, "LEFT", -10, 0)
            rightOf = gear
        end
        if opts.back then
            local link = UI.Link(f, "< " .. opts.back.text, function()
                f:Hide()
                opts.back.onClick()
            end)
            link:SetPoint("RIGHT", rightOf, "LEFT", -14, 0)
            rightOf = link
        end
        if opts.version then
            local v = f:CreateFontString(nil, "ARTWORK", UI.FONT_HINT)
            v:SetPoint("RIGHT", rightOf, "LEFT", -14, 0)
            v:SetText(opts.version)
        end

        -- tab strip: steel baseline, rogue underline on the active tab
        local base = Fill(f, "BORDER", C.steel)
        base:SetPoint("TOPLEFT", 1, -(TITLE_H + TABS_H - 1))
        base:SetPoint("TOPRIGHT", -1, -(TITLE_H + TABS_H - 1))
        base:SetHeight(1)

        self.tabs = opts.tabs()
        local x, gap = 16, 18
        for _, t in ipairs(self.tabs) do
            local page = CreateFrame("Frame", nil, f)
            page:SetPoint("TOPLEFT", 14, -(TITLE_H + TABS_H + 6))
            page:SetPoint("BOTTOMRIGHT", -14, 10)
            page:Hide()
            t.build(page)
            t.page = page

            local tab = CreateFrame("Button", nil, f)
            local fs = tab:CreateFontString(nil, "ARTWORK", UI.FONT_TAB)
            fs:SetPoint("BOTTOMLEFT", 0, 8)
            fs:SetText(t.title:upper())
            tab:SetSize(fs:GetStringWidth() + 2, TABS_H)
            tab:SetPoint("TOPLEFT", f, "TOPLEFT", x, -TITLE_H)
            x = x + tab:GetWidth() + gap
            local line = Fill(tab, "ARTWORK", C.rogue)
            line:SetPoint("BOTTOMLEFT", 0, 0)
            line:SetPoint("BOTTOMRIGHT", 0, 0)
            line:SetHeight(2)
            function tab:Paint()
                local c = (self.on or self.hover) and C.text or C.muted
                fs:SetTextColor(c[1], c[2], c[3])
                line:SetShown(self.on and true or false)
            end
            tab:SetScript("OnEnter", function(self) self.hover = true; self:Paint() end)
            tab:SetScript("OnLeave", function(self) self.hover = false; self:Paint() end)
            tab:SetScript("OnClick", function()
                PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
                w:Select(t.key)
            end)
            t.button = tab
        end
        -- more tabs than fit: close the gaps up so the last tab stays clear of the cut corner
        local room = WIN_W - 16 - 24
        local used = x - gap - 16
        if used > room and #self.tabs > 1 then
            local tighter = math.max(6, gap - math.ceil((used - room) / (#self.tabs - 1)))
            local tx = 16
            for _, t in ipairs(self.tabs) do
                t.button:SetPoint("TOPLEFT", f, "TOPLEFT", tx, -TITLE_H)
                tx = tx + t.button:GetWidth() + tighter
            end
        end

        local p = opts.state().pos or { "CENTER", "CENTER", 0, 40 }
        f:ClearAllPoints()
        f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
        f:SetScript("OnShow", function(frame)
            PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN)
            w:Update()
            -- times keep ticking while the window is open
            frame.ticker = frame.ticker or C_Timer.NewTicker(2, function() w:Update() end)
        end)
        f:SetScript("OnHide", function(frame)
            PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE)
            if frame.ticker then frame.ticker:Cancel(); frame.ticker = nil end
        end)
        f:Hide()
    end

    -- Open on a tab (by key), or toggle when no tab is given.
    function w:Open(tab)
        if not self.frame then self:Build() end
        if tab == nil and self.frame:IsShown() then self.frame:Hide(); return end
        self.frame:Show()
        self:Select(tab or opts.state().tab or self.tabs[1].key)
    end

    function w:IsShown() return self.frame and self.frame:IsShown() end
    function w:Hide() if self.frame then self.frame:Hide() end end

    windows[#windows + 1] = w
    return w
end

function TAT.UpdateWindow()
    for _, w in ipairs(windows) do w:Update() end
end

-- The suite's main window: Overview first, then each module's tabs.
local overviewRows = {}
local main = UI.NewTabWindow({
    name = "ThickAsThievesWindow",
    title = TAT.name,
    version = "v" .. TAT.version,
    settings = function() TAT.OpenSettings() end,
    state = function() return TAT.db.window end,
    tabs = function()
        local list = { { key = "overview", title = "Overview", build = UI.BuildOverview, update = UI.UpdateOverview } }
        for m in TAT.EachModule() do
            for _, t in ipairs(m.tabs) do list[#list + 1] = t end
        end
        return list
    end,
})
TAT.mainWindow = main

function TAT.OpenWindow(tab) main:Open(tab) end

-- Overview tab: which modules are installed, with a short description of each.
function UI.BuildOverview(page)
    local W = UI.PAGE_W
    local y = UI.Header(page, "Modules", -10, W)
    for i, known in ipairs(TAT.KNOWN) do
        local icon = UI.Icon(page, 28)
        icon.holder:SetPoint("TOPLEFT", 16, y)
        UI.Label(page, known.title, 54, y)
        local status = UI.Value(page, W - 12, y)
        local desc = UI.Label(page, known.description, 54, y - 17, UI.FONT_SMALL)
        desc:SetWidth(W - 70)
        overviewRows[i] = { icon = icon, status = status, known = known }
        y = y - 52
    end
    y = UI.Header(page, "Getting started", y - 4, W)
    local help = UI.Label(page,
        "Click the minimap button or type /tat to open this window.\n" ..
        "Click the gear at the top right, or type /tat config, for settings.\n" ..
        "Type /tat help for all commands.", 16, y, UI.FONT_SMALL)
    help:SetWidth(W - 32)
    help:SetSpacing(3)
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
local subCategories = {}                 -- module key -> its Options subpage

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
        y = y - h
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
    local hint = panel:CreateFontString(nil, "ARTWORK", UI.FONT_HINT)
    hint:SetPoint("TOPLEFT", open, "BOTTOMLEFT", 0, -12)
    hint:SetText("Each module has its own page below. Type /tat help in chat to see all commands.")

    mainCategory = Settings.RegisterCanvasLayoutCategory(panel, TAT.name)
    Settings.RegisterAddOnCategory(mainCategory)

    for m in TAT.EachModule() do
        if #m.settings > 0 or m.buildSettings then
            local sub = SettingsPage(m.title, m.description or "")
            local sy = AddChecks(sub, m.settings, -70)
            if m.buildSettings then m.buildSettings(sub, sy) end
            subCategories[m.key] = Settings.RegisterCanvasLayoutSubcategory(mainCategory, sub, m.title)
        end
    end
end

-- Open Options > AddOns > Thick as Thieves, or a module's subpage by its key.
function TAT.OpenSettings(moduleKey)
    local cat = moduleKey and subCategories[moduleKey] or mainCategory
    if cat and Settings and Settings.OpenToCategory then
        if not pcall(Settings.OpenToCategory, cat:GetID()) and cat ~= mainCategory then
            Settings.OpenToCategory(mainCategory:GetID())
        end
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
