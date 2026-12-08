-- Thick as Thieves: shared look and windows
-- UI building blocks for modules, the stats window (module tabs), the Options
-- page (one subpage per module) and the minimap button.
-- Look: windows are journals: a dark leather cover with a stitched spine and
-- rounded right corners, a gold title, bookmark ribbons down the right edge
-- for tabs. Inside, an old notebook: a warm dark ruled page, sections on warm
-- panels with bronze edges and gold-underlined labels, Friz Quadrata, bronze
-- checkboxes with a gold tick, leather buttons with one gold primary. Popups
-- are the game's dark dialogs. The BRD banner uses the notebook look too.

local TAT = ThickAsThieves
local UI = {}
TAT.UI = UI

local NONE = "|cff999999--|r"
UI.NONE = NONE

---------------------------------------------------------------------------
-- Colors and fonts
---------------------------------------------------------------------------
local function RGB(hex)
    return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 }
end
-- Kept under their old names so modules can keep using them.
local C = {
    ground950   = RGB("08080a"),   -- darkest fills
    ground900   = RGB("0d0d0f"),
    ground800   = RGB("141416"),   -- hover and pressed fills, checkbox insides
    steel       = RGB("2a2a30"),   -- quiet lines
    steelStrong = RGB("626270"),   -- separators that should show
    rogue       = RGB("fff569"),   -- the accent
    onRogue     = RGB("0d0d0f"),
    text        = RGB("ffffff"),
    muted       = RGB("999999"),
    hint        = RGB("808080"),
}
UI.C = C
UI.PANEL_ALPHA = 0.9

-- The old notebook: inside the journal windows. Warm dark page and panels,
-- bronze edges, gold for what matters, warm off-white text. (The BRD banner
-- keeps the cooler steel colors above.)
local N = {
    page        = RGB("14110e"),   -- the page, with faint ruled lines
    rule        = RGB("1c1814"),
    pageEdge    = RGB("3a3026"),
    panel       = RGB("1b1712"),   -- a section
    bronze      = RGB("4a3d2c"),   -- a section's edge, fields
    bronzeStrong= RGB("6b5a3e"),   -- buttons, checkboxes
    field       = RGB("120f0c"),   -- checkbox and text box insides
    button      = RGB("211b15"),
    gold        = RGB("c9a24a"),   -- underlines, the primary button
    goldLight   = RGB("e0bf6a"),
    tick        = RGB("ffd100"),
    text        = RGB("e8dcc0"),
    muted       = RGB("9c8f74"),
    dim         = RGB("6f6553"),   -- disabled
    onGold      = RGB("1b1712"),
}
UI.N = N

-- The game's fonts (Friz Quadrata), copied so the suite can set colors: for
-- window titles, which stay the game's gold.
local function NewFont(name, base, color)
    local f = CreateFont(name)
    local src = _G[base]
    if src then f:CopyFontObject(src) else f:SetFont("Fonts\\FRIZQT__.TTF", 12, "") end
    if color then f:SetTextColor(color[1], color[2], color[3]) end
    f:SetJustifyH("LEFT")
    return name
end

-- Fira Sans (SIL Open Font License, see Fonts/FiraSans-OFL.txt), bundled
-- because it stays crisp at small sizes. Falls back to the game's Arial Narrow.
local FONT_DIR = "Interface\\AddOns\\ThickAsThieves\\Fonts\\"
local function FlatFont(name, file, size, color)
    local f = CreateFont(name)
    local path = file:find("\\") and file or (FONT_DIR .. file)
    if not f:SetFont(path, size, "") then f:SetFont("Fonts\\ARIALN.TTF", size + 1, "") end
    f:SetTextColor(color[1], color[2], color[3])
    f:SetShadowColor(0, 0, 0, 0.6)
    f:SetShadowOffset(1, -1)
    f:SetJustifyH("LEFT")
    return name
end

UI.FONT_TITLE   = NewFont("ThickAsThievesFontTitle", "GameFontNormal")        -- the game's gold
UI.FONT_TAB     = NewFont("ThickAsThievesFontTab",   "GameFontNormalSmall")
-- Inside windows: Friz Quadrata, the game's own font, so text reads like the
-- rest of WoW. Section labels in a warm parchment tone to sit on the leather.
local FRIZ = "Fonts\\FRIZQT__.TTF"
local PARCHMENT = { 0xc9 / 255, 0xb8 / 255, 0x8f / 255 }
UI.FONT_HEADER  = FlatFont("ThickAsThievesFontHeader",  FRIZ, 10, PARCHMENT)   -- section labels, in capitals
UI.FONT_EYEBROW = UI.FONT_HEADER
UI.FONT_BODY    = FlatFont("ThickAsThievesFontBody",    FRIZ, 12, N.text)
UI.FONT_SMALL   = FlatFont("ThickAsThievesFontSmall",   FRIZ, 11, N.text)
UI.FONT_HINT    = FlatFont("ThickAsThievesFontHint",    FRIZ, 10, N.muted)
UI.FONT_BIG     = FlatFont("ThickAsThievesFontBig",     FRIZ, 18, N.text)    -- a card's headline number
UI.FONT_FLAT_BODY  = FlatFont("ThickAsThievesFontFlatBody",  "FiraSans-Regular.ttf", 14, C.text)
UI.FONT_FLAT_SMALL = FlatFont("ThickAsThievesFontFlatSmall", "FiraSans-Regular.ttf", 12, C.text)

local function Fill(region, layer, color, alpha, sub)
    local t = region:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    t:SetColorTexture(color[1], color[2], color[3], alpha or 1)
    return t
end
UI.Fill = Fill

local function SetColor(t, color, alpha)
    t:SetColorTexture(color[1], color[2], color[3], alpha or 1)
end

-- Four 1px edges around a region; returns them so their color can change.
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

-- An on-screen panel's frame: the game's tooltip border over a near-black
-- background, like a tooltip pinned to the screen. opts = { alpha }.
function UI.Chrome(f, opts)
    opts = opts or {}
    if NineSliceUtil and NineSliceUtil.ApplyLayoutByName then
        NineSliceUtil.ApplyLayoutByName(f, "TooltipDefaultLayout")
        if f.Center then f.Center:SetVertexColor(0.03, 0.03, 0.04, opts.alpha or UI.PANEL_ALPHA) end
    else
        Fill(f, "BACKGROUND", C.ground900, opts.alpha or UI.PANEL_ALPHA):SetAllPoints()
        Edges(f, C.steelStrong)
    end
    return f
end


---------------------------------------------------------------------------
-- The flat look ("shadow and steel"), kept for on-screen panels that should
-- stay minimal, like the BRD Buddy banner: near-black body, steel hairlines,
-- a cut top-right corner, a rogue-yellow blade along the top, Fira Sans.
---------------------------------------------------------------------------
local CUT, BLADE = 10, 56            -- cut corner size, blade edge length

-- The flat frame: body, steel hairline, cut top-right corner, rogue blade
-- edge and a shadow. opts = { bg, alpha, top, topHeight, shadow }: `top` colors
-- a band `topHeight` tall across the top (the title bar and tab strip).
function UI.FlatChrome(f, opts)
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


-- The notebook look for small on-screen panels (the BRD Buddy banner): a warm
-- dark panel, a bronze hairline, a gold underline along the top edge's left
-- end, and a tight shadow.
function UI.NotebookChrome(f, alpha)
    alpha = alpha or 0.92
    for _, l in ipairs({ { 1, 2, 0.25 }, { 2, 3, 0.12 } }) do          -- spread, drop, alpha
        local sh = f:CreateTexture(nil, "BACKGROUND", nil, -8)
        sh:SetColorTexture(0, 0, 0, l[3] * alpha)
        sh:SetPoint("TOPLEFT", -l[1], 0)
        sh:SetPoint("BOTTOMRIGHT", l[1], -l[2])
    end
    Fill(f, "BACKGROUND", N.panel, alpha, -7):SetAllPoints()
    Edges(f, N.bronze)
    local gold = Fill(f, "ARTWORK", N.gold, 1, 7)
    gold:SetPoint("TOPLEFT", 1, -1)
    gold:SetSize(40, 1)
    return f
end

-- A movable on-screen panel in the notebook look. Saves its position in posTable.
function UI.NotebookPanel(name, parent, posTable)
    return UI.Panel(name, parent, posTable, "notebook")
end

-- A movable on-screen panel in the flat look. Saves its position in posTable.
function UI.FlatPanel(name, parent, posTable)
    local f = UI.Panel(name, parent, posTable, true)
    return f
end


-- A popup's frame: the game's dark dialog (metal frame, dark background).
local function DialogFrame(f)
    local border = CreateFrame("Frame", nil, f, "DialogBorderDarkTemplate")
    border:SetAllPoints()
    border:SetFrameLevel(f:GetFrameLevel())
    return border
end

-- A movable on-screen panel. Saves its position in posTable.
function UI.Panel(name, parent, posTable, flat)
    local f = CreateFrame("Frame", name, parent or UIParent)
    if flat == "notebook" then
        UI.NotebookChrome(f)
    elseif flat then
        UI.FlatChrome(f, { bg = C.ground900, alpha = 0.88, shadow = "small" })
    else
        UI.Chrome(f, { alpha = UI.PANEL_ALPHA })
    end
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
-- corner in place. The game's own size grabber, shown only while the mouse is
-- over the frame. opts = { min, max, get() -> scale, set(scale), posTable };
-- double-click resets to 1.
function UI.ScaleGrip(frame, opts)
    local minS, maxS = opts.min or 0.6, opts.max or 2
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(14, 14)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetFrameLevel(frame:GetFrameLevel() + 5)
    if opts.flat and grip.CreateLine then
        -- three short steel diagonals in the corner, rogue on hover
        local strokes = {}
        for _, d in ipairs({ 3, 6, 9 }) do
            local l = grip:CreateLine(nil, "OVERLAY")
            l:SetThickness(1)
            l:SetStartPoint("BOTTOMRIGHT", -d, 1)
            l:SetEndPoint("BOTTOMRIGHT", -1, d)
            strokes[#strokes + 1] = l
        end
        local function Paint(c) for _, l in ipairs(strokes) do l:SetColorTexture(c[1], c[2], c[3], 1) end end
        local base, hover = opts.notebook and N.bronzeStrong or C.steelStrong, opts.notebook and N.gold or C.rogue
        Paint(base)
        grip:HookScript("OnEnter", function() Paint(hover) end)
        grip:HookScript("OnLeave", function() Paint(base) end)
    else
        grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
        grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
        grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    end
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
    grip:HookScript("OnEnter", function(self)
        if self.sizing then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:AddLine("Resize")
        GameTooltip:AddLine(("Drag to resize (now %d%%). Double-click to reset."):format(math.floor(frame:GetScale() * 100 + 0.5)), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    grip:HookScript("OnLeave", function(self)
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
        fs:SetTextColor(N.tick[1], N.tick[2], N.tick[3])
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

---------------------------------------------------------------------------
-- Cards: every section of a page sits on one. A card is a dark panel with a
-- steel hairline, its top-right corner cut at 45 degrees and a short
-- rogue-yellow blade along its top. Its textures belong to the frame the
-- section is built on, so they always sit under that section's text.
--
-- A section only says where it starts (UI.Header). How far down its card
-- reaches is worked out after the page is laid out: to just below the
-- section's lowest visible control, and never into the next card.
---------------------------------------------------------------------------
local CARD_PAD_TOP, CARD_PAD_BOTTOM, CARD_GAP = 9, 9, 8
local SECTION_SHIFT = 16                 -- extra room above every section after the first

-- The page a section belongs to (the window's page), where its cards are listed.
local function CardRoot(frame)
    local f = frame
    while f do
        if f.tatCards then return f end
        f = f:GetParent()
    end
    frame.tatCards = {}
    return frame
end

local function NewCard(parent, top, left, right)
    local card = { parent = parent, top = top, tex = {}, l = left, r = right }
    local function T(layer, sub, color)
        local t = Fill(parent, layer, color, 1, sub)
        t.tatCard = true
        card.tex[#card.tex + 1] = t
        return t
    end
    card.body = T("BACKGROUND", -6, N.panel)
    card.body:SetPoint("TOPLEFT", parent, "TOPLEFT", left, top)
    card.body:SetPoint("TOPRIGHT", parent, "TOPLEFT", right, top)
    local topLine = T("BACKGROUND", -5, N.bronze)
    topLine:SetPoint("TOPLEFT", parent, "TOPLEFT", left, top)
    topLine:SetPoint("TOPRIGHT", parent, "TOPLEFT", right, top)
    topLine:SetHeight(1)
    card.bottom = T("BACKGROUND", -5, N.bronze)
    card.left = T("BACKGROUND", -5, N.bronze)
    card.left:SetWidth(1)
    card.left:SetPoint("TOPLEFT", parent, "TOPLEFT", left, top)
    card.right = T("BACKGROUND", -5, N.bronze)
    card.right:SetWidth(1)
    card.right:SetPoint("TOPRIGHT", parent, "TOPLEFT", right, top)

    function card:SetHeight(h)
        h = math.max(h, 12)
        self.body:SetHeight(h)
        self.left:SetHeight(h)
        self.right:SetHeight(h)
        self.bottom:ClearAllPoints()
        self.bottom:SetPoint("TOPLEFT", self.parent, "TOPLEFT", self.l, self.top - h + 1)
        self.bottom:SetPoint("TOPRIGHT", self.parent, "TOPLEFT", self.r, self.top - h + 1)
        self.bottom:SetHeight(1)
    end
    card:SetHeight(40)
    return card
end

-- A section label's gold underline, like a heading written in a notebook.
function UI.Underline(label)
    local parent = label:GetParent()
    local u = Fill(parent, "ARTWORK", N.gold)
    u:SetHeight(1)
    u:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -3)
    u:SetPoint("TOPRIGHT", label, "BOTTOMRIGHT", 0, -3)
    return u
end
UI.NewCard = NewCard

-- The lowest point (screen units) of anything visible under `frame` whose
-- top lies between `from` and `to`, ignoring the cards themselves.
local function Lowest(frame, from, to, low)
    for _, r in ipairs({ frame:GetRegions() }) do
        if not r.tatCard and r:IsVisible() then
            local t, b = r:GetTop(), r:GetBottom()
            if t and b and t <= from + 1 and t > to and (not low or b < low) then low = b end
        end
    end
    for _, c in ipairs({ frame:GetChildren() }) do
        if c:IsVisible() then
            local kind = c:GetObjectType()
            if kind ~= "Frame" then                      -- buttons, checkboxes, text boxes
                local t, b = c:GetTop(), c:GetBottom()
                if t and b and t <= from + 1 and t > to and (not low or b < low) then low = b end
            end
            low = Lowest(c, from, to, low)
        end
    end
    return low
end

-- Size every card on a page to its section. Run after the page's contents
-- change (the window does this on every refresh).
function UI.LayoutCards(page)
    local cards = page.tatCards
    if not cards or #cards == 0 or not page:IsVisible() then return end
    local function Top(card)
        local pt = card.parent:GetTop()
        return pt and (pt + card.top) or nil
    end
    -- cards in order down the page
    table.sort(cards, function(a, b) return (Top(a) or 0) > (Top(b) or 0) end)
    for i, card in ipairs(cards) do
        local top = Top(card)
        if top then
            local nextTop = cards[i + 1] and Top(cards[i + 1]) or -math.huge
            local low = Lowest(page, top - CARD_PAD_TOP + 1, nextTop + CARD_GAP)
            local bottom = (low or (top - 40)) - CARD_PAD_BOTTOM
            if nextTop > -math.huge then bottom = math.max(bottom, nextTop + CARD_GAP) end
            card:SetHeight(math.floor(top - bottom + 0.5))
        end
    end
end

-- How far down a page its contents reach (in its own units), or nil.
function UI.ContentHeight(page)
    local top = page:GetTop()
    if not top then return nil end
    local low = Lowest(page, top + 1, -math.huge)
    return low and (top - low) or 0
end

-- A page that scrolls, for a tab with more than fits (BRD Buddy). Build on the
-- frame it returns as on a page; call UI.ScrollRefresh(child) after its
-- contents change. Scroll with the mouse wheel, or drag the slim bronze bar
-- that sits in the margin right of the page. Such a tab doesn't count when
-- the window sizes itself: it fits the window instead.
function UI.ScrollPage(page)
    local sf = CreateFrame("ScrollFrame", nil, page)
    sf:SetAllPoints(page)
    local child = CreateFrame("Frame", nil, sf)
    child:SetSize(UI.PAGE_W, 1)
    sf:SetScrollChild(child)
    child.scroll = sf

    -- the bar: a hairline track with a bronze thumb, in the page's right margin
    local track = Fill(page, "ARTWORK", N.pageEdge)
    track:SetWidth(1)
    track:SetPoint("TOPLEFT", page, "TOPRIGHT", 2, -2)
    track:SetPoint("BOTTOMLEFT", page, "BOTTOMRIGHT", 2, 2)
    local thumb = CreateFrame("Button", nil, page)
    thumb:SetWidth(4)
    thumb:SetHitRectInsets(-4, -4, 0, 0)
    local tfill = Fill(thumb, "ARTWORK", N.bronzeStrong)
    tfill:SetAllPoints()
    thumb:SetScript("OnEnter", function() tfill:SetColorTexture(N.gold[1], N.gold[2], N.gold[3], 1) end)
    thumb:SetScript("OnLeave", function()
        if not thumb.dragging then tfill:SetColorTexture(N.bronzeStrong[1], N.bronzeStrong[2], N.bronzeStrong[3], 1) end
    end)

    local function Range() return math.max(0, child:GetHeight() - sf:GetHeight()) end
    local function Place()
        local range, h = Range(), sf:GetHeight()
        if range <= 0 or h <= 0 then thumb:Hide(); track:Hide(); return end
        track:Show(); thumb:Show()
        local th = math.max(24, (h - 4) * h / child:GetHeight())
        local y = (h - 4 - th) * (sf:GetVerticalScroll() / range)
        thumb:SetHeight(th)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOPLEFT", page, "TOPRIGHT", 1, -2 - y)
    end
    local function ScrollTo(v)
        sf:SetVerticalScroll(math.max(0, math.min(Range(), v)))
        Place()
    end
    child.ScrollTo = ScrollTo
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(_, delta) ScrollTo(sf:GetVerticalScroll() - delta * 40) end)
    sf:SetScript("OnSizeChanged", function() ScrollTo(sf:GetVerticalScroll()) end)
    thumb:SetScript("OnMouseDown", function(self)
        self.dragging = true
        local _, cy = GetCursorPosition()
        self.startY, self.startScroll = cy / self:GetEffectiveScale(), sf:GetVerticalScroll()
        self:SetScript("OnUpdate", function()
            local _, y = GetCursorPosition()
            y = y / self:GetEffectiveScale()
            local h = sf:GetHeight() - 4 - self:GetHeight()
            if h > 0 then ScrollTo(self.startScroll + (self.startY - y) / h * Range()) end
        end)
    end)
    thumb:SetScript("OnMouseUp", function(self)
        self.dragging = false
        self:SetScript("OnUpdate", nil)
        self:GetScript("OnLeave")(self)
    end)
    child.Place = Place
    return child
end

-- Size a scrolling page's contents to what's on it, and redraw its bar.
function UI.ScrollRefresh(child)
    local h = UI.ContentHeight(child)
    if h then child:SetHeight(math.max(1, h + 14)) end
    child.ScrollTo(child.scroll:GetVerticalScroll())
end

-- After a control changes what a page shows, size its cards again (next frame,
-- once the page has updated), and let its window fit the page.
function UI.Relayout(frame)
    local f = frame
    while f and not f.tatCards do f = f:GetParent() end
    if f then
        C_Timer.After(0, function()
            UI.LayoutCards(f)
            if f.tatWindow then f.tatWindow:Fit() end
        end)
    end
end

-- Section: its label (in capitals) at the top of a new card.
-- Returns the y for the section's first row.
function UI.Header(parent, text, y, width, icon)
    local root = CardRoot(parent)
    if #root.tatCards > 0 then y = y - SECTION_SHIFT end
    local card = NewCard(parent, y + CARD_PAD_TOP, 6, (width or UI.PAGE_W or 400) - 2)
    root.tatCards[#root.tatCards + 1] = card
    local x = 16
    if icon then
        -- a small icon before the label
        local ic = UI.Icon(parent, 16)
        ic.holder:SetPoint("TOPLEFT", parent, "TOPLEFT", 15, y + 4)
        ic:SetTexture(icon)
        x = 40
    end
    local fs = UI.Label(parent, text and text:upper(), x, y, UI.FONT_HEADER)
    fs:SetWidth(0)                                  -- as wide as its text, for the underline
    UI.Underline(fs)
    card.label = fs
    return y - 22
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

UI.allChecks = setmetatable({}, { __mode = "k" })
function UI.RefreshChecks()
    for cb in pairs(UI.allChecks) do
        if cb:IsVisible() then cb:Refresh() end
    end
end

-- Checkbox for a setting { label, tooltip, get, set }: a small square with a
-- steel edge on a dark fill; checked, a rogue square inside. Its label is
-- clickable too. Returns it and its row height.
function UI.Check(parent, def, x, y)
    local cb = CreateFrame("CheckButton", nil, parent)
    cb:SetSize(14, 14)
    cb:SetPoint("TOPLEFT", x, y - 1)
    Fill(cb, "BACKGROUND", N.field):SetAllPoints()
    local edge = Edges(cb, N.bronzeStrong)
    -- the tick: two gold strokes
    local strokes = {}
    if cb.CreateLine then
        for _, seg in ipairs({ { -4.5, 0.5, -1.5, -2.5 }, { -1.5, -2.5, 4, 3.5 } }) do
            local l = cb:CreateLine(nil, "ARTWORK")
            l:SetThickness(2)
            l:SetColorTexture(N.tick[1], N.tick[2], N.tick[3], 1)
            l:SetStartPoint("CENTER", seg[1], seg[2])
            l:SetEndPoint("CENTER", seg[3], seg[4])
            strokes[#strokes + 1] = l
        end
    end
    local mark = {}
    function mark:SetShown(on) for _, l in ipairs(strokes) do l:SetShown(on) end end
    mark:SetShown(false)
    local fs = cb:CreateFontString(nil, "ARTWORK", UI.FONT_BODY)
    -- def.icon (a texture, or a function returning one): a small icon between
    -- the box and its label
    local iconW = 0
    if def.icon then
        cb.Icon = UI.Icon(cb, 16)
        cb.Icon.holder:SetPoint("LEFT", cb, "RIGHT", 6, 0)
        iconW = 18 + 6
    end
    fs:SetPoint("LEFT", cb, "RIGHT", 7 + iconW, 0)
    fs:SetText(def.label)
    cb.Text = fs
    cb:SetHitRectInsets(-2, -(fs:GetStringWidth() + 9 + iconW), -4, -4)
    local function Paint() mark:SetShown(cb:GetChecked() and true or false) end
    hooksecurefunc(cb, "SetChecked", Paint)

    cb:SetScript("OnClick", function(self)
        Paint()
        PlaySound(self:GetChecked() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON
                                     or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
        def.set(self:GetChecked() and true or false)
        UI.Relayout(self)
    end)
    cb:SetScript("OnEnter", function(self)
        edge:SetColor(N.gold)
        if def.tooltip then ShowTooltip(self, def.label, def.tooltip) end
    end)
    cb:SetScript("OnLeave", function() edge:SetColor(N.bronzeStrong); GameTooltip:Hide() end)
    cb:HookScript("OnDisable", function() fs:SetTextColor(N.dim[1], N.dim[2], N.dim[3]) end)
    cb:HookScript("OnEnable", function() fs:SetTextColor(N.text[1], N.text[2], N.text[3]) end)
    cb.def = def
    cb.Refresh = function(self)
        local ok, v = pcall(self.def.get)               -- settings may not be loaded yet
        if ok then self:SetChecked(v and true or false) end
        if self.Icon then
            local icon = self.def.icon
            if type(icon) == "function" then ok, icon = pcall(icon) end
            self.Icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        end
    end
    -- always show the real setting: now, whenever it comes into view, and on
    -- every window refresh (the same setting can be on a tab and in Options)
    cb:Refresh()
    cb:HookScript("OnShow", cb.Refresh)
    UI.allChecks[cb] = true
    return cb, 24
end

-- Flat button: steel outline that turns rogue on hover, or a solid rogue `primary`
-- button (one per page at most). tooltip is a string or function(tooltip, button).
-- Colors for a flat button: the banner's steel, or the notebook's leather.
local STEEL_BUTTON = { fill = nil, press = C.ground800, edge = C.steelStrong, hover = C.rogue, text = C.text,
    hoverText = C.rogue, primary = C.rogue, primaryEdge = nil, onPrimary = C.onRogue,
    offEdge = C.steel, offText = C.hint }
local NOTEBOOK_BUTTON = { fill = N.button, press = N.field, edge = N.bronzeStrong, hover = N.gold, text = N.text,
    hoverText = { 1, 1, 1 }, primary = N.gold, primaryEdge = N.goldLight, onPrimary = N.onGold,
    offEdge = N.pageEdge, offText = N.dim }

function UI.FlatButton(parent, text, width, onClick, tooltip, primary, pal)
    pal = pal or STEEL_BUTTON
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or 160, 22)
    local ground = pal.fill and not primary and Fill(b, "BACKGROUND", pal.fill, 1, -1) or nil
    if ground then ground:SetAllPoints() end
    local fill = Fill(b, "BACKGROUND", primary and pal.primary or pal.press)
    fill:SetAllPoints()
    fill:SetShown(primary and true or false)
    local edgeColor = primary and pal.primaryEdge or (not primary and pal.edge) or nil
    local edge = edgeColor and Edges(b, edgeColor) or nil
    local fs = b:CreateFontString(nil, "ARTWORK", UI.FONT_BODY)
    fs:SetPoint("CENTER", 0, 0)
    b:SetFontString(fs)
    b:SetText(text)
    local base = primary and pal.onPrimary or pal.text
    fs:SetTextColor(base[1], base[2], base[3])

    local function Lit(on)
        if primary then
            fill:SetAlpha(on and 0.82 or 1)
        else
            edge:SetColor(on and pal.hover or pal.edge)
            local c = on and pal.hoverText or pal.text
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
    b:HookScript("OnClick", function(self) UI.Relayout(self) end)
    b:HookScript("OnDisable", function()
        fs:SetTextColor(pal.offText[1], pal.offText[2], pal.offText[3])
        if edge then edge:SetColor(pal.offEdge) end
        if primary then fill:SetAlpha(0.35) end
    end)
    b:HookScript("OnEnable", function()
        fs:SetTextColor(base[1], base[2], base[3])
        if edge then edge:SetColor(edgeColor) end
        if primary then fill:SetAlpha(1) end
    end)
    return b
end
-- Button: dark leather with a bronze edge; `primary` makes it the page's one
-- gold button. tooltip is a string or function(tooltip, button).
function UI.Button(parent, text, width, onClick, tooltip, primary)
    return UI.FlatButton(parent, text, width, onClick, tooltip, primary, NOTEBOOK_BUTTON)
end

-- Icons look like the Cooldown Manager's: rounded by its mask, with its
-- thin frame over the top. Without that art, a square icon with a black edge.
local CDM_MASK, CDM_OVERLAY = "UI-HUD-CoolDownManager-Mask", "UI-HUD-CoolDownManager-IconOverlay"
local hasCDM
function UI.CDMStyle(owner, icon, size)
    if hasCDM == nil then
        hasCDM = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(CDM_MASK) and true or false
    end
    if hasCDM and owner.CreateMaskTexture then
        local mask = owner:CreateMaskTexture()
        mask:SetAtlas(CDM_MASK)
        mask:SetAllPoints(icon)
        icon:AddMaskTexture(mask)
        local overlay = owner:CreateTexture(nil, "OVERLAY")
        overlay:SetAtlas(CDM_OVERLAY)
        local dx, dy = size * 0.2, size * 0.175            -- the frame art's margin, as on a 40px icon
        overlay:SetPoint("TOPLEFT", icon, "TOPLEFT", -dx, dy)
        overlay:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", dx, -dy)
    else
        Fill(owner, "BACKGROUND", { 0, 0, 0 }):SetAllPoints()
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
end

-- Icon button: a square icon with a black edge and the game's button
-- highlight. tooltip is a string or function(tooltip, button), like UI.Button.
function UI.IconButton(parent, texture, size, onClick, tooltip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    UI.CDMStyle(b, icon, size)
    icon:SetTexture(texture)
    b.icon = icon
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetScript("OnEnter", function(self)
        if tooltip then ShowTooltip(self, "", tooltip) end
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    b:SetScript("OnMouseDown", function() icon:SetPoint("TOPLEFT", 2, -2) end)
    b:SetScript("OnMouseUp", function() icon:SetPoint("TOPLEFT", 1, -1) end)
    b:SetScript("OnClick", onClick)
    return b
end

-- Number stepper: [-] value [+]. Right edge at x; returns the value text.
-- get() -> number, set(number); fmt formats the value (default: the number).
-- One arrow of a stepper: a small outlined square with a chevron.
local function StepArrow(parent, dir, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(20, 20)
    local fill = Fill(b, "BACKGROUND", N.field)
    fill:SetAllPoints()
    fill:Hide()
    local edge = Edges(b, N.bronzeStrong)
    local strokes = {}
    if b.CreateLine then
        for _, half in ipairs({ 1, -1 }) do
            local l = b:CreateLine(nil, "ARTWORK")
            l:SetThickness(1.5)
            l:SetStartPoint("CENTER", -2 * dir, 4 * half)
            l:SetEndPoint("CENTER", 2 * dir, 0)
            strokes[#strokes + 1] = l
        end
    end
    local function Paint(c)
        for _, l in ipairs(strokes) do l:SetColorTexture(c[1], c[2], c[3], 1) end
    end
    Paint(N.text)
    b:SetScript("OnEnter", function() edge:SetColor(N.gold); Paint(N.gold) end)
    b:SetScript("OnLeave", function(self)
        edge:SetColor(N.bronzeStrong)
        Paint(self:IsEnabled() and N.text or N.dim)
    end)
    b:SetScript("OnMouseDown", function() fill:Show() end)
    b:SetScript("OnMouseUp", function() fill:Hide() end)
    b:HookScript("OnDisable", function() edge:SetColor(N.pageEdge); Paint(N.dim) end)
    b:HookScript("OnEnable", function() edge:SetColor(N.bronzeStrong); Paint(N.text) end)
    b:SetScript("OnClick", onClick)
    return b
end

-- Stepper: < value >, its right edge at x. The value is centered between
-- the arrows, and an arrow grays out at the end of the range.
local STEP_VALUE_W = 56
function UI.Stepper(parent, x, y, get, set, step, min, max, fmt)
    local plus, minus
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(STEP_VALUE_W, 20)
    box:SetPoint("TOPRIGHT", parent, "TOPLEFT", x - 20, y + 2)
    local value = box:CreateFontString(nil, "ARTWORK", UI.FONT_BODY)
    value:SetAllPoints()
    value:SetJustifyH("CENTER")
    local function Show()
        local v = get()
        value:SetText((fmt or tostring)(v))
        minus:SetEnabled(v > min)
        plus:SetEnabled(v < max)
    end
    local function Step(d)
        set(math.max(min, math.min(max, get() + d)))
        Show()
    end
    minus = StepArrow(parent, -1, function() Step(-step) end)
    minus:SetPoint("RIGHT", box, "LEFT", -2, 0)
    plus = StepArrow(parent, 1, function() Step(step) end)
    plus:SetPoint("LEFT", box, "RIGHT", 2, 0)
    value.Refresh = Show
    value.parts = { box, minus, plus }
    Show()
    return value
end

-- Small square icon with a black edge.
function UI.Icon(parent, size, layer)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(size + 2, size + 2)
    local icon = holder:CreateTexture(nil, layer or "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    UI.CDMStyle(holder, icon, size)
    icon.holder = holder
    return icon
end

-- The game's red close button.
function UI.CloseButton(parent, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelCloseButtonNoScripts")
    b:SetScript("OnClick", onClick or function() parent:Hide() end)
    return b
end

-- A small red "x" for removing a row (the game's pass button).
function UI.RemoveButton(parent, onClick, tooltip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(16, 16)
    local strokes = {}
    if b.CreateLine then
        for _, d in ipairs({ { -4, 4, 4, -4 }, { -4, -4, 4, 4 } }) do
            local l = b:CreateLine(nil, "ARTWORK")
            l:SetThickness(1.5)
            l:SetStartPoint("CENTER", d[1], d[2])
            l:SetEndPoint("CENTER", d[3], d[4])
            strokes[#strokes + 1] = l
        end
    end
    local function Paint(c) for _, l in ipairs(strokes) do l:SetColorTexture(c[1], c[2], c[3], 1) end end
    Paint(N.bronzeStrong)
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self)
        Paint(N.gold)
        if tooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(tooltip)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function() Paint(N.bronzeStrong); GameTooltip:Hide() end)
    return b
end

-- The settings gear.
function UI.GearButton(parent, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(16, 16)
    -- the game's own gear (quest log), or the older file if that's missing
    local atlas = "questlog-icon-setting"
    local hasAtlas = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
    local t = b:CreateTexture(nil, "OVERLAY")
    t:SetAllPoints()
    local h = b:CreateTexture(nil, "HIGHLIGHT")
    h:SetAllPoints()
    h:SetBlendMode("ADD")
    h:SetAlpha(0.5)
    if hasAtlas then
        t:SetAtlas(atlas)
        h:SetAtlas(atlas)
    else
        t:SetTexture("Interface\\Buttons\\UI-OptionsButton")
        h:SetTexture("Interface\\Buttons\\UI-OptionsButton")
    end
    b:SetScript("OnMouseDown", function() t:SetPoint("TOPLEFT", 1, -1); t:SetPoint("BOTTOMRIGHT", 1, -1) end)
    b:SetScript("OnMouseUp", function() t:ClearAllPoints(); t:SetAllPoints() end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(SETTINGS or "Settings")
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    b:SetScript("OnClick", onClick)
    return b
end

-- Text link: gray text that turns the accent color on hover (the back link).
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
            b:SetText(key and UI.KeyText(key) or (NOT_BOUND or "Not Bound"))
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

-- A text box: the game's input box.
function UI.TextBox(parent, width)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(width, 22)
    box:SetAutoFocus(false)
    box:SetFontObject(UI.FONT_BODY)
    box:SetTextInsets(7, 7, 0, 0)
    Fill(box, "BACKGROUND", N.field):SetAllPoints()
    local edge = Edges(box, N.bronze)
    box:HookScript("OnEditFocusGained", function() edge:SetColor(N.gold) end)
    box:HookScript("OnEditFocusLost", function() edge:SetColor(N.bronze) end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)   -- callers may replace it
    box:SetMaxLetters(60)
    box:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    return box
end

-- A small movable popup window: the game's dark dialog, with a title and
-- its close button (e.g. the poison picker). Content starts 34px from the top.
function UI.SmallWindow(name, w, h, title)
    local f = CreateFrame("Frame", name, UIParent)
    DialogFrame(f)
    f:SetSize(w, h)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    local t = f:CreateFontString(nil, "ARTWORK", UI.FONT_TITLE)
    t:SetPoint("TOP", 0, -14)
    t:SetText(title)
    local close = UI.CloseButton(f)
    close:SetPoint("TOPRIGHT", -2, -2)
    if name then tinsert(UISpecialFrames, name) end
    f:Hide()
    return f
end

-- The suite's question popup, like the game's own: a question, Yes and No.
-- No, Escape and closing all count as No.
local ask
function UI.Ask(text, onYes, onNo)
    if not ask then
        ask = CreateFrame("Frame", "ThickAsThievesAsk", UIParent)
        DialogFrame(ask)
        ask:SetWidth(360)
        ask:SetFrameStrata("DIALOG")
        ask:SetToplevel(true)
        ask:SetClampedToScreen(true)
        ask:EnableMouse(true)
        ask:SetPoint("TOP", 0, -160)
        ask.text = ask:CreateFontString(nil, "ARTWORK", UI.FONT_BODY)
        ask.text:SetPoint("TOP", 0, -20)
        ask.text:SetWidth(320)
        ask.text:SetJustifyH("CENTER")
        ask.text:SetSpacing(3)
        ask.yes = UI.Button(ask, YES, 110, function()
            ask.answered = true
            ask:Hide()
            if ask.onYes then ask.onYes() end
        end)
        ask.yes:SetPoint("BOTTOMRIGHT", ask, "BOTTOM", -4, 16)
        ask.no = UI.Button(ask, NO, 110, function() ask:Hide() end)
        ask.no:SetPoint("BOTTOMLEFT", ask, "BOTTOM", 4, 16)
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
    ask:SetHeight(20 + ask.text:GetStringHeight() + 16 + 22 + 18)
    ask:Show()
end

---------------------------------------------------------------------------
-- Stats windows: the game's standard window (portrait, title, close button,
-- stone background) with tabs along the bottom, like the character window.
-- UI.NewTabWindow builds one; the suite's main window and module windows
-- (like BRD Buddy) all use it. TAT.UpdateWindow refreshes every open one.
---------------------------------------------------------------------------
-- The window is a journal: a leather cover with a spine down the left, its
-- right corners rounded, and the page set into it. Tabs are bookmark ribbons
-- sticking out of the right edge.
local PAGE_L, PAGE_R, PAGE_T, PAGE_B = 48, 14, 38, 14     -- the page inside the cover
local SPINE_W, CORNER = 30, 12
local LEATHER = { 0x22 / 255, 0x1c / 255, 0x17 / 255 }
local SPINE   = { 0x16 / 255, 0x12 / 255, 0x0f / 255 }
local RIBBON  = { 0x1c / 255, 0x17 / 255, 0x13 / 255 }
local RIBBON_HOVER = { 0x2e / 255, 0x27 / 255, 0x20 / 255 }
local RIBBON_TEXT  = { 0xc9 / 255, 0xc0 / 255, 0xa5 / 255 }
local STITCH  = { 0xc9 / 255, 0xa2 / 255, 0x4a / 255 }
local CIRCLE_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
UI.PAGE_W = 472                          -- usable page width
local WIN_W, WIN_H = UI.PAGE_W + 8 + PAGE_L + PAGE_R, 650

-- A filled circle (a square of color through the game's round mask).
local function Disc(parent, layer, sub, color, size)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetColorTexture(color[1], color[2], color[3], 1)
    t:SetSize(size, size)
    if parent.CreateMaskTexture then
        local m = parent:CreateMaskTexture()
        m:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        m:SetAllPoints(t)
        t:AddMaskTexture(m)
    end
    return t
end

-- The cover: a black outline, leather, the spine and its stitching.
local function JournalCover(f)
    local R = CORNER
    for _, layer in ipairs({ { 0, { 0, 0, 0 }, -8 }, { 1, LEATHER, -7 } }) do
        local i, color, sub = layer[1], layer[2], layer[3]
        local body = Fill(f, "BACKGROUND", color, 1, sub)
        body:SetPoint("TOPLEFT", i, -i)
        body:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -R, i)
        local strip = Fill(f, "BACKGROUND", color, 1, sub)
        strip:SetPoint("TOPLEFT", f, "TOPRIGHT", -R, -R)
        strip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -i, R)
        local top = Disc(f, "BACKGROUND", sub, color, 2 * (R - i))
        top:SetPoint("TOPRIGHT", -i, -i)
        local bottom = Disc(f, "BACKGROUND", sub, color, 2 * (R - i))
        bottom:SetPoint("BOTTOMRIGHT", -i, i)
    end
    local spine = Fill(f, "BACKGROUND", SPINE, 1, -6)
    spine:SetPoint("TOPLEFT", 1, -1)
    spine:SetPoint("BOTTOMLEFT", 1, 1)
    spine:SetWidth(SPINE_W - 1)
    local seam = Fill(f, "BACKGROUND", { 0, 0, 0 }, 1, -5)
    seam:SetPoint("TOPLEFT", SPINE_W, -1)
    seam:SetPoint("BOTTOMLEFT", SPINE_W, 1)
    seam:SetWidth(1)
    -- stitching: a dashed line just right of the spine, as long as the cover
    local dashes = {}
    for y = 10, 1200, 7 do
        local d = Fill(f, "BACKGROUND", STITCH, 0.45, -4)
        d:SetSize(1, 4)
        d:SetPoint("TOPLEFT", SPINE_W + 8, -y)
        d.y = y
        dashes[#dashes + 1] = d
    end
    local function Stitch(_, _, h)
        for _, d in ipairs(dashes) do d:SetShown(d.y + 4 <= h - 10) end
    end
    f:HookScript("OnSizeChanged", Stitch)
    Stitch(nil, nil, f:GetHeight())
end

-- A bookmark ribbon: a tab tucked under the cover's right edge, its end
-- rounded. Quiet leather; the open one has a rogue-yellow edge and bright text.
local RIBBON_H, RIBBON_GAP = 22, 3
local function Ribbon(f, text, onClick)
    local b = CreateFrame("Button", nil, f)
    b:SetHeight(RIBBON_H)
    local R = RIBBON_H / 2
    local body = Fill(b, "BACKGROUND", RIBBON)
    body:SetPoint("TOPLEFT")
    body:SetPoint("BOTTOMRIGHT", -R, 0)
    local cap = Disc(b, "BACKGROUND", 0, RIBBON, RIBBON_H)       -- the rounded end
    cap:SetPoint("RIGHT")
    local mark = Fill(b, "BORDER", C.rogue)                       -- the open tab's edge
    mark:SetPoint("TOPLEFT")
    mark:SetPoint("BOTTOMLEFT")
    mark:SetWidth(3)
    local fs = b:CreateFontString(nil, "ARTWORK", UI.FONT_SMALL)
    fs:SetPoint("LEFT", 12, 0)
    fs:SetText(text)
    b.textWidth = math.ceil(fs:GetStringWidth())
    local function Paint(c)
        body:SetColorTexture(c[1], c[2], c[3], 1)
        cap:SetColorTexture(c[1], c[2], c[3], 1)
    end
    function b:SetActive(on)
        self.active = on
        Paint(on and RIBBON_HOVER or RIBBON)
        mark:SetShown(on)
        local t = on and C.text or RIBBON_TEXT
        fs:SetTextColor(t[1], t[2], t[3])
    end
    b:SetScript("OnEnter", function(self) if not self.active then Paint(RIBBON_HOVER) end end)
    b:SetScript("OnLeave", function(self) self:SetActive(self.active) end)
    b:SetScript("OnClick", onClick)
    b:SetActive(false)
    return b
end

local windows = {}

-- opts = {
--   name, title,                     frame name, title text
--   icon,                            portrait (default: the suite's icon)
--   tabs = function() -> list,       { key, title, build(page), update() }
--   state = function() -> table,     saved { pos = {point, rel, x, y}, tab = key }
--   back = { text, onClick },        optional link in the title bar
--   settings = function(),           optional: shows the gear, which runs this
--   (eyebrow and version are accepted from older callers and not shown)
-- }
function UI.NewTabWindow(opts)
    local w = { opts = opts }

    function w:Update()
        local f = self.frame
        if not f or not f:IsShown() then return end
        for _, t in ipairs(self.tabs) do
            if t.key == self.cur then
                if t.update then
                    local ok, err = pcall(t.update)
                    if not ok then geterrorhandler()(err) end
                end
                UI.LayoutCards(t.page)
            end
        end
        UI.RefreshChecks()
        -- the Status page's contents change on their own (a poison runs out, a
        -- run starts), so it refits as it refreshes; other pages refit when
        -- you change something on them
        local cur = self.tabs and self.tabs[self.curIndex or 0]
        if self.heights and cur and cur.dynamic then self:Fit() end
    end

    function w:Select(key)
        local found = 1
        for i, t in ipairs(self.tabs) do
            if t.key == key then found = i end
        end
        self.cur = self.tabs[found].key
        self.curIndex = found
        opts.state().tab = self.cur
        for i, t in ipairs(self.tabs) do
            t.page:SetShown(i == found)
            t.button:SetActive(i == found)
        end
        self:Update()
    end

    function w:Build()
        local f = CreateFrame("Frame", opts.name, UIParent)
        self.frame = f
        f:SetSize(WIN_W, opts.height or WIN_H)
        f:SetFrameStrata("DIALOG")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetClampRectInsets(0, -110, 0, 0)              -- keep the ribbons on screen too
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
        JournalCover(f)

        -- the emblem at the top of the spine: the icon in a gold ring
        local ring = Disc(f, "ARTWORK", 0, { 0x8a / 255, 0x7a / 255, 0x52 / 255 }, 24)
        ring:SetPoint("CENTER", f, "TOPLEFT", SPINE_W / 2 + 0.5, -24)
        local emblem = Disc(f, "ARTWORK", 1, { 1, 1, 1 }, 20)
        emblem:SetPoint("CENTER", ring, "CENTER")
        emblem:SetTexture(opts.icon or TAT.icon)

        local title = f:CreateFontString(nil, "ARTWORK", UI.FONT_TITLE)
        title:SetPoint("TOP", f, "TOP", SPINE_W / 2, -12)
        title:SetText(opts.title)

        f.CloseButton = CreateFrame("Button", nil, f, "UIPanelCloseButtonNoScripts")
        f.CloseButton:SetPoint("TOPRIGHT", -8, -5)
        f.CloseButton:SetScript("OnClick", function() f:Hide() end)

        -- the page, set into the cover: near-black inside a steel hairline
        f.Inset = CreateFrame("Frame", nil, f)
        f.Inset:SetPoint("TOPLEFT", PAGE_L, -PAGE_T)
        f.Inset:SetPoint("BOTTOMRIGHT", -PAGE_R, PAGE_B)
        Fill(f.Inset, "BACKGROUND", N.page, 1, -8):SetAllPoints()
        Edges(f.Inset, N.pageEdge)
        -- faint ruled lines, every 24px, as far down as the page goes
        local rules = {}
        for y = 24, 1200, 24 do
            local r = Fill(f.Inset, "BACKGROUND", N.rule, 1, -7)
            r:SetHeight(1)
            r:SetPoint("TOPLEFT", 1, -y)
            r:SetPoint("TOPRIGHT", -1, -y)
            r.y = y
            rules[#rules + 1] = r
        end
        f.Inset:SetScript("OnSizeChanged", function(_, _, h)
            for _, r in ipairs(rules) do r:SetShown(r.y < h - 2) end
        end)

        -- title bar: the gear and the back link, left of the close button
        local rightOf = f.CloseButton
        if opts.settings then
            local gear = UI.GearButton(f, function()
                f:Hide()
                opts.settings()
            end)
            -- above the window's border art, which otherwise draws over it
            gear:SetFrameLevel(f.CloseButton:GetFrameLevel() + 1)
            gear:SetPoint("RIGHT", f.CloseButton, "LEFT", -2, 0)
            rightOf = gear
        end
        if opts.back then
            local link = UI.Link(f, "< " .. opts.back.text, function()
                f:Hide()
                opts.back.onClick()
            end)
            link:SetPoint("RIGHT", rightOf, "LEFT", -10, 0)
        end

        -- pages fill the page area; ribbons down the right edge
        local inset = f.Inset or f
        self.tabs = opts.tabs()
        for i, t in ipairs(self.tabs) do
            local page = CreateFrame("Frame", nil, f)
            page:SetPoint("TOPLEFT", inset, "TOPLEFT", 4, -6)
            page:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -4, 6)
            page:Hide()
            page.tatCards = {}
            page.tatWindow = self
            t.page = page
            -- one page failing to build shouldn't stop the window opening
            local ok, err = pcall(t.build, page)
            if not ok then
                t.update = nil
                geterrorhandler()(err)
            end

            -- its bookmark ribbon, down the cover's right edge
            local tab = Ribbon(f, t.title, function()
                PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
                w:Select(t.key)
            end)
            tab:SetPoint("TOPLEFT", f, "TOPRIGHT", -1, -(PAGE_T + 12) - (i - 1) * (RIBBON_H + RIBBON_GAP))
            t.button = tab
        end
        -- every ribbon as wide as the longest label needs
        local widest = 0
        for _, t in ipairs(self.tabs) do widest = math.max(widest, t.button.textWidth) end
        for _, t in ipairs(self.tabs) do t.button:SetWidth(math.max(72, widest + 26)) end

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
    -- One height for every tab: the tallest page's contents, plus the cover.
    -- Measured on opening (each page shown in turn, before the frame draws),
    -- and again when a page grows or shrinks.
    function w:Fit(all)
        local f = self.frame
        if not f then return end
        self.heights = self.heights or {}
        for _, t in ipairs(self.tabs) do
            if t.scroll then
                -- a scrolling tab fits the window instead; just fill it in
                if all then
                    local shown = t.page:IsShown()
                    t.page:Show()
                    if t.update then pcall(t.update) end
                    t.page:SetShown(shown)
                end
            elseif all or t.key == self.cur then
                local shown = t.page:IsShown()
                t.page:Show()
                if all and t.update then pcall(t.update) end
                UI.LayoutCards(t.page)
                self.heights[t.key] = UI.ContentHeight(t.page) or self.heights[t.key]
                t.page:SetShown(shown)
            end
        end
        local tallest = 0
        for _, h in pairs(self.heights) do tallest = math.max(tallest, h) end
        local ribbons = 12 + #self.tabs * (RIBBON_H + RIBBON_GAP) + 16
        local h = PAGE_T + 6 + math.max(tallest + 12, ribbons) + 6 + PAGE_B
        -- never taller than the screen, whatever a page reports
        local cap = (UIParent:GetHeight() or 1000) - 40
        f:SetHeight(math.min(cap, math.max(260, math.ceil(h))))
    end

    function w:Open(tab)
        if not self.frame then self:Build() end
        if tab == nil and self.frame:IsShown() then self.frame:Hide(); return end
        self.frame:Show()
        local key = tab or opts.state().tab or self.tabs[1].key
        for _, t in ipairs(self.tabs) do t.page:Hide() end
        self:Fit(true)
        self:Select(key)
    end

    function w:IsShown() return self.frame and self.frame:IsShown() end
    function w:Hide() if self.frame then self.frame:Hide() end end

    windows[#windows + 1] = w
    return w
end

function TAT.UpdateWindow()
    for _, w in ipairs(windows) do w:Update() end
end

-- The suite's main window: Status first, then each module's tabs.
local main = UI.NewTabWindow({
    name = "ThickAsThievesWindow",
    title = TAT.name,
    settings = function() TAT.OpenSettings() end,
    state = function() return TAT.db.window end,
    tabs = function()
        local list = { { key = "status", title = "Status", build = UI.BuildStatus, update = UI.UpdateStatus, dynamic = true } }
        for m in TAT.EachModule() do
            for _, t in ipairs(m.tabs) do list[#list + 1] = t end
        end
        return list
    end,
})
TAT.mainWindow = main

function TAT.OpenWindow(tab) main:Open(tab) end

---------------------------------------------------------------------------
-- Status tab: your rogue at a glance, one card per module.
-- A module adds to it with, in its RegisterModule definition:
--   status   = function() -> card or nil
--     card = { title, order, half,                   half: share a row with the next half card
--              headline, sub,                        a big value and the line under it
--              rows = { { icon, label, sub, detail, value } },
--              note,                                 a line of text under the rows
--              button = { text, onClick, tooltip } }
--   supplies = function() -> rows                   added to the Supplies card
--   actions  = function() -> { { text, onClick, tooltip, primary, enabled } }
-- Text may carry color codes. Cards are rebuilt on every refresh from pooled parts.
---------------------------------------------------------------------------
local statusPage, statusCards, actionButtons, statusEmpty = nil, {}, {}, nil
local CARD_W                                     -- full card width
local GAP = 8
local ROW_SMALL, ROW_BIG = 20, 36

local function StatusCard(i)
    local c = statusCards[i]
    if c then return c end
    c = CreateFrame("Frame", nil, statusPage)
    c.rows = {}
    c.label = c:CreateFontString(nil, "ARTWORK", UI.FONT_HEADER)
    c.label:SetPoint("TOPLEFT", 10, -10)
    UI.Underline(c.label)
    c.corner = c:CreateFontString(nil, "ARTWORK", UI.FONT_SMALL)       -- right of the label
    c.corner:SetPoint("TOPRIGHT", -14, -9)
    c.corner:SetJustifyH("RIGHT")
    c.headline = c:CreateFontString(nil, "ARTWORK", UI.FONT_BIG)
    c.headline:SetJustifyH("LEFT")
    c.sub = c:CreateFontString(nil, "ARTWORK", UI.FONT_HINT)
    c.sub:SetJustifyH("LEFT")
    c.note = c:CreateFontString(nil, "ARTWORK", UI.FONT_SMALL)
    c.note:SetJustifyH("LEFT")
    c.button = UI.Button(c, "", 100, function(self) if self.run then self.run() end; TAT.UpdateWindow() end)
    statusCards[i] = c
    return c
end

local function StatusRow(c, i)
    local r = c.rows[i]
    if r then return r end
    r = {}
    r.icon = UI.Icon(c, 26)
    r.label = c:CreateFontString(nil, "ARTWORK", UI.FONT_BODY)
    r.label:SetJustifyH("LEFT")
    r.label:SetWordWrap(false)
    r.sub = c:CreateFontString(nil, "ARTWORK", UI.FONT_HINT)
    r.sub:SetJustifyH("LEFT")
    r.value = c:CreateFontString(nil, "ARTWORK", UI.FONT_BODY)
    r.value:SetJustifyH("RIGHT")
    r.detail = c:CreateFontString(nil, "ARTWORK", UI.FONT_SMALL)
    r.detail:SetJustifyH("RIGHT")
    r.detail:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
    c.rows[i] = r
    return r
end

-- Fill a card from its definition at width w; returns its height.
local function FillCard(c, def, w)
    c:SetWidth(w)
    if not c.chrome or c.chromeW ~= w then
        -- the card's art is drawn for one width; a new width gets new art
        if c.chrome then for _, t in ipairs(c.chrome.tex) do t:Hide() end end
        c.chrome = UI.NewCard(c, 0, 0, w)
        c.chromeW = w
    end
    c.label:SetText((def.title or ""):upper())
    c.corner:SetText(def.corner or "")
    local y = -30
    if def.headline then
        c.headline:ClearAllPoints()
        c.headline:SetPoint("TOPLEFT", 10, y + 2)
        c.headline:SetText(def.headline)
        c.headline:Show()
        y = y - 24
        c.sub:ClearAllPoints()
        c.sub:SetPoint("TOPLEFT", 10, y)
        c.sub:SetText(def.sub or "")
        c.sub:Show()
        y = y - 20
    else
        c.headline:Hide()
        c.sub:Hide()
    end
    local rows = def.rows or {}
    for i, rd in ipairs(rows) do
        local r = StatusRow(c, i)
        local big = rd.sub ~= nil
        local h = big and ROW_BIG or ROW_SMALL
        local x = 10
        r.icon.holder:ClearAllPoints()
        if rd.icon then
            local size = big and 26 or 16
            r.icon.holder:SetSize(size + 2, size + 2)
            r.icon.holder:SetPoint("TOPLEFT", c, "TOPLEFT", 9, y + (big and 0 or 1))
            r.icon:SetTexture(rd.icon)
            r.icon:SetDesaturated(rd.dim and true or false)
            r.icon.holder:Show()
            x = x + size + 10
        else
            r.icon.holder:Hide()
        end
        r.value:ClearAllPoints()
        r.value:SetPoint("TOPRIGHT", c, "TOPRIGHT", -12, y - (big and 9 or 1))
        r.value:SetText(rd.value or "")
        r.detail:ClearAllPoints()
        r.detail:SetPoint("RIGHT", r.value, "LEFT", -10, 0)
        r.detail:SetText(rd.detail or "")
        r.label:ClearAllPoints()
        r.label:SetPoint("TOPLEFT", c, "TOPLEFT", x, y - (big and 1 or 1))
        r.label:SetPoint("RIGHT", rd.detail and r.detail or r.value, "LEFT", -8, 0)
        r.label:SetText(rd.label or "")
        r.sub:ClearAllPoints()
        r.sub:SetPoint("TOPLEFT", c, "TOPLEFT", x, y - 18)
        r.sub:SetText(rd.sub or "")
        r.sub:SetShown(big)
        for _, part in ipairs({ r.label, r.value, r.detail }) do part:Show() end
        y = y - h - 4
    end
    for i = #rows + 1, #c.rows do
        local r = c.rows[i]
        for _, part in ipairs({ r.icon.holder, r.label, r.sub, r.value, r.detail }) do part:Hide() end
    end
    if def.note and def.note ~= "" then
        c.note:ClearAllPoints()
        c.note:SetPoint("TOPLEFT", 10, y - 2)
        c.note:SetWidth(w - 22)
        c.note:SetText(def.note)
        c.note:Show()
        y = y - 2 - c.note:GetStringHeight() - 6
    else
        c.note:Hide()
    end
    if def.button then
        c.button:ClearAllPoints()
        c.button:SetPoint("TOPLEFT", 10, y - 4)
        c.button:SetWidth(w - 20)
        c.button:SetText(def.button.text)
        c.button.run = def.button.onClick
        c.button:Show()
        y = y - 4 - 22 - 4
    else
        c.button:Hide()
    end
    return -y + 8
end

function UI.BuildStatus(page)
    statusPage = page
    CARD_W = UI.PAGE_W - 8
    statusEmpty = UI.Label(page, "Turn on a module in the AddOns list to see it here.", 16, -14, UI.FONT_SMALL)
    statusEmpty:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
    -- the version sits on the cover's bottom edge, not on the page: anything
    -- pinned to the page's bottom would count as content and keep the window
    -- from shrinking to fit
    local cover = page:GetParent()
    local version = cover:CreateFontString(nil, "ARTWORK", UI.FONT_HINT)
    version:SetPoint("BOTTOMRIGHT", cover, "BOTTOMRIGHT", -18, 2)
    version:SetText("v" .. TAT.version)
end

function UI.UpdateStatus()
    if not statusPage then return end
    -- gather cards, supplies and actions from the modules
    local defs, supplies, actions = {}, {}, {}
    for m in TAT.EachModule() do
        local ok, d = true, nil
        if m.status then ok, d = pcall(m.status) end
        if ok and d then
            d.order = d.order or m.order
            defs[#defs + 1] = d
        end
        if m.supplies then
            local ok2, rows = pcall(m.supplies)
            if ok2 and rows then for _, r in ipairs(rows) do supplies[#supplies + 1] = r end end
        end
        if m.actions then
            local ok3, list = pcall(m.actions)
            if ok3 and list then for _, a in ipairs(list) do actions[#actions + 1] = a end end
        end
    end
    if #supplies > 0 then
        defs[#defs + 1] = { title = "Supplies", order = 1000, half = true, rows = supplies }
    end
    table.sort(defs, function(a, b) return a.order < b.order end)

    -- lay the cards out: full width, or two half cards side by side
    local x0, y = 6, -6
    local halfW = math.floor((CARD_W - GAP) / 2)
    local i = 1
    local n = 0
    while i <= #defs do
        local d = defs[i]
        if d.half and defs[i + 1] and defs[i + 1].half then
            local a, b = StatusCard(n + 1), StatusCard(n + 2)
            local ha = FillCard(a, d, halfW)
            local hb = FillCard(b, defs[i + 1], halfW)
            local h = math.max(ha, hb)
            a:ClearAllPoints(); a:SetPoint("TOPLEFT", statusPage, "TOPLEFT", x0, y)
            b:ClearAllPoints(); b:SetPoint("TOPLEFT", statusPage, "TOPLEFT", x0 + halfW + GAP, y)
            a.chrome:SetHeight(h); b.chrome:SetHeight(h)
            a:SetHeight(h); b:SetHeight(h)
            a:Show(); b:Show()
            n, i, y = n + 2, i + 2, y - h - GAP
        else
            local c = StatusCard(n + 1)
            local h = FillCard(c, d, CARD_W)
            c:ClearAllPoints(); c:SetPoint("TOPLEFT", statusPage, "TOPLEFT", x0, y)
            c.chrome:SetHeight(h)
            c:SetHeight(h)
            c:Show()
            n, i, y = n + 1, i + 1, y - h - GAP
        end
    end
    for k = n + 1, #statusCards do statusCards[k]:Hide() end
    statusEmpty:SetShown(n == 0)

    -- quick actions: up to three a row, under the cards
    local perRow = math.min(3, #actions)
    local bw = perRow > 0 and math.floor((CARD_W - (perRow - 1) * GAP) / perRow) or 0
    for k, a in ipairs(actions) do
        local b = actionButtons[k]
        if not b or b.primary ~= (a.primary and true or false) then
            if b then b:Hide() end
            b = UI.Button(statusPage, a.text, bw, function(self)
                if self.run then self.run() end
                TAT.UpdateWindow()
            end, function(tt, self)
                tt:AddLine(self:GetText())
                if self.tip then tt:AddLine(self.tip, 1, 1, 1, true) end
            end,
            a.primary)
            b.primary = a.primary and true or false
            actionButtons[k] = b
        end
        b.run, b.tip = a.onClick, a.tooltip
        b:SetText(a.text)
        b:SetWidth(bw)
        b:SetEnabled(a.enabled ~= false)
        local col, line = (k - 1) % 3, math.floor((k - 1) / 3)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", statusPage, "TOPLEFT", x0 + col * (bw + GAP), y - 2 - line * 30)
        b:Show()
    end
    for k = #actions + 1, #actionButtons do actionButtons[k]:Hide() end
end

---------------------------------------------------------------------------
-- Options > AddOns > Thick as Thieves, with a subpage per module.
-- Laid out like the game's own pages: a large title over its divider line.
---------------------------------------------------------------------------
local mainCategory
local subCategories = {}                 -- module key -> its Options subpage

local function SettingsPage(title)
    local panel = CreateFrame("Frame")
    local t = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightHuge")
    t:SetPoint("TOPLEFT", 7, -22)
    t:SetText(title)
    local line = panel:CreateTexture(nil, "ARTWORK")
    line:SetAtlas("Options_HorizontalDivider", true)
    line:SetPoint("TOP", 0, -50)
    panel.checks = {}
    panel:SetScript("OnShow", function(self)
        for _, cb in ipairs(self.checks) do cb:Refresh() end
    end)
    return panel
end

-- Lay out checkboxes for `settings` from y; returns the y below them.
local function AddChecks(panel, settings, y)
    for _, def in ipairs(settings) do
        local cb, h = UI.Check(panel, def, 20, y)
        panel.checks[#panel.checks + 1] = cb
        y = y - h - 4
    end
    return y
end

local CORE_SETTINGS = {
    { label = "Show Minimap Button",
      tooltip = "When hidden, use the AddOns button next to the minimap or type /tat.",
      get = function() return not TAT.db.hideMinimap end,
      set = function(v)
          TAT.db.hideMinimap = not v
          if TAT.minimapButton then TAT.minimapButton:SetShown(v) end
      end },
}

function TAT.RegisterSettings()
    if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
    local panel = SettingsPage(TAT.name)
    local y = AddChecks(panel, CORE_SETTINGS, -66)
    -- (the window opens above Options; closing Options from an addon would
    -- run the game's panel code as ours and can block actions later)
    local open = UI.Button(panel, "Open " .. TAT.name, 180, function()
        TAT.OpenWindow("status")
    end)
    open:SetPoint("TOPLEFT", 20, y - 8)

    -- which modules are on (this used to be the window's first page)
    local my = y - 48
    local head = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    head:SetPoint("TOPLEFT", 20, my)
    head:SetText("Modules")
    my = my - 22
    local moduleRows = {}
    for _, known in ipairs(TAT.KNOWN) do
        local name = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        name:SetPoint("TOPLEFT", 20, my)
        name:SetText(known.title)
        local state = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        state:SetPoint("TOPLEFT", 180, my)
        local desc = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        desc:SetPoint("TOPLEFT", 20, my - 16)
        desc:SetWidth(520)
        desc:SetJustifyH("LEFT")
        desc:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
        desc:SetText(known.description)
        moduleRows[#moduleRows + 1] = { known = known, state = state }
        my = my - 40
    end
    panel:HookScript("OnShow", function()
        for _, row in ipairs(moduleRows) do
            local loaded = false
            for m in TAT.EachModule() do
                if m.title == row.known.title then loaded = true end
            end
            if loaded then
                row.state:SetText("|cff40ff40Enabled|r")
            else
                local exists = C_AddOns and C_AddOns.DoesAddOnExist and C_AddOns.DoesAddOnExist(row.known.addon)
                row.state:SetText(exists and "|cffffaa00Disabled|r" or "|cff999999Not Installed|r")
            end
        end
    end)

    mainCategory = Settings.RegisterCanvasLayoutCategory(panel, TAT.name)
    Settings.RegisterAddOnCategory(mainCategory)

    for m in TAT.EachModule() do
        if #m.settings > 0 or m.buildSettings then
            local sub = SettingsPage(m.title)
            local sy = AddChecks(sub, m.settings, -66)
            if m.buildSettings then m.buildSettings(sub, sy) end
            subCategories[m.key] = Settings.RegisterCanvasLayoutSubcategory(mainCategory, sub, m.title)
        end
    end
end

-- Open Options > AddOns > Thick as Thieves, or a module's subpage by its key.
local settingsWaiting                -- Options asked for in combat: opened when it ends
function TAT.OpenSettings(moduleKey)
    -- Opening Options from an addon in combat can taint it and block actions,
    -- so it waits for combat to end
    if InCombatLockdown() then
        if not settingsWaiting then
            settingsWaiting = CreateFrame("Frame")
            settingsWaiting:SetScript("OnEvent", function(self)
                self:UnregisterEvent("PLAYER_REGEN_ENABLED")
                TAT.OpenSettings(self.key)
            end)
        end
        settingsWaiting.key = moduleKey
        settingsWaiting:RegisterEvent("PLAYER_REGEN_ENABLED")
        TAT.Msg("Options will open when combat ends.")
        return
    end
    local cat = moduleKey and subCategories[moduleKey] or mainCategory
    if cat and Settings and Settings.OpenToCategory then
        if not pcall(Settings.OpenToCategory, cat:GetID()) and cat ~= mainCategory then
            Settings.OpenToCategory(mainCategory:GetID())
        end
    else
        TAT.OpenWindow("status")
    end
end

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
