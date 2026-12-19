-- Thick as Thieves: BRD Buddy module
-- Pickpocket marks, the gold per hour banner, and Blackrock Depths coffer and
-- run stats on its tab in the main window. Event-driven: no combat log, no
-- always-on OnUpdate.
-- The suite core (ThickAsThieves) provides the window, settings, minimap button,
-- commands and shared helpers; this module registers with it at the bottom.

local ADDON       = ...
local TAT         = ThickAsThieves
local UI          = TAT.UI
local MODULE      = "BRD Buddy"
local PICK_POCKET = 921          -- Pick Pocket spell ID (name is also checked, see below)
local RESET_TIME  = 8 * 60       -- seconds until a mob can be picked again
local MAX_KEPT    = 60           -- marks followed across nameplates where the game hides mob IDs
local SIZE        = 14           -- nameplate circle size in pixels
local GPH_REFRESH = 1            -- seconds between banner refreshes while tracking runs
local GPH_MIN     = 60           -- seconds of tracked time before GPH is shown

local GetTime, UnitGUID, C_Timer, GetMoney, time = GetTime, UnitGUID, C_Timer, GetMoney, time
local GetNamePlateForUnit = C_NamePlate.GetNamePlateForUnit
local issecret = issecretvalue or function() return false end

local DB                         -- ThickAsThieves_BRDBuddyDB (saved)
local picked  = {}               -- [guid]  = expiry (survives the plate scrolling off screen)
local direct  = {}               -- [plate] = expiry (fallback if the game hides the GUID)
local plates  = {}               -- [nameplate unit] = guid or false (visible plates only)
local markers = {}               -- [plate] = marker frame
local kept    = {}               -- { guid = plain, exp, kind }: marks kept where nameplate IDs are hidden

-- A readable ID (hidden values are checked first: even a truth test on one errors).
local function ValidGUID(guid)
    if issecret(guid) then return false end
    return guid ~= nil
end

local function Debug(...) TAT.Debug(MODULE, ...) end
local function Msg(text) TAT.Msg(text, MODULE) end
local Plural, ShortDate = TAT.Plural, TAT.ShortDate

local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    return GetSpellInfo and (GetSpellInfo(id))
end
local PP_NAME = SpellName(PICK_POCKET) or "Pick Pocket"

local function IsPickPocket(spellID)
    if issecret(spellID) then return false end
    return spellID == PICK_POCKET or SpellName(spellID) == PP_NAME
end

---------------------------------------------------------------------------
-- Nameplate markers
---------------------------------------------------------------------------
-- The circle counts down: the yellow is the game's own cooldown sweep, a
-- pie of the time left that shrinks round a faint dark disc until the mob's
-- pockets refill and the mark goes. The game draws it: no addon work per
-- frame. If the sweep can't be made, the circle stays plain yellow.
-- Two small textures of our own (Media): the rim, and a plain round disc for
-- the face and the sweep. Drawing from them needs no masks, which keeps
-- each mark to two textures and the sweep.
local MEDIA = "Interface\\AddOns\\ThickAsThieves_BRDBuddy\\Media\\"
local RING_TEX, DISC_TEX = MEDIA .. "mark-ring", MEDIA .. "mark-disc"
local function AddTimer(frame, disc)
    local ok = pcall(function()
        local cd = CreateFrame("Cooldown", nil, frame, "CooldownFrameTemplate")
        cd:SetAllPoints()
        cd:SetSwipeTexture(DISC_TEX)
        cd:SetSwipeColor(1, 0.82, 0, 1)          -- bright gold: the time left
        if cd.SetDrawEdge then cd:SetDrawEdge(false) end
        if cd.SetDrawBling then cd:SetDrawBling(false) end
        if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(true) end
        frame.timer = cd
    end)
    -- the face under it turns dark leather, so the shape still shows as the gold runs out
    if ok and frame.timer then disc:SetVertexColor(0x1b / 255, 0x17 / 255, 0x12 / 255, 0.9) end
end

-- The mark, in the suite's notebook style: a black outline, a bronze rim
-- and a dark leather disc, with the time left swept round in bright gold.
-- Gold on dark inside a black edge stays easy to spot over any background.
local MARK = SIZE + 4                            -- with its rim
-- Draws the mark into `frame` (MARK x MARK): rim, face, sweep.
local function DrawMark(frame)
    local ring = frame:CreateTexture(nil, "ARTWORK", nil, 1)
    ring:SetAllPoints()
    ring:SetTexture(RING_TEX)
    local face = frame:CreateTexture(nil, "ARTWORK", nil, 2)  -- gold until the sweep takes over
    face:SetPoint("TOPLEFT", 3, -3)
    face:SetPoint("BOTTOMRIGHT", -3, 3)
    face:SetTexture(DISC_TEX)
    face:SetVertexColor(1, 0.82, 0)
    local holder = CreateFrame("Frame", nil, frame)          -- the sweep sits inside the rim
    holder:SetPoint("TOPLEFT", 3, -3)
    holder:SetPoint("BOTTOMRIGHT", -3, 3)
    AddTimer(holder, face)
    frame.timer = holder.timer
end

local function SetTimer(frame, exp)
    if not frame.timer or frame.timerExp == exp then return end
    frame.timerExp = exp
    pcall(frame.timer.SetCooldown, frame.timer, exp - RESET_TIME, RESET_TIME)
end

local function GetMarker(plate)
    local m = markers[plate]
    if not m then
        -- own child frame, drawn well above the nameplate's own frames
        m = CreateFrame("Frame", nil, plate)
        m:SetSize(MARK, MARK)
        m:SetPoint("BOTTOM", plate, "TOP", 0, 2)
        m:SetFrameLevel(plate:GetFrameLevel() + 50)
        DrawMark(m)
        markers[plate] = m
    end
    return m
end

local function Refresh(unit)
    local plate = GetNamePlateForUnit(unit)
    if not plate then return end
    local now, guid = GetTime(), plates[unit]
    local exp = math.max(guid and picked[guid] or 0, direct[plate] or 0)
    if exp > now and not DB.hideCircles then
        local m = GetMarker(plate)
        SetTimer(m, exp)
        m:Show()
    elseif markers[plate] then
        markers[plate]:Hide()
    end
end

local function RefreshAll()
    for unit in pairs(plates) do Refresh(unit) end
end

local function MarkTarget(reason)
    if not UnitExists("target") then return end
    local exp = GetTime() + RESET_TIME
    local guid = UnitGUID("target")
    local plate = GetNamePlateForUnit("target")
    if ValidGUID(guid) then
        picked[guid] = exp
    end
    if plate then direct[plate] = exp end
    Debug(("marked target (%s) guid=%s plate=%s"):format(reason,
        ValidGUID(guid) and "ok" or "HIDDEN", plate and "found" or "NONE"))
    RefreshAll()
    if plate then Refresh("target") end -- target may not be in our table yet
    C_Timer.After(RESET_TIME, function()
        local now = GetTime()
        if ValidGUID(guid) and picked[guid] and picked[guid] <= now then picked[guid] = nil end
        if plate and direct[plate] and direct[plate] <= now then direct[plate] = nil end
        RefreshAll()
    end)
end

---------------------------------------------------------------------------
-- Kept marks, for dungeons, where the game hides each nameplate's mob ID.
--
-- The pickpocket's loot window names the mob it came from by its real ID,
-- which an addon can read. A nameplate's ID stays hidden, and an addon may
-- hand a hidden value to the game but never look at it. So the addon never
-- learns which nameplate is the picked mob; the game shows the circle where
-- it belongs:
--   For each kept mark, each such nameplate gets a cell. The game compares
--   the nameplate's hidden ID with the mark's ID (C_Intl.CompareStrings),
--   giving a hidden -1, 0 or 1, and two status bars take those values:
--     bar 1 (range -1..0) is full unless the nameplate's ID sorts first;
--     bar 2 fills bar 1's filled part, full unless the mark's ID sorts first.
--   The circle sits in the right half of the cell, inside a frame clipped
--   to bar 2's fill, so it only shows when both are full: the same mob.
-- Cost: one cell per nameplate and kept mark. It's kept down by following
-- only unexpired marks (at most MAX_KEPT), only on nameplates of the same
-- level and rank as the picked mob, and by working through nameplates that
-- appear together a few per frame. Cells are reused with their nameplates.
-- If anything errors, it switches itself off for the session.
-- The idea (comparing hidden IDs through the game into status bars) comes
-- from Pickpocket Companion by Titobenzo; this is its own implementation.
---------------------------------------------------------------------------
local keepOn = true
local keptTicker
local openPlates = {}            -- [plate] = unit, nameplates whose mob ID is hidden
local cellsOf = {}               -- [plate] = { used = { [entry] = cell }, spare = { cell, ... } }
local queue, queued = {}, false  -- nameplates waiting for their cells
local plateKind = {}             -- [plate] = level and rank of its mob, when readable

local function CanKeep()
    return keepOn and C_Intl and C_Intl.CompareStrings and issecretvalue and true or false
end

-- "52:elite": a unit's level and rank, or nil if the game hides them.
local function KindOf(unit)
    local level = UnitLevel and UnitLevel(unit)
    if issecret(level) or type(level) ~= "number" then return nil end
    local rank = UnitClassification and UnitClassification(unit)
    if issecret(rank) or type(rank) ~= "string" then rank = "" end
    return level .. ":" .. rank
end

local function MakeCell(plate)
    local c = {}
    c.spot = CreateFrame("Frame", nil, plate)
    c.spot:SetSize(MARK * 2, MARK)
    c.spot:SetPoint("BOTTOMRIGHT", plate, "TOP", MARK / 2, 2)    -- its right half is where the mark goes
    c.spot:SetFrameLevel(plate:GetFrameLevel() + 50)
    local function Bar(parent)
        local bar = CreateFrame("StatusBar", nil, parent)
        bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
        bar:SetStatusBarColor(1, 1, 1, 0)
        bar:SetMinMaxValues(-1.01, 0)
        bar:SetValue(-1.01)
        return bar
    end
    c.first = Bar(c.spot)
    c.first:SetAllPoints(c.spot)
    c.second = Bar(c.first)
    c.second:SetAllPoints(c.first:GetStatusBarTexture())
    c.clip = CreateFrame("Frame", nil, c.spot)
    c.clip:SetAllPoints(c.second:GetStatusBarTexture())
    c.clip:SetClipsChildren(true)
    c.clip:SetFrameLevel(c.spot:GetFrameLevel() + 2)
    local dot = CreateFrame("Frame", nil, c.clip)
    dot:SetSize(MARK, MARK)
    dot:SetPoint("RIGHT", c.spot, "RIGHT")
    DrawMark(dot)
    c.dot = dot
    c.spot:Hide()
    return c
end

local liveCells, MAX_CELLS = 0, 600              -- a hard ceiling on cells in use at once
local function CellFor(plate, e)
    local set = cellsOf[plate]
    if not set then
        set = { used = {}, spare = {} }
        cellsOf[plate] = set
    end
    local c = set.used[e]
    if c then return c end
    if liveCells >= MAX_CELLS then return nil end
    c = table.remove(set.spare) or MakeCell(plate)
    set.used[e] = c
    liveCells = liveCells + 1
    return c
end

local function FreeCell(plate, e)
    local set = cellsOf[plate]
    local c = set and set.used[e]
    if not c then return end
    c.spot:Hide()
    set.used[e] = nil
    set.spare[#set.spare + 1] = c
    liveCells = liveCells - 1
end

local function KeepOff(why)
    keepOn = false
    for plate, set in pairs(cellsOf) do
        for e in pairs(set.used) do FreeCell(plate, e) end
    end
    Debug("kept marks off: " .. tostring(why))
end

-- One kept mark on one nameplate: the game decides whether its circle shows.
local function Place(plate, unit, e)
    if e.kind and plateKind[plate] and e.kind ~= plateKind[plate] then
        FreeCell(plate, e)                       -- a different kind of mob: can't be this one
        return
    end
    local id = UnitGUID(unit)
    local strength = (Enum and Enum.CollationStrength and Enum.CollationStrength.Identical) or 4
    local c = CellFor(plate, e)
    if not c then return end                     -- at the ceiling: newer marks wait for room
    c.first:SetValue(C_Intl.CompareStrings(id, e.guid, strength))
    c.second:SetValue(C_Intl.CompareStrings(e.guid, id, strength))
    SetTimer(c.dot, e.exp)
    c.spot:SetShown(not DB.hideCircles)
end

local function Fill(plate, unit)
    local now = GetTime()
    for _, e in ipairs(kept) do
        if e.exp > now then
            local ok, err = pcall(Place, plate, unit, e)
            if not ok then KeepOff(err) return end
        end
    end
end

-- Nameplates that appeared, a few per frame (a camera turn in a busy room
-- can bring twenty at once); one gone before its turn costs nothing.
local drain = CreateFrame("Frame")
drain:Hide()
drain:SetScript("OnUpdate", function(self)
    local n = 0
    for plate, unit in pairs(queue) do
        queue[plate] = nil
        if openPlates[plate] == unit then Fill(plate, unit) end
        n = n + 1
        if n >= 4 then return end
    end
    queued = false
    self:Hide()
end)

local function PlateShown(unit, plate)
    if not CanKeep() then return end
    -- only mobs you could have picked: friendly nameplates get nothing
    local hostile = UnitCanAttack("player", unit)
    if not issecret(hostile) and not hostile then return end
    openPlates[plate] = unit                     -- remembered even with no marks yet, for the first one
    plateKind[plate] = KindOf(unit)
    if #kept == 0 then return end
    queue[plate] = unit
    if not queued then queued = true; drain:Show() end
end

local function PlateGone(plate)
    openPlates[plate], plateKind[plate], queue[plate] = nil, nil, nil
    local set = cellsOf[plate]
    if set then
        for e in pairs(set.used) do FreeCell(plate, e) end
    end
end

local function DropExpired()
    local now = GetTime()
    for i = #kept, 1, -1 do
        local e = kept[i]
        if e.exp <= now then
            for plate in pairs(cellsOf) do FreeCell(plate, e) end
            table.remove(kept, i)
        end
    end
end

-- A pickpocket's loot window named the mob: keep its mark by that ID.
local function Keep(guid, kind)
    if not CanKeep() then return end
    local now = GetTime()
    DropExpired()
    for _, e in ipairs(kept) do
        if e.guid == guid then e.exp = now + RESET_TIME; return end
    end
    local e = { guid = guid, exp = now + RESET_TIME, kind = kind }
    kept[#kept + 1] = e
    if #kept > MAX_KEPT then
        local old = table.remove(kept, 1)
        for plate in pairs(cellsOf) do FreeCell(plate, old) end
    end
    for plate, unit in pairs(openPlates) do
        local ok, err = pcall(Place, plate, unit, e)
        if not ok then KeepOff(err) return end
    end
    if not keptTicker then
        keptTicker = C_Timer.NewTicker(15, function()
            DropExpired()
            if #kept == 0 and keptTicker then keptTicker:Cancel(); keptTicker = nil end
        end)
    end
end

local function ClearKept()
    for _, e in ipairs(kept) do
        for plate in pairs(cellsOf) do FreeCell(plate, e) end
    end
    wipe(kept)
end

local function ResetMarks(quiet)
    wipe(picked); wipe(direct)
    ClearKept()
    RefreshAll()
    if not quiet then Msg("Pickpocket marks cleared.") end
end

---------------------------------------------------------------------------
-- Gold tracking
---------------------------------------------------------------------------
local lastMoney
local atMerchant = false
local atMailbox = false
local inInstance, curMap, curName = false, nil, nil
local BRD_MAP = 230              -- Blackrock Depths

local function IsBRD(map, name)
    return map == BRD_MAP or name == "Blackrock Depths"
end

-- True while you're inside Blackrock Depths (lifetime totals only count BRD).
local function InBRDNow()
    return inInstance and IsBRD(curMap, curName)
end

local function UpdateWindow() TAT.UpdateWindow() end
local ImportLegacy, RetireLegacy  -- one-time import from Pickpocket Tracker; defined below
-- BRD Buddy lives on its tab in the main window. OpenWindow() toggles it;
-- OpenWindow("coffers" | "runs" | "lifetime") opens it scrolled to that part.
local ScrollToSection                 -- set once the tab exists
local function OpenWindow(section)
    local w = TAT.mainWindow
    if not section and w:IsShown() and w.cur == "brdbuddy" then w:Hide(); return end
    TAT.OpenWindow("brdbuddy")
    if ScrollToSection then ScrollToSection(section) end
end
local AskNewRun                  -- "start a new BRD run?" popup; defined with the zone code

local Money = TAT.Money          -- coin icons, e.g. 12[gold] 47[silver]

-- True when Auctionator or TSM is loaded, so auction prices are available.
local function HasAH()
    return (Auctionator and Auctionator.API and Auctionator.API.v1) or (TSM_API and TSM_API.GetCustomPriceValue)
end

local function Elapsed()
    return DB.elapsed + (DB.running and (time() - DB.runStart) or 0)
end

local banner, toggleBtn, resetBtn
local cells, seps = {}, {}       -- banner grid: cells[row][col], seps[row][1..2] ("|")
local COL_GAP = 10               -- space on each side of a "|" separator

local Clock = TAT.Clock

-- Seconds spent inside a run (only counts time actually inside the instance).
local function RunTime(r)
    return (r.timeIn or 0) + (r.enteredAt and (time() - r.enteredAt) or 0)
end

local function BannerTooltip()
    local tt = GameTooltip
    tt:SetOwner(banner, "ANCHOR_BOTTOM")
    tt:ClearLines()
    tt:AddLine(TAT.Accent(TAT.name .. ": " .. MODULE))
    local elapsed = Elapsed()
    local total = DB.raw + DB.vendor + DB.ah
    tt:AddLine(" ")
    tt:AddLine(DB.running and "Session (tracking)" or "Session (paused)", 1, 0.96, 0.41)
    tt:AddDoubleLine("Raw (coin)", Money(DB.raw), 1, 1, 1)
    tt:AddDoubleLine("Sellables (items)", Money(DB.vendor + DB.ah), 1, 1, 1)
    if HasAH() then
        tt:AddDoubleLine("    Best sold to a vendor", Money(DB.vendor), 0.7, 0.7, 0.7)
        tt:AddDoubleLine("    Best sold on the AH", Money(DB.ah), 0.7, 0.7, 0.7)
    end
    tt:AddDoubleLine("Total", Money(total), 1, 1, 1)
    tt:AddDoubleLine("Time Tracked", Clock(elapsed), 1, 1, 1, 1, 1, 1)
    tt:AddDoubleLine("Gold per Hour", elapsed >= GPH_MIN and Money(total / elapsed * 3600) or "--", 1, 1, 1, 1, 1, 1)
    local r = DB.inst
    if r.name then
        tt:AddLine(" ")
        tt:AddLine("Current run: " .. r.name, 1, 0.96, 0.41)
        tt:AddDoubleLine("Raw (coin)", Money(r.coin), 1, 1, 1)
        tt:AddDoubleLine("Sellables (items)", Money((r.vendor or 0) + (r.ah or 0)), 1, 1, 1)
        tt:AddDoubleLine("Total", Money(r.gold), 1, 1, 1)
        tt:AddDoubleLine("Time Inside", Clock(RunTime(r)), 1, 1, 1, 1, 1, 1)
        tt:AddDoubleLine("Coffers Opened", r.coffers or 0, 1, 1, 1, 1, 1, 1)
    end
    tt:AddLine(" ")
    tt:AddDoubleLine("Lifetime total (BRD)", Money(DB.life.coin + DB.life.vendor + DB.life.ah), 1, 0.96, 0.41)
    tt:AddLine(" ")
    tt:AddLine("Click to open BRD Buddy. Drag to move.", 0.6, 0.6, 0.6, true)
    tt:Show()
end

local function UpdateBanner()
    if not banner or not banner:IsShown() then return end
    if GameTooltip:IsOwned(banner) then BannerTooltip() end
    local elapsed = Elapsed()
    local total = DB.raw + DB.vendor + DB.ah
    local gph = elapsed >= GPH_MIN and Money(total / elapsed * 3600) or "--"
    -- labels in the notebook's parchment tone, values in its warm white
    local function L(label) return "|cffc9b88f" .. label .. ":|r " end
    local inst = L("Current Instance") .. (DB.inst.name and Money(DB.inst.gold) or "--")
    local state = DB.running and "" or "  |cff9c8f74(paused)|r"
    local text = {
        { L("Raw") .. Money(DB.raw), L("Sellables") .. Money(DB.vendor + DB.ah), L("Total") .. Money(total) },
        { inst, L("Time") .. Clock(elapsed), L("GPH") .. gph .. state },
    }
    -- Each column is as wide as its wider cell, so both lines end at the same
    -- point and the separators line up.
    local x = 0
    for col = 1, 3 do
        local w = 0
        for row = 1, 2 do
            cells[row][col]:SetText(text[row][col])
            w = math.max(w, cells[row][col]:GetStringWidth())
        end
        for row = 1, 2 do
            cells[row][col]:SetPoint("LEFT", cells[row].anchor, "RIGHT", 10 + x, 0)
            if col < 3 then seps[row][col]:SetPoint("LEFT", cells[row].anchor, "RIGHT", 10 + x + w + COL_GAP, 0) end
        end
        x = x + w + (col < 3 and (COL_GAP * 2 + seps[1][1]:GetStringWidth()) or 0)
    end
    toggleBtn:SetText(DB.running and "Pause" or "Start")
    banner:SetWidth(x + toggleBtn:GetWidth() + 28)     -- room for the resize grip
end

-- Buckets: Raw = coin, Vendor = items valued at vendor price, AH = items valued
-- at auction price (when that beats vendor). All three only count while running;
-- GPH uses their sum. Instance gold (everything) always counts.
local function AddEarned(copper, wasInInstance, bucket, wasInBRD)
    if not copper or copper <= 0 then return end
    if DB.running then
        if bucket == "vendor" then DB.vendor = DB.vendor + copper
        elseif bucket == "ah" then DB.ah = DB.ah + copper
        else DB.raw = DB.raw + copper end
    end
    local key = bucket or "coin"
    if wasInInstance then
        DB.inst.gold = DB.inst.gold + copper
        DB.inst[key] = (DB.inst[key] or 0) + copper
    end
    if wasInBRD then
        DB.life[key] = DB.life[key] + copper       -- lifetime totals: BRD only, even while paused
    end
    if DB.running and DB.floatGold and banner and banner:IsShown() and cells[1] then
        UI.FloatText(cells[1][3], "+" .. Money(copper))
    end
    UpdateBanner()
    if UpdateWindow then UpdateWindow() end
end

local function StartGPH()
    if DB.running then return end
    DB.running, DB.runStart = true, time()
    UpdateBanner()
end

local function PauseGPH()
    if not DB.running then return end
    DB.elapsed = DB.elapsed + (time() - DB.runStart)
    DB.running = false
    UpdateBanner()
end

local function ToggleGPH()
    if DB.running then PauseGPH() else StartGPH() end
end

-- Save the finished run to history (kept to the most recent 300 runs).
local function ArchiveRun(r)
    if not r or not r.name then return end
    local secs = RunTime(r)
    if (r.gold or 0) <= 0 and secs < 60 then return end
    table.insert(DB.history, {
        map = r.map, name = r.name, date = r.started or time(), time = secs,
        gold = r.gold or 0, coin = r.coin or 0, vendor = r.vendor or 0, ah = r.ah or 0,
        coffers = r.coffers or 0,
    })
    while #DB.history > 300 do table.remove(DB.history, 1) end
end

local function NewInstance(map, name, zone)
    ArchiveRun(DB.inst)
    DB.inst = { map = map, name = name, zone = zone, gold = 0, started = time(),
                enteredAt = inInstance and time() or nil }
    UpdateBanner()
    if UpdateWindow then UpdateWindow() end
end

-- Resets only the banner session (Raw, Vendor, AH, time, GPH). Instance runs,
-- run history, coffer stats and lifetime totals are not touched.
local function ResetGold(quiet)
    DB.raw, DB.vendor, DB.ah, DB.elapsed, DB.runStart = 0, 0, 0, 0, time()
    UpdateBanner()
    if not quiet then Msg("Banner reset.") end
end

---------------------------------------------------------------------------
-- BRD coffers (Relic Coffer, Dark Coffer). Stats are kept per coffer type and
-- never cleared by /ppt reset, so the sample keeps growing across sessions.
---------------------------------------------------------------------------
local COFFER_TYPES = { "Relic Coffer", "Dark Coffer" }
local IS_COFFER    = { ["Relic Coffer"] = true, ["Dark Coffer"] = true }
local COFFER_KEY   = 11078        -- Relic Coffer Key
local OPENING      = 6477         -- generic "Opening" cast used on locked objects
local UNKNOWN      = "Unidentified"
local pendingOpen                 -- snapshot taken when an Opening cast starts
local activeCoffer                -- coffer type whose loot is coming in right now
local cofferGrace = 0

local function CofferData(kind)
    local c = DB.coffers[kind]
    if not c then
        c = { opened = 0, coin = 0, items = {} }
        DB.coffers[kind] = c
    end
    return c
end

local function CofferActive()
    if activeCoffer and (cofferGrace == 0 or GetTime() < cofferGrace) then return activeCoffer end
end

local function KeyCount()
    local byID = C_Item.GetItemCount(COFFER_KEY) or 0
    local byName = C_Item.GetItemCount("Relic Coffer Key") or 0   -- in case Forever uses a new item ID
    return math.max(byID, byName)
end

local function InBRD()
    if not inInstance then return false end
    local name, _, _, _, _, _, _, mapID = GetInstanceInfo()
    return IsBRD(mapID, name)
end

-- Name of the object under the mouse, read from the tooltip (nil if unavailable).
local function TooltipName()
    if not GameTooltip:IsShown() then return nil end
    local fs = _G.GameTooltipTextLeft1
    local txt = fs and fs:GetText()
    if not issecret(txt) and txt and txt ~= "" then return txt end
end

-- Name of the object you're about to interact with when using the interact key.
local function SoftInteractName()
    if not UnitExists("softinteract") then return nil end
    local name = UnitName("softinteract")
    if not issecret(name) and name and name ~= "" then return name end
end

local function ObjectName()
    return SoftInteractName() or TooltipName()
end

-- Object ID of the loot window's source, if it's a world object.
local function LootObjectID()
    if not GetLootSourceInfo or GetNumLootItems() == 0 then return nil end
    local guid = GetLootSourceInfo(1)
    if issecret(guid) or not guid then return nil end
    local kind, _, _, _, _, id = strsplit("-", guid)
    if kind == "GameObject" then return tonumber(id) end
end

-- Called on UNIT_SPELLCAST_SENT: remember what we were opening.
local function OnOpenStart(targetName, spellID)
    local isOpening = not issecret(spellID) and spellID == OPENING
    local name = not issecret(targetName) and targetName and targetName ~= "" and targetName or nil
    if not isOpening and not IS_COFFER[name or ""] then return end
    pendingOpen = { t = GetTime(), keys = KeyCount(), name = name, tip = ObjectName() }
    Debug(("opening: castTarget=%s object=%s keys=%d"):format(
        tostring(pendingOpen.name), tostring(pendingOpen.tip), pendingOpen.keys))
end

-- Called on LOOT_READY: which coffer (if any) is this loot window from?
-- Signals, strongest first: a learned object ID, the object's name (from the cast,
-- or the tooltip at cast time or right now), a Relic Coffer Key being used up,
-- and finally "an Opening cast inside BRD" (counted as Unidentified).
-- Every signal needs the loot to come from a world object, so doors, mobs and
-- lockboxes from your bags never count.
local lootHandled = false        -- LOOT_READY can fire more than once per window
local SACKS = { ["Fat Sack of Coins"] = true, ["Small Sack of Coins"] = true }
local cofferSlots = {}           -- [slot] = { itemID, quantity } for the open coffer

-- Snapshot the coffer's loot; each item is credited when its slot is taken.
local function SnapshotCofferSlots()
    wipe(cofferSlots)
    local ITEM = (Enum and Enum.LootSlotType and Enum.LootSlotType.Item) or 1
    for slot = 1, GetNumLootItems() do
        if GetLootSlotType(slot) == ITEM then
            local link = GetLootSlotLink(slot)
            local _, name, qty = GetLootSlotInfo(slot)
            local id = not issecret(link) and link and tonumber(link:match("|Hitem:(%d+)"))
            if id and not issecret(qty) then
                cofferSlots[slot] = { id, qty or 1, not issecret(name) and name or nil }
            end
        end
    end
end

local function CheckCofferLoot()
    if lootHandled then return activeCoffer and cofferGrace == 0 end
    lootHandled = true
    local p = pendingOpen
    pendingOpen = nil
    local obj = LootObjectID()
    if not obj then return end
    local recent = p and GetTime() - p.t < 5
    local named = (recent and (p.name or p.tip)) or ObjectName()
    local kind, why

    if DB.cofferObjects[obj] then
        kind, why = DB.cofferObjects[obj], "known object " .. obj
    elseif named then
        if IS_COFFER[named] then kind, why = named, "name" end
    elseif recent and KeyCount() < p.keys then
        kind, why = "Relic Coffer", "key used"
    elseif recent and InBRD() then
        kind, why = UNKNOWN, "Opening cast in BRD (guess)"
    end

    Debug(("loot: object=%s name=%s keysNow=%d inBRD=%s -> %s (%s)"):format(
        tostring(obj), tostring(named), KeyCount(), tostring(InBRD()),
        kind or "not a coffer", why or "no signal"))
    if not kind then return end

    -- remember this object's type, but only when we're sure
    if kind ~= UNKNOWN then DB.cofferObjects[obj] = kind end
    local c = CofferData(kind)
    c.opened = c.opened + 1
    DB.inst.coffers = (DB.inst.coffers or 0) + 1
    DB.life.coffers = DB.life.coffers + 1
    activeCoffer, cofferGrace = kind, 0
    SnapshotCofferSlots()
    Debug(kind .. " opened (#" .. c.opened .. ")")
    if UpdateWindow then UpdateWindow() end
    return true
end

local function CofferClosed()
    lootHandled = false
    wipe(cofferSlots)
    if activeCoffer then
        cofferGrace = GetTime() + 1.5     -- coin can land just after the window closes
    end
end

-- A coffer loot slot was taken: record that item.
local function CofferSlotCleared(slot)
    local info = cofferSlots[slot]
    if not info or not activeCoffer then return end
    cofferSlots[slot] = nil
    local c = CofferData(activeCoffer)
    c.items[info[1]] = (c.items[info[1]] or 0) + info[2]
    Debug(("coffer item %d x%d"):format(info[1], info[2]))
    -- sacks of coins: remember which coffer each one came from, so the coin
    -- inside is credited to that coffer when the sack is opened later
    if SACKS[info[3] or ""] then
        local q = DB.sackQueue[info[1]] or {}
        for _ = 1, info[2] do q[#q + 1] = activeCoffer end
        DB.sackQueue[info[1]] = q
        Debug(("%s from %s queued (%d waiting)"):format(info[3], activeCoffer, #q))
    end
    if UpdateWindow then UpdateWindow() end
end

-- Opening a sack from your bags. The bag click is seen through a secure hook
-- (no taint, no polling); the next loot window within 5 seconds is the sack.
-- Sacks with no recorded origin (looted before tracking existed) count toward
-- this coffer type, since that's where sacks of coins usually come from.
local SACK_DEFAULT = "Relic Coffer"

local pendingSack
local function OnUseContainerItem(bag, slot)
    local getID = (C_Container and C_Container.GetContainerItemID) or GetContainerItemID
    local id = getID and getID(bag, slot)
    if not id then return end
    local q = DB.sackQueue[id]
    if q and #q > 0 then
        pendingSack = { id = id, t = GetTime() }
    elseif SACKS[C_Item.GetItemNameByID(id) or ""] then
        pendingSack = { id = id, t = GetTime(), kind = SACK_DEFAULT }
    end
end
if C_Container and C_Container.UseContainerItem then
    hooksecurefunc(C_Container, "UseContainerItem", OnUseContainerItem)
elseif UseContainerItem then
    hooksecurefunc("UseContainerItem", OnUseContainerItem)
end

-- Called on LOOT_READY after the coffer check: is this the sack we just opened?
local function CheckSackLoot()
    local p = pendingSack
    pendingSack = nil
    if not p or GetTime() - p.t > 5 then return end
    local kind, q = p.kind, DB.sackQueue[p.id]
    if not kind then
        kind = q and table.remove(q, 1)
        if not kind then return end
        if #q == 0 then DB.sackQueue[p.id] = nil end
    end
    activeCoffer, cofferGrace = kind, 0           -- coin from this window goes to that coffer
    wipe(cofferSlots)
    Debug(("sack opened: coin goes to %s%s"):format(kind, p.kind and " (origin unknown)" or ""))
    return true
end

local function CofferCoin(copper)
    local kind = CofferActive()
    if kind then
        local c = CofferData(kind)
        c.coin = c.coin + copper
        if UpdateWindow then UpdateWindow() end
    end
end

-- Auction price from Auctionator or TSM if either is installed, else nil.
-- Pass an item link when you have one (exact variant), else an item ID.
-- What you actually receive from an AH sale: the price minus the AH's 5% cut.
local AH_CUT = 0.05
local function NetAH(price)
    return price and math.floor(price * (1 - AH_CUT)) or nil
end

local function AHPrice(id, link)
    id = id or (link and tonumber(link:match("|Hitem:(%d+)")))
    if Auctionator and Auctionator.API and Auctionator.API.v1 then
        local api = Auctionator.API.v1
        if link and api.GetAuctionPriceByItemLink then
            local ok, v = pcall(api.GetAuctionPriceByItemLink, ADDON, link)
            if ok and v then return v, "Auctionator" end
        end
        if id then
            local ok, v = pcall(api.GetAuctionPriceByItemID, ADDON, id)
            if ok and v then return v, "Auctionator" end
        end
    end
    if TSM_API and TSM_API.GetCustomPriceValue and id then
        local itemString = (link and TSM_API.ToItemString and TSM_API.ToItemString(link)) or ("i:" .. id)
        local ok, v = pcall(TSM_API.GetCustomPriceValue, "dbmarket", itemString)
        if ok and v then return v, "TSM" end
    end
end

local Signed = TAT.Signed

local function ParseMoney(str)
    if not str or str == "" then return nil end
    if str:match("^%d+%.?%d*$") then return math.floor(tonumber(str) * 10000 + 0.5) end
    local g, s, c = str:match("(%d+)g"), str:match("(%d+)s"), str:match("(%d+)c")
    if not (g or s or c) then return nil end
    return (tonumber(g) or 0) * 10000 + (tonumber(s) or 0) * 100 + (tonumber(c) or 0)
end

local function PlainMoney(copper)
    copper = math.floor(copper or 0)
    local g, sv, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local out = ""
    if g > 0 then out = out .. g .. "g" end
    if sv > 0 then out = out .. sv .. "s" end
    if c > 0 or out == "" then out = out .. c .. "c" end
    return out
end

-- Averages per coffer for one type. Items are stored as counts, so values use today's prices.
local function CofferStats(kind)
    local C = DB.coffers[kind] or { opened = 0, coin = 0, items = {} }
    local n = C.opened
    local st = { n = n, coin = C.coin, vendor = 0, ah = 0, rows = {} }
    for id, qty in pairs(C.items) do
        local v = select(11, C_Item.GetItemInfo(id))
        if not v then st.missing = true; C_Item.RequestLoadItemDataByID(id); v = 0 end
        local a, src = AHPrice(id)
        if src then st.ahSource = src end
        local each = math.max(NetAH(a) or 0, v)   -- best of AH (after 5% cut) or vendor
        st.vendor, st.ah = st.vendor + v * qty, st.ah + each * qty
        st.rows[#st.rows + 1] = { id = id, qty = qty, value = each * qty }
    end
    table.sort(st.rows, function(a, b) return a.value > b.value end)
    if n > 0 then
        st.perVendor = (C.coin + st.vendor) / n
        st.perAH = (C.coin + st.ah) / n
    end
    return st
end

local function CofferReport()
    local any = false
    for _, kind in ipairs(COFFER_TYPES) do
        local st = CofferStats(kind)
        if st.n > 0 then
            any = true
            local n = st.n
            print(("|cffffd100%s:|r %s opened%s"):format(kind, Plural(n, "coffer"),
                n < 20 and "  |cff999999(small sample)|r" or ""))
            print(("  Avg coin: %s   Avg items (vendor value): %s"):format(Money(st.coin / n), Money(st.vendor / n)))
            print(("  Break-even key price: %s vendoring%s"):format(Money(st.perVendor),
                st.ahSource and (", %s selling at best price"):format(Money(st.perAH)) or ""))
        end
    end
    local u = DB.coffers[UNKNOWN]
    if u and u.opened > 0 then
        print(("|cff999999%s not included above. Use /ppt coffer merge to add them to Relic Coffer.|r"):format(
            Plural(u.opened, "unidentified BRD container")))
    end
    if not any then Msg("No coffers opened yet.") end
end

-- Coin. Vendor sales and mailbox gold (AH sales) are skipped: those items were
-- already counted at their vendor/AH value when looted.
local function OnMoney()
    local now = GetMoney()
    local delta = now - (lastMoney or now)
    lastMoney = now
    if delta > 0 and not atMerchant and not atMailbox then
        -- coin from a BRD coffer's sack counts as BRD even if opened in town
        AddEarned(delta, inInstance, nil, InBRDNow() or CofferActive() ~= nil)
        CofferCoin(delta)
    end
end

-- Items: counted from "You receive loot:" messages, i.e. only items that
-- actually reached your bags (kills, pickpockets, opened lockboxes).
local function ToPattern(fmt)
    fmt = fmt:gsub("([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")
    fmt = fmt:gsub("%%s", "(.+)")
    fmt = fmt:gsub("%%d", "(%%d+)")
    return "^" .. fmt .. "$"
end
local LOOT_MULTI = ToPattern(LOOT_ITEM_SELF_MULTIPLE or "You receive loot: %sx%d.")
local LOOT_SINGLE = ToPattern(LOOT_ITEM_SELF or "You receive loot: %s.")

-- Each item goes to AH (at auction price) if it has one higher than its vendor
-- price, otherwise to Vendor. Soulbound/no-data items always land in Vendor.
local function CreditItem(link, qty)
    local wasInInstance, wasInBRD = inInstance, InBRDNow()
    local function credit()
        local v = select(11, C_Item.GetItemInfo(link)) or 0
        local a = NetAH(AHPrice(nil, link))          -- AH proceeds after the 5% cut
        if a and a > v then                          -- sells for more on the AH
            AddEarned(a * qty, wasInInstance, "ah", wasInBRD)
        else
            AddEarned(v * qty, wasInInstance, "vendor", wasInBRD)
        end
    end
    if select(11, C_Item.GetItemInfo(link)) then return credit() end
    Item:CreateFromItemLink(link):ContinueOnItemLoad(credit)
end

local function OnLootMessage(msg)
    if issecret(msg) then return end
    local link, qty = msg:match(LOOT_MULTI)
    if not link then link = msg:match(LOOT_SINGLE); qty = 1 end
    if link and link:find("|Hitem:") then
        qty = tonumber(qty) or 1
        CreditItem(link, qty)
    end
end

-- A run is one copy of an instance. The game gives addons the same instance ID
-- for every copy of a dungeon, so a new copy is recognized by the game's own
-- "<name> has been reset." message (or by entering a different instance).
-- Zoning out and back in, dying, or pickpocketing never splits a run.
-- Popup shown when you re-enter BRD and the current run started DB.askAfter+ minutes
-- ago without a new run being detected (no reset message, not away long enough).
local function AwayText(secs)
    local m = math.floor(secs / 60)
    if m < 60 then return m .. " minutes" end
    local h = math.floor(m / 60)
    if h < 24 then return ("%d hour%s %d min"):format(h, h == 1 and "" or "s", m % 60) end
    local d = math.floor(h / 24)
    return ("%d day%s"):format(d, d == 1 and "" or "s")
end

function AskNewRun(age)
    if not (inInstance and IsBRD(curMap, curName)) then return end
    UI.Ask(("No new Blackrock Depths run has been detected in %s.\nWould you like to start a new run?"):format(AwayText(age)),
        function()
            NewInstance(curMap, curName, nil)
            Msg("Started a new Blackrock Depths run.")
        end,
        function()
            DB.inst.confirmedAt = time()     -- don't ask again for another while
        end)
end

local function OnZoneChange()
    local wasIn = inInstance
    local isIn, iType = IsInInstance()
    inInstance = isIn and (iType == "party" or iType == "raid" or iType == "scenario")
    if not inInstance then
        if DB.inst.enteredAt then                  -- left the instance: bank the time inside
            DB.inst.timeIn = RunTime(DB.inst)
            DB.inst.enteredAt = nil
            DB.inst.leftAt = time()                -- for the new-run-after-a-break rule
        end
        if wasIn and DB.autoTrack then PauseGPH() end
        return
    end
    local name, _, _, _, _, _, _, mapID = GetInstanceInfo()
    curMap, curName = mapID, name
    if DB.inst.map ~= mapID then
        NewInstance(mapID, name, nil)
    elseif DB.resetPending and DB.resetPending[name] then
        DB.resetPending[name] = nil              -- "X has been reset" was seen: fresh copy
        NewInstance(mapID, name, nil)
    elseif not DB.inst.enteredAt and DB.inst.leftAt
           and time() - DB.inst.leftAt > DB.runGap * 60 then
        -- away longer than the game keeps an empty dungeon: it's a fresh copy
        -- (covers the first run of the day and coming back after logging off)
        NewInstance(mapID, name, nil)
    elseif not wasIn and not DB.inst.enteredAt then
        DB.inst.enteredAt = time()                 -- back inside the same run
        DB.inst.leftAt = nil
        -- No new run was detected, but this BRD run started a while ago: ask.
        -- measured from the run's start, or from your last "Same run" answer
        local age = time() - math.max(DB.inst.started or time(), DB.inst.confirmedAt or 0)
        if IsBRD(mapID, name) and age >= DB.askAfter * 60 then
            C_Timer.After(1, function() AskNewRun(age) end)   -- after the loading screen
        end
    end
    if not wasIn and DB.autoTrack then StartGPH() end
end

-- "Blackrock Depths has been reset." -> the next time you enter it is a new run.
local RESET_PAT
local function OnSystemMessage(msg)
    if issecret(msg) or not msg then return end
    RESET_PAT = RESET_PAT or ToPattern(INSTANCE_RESET_SUCCESS or "%s has been reset.")
    local name = msg:match(RESET_PAT)
    if name then
        DB.resetPending = DB.resetPending or {}
        DB.resetPending[name] = true
        Debug("reset seen for " .. name)
    end
end

---------------------------------------------------------------------------
-- Banner: [Start/Pause]  Raw | GPH | Instance   (drag to move)
---------------------------------------------------------------------------
local function CreateBanner()
    -- the suite's notebook look, drag to move, position saved in DB.bannerPos
    banner = UI.NotebookPanel("ThickAsThievesBRDBuddyBanner", UIParent, DB.bannerPos)
    banner:SetSize(240, 46)
    banner:SetFrameStrata("MEDIUM")

    -- two small outline buttons, stacked
    local function SmallButton(text, onClick, tooltip)
        local b = UI.Button(banner, text, 46, onClick, tooltip)
        b:SetHeight(16)
        b:GetFontString():SetFontObject(UI.FONT_SMALL)
        return b
    end
    toggleBtn = SmallButton("Pause", ToggleGPH)
    toggleBtn:SetPoint("TOPLEFT", 6, -6)
    resetBtn = SmallButton("Reset", function() ResetGold() end, function(tt)
        tt:AddLine("Reset banner")
        tt:AddLine("Clears Raw, Sellables, Time and GPH.", 1, 1, 1, true)
        tt:AddLine("Runs, coffer stats and lifetime totals are kept.", 0.6, 0.6, 0.6, true)
    end)
    resetBtn:SetPoint("TOPLEFT", toggleBtn, "BOTTOMLEFT", 0, -2)

    -- 2 x 3 grid of text cells; row 1 sits beside Start/Pause, row 2 beside Reset
    for row, anchor in ipairs({ toggleBtn, resetBtn }) do
        cells[row], seps[row] = { anchor = anchor }, {}
        for col = 1, 3 do
            local fs = banner:CreateFontString(nil, "OVERLAY", UI.FONT_SMALL)
            fs:SetJustifyH("LEFT")
            cells[row][col] = fs
            if col < 3 then
                local sep = banner:CreateFontString(nil, "OVERLAY", UI.FONT_SMALL)
                sep:SetText("||")          -- "||" shows a single "|" in WoW text
                local c = UI.N.bronzeStrong
                sep:SetTextColor(c[1], c[2], c[3])
                seps[row][col] = sep
            end
        end
    end

    -- Click opens the stats window; click-and-drag moves the banner instead.
    banner:SetScript("OnMouseDown", function(self) self.dragged = false end)
    banner:SetScript("OnMouseUp", function(self, button)
        if button ~= "LeftButton" or self.dragged then return end
        OpenWindow()                     -- toggles BRD Buddy on its last tab
    end)
    banner:SetScript("OnDragStart", function(self)
        self.dragged = true
        GameTooltip:Hide()
        self:StartMoving()
    end)
    banner:SetScript("OnShow", UpdateBanner)
    banner:SetScript("OnEnter", BannerTooltip)
    banner:SetScript("OnLeave", GameTooltip_Hide)
    -- drag the bottom-right corner to resize; the size is saved
    UI.ScaleGrip(banner, {
        flat = true, notebook = true,
        min = 0.6, max = 2,
        get = function() return DB.bannerScale end,
        set = function(v) DB.bannerScale = v end,
        posTable = DB.bannerPos,
    })

    banner:SetShown(DB.showBanner)
    C_Timer.NewTicker(GPH_REFRESH, function()
        if DB.running then UpdateBanner() end
    end)
    UpdateBanner()
end

local function SetBanner(show)
    DB.showBanner = show
    if banner then banner:SetShown(show) end
end

-- the suite's minimap button: right-click shows or hides the banner
TAT.ToggleBanner = function() if DB then SetBanner(not DB.showBanner) end end

---------------------------------------------------------------------------
-- "Scan coffer item prices": asks Auctionator to search the AH for every item
-- your coffers have dropped. Searches only work with the AH open, and other
-- addons can't start Auctionator's full scan, so this is a targeted search.
-- Auctionator records the prices it finds, and WatchAuctionator() refreshes
-- the stats window when they land.
---------------------------------------------------------------------------
local atAuctionHouse = false

local function CanSearchAH()
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    return api and api.MultiSearchExact and api
end

local function ScanCofferPrices()
    local api = CanSearchAH()
    if not api then
        Msg("Scanning needs Auctionator.")
        return
    end
    if not atAuctionHouse then
        Msg("Open the Auction House first, then click Scan Coffer Prices below it.")
        return
    end
    local names, seen, waiting = {}, {}, 0
    for _, c in pairs(DB.coffers) do
        for id in pairs(c.items) do
            local name = C_Item.GetItemNameByID(id)
            if name and not seen[name] then
                seen[name] = true
                names[#names + 1] = name
            elseif not name then
                waiting = waiting + 1
                C_Item.RequestLoadItemDataByID(id)
            end
        end
    end
    if #names == 0 then
        Msg(waiting > 0 and "Item data is still loading. Try again in a moment."
                         or "No coffer items to scan yet. Open some coffers first.")
        return
    end
    local ok = pcall(api.MultiSearchExact, ADDON, names)
    if ok then
        Msg(("Searching the Auction House for %s from your coffers."):format(Plural(#names, "item")))
    else
        Msg("Auctionator couldn't start the search. Try its Shopping tab instead.")
    end
end

-- The scan button hangs under the Auction House window, since that's the
-- only place a search can run (opening settings would close the AH).
local scanButton
local function ShowScanButton()
    local ah = AuctionHouseFrame or AuctionFrame
    if not ah or not CanSearchAH() then return end
    if not scanButton then
        scanButton = UI.Button(ah, "Scan Coffer Prices", 150, ScanCofferPrices, function(tt)
            tt:AddLine("Searches the Auction House for every item your coffers have dropped, "
                .. "so AH values and break-even prices are up to date.", 1, 1, 1, true)
            tt:AddLine("Uses Auctionator.", 0.6, 0.6, 0.6, true)
        end)
        scanButton:SetPoint("TOPRIGHT", ah, "BOTTOMRIGHT", -4, -2)
    end
    scanButton:Show()
end

---------------------------------------------------------------------------
-- Settings shared by the stats window and the Options > AddOns panel
---------------------------------------------------------------------------
local SETTINGS = {
    { label = "Show Gold Banner",
      tooltip = "The two-line gold tracker with Start/Pause and Reset buttons. Click it to open the stats window.",
      get = function() return DB.showBanner end,
      set = function(v) SetBanner(v) end },
    { label = "Show Floating Gold When You Earn It",
      tooltip = "A short \"+47s\" rises above the banner's Total as gold comes in.",
      get = function() return DB.floatGold end,
      set = function(v) DB.floatGold = v end },
    { label = "Start and Pause Tracking Automatically",
      tooltip = "Tracking starts when you enter a dungeon or raid and pauses when you leave.",
      get = function() return DB.autoTrack end,
      set = function(v) DB.autoTrack = v end },
    { label = "Show Pickpocket Circles on Nameplates",
      tooltip = "Shows a yellow circle above mobs you've pickpocketed in the last 8 minutes.",
      get = function() return not DB.hideCircles end,
      set = function(v) DB.hideCircles = not v; RefreshAll() end },
}

---------------------------------------------------------------------------
-- Stats window tabs: Coffers | BRD Runs | Lifetime
-- The core builds the window; these build and refresh this module's pages.
---------------------------------------------------------------------------
local refreshQueued = false
local cofferCells, cofferNote = {}, nil
local runCells, recentLines, runNote = {}, {}, nil
local lifeCells = {}
local NONE = UI.NONE
local PAGE_W = UI.PAGE_W
local ROW = 19

local Hours, Label, Value = TAT.Hours, UI.Label, UI.Value
local function Header(parent, text, y) return UI.Header(parent, text, y, PAGE_W) end

-- ---------- Coffers tab ----------
local COFFER_COLS = { ["Relic Coffer"] = PAGE_W - 122, ["Dark Coffer"] = PAGE_W - 12 }

local function BuildCoffersPage(page, y)
    y = Header(page, "Averages per Coffer", y)
    for kind, x in pairs(COFFER_COLS) do
        local h = page:CreateFontString(nil, "ARTWORK", UI.FONT_EYEBROW)
        h:SetPoint("TOPRIGHT", page, "TOPLEFT", x, y - 3)
        h:SetText(kind:upper())
        cofferCells[kind] = {}
    end
    y = y - ROW
    local function Row(key, label)
        Label(page, label, 16, y)
        for kind, x in pairs(COFFER_COLS) do cofferCells[kind][key] = Value(page, x, y) end
        y = y - ROW
    end
    Row("opened", "Coffers Opened")
    Row("coin",   "Avg Coin")
    Row("vendor", "Avg Items (Vendor Value)")
    Row("ah",     "Avg Items (Best Price)")
    Row("top",    "Most Valuable Item")
    y = Header(page, "Break-Even Key Price", y - 6)
    Row("beVendor", "Vendoring Everything")
    Row("beAH",     "Selling at Best Price")
    cofferNote = Label(page, nil, 16, y - 8, UI.FONT_HINT)
    cofferNote:SetWidth(PAGE_W - 32)
    return y - 8 - 28                               -- room for a two-line note
end

local function UpdateCoffersPage()
    local notes = {}
    for kind, cells in pairs(cofferCells) do
        local st = CofferStats(kind)
        local n = st.n
        cells.opened:SetText(n)
        if n == 0 then
            for k, fs in pairs(cells) do if k ~= "opened" then fs:SetText(NONE) end end
        else
            cells.coin:SetText(Money(st.coin / n))
            cells.vendor:SetText(Money(st.vendor / n))
            cells.ah:SetText(st.ahSource and Money(st.ah / n) or NONE)
            cells.beVendor:SetText(Money(st.perVendor))
            cells.beAH:SetText(st.ahSource and Money(st.perAH) or NONE)
            local top = st.rows[1]
            if top then
                local name = C_Item.GetItemNameByID(top.id) or ("item " .. top.id)
                if #name > 13 then name = name:sub(1, 12) .. "…" end
                cells.top:SetText(name)
            else
                cells.top:SetText(NONE)
            end
            if n < 20 then notes[#notes + 1] = kind .. ": fewer than 20 opened, so averages may still shift." end
            if st.missing then notes[#notes + 1] = "Some item prices are still loading." end
        end
    end
    if not HasAH() then
        notes[#notes + 1] = "Install Auctionator or TSM for AH values."
    end
    local u = DB.coffers[UNKNOWN]
    if u and u.opened > 0 then
        notes[#notes + 1] = Plural(u.opened, "unidentified BRD container") .. " not included. Use /ppt coffer merge to add them."
    end
    notes[#notes + 1] = "Best price: each item at its AH price after the 5% cut, or vendor price if higher. Break-even is the most a key can cost before a coffer loses money."
    cofferNote:SetText(table.concat(notes, "\n"))
end

-- ---------- BRD Runs tab ----------
-- Saved BRD runs plus the current one (if it has started earning or running).
local function BRDRuns()
    local runs = {}
    for _, r in ipairs(DB.history) do
        if IsBRD(r.map, r.name) then runs[#runs + 1] = r end
    end
    local c = DB.inst
    if c.name and IsBRD(c.map, c.name) and ((c.gold or 0) > 0 or RunTime(c) >= 60) then
        runs[#runs + 1] = { map = c.map, name = c.name, date = c.started or time(), time = RunTime(c),
            gold = c.gold or 0, coin = c.coin or 0, vendor = c.vendor or 0, ah = c.ah or 0,
            coffers = c.coffers or 0, current = true }
    end
    return runs
end

local function BuildRunsPage(page, y)
    y = Header(page, "Averages per Run", y)
    local RIGHT = PAGE_W - 12
    local function Row(key, label)
        Label(page, label, 16, y)
        runCells[key] = Value(page, RIGHT, y)
        y = y - ROW
    end
    Row("runs",    "Runs Recorded")
    Row("gold",    "Avg Gold")
    Row("coin",    "    Avg Coin")
    Row("vendor",  "    Avg Items (Vendor Value)")
    Row("ah",      "    Avg Items (AH Value)")
    Row("time",    "Avg Time Inside")
    Row("gph",     "Avg Gold per Hour")
    Row("coffers", "Avg Coffers Opened")
    y = Header(page, "Totals", y - 6)
    Row("best",    "Best Run")
    Row("total",   "All BRD Runs")
    Row("current", "Current Run")
    y = Header(page, "Recent Runs", y - 6)
    for i = 1, 5 do
        recentLines[i] = Label(page, nil, 16, y, UI.FONT_SMALL)
        y = y - 15
    end
    runNote = Label(page, nil, 16, y - 6, UI.FONT_HINT)
    runNote:SetWidth(PAGE_W - 32)
    return y - 6 - 14
end

local function UpdateRunsPage()
    local runs = BRDRuns()
    local n = #runs
    runCells.runs:SetText(n)
    if n == 0 then
        for k, fs in pairs(runCells) do if k ~= "runs" and k ~= "current" then fs:SetText(NONE) end end
        for i = 1, 5 do recentLines[i]:SetText(i == 1 and "|cff999999No runs recorded yet.|r" or "") end
    else
        local t = { gold = 0, coin = 0, vendor = 0, ah = 0, time = 0, coffers = 0 }
        local best
        for _, r in ipairs(runs) do
            for k in pairs(t) do t[k] = t[k] + (r[k] or 0) end
            if not best or r.gold > best.gold then best = r end
        end
        runCells.gold:SetText(Money(t.gold / n))
        runCells.coin:SetText(Money(t.coin / n))
        runCells.vendor:SetText(Money(t.vendor / n))
        runCells.ah:SetText(Money(t.ah / n))
        runCells.time:SetText(Hours(t.time / n))
        runCells.gph:SetText(t.time >= 60 and Money(t.gold / t.time * 3600) or NONE)
        runCells.coffers:SetText(("%.1f"):format(t.coffers / n))
        runCells.best:SetText(("%s  |cff999999%s|r"):format(Money(best.gold), ShortDate(best.date)))
        runCells.total:SetText(Money(t.gold))
        for i = 1, 5 do
            local r = runs[n - i + 1]
            recentLines[i]:SetText(r and ("%s %s    %s    %s    %s%s"):format(
                ShortDate(r.date), date("%H:%M", r.date), Hours(r.time), Money(r.gold),
                Plural(r.coffers or 0, "coffer"), r.current and "   |cff8fcf6f(current)|r" or "") or "")
        end
    end
    local cur = DB.inst
    if cur.name and IsBRD(cur.map, cur.name) then
        runCells.current:SetText(("%s  |cff999999%s|r"):format(Money(cur.gold), Hours(RunTime(cur))))
    else
        runCells.current:SetText(NONE)
    end
    runNote:SetText("")
end

-- ---------- Overview & Settings tab ----------
local function BuildLifetimePage(page, y)
    y = Header(page, "Lifetime Totals (Blackrock Depths Only)", y)
    local RIGHT = PAGE_W - 12
    local function Row(key, label)
        Label(page, label, 16, y)
        lifeCells[key] = Value(page, RIGHT, y)
        y = y - ROW
    end
    Row("coin",        "Coin")
    Row("vendor",      "Items (Vendor Value)")
    Row("ah",          "Items (AH Value)")
    Row("total",       "Total")
    Row("pickpockets", "Pickpockets")
    Row("coffers",     "Coffers Opened")
    Row("since",       "Tracking Since")
    return y
end

local function UpdateLifetimePage()
    local L = DB.life
    lifeCells.coin:SetText(Money(L.coin))
    lifeCells.vendor:SetText(Money(L.vendor))
    lifeCells.ah:SetText(Money(L.ah))
    lifeCells.total:SetText(Money(L.coin + L.vendor + L.ah))
    lifeCells.pickpockets:SetText(L.pickpockets)
    lifeCells.coffers:SetText(L.coffers)
    lifeCells.since:SetText(ShortDate(L.since, true))
end

---------------------------------------------------------------------------
-- Refresh the stats window when Auctionator finishes a scan, so AH values and
-- break-even prices update without reopening it. Does nothing without Auctionator.
local function WatchAuctionator()
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if not (api and api.RegisterForDBUpdate) then return end
    pcall(api.RegisterForDBUpdate, ADDON, function()
        Debug("Auctionator prices updated")
        UpdateWindow()
    end)
end

---------------------------------------------------------------------------
-- Saved data: defaults + versioned migrations
-- DB.version records which migrations have run. To change the saved layout,
-- add MIGRATIONS[n + 1] and bump DB_VERSION; each runs once, in order, so
-- players who skip several updates are upgraded step by step.
---------------------------------------------------------------------------
local DB_VERSION = 5

local MIGRATIONS = {
    -- 2: everything from before saved data was versioned (v1.2 - v1.21)
    [2] = function(db)
        db.start = nil                                   -- v1.2-1.4 session start
        if db.coffer then                                -- v1.9-1.12 single Relic Coffer table
            local old = db.coffer
            db.coffers = db.coffers or {}
            db.cofferObjects = db.cofferObjects or {}
            db.coffers["Relic Coffer"] = { opened = old.opened or 0, coin = old.coin or 0,
                                           items = old.items or {} }
            for obj in pairs(old.objects or {}) do db.cofferObjects[obj] = "Relic Coffer" end
            db.coffer = nil
        end
        for _, c in pairs(db.coffers or {}) do c.keyPrice = nil end   -- v1.12-1.14 key price input
        db.cofferPos, db.showCoffer = nil, nil           -- v1.12 coffer panel
    end,
    -- 3: lifetime totals become BRD-only. Rebuild coin/vendor/AH from saved BRD
    -- runs (plus the current one); pickpockets can't be split by place, so restart at 0.
    [3] = function(db)
        if not db.life then return end
        local life = { coin = 0, vendor = 0, ah = 0, pickpockets = 0,
                       coffers = db.life.coffers or 0, since = time() }
        local runs = {}
        for _, r in ipairs(db.history or {}) do runs[#runs + 1] = r end
        if db.inst then runs[#runs + 1] = db.inst end
        for _, r in ipairs(runs) do
            if IsBRD(r.map, r.name) then
                life.coin = life.coin + (r.coin or 0)
                life.vendor = life.vendor + (r.vendor or 0)
                life.ah = life.ah + (r.ah or 0)
                local started = r.date or r.started
                if started and started < life.since then life.since = started end
            end
        end
        db.life = life
    end,
    -- 4: (v1.25 test build) away-time default briefly changed from 30 to 25 minutes
    [4] = function(db)
        if db.runGap == 30 then db.runGap = 25 end
    end,
    -- 5: auto-split is back at 30 minutes; the 25-minute value is now the popup's
    [5] = function(db)
        if db.runGap == 25 then db.runGap = 30 end
    end,
}

local DEFAULTS = {
    floatGold = true,
    raw = 0, vendor = 0, ah = 0, elapsed = 0, running = false,
    showBanner = true, autoTrack = true, runGap = 30, askAfter = 25,
    bannerPos = { "TOP", "TOP", 0, -120 },
    bannerScale = 1,
}

local function InitDB()
    local from = DB.version or 1
    for v = from + 1, DB_VERSION do
        if MIGRATIONS[v] then MIGRATIONS[v](DB) end
    end
    DB.version = DB_VERSION
    for k, v in pairs(DEFAULTS) do
        if DB[k] == nil then DB[k] = type(v) == "table" and CopyTable(v) or v end
    end
    DB.runStart      = DB.runStart or time()
    DB.inst          = DB.inst or { gold = 0 }
    DB.coffers       = DB.coffers or {}
    DB.cofferObjects = DB.cofferObjects or {}
    DB.sackQueue     = DB.sackQueue or {}
    DB.history       = DB.history or {}
    DB.life          = DB.life or { coin = 0, vendor = 0, ah = 0, pickpockets = 0, coffers = 0, since = time() }
end

---------------------------------------------------------------------------
-- One-time import from the addon BRD Buddy replaces: the standalone Pickpocket
-- Tracker, or the suite's earlier "Pickpocket" test module. Their saved data is
-- only readable while they're enabled, so this module lists them as optional
-- dependencies (they load first), copies their data once, then turns them off
-- for the next reload so they don't run side by side.
---------------------------------------------------------------------------
local LEGACY = {
    { addon = "ThickAsThieves_Pickpocket", db = "ThickAsThieves_PickpocketDB", title = "the Pickpocket module",
      frames = { "ThickAsThievesPickpocketBanner" } },
    { addon = "PickpocketTracker", db = "PickpocketTrackerDB", title = "Pickpocket Tracker",
      frames = { "PickpocketTrackerBanner", "PickpocketTrackerMinimapButton" } },
}
local importedFrom

function ImportLegacy()
    if DB.version or DB.imported then return end      -- this module already has data
    for _, l in ipairs(LEGACY) do
        local old = TAT.LegacyData(l.db)
        if old then
            for k, v in pairs(old) do
                DB[k] = type(v) == "table" and CopyTable(v) or v
            end
            -- the suite core owns these now
            DB.angle, DB.hideMinimap, DB.winPos, DB.winTab, DB.debug = nil, nil, nil, nil, nil
            DB.imported = time()
            importedFrom = l.title
            return
        end
    end
end

function RetireLegacy()
    local retired = {}
    for _, l in ipairs(LEGACY) do
        local loaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(l.addon)
        if loaded then
            -- hide its banner and buttons for this session, turn it off for the next
            for _, name in ipairs(l.frames) do
                if _G[name] then _G[name]:Hide() end
            end
            if C_AddOns.DisableAddOn then C_AddOns.DisableAddOn(l.addon) end
            retired[#retired + 1] = l.title
        end
    end
    if #retired == 0 then return end
    C_Timer.After(4, function()
        if importedFrom then
            Msg("Imported your stats from " .. importedFrom .. ": coffers, runs and lifetime totals.")
        end
        Msg("BRD Buddy replaces " .. table.concat(retired, " and ") ..
            ", so it has been turned off. Type /reload to finish.")
    end)
end

---------------------------------------------------------------------------
-- Registration: BRD Buddy is one scrolling tab in the main window.
---------------------------------------------------------------------------
local ICON = (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(PICK_POCKET))
    or "Interface\\Icons\\INV_Misc_Bag_11"


-- Summary tab in the main window
local sumCells = {}

local function BuildSummaryPage(page, y)
    local RIGHT = PAGE_W - 12
    local function Row(key, label)
        Label(page, label, 16, y)
        sumCells[key] = Value(page, RIGHT, y)
        y = y - ROW
    end
    y = Header(page, "This Session", y)
    Row("total", "Total")
    Row("gph",   "Gold per Hour")
    Row("time",  "Time Tracked")
    y = Header(page, "Current Run", y - 6)
    Row("inst",    "Instance")
    Row("runGold", "Gold")
    Row("runTime", "Time Inside")
    return y
end

local function UpdateSummaryPage()
    local elapsed = Elapsed()
    local total = DB.raw + DB.vendor + DB.ah
    sumCells.total:SetText(Money(total))
    sumCells.gph:SetText(elapsed >= GPH_MIN and Money(total / elapsed * 3600) or NONE)
    sumCells.time:SetText(Clock(elapsed) .. (DB.running and "" or "  |cff9c8f74(paused)|r"))
    local r = DB.inst
    sumCells.inst:SetText(r.name or NONE)
    sumCells.runGold:SetText(r.name and Money(r.gold) or NONE)
    sumCells.runTime:SetText(r.name and Hours(RunTime(r)) or NONE)
end

-- The BRD Buddy tab: everything on one page that scrolls, in this order:
-- session, current run, coffers, runs, lifetime. sectionAt remembers where
-- each part starts so commands like /brdb runs can scroll to it.
local buddyPage
local sectionAt = {}
local function BuildBuddyTab(page)
    buddyPage = UI.ScrollPage(page)
    local y = BuildSummaryPage(buddyPage, -10)
    sectionAt.coffers = -(y - 6)
    y = BuildCoffersPage(buddyPage, y - 6)
    sectionAt.runs = -(y - 6)
    y = BuildRunsPage(buddyPage, y - 6)
    sectionAt.lifetime = -(y - 6)
    BuildLifetimePage(buddyPage, y - 6)
end

ScrollToSection = function(section)
    if not buddyPage then return end
    UI.ScrollRefresh(buddyPage)
    buddyPage.ScrollTo(section and sectionAt[section] or 0)
end

local function UpdateBuddyTab()
    UpdateSummaryPage()
    UpdateCoffersPage()
    UpdateRunsPage()
    UpdateLifetimePage()
    if buddyPage then
        UI.LayoutCards(buddyPage:GetParent():GetParent())     -- the tab's page holds the cards
        UI.ScrollRefresh(buddyPage)
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local f = CreateFrame("Frame")
for _, e in ipairs({
    "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA",
    "PLAYER_MONEY", "CHAT_MSG_LOOT", "LOOT_READY", "MERCHANT_SHOW", "MERCHANT_CLOSED",
    "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "UI_ERROR_MESSAGE",
    "LOOT_CLOSED", "MAIL_SHOW", "MAIL_CLOSED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "LOOT_SLOT_CLEARED", "GET_ITEM_INFO_RECEIVED",
    "CHAT_MSG_SYSTEM",
}) do f:RegisterEvent(e) end
f:RegisterEvent("PLAYER_LOGOUT")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
f:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")

f:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
    if event == "NAME_PLATE_UNIT_ADDED" then
        local guid = UnitGUID(a1)
        guid = ValidGUID(guid) and guid or false
        plates[a1] = guid
        Refresh(a1)
        if not guid then
            local plate = GetNamePlateForUnit(a1)
            if plate then PlateShown(a1, plate) end
        end

    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        plates[a1] = nil
        local plate = GetNamePlateForUnit(a1)
        if plate then
            direct[plate] = nil               -- plate frames get reused for other mobs
            if markers[plate] then markers[plate]:Hide() end
            PlateGone(plate)
        end

    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if TAT.db.debug then
            Debug("cast", issecret(a3) and "(hidden id)" or a3,
                issecret(a3) and "" or (SpellName(a3) or "?"))
        end
        if IsPickPocket(a3) then
            MarkTarget("cast")
            if InBRDNow() then DB.life.pickpockets = DB.life.pickpockets + 1 end
        end

    elseif event == "UNIT_SPELLCAST_SENT" then
        -- unit, targetName, castGUID, spellID
        OnOpenStart(a2, a4)

    elseif event == "LOOT_CLOSED" then
        CofferClosed()

    elseif event == "CHAT_MSG_SYSTEM" then
        OnSystemMessage(a1)

    elseif event == "LOOT_SLOT_CLEARED" then
        CofferSlotCleared(a1)

    elseif event == "GET_ITEM_INFO_RECEIVED" then
        -- item prices finished loading: refresh the window once (batched)
        if not refreshQueued then
            refreshQueued = true
            C_Timer.After(0.5, function() refreshQueued = false; UpdateWindow() end)
        end

    elseif event == "LOOT_READY" then
        if CheckCofferLoot() or CheckSackLoot() then return end
        -- backup detection: a loot window while stealthed on a living hostile target is a pickpocket.
        -- Where the game hides whether the target is hostile, count it as hostile
        -- (as nameplates do): a truth test on the hidden value would error.
        local hostile = UnitExists("target") and UnitCanAttack("player", "target")
        if IsStealthed() and UnitExists("target") and not UnitIsDead("target")
           and (issecret(hostile) or hostile) then
            MarkTarget("loot")
            -- where the target's ID is hidden, the loot names the mob: keep its mark
            if not ValidGUID(UnitGUID("target")) and GetLootSourceInfo then
                local src = GetLootSourceInfo(1)
                if ValidGUID(src) then Keep(src, KindOf("target")) end
            end
        end

    elseif event == "UI_ERROR_MESSAGE" then
        if ERR_ALREADY_PICKPOCKETED and not issecret(a2) and a2 == ERR_ALREADY_PICKPOCKETED then
            MarkTarget("already picked")
        end

    elseif event == "PLAYER_MONEY" then
        OnMoney()

    elseif event == "CHAT_MSG_LOOT" then
        OnLootMessage(a1)

    elseif event == "MERCHANT_SHOW" then
        lastMoney, atMerchant = GetMoney(), true

    elseif event == "MERCHANT_CLOSED" then
        lastMoney, atMerchant = GetMoney(), false

    elseif event == "MAIL_SHOW" then
        lastMoney, atMailbox = GetMoney(), true

    elseif event == "MAIL_CLOSED" then
        lastMoney, atMailbox = GetMoney(), false

    elseif event == "AUCTION_HOUSE_SHOW" then
        atAuctionHouse = true
        C_Timer.After(0, ShowScanButton)              -- once the game has built the AH window

    elseif event == "AUCTION_HOUSE_CLOSED" then
        atAuctionHouse = false

    elseif event == "ZONE_CHANGED_NEW_AREA" then
        OnZoneChange()

    elseif event == "PLAYER_ENTERING_WORLD" then
        -- a1 = isInitialLogin: fresh, paused gold session on login; kept across /reload
        if a1 then
            DB.raw, DB.vendor, DB.ah, DB.elapsed, DB.running = 0, 0, 0, 0, false
            if DB.inst.enteredAt then                -- don't count time spent logged out
                DB.inst.timeIn = (DB.inst.timeIn or 0) + math.max(0, (DB.lastSeen or time()) - DB.inst.enteredAt)
                DB.inst.enteredAt = nil
                DB.inst.leftAt = DB.lastSeen or time()  -- the break started when you logged out
            end
        end
        lastMoney = GetMoney()
        OnZoneChange()
        UpdateBanner()

    elseif event == "PLAYER_LOGOUT" then
        DB.lastSeen = time()

    elseif event == "PLAYER_LOGIN" then
        RetireLegacy()

    elseif event == "ADDON_LOADED" and a1 == ADDON then
        ThickAsThieves_BRDBuddyDB = ThickAsThieves_BRDBuddyDB or {}
        DB = ThickAsThieves_BRDBuddyDB
        ImportLegacy()
        InitDB()
        CreateBanner()
        WatchAuctionator()
        f:UnregisterEvent("ADDON_LOADED")
    end
end)

---------------------------------------------------------------------------
-- Commands: /tat <command>, and /ppt <command> for players used to the old addon
---------------------------------------------------------------------------
local function RunCommand(msg)
    msg = strtrim((msg or ""):lower())
    if msg == "" or msg == "buddy" then
        OpenWindow()
    elseif msg == "reset" then
        ResetMarks(true); ResetGold(true)
        Msg("Pickpocket marks cleared and banner reset.")
    elseif msg == "start" then StartGPH()
    elseif msg == "pause" then PauseGPH()
    elseif msg == "show"  then SetBanner(true);  Msg("Banner shown.")
    elseif msg == "hide"  then SetBanner(false); Msg("Banner hidden. Type /brdb show to bring it back.")
    elseif msg == "marks" then ResetMarks()
    elseif msg == "gold"  then ResetGold()
    elseif msg == "scan" then
        ScanCofferPrices()
    elseif msg == "lifetime" then
        OpenWindow("lifetime")
    elseif msg == "runs" then
        OpenWindow("runs")
    elseif msg:match("^runs gap") then
        local m = tonumber(msg:match("^runs gap%s+(%d+)$"))
        if m and m >= 1 then DB.runGap = m end
        Msg(("A new run starts automatically after %s away from an instance."):format(Plural(DB.runGap, "minute")))
    elseif msg:match("^runs ask") then
        local m = tonumber(msg:match("^runs ask%s+(%d+)$"))
        if m and m >= 1 then DB.askAfter = m end
        Msg(("If no new run is detected for %s, entering Blackrock Depths asks whether to start one."):format(Plural(DB.askAfter, "minute")))
    elseif msg == "runs new" then
        NewInstance(DB.inst.map, DB.inst.name, nil)   -- saves the current run, starts a fresh one
        Msg("Started a new run.")
    elseif msg == "runs reset" then
        wipe(DB.history)
        local c = DB.inst                    -- the current run starts over too (not saved)
        DB.inst = { map = c.map, name = c.name, zone = c.zone, gold = 0, started = time(),
                    enteredAt = inInstance and time() or nil }
        UpdateBanner()
        UpdateWindow()
        Msg("Run history cleared and current run restarted.")
    elseif msg == "lifetime reset" then
        DB.life = { coin = 0, vendor = 0, ah = 0, pickpockets = 0, coffers = 0, since = time() }
        UpdateWindow()
        Msg("Lifetime totals cleared.")
    elseif msg:match("^coffer") then
        local arg = strtrim(msg:sub(7))
        if arg == "" then OpenWindow("coffers")
        elseif arg == "report" then CofferReport()
        elseif arg == "reset" then
            for kind in pairs(DB.coffers) do
                DB.coffers[kind] = { opened = 0, coin = 0, items = {} }
            end
            wipe(DB.sackQueue)        -- sacks from before the reset shouldn't count
            UpdateWindow()
            Msg("Coffer stats cleared.")
        elseif arg == "merge" then
            -- fold "Unidentified" BRD containers into Relic Coffer stats
            local u = DB.coffers[UNKNOWN]
            if u and u.opened > 0 then
                local r = CofferData("Relic Coffer")
                r.opened, r.coin = r.opened + u.opened, r.coin + u.coin
                for id, q in pairs(u.items) do r.items[id] = (r.items[id] or 0) + q end
                DB.coffers[UNKNOWN] = nil
                for _, q in pairs(DB.sackQueue) do          -- waiting sacks follow the merge
                    for i, kind in ipairs(q) do if kind == UNKNOWN then q[i] = "Relic Coffer" end end
                end
                Msg(("Moved %s into Relic Coffer stats."):format(Plural(u.opened, "unidentified container")))
            else
                Msg("There are no unidentified containers to merge.")
            end
            UpdateWindow()
        else
            Msg("Unknown option. Try /tat coffer, /tat coffer report, /tat coffer reset or /tat coffer merge.")
        end
    else
        Msg("Unknown command. Type /tat help to see all commands.")
    end
end

SLASH_THICKASTHIEVESPP1 = "/brdb"       -- any BRD Buddy command, e.g. /brdb hide
SLASH_THICKASTHIEVESPP2 = "/ppt"        -- Pickpocket Tracker's old command
SlashCmdList.THICKASTHIEVESPP = RunCommand

-- word = what follows /tat; usage/help appear in /tat help (entries without
-- usage are extra words for the same command and aren't listed separately)
local function Cmd(word, usage, help)
    return { word = word, usage = usage, help = help,
             run = function(args) RunCommand(word .. (args ~= "" and (" " .. args) or "")) end }
end

local COMMANDS = {
    Cmd("start",          "/tat start, /tat pause",  "Start or pause tracking"),
    Cmd("pause"),
    Cmd("gold",           "/tat gold",               "Reset the banner (runs and lifetime totals are kept)"),
    Cmd("show",           "/tat show, /tat hide (or /brdb show, /brdb hide)", "Show or hide the banner"),
    Cmd("hide"),
    Cmd("buddy",          "/tat buddy",              "Open or close the BRD Buddy tab"),
    Cmd("coffer",         "/tat coffer, /tat runs, /tat lifetime", "Open BRD Buddy on that tab"),
    Cmd("runs"),
    Cmd("lifetime"),
    Cmd("coffer report",  "/tat coffer report",      "Print coffer stats to chat"),
    Cmd("scan",           "/tat scan",               "Search the AH for coffer item prices (AH must be open)"),
    Cmd("runs new",       "/tat runs new",           "Save the current run and start a new one"),
    Cmd("runs gap",       "/tat runs gap <minutes>", "Minutes away before a new run starts automatically (default 30)"),
    Cmd("runs ask",       "/tat runs ask <minutes>", "Minutes without a new BRD run before entering BRD asks (default 25)"),
    Cmd("marks",          "/tat marks",              "Clear pickpocket marks"),
    Cmd("reset",          "/tat reset",              "Clear pickpocket marks and reset the banner"),
    Cmd("coffer reset",   "/tat coffer reset",       "Clear coffer stats"),
    Cmd("coffer merge",   "/tat coffer merge",       "Move unidentified containers into Relic Coffer stats"),
    Cmd("runs reset",     "/tat runs reset",         "Clear run history and restart the current run"),
    Cmd("lifetime reset", "/tat lifetime reset",     "Clear lifetime totals"),
}

---------------------------------------------------------------------------
-- Register with the suite
---------------------------------------------------------------------------
-- The suite's Status tab: this session's gold, and starting or pausing it.
local function StatusCard()
    if not DB then return nil end
    local elapsed = Elapsed()
    local total = DB.raw + DB.vendor + DB.ah
    local r = DB.inst
    local rows = {
        { label = "Gold per Hour", value = elapsed >= GPH_MIN and Money(total / elapsed * 3600) or NONE },
        r.name and { label = "Current Run", value = Hours(RunTime(r)) }
            or { label = "Time Tracked", value = TAT.Clock(elapsed) },
    }
    return {
        title = MODULE, order = 30, half = true,
        headline = total > 0 and Money(total) or NONE,
        sub = "This Session" .. (DB.running and "" or "  ·  Paused"),
        rows = rows,
        button = { text = DB.running and "Pause Tracking" or "Start Tracking", onClick = ToggleGPH },
    }
end

local function StatusActions()
    if not CanSearchAH() then return nil end
    return { { text = "Scan Coffer Prices", onClick = ScanCofferPrices, enabled = atAuctionHouse,
               tooltip = atAuctionHouse and "Searches the Auction House for every item your coffers have dropped."
                   or "Open the Auction House to scan." } }
end

TAT.RegisterModule("brdbuddy", {
    status = StatusCard,
    actions = StatusActions,
    title = MODULE,
    order = 10,
    icon = ICON,
    description = "Pickpocket marks, gold per hour, and Blackrock Depths coffer and run stats.",
    tabs = {
        { key = "brdbuddy", title = MODULE, build = BuildBuddyTab, update = UpdateBuddyTab, scroll = true },
    },
    settings = SETTINGS,
    commands = COMMANDS,
    minimapTooltip = function(tt)
        local elapsed = Elapsed()
        local total = DB.raw + DB.vendor + DB.ah
        tt:AddLine(MODULE .. (DB.running and "" or "  |cff999999(paused)|r"), 1, 0.96, 0.41)
        tt:AddDoubleLine("Session Total", Money(total), 1, 1, 1, 1, 1, 1)
        tt:AddDoubleLine("Gold per Hour", elapsed >= GPH_MIN and Money(total / elapsed * 3600) or NONE,
            1, 1, 1, 1, 1, 1)
    end,
})

