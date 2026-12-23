-- Thick as Thieves: Combat module
-- Works with the game's own combat displays instead of adding a window:
--  * Energy colors: the game's Personal Resource Display energy bar changes
--    color at energy levels you choose.
--  * Buff and proc icons beside the game's Cooldown Manager for what it doesn't
--    track itself: weapon procs (Crusader), buffs you add, and
--    any of Slice and Dice, Venom, Rupture or Garrote you tick. Buffs and procs
--    sit to the right of its Tracked Buffs, your bleeds on the target to the
--    left, drawn like its icons and scaled with it.
--
-- WoW Forever hides aura data from addons in combat, so this module never
-- reads your auras in a fight. It gives the game's aura containers a list of
-- spell IDs to watch, and the game shows the icons and times itself.
-- Out of combat, while auras can be read, it learns the spell IDs of tracked
-- auras by name, so other ranks and Forever's own spells (like Venom) are
-- picked up after you've had them once.
-- Energy can be hidden from addons in combat too. The bar's color then comes
-- from a color curve the game works out, so it still changes in a fight.

local ADDON    = ...
local TAT      = ThickAsThieves
local UI       = TAT.UI
local C        = UI.C
local MODULE   = "Combat"
local issecret = TAT.issecret
local DB                                          -- ThickAsThieves_CombatDB (per character)
local isRogue  = false

local ENERGY = (Enum and Enum.PowerType and Enum.PowerType.Energy) or 3

---------------------------------------------------------------------------
-- What it can show beside the Cooldown Manager
---------------------------------------------------------------------------
-- Timers: matched on you (buffs) or your target (bleeds you applied).
-- ids are the known spell IDs (every rank); more are learned by name.
local TIMERS = {
    { key = "snd",     title = "Slice and Dice", unit = "player", ids = { 5171, 6774 } },
    { key = "venom",   title = "Venom",          unit = "player", ids = {}, icon = 1329328 },  -- its icon: this spell's
    { key = "rupture", title = "Rupture",        unit = "target", ids = { 1943, 8639, 8640, 11273, 11274, 11275 } },
    { key = "garrote", title = "Garrote",        unit = "target", ids = { 703, 8631, 8632, 8633, 11289, 11290 } },
}

-- Procs. `aura` is the buff's name when it isn't the proc's (Crusader -> Holy Strength).
local PROCS = {
    { key = "crusader",   title = "Crusader",   aura = "Holy Strength", ids = { 20007 } },
}
local MAX_CUSTOM = 4                              -- buffs you add yourself
-- One click each from the Combat tab: buffs the Cooldown Manager doesn't
-- track that rogues often want to see.
local COMMON_BUFFS = { "Juju Flurry", "Kiss of the Spider", "Earthstrike", "Jom Gabbar", "Blood Fury", "Berserking" }
local MAX_BANDS  = 4                              -- energy colors
local STEP, MAX_AT = 5, 150                       -- energy color levels: step and highest

local DB_VERSION = 6
local MIGRATIONS = {
    -- 2: no window of its own any more; timers default to off (the Cooldown
    -- Manager tracks those it offers)
    [2] = function(db)
        for _, k in ipairs({ "show", "onlyCombat", "locked", "pos", "scale", "energy", "energyText", "combo" }) do
            db[k] = nil
        end
        db.timers = nil
    end,
    -- 3: Slice and Dice joins the abilities pooled for
    [3] = function(db)
        if db.watch and db.watch.snd == nil then db.watch.snd = true end
    end,
    -- 4: Felstriker removed (its buff can't be matched in this client)
    [4] = function(db)
        if db.procs then db.procs.felstriker = nil end
        if db.learned then db.learned.felstriker = nil end
    end,
    -- 5: clearer smart colors. Only colors still on the old defaults change;
    -- any you picked yourself stay.
    [5] = function(db)
        local old = {
            shankColor = { 0.3, 0.9, 0.35 }, poolColor = { 0.85, 0.12, 0.12 },
            spendColor = { 1, 1, 0.55 },     normalColor = { 0.9, 0.72, 0.15 },
        }
        for key, was in pairs(old) do
            local c = db[key]
            if type(c) == "table" and c[1] == was[1] and c[2] == was[2] and c[3] == was[3] then
                db[key] = nil                     -- the new default fills it in
            end
        end
    end,
    -- 6: smart colors are Shank and Spend only: pooling is gone
    [6] = function(db)
        for _, k in ipairs({ "poolColor", "watch", "bleedLead", "markLead", "ruptureCP", "sndCP", "lengths", "pool", "fineTune" }) do
            db[k] = nil
        end
    end,
}
local DEFAULTS = {
    colorEnergy = true,      -- color the game's energy bar
    bands = {                -- from `at` energy upward, the bar is `color`
        { at = 0,  color = { 0.85, 0.27, 0.27 } },
        { at = 35, color = { 1, 0.67, 0 } },
        { at = 60, color = { 1, 0.96, 0.41 } },
    },
    smart = true,            -- Shank and Spend colors on the energy bar
    -- Build is the game's own energy yellow, so the bar only looks different
    -- when there's something to do. Spend is the loud one (hot orange),
    -- Shank says "press it" (green).
    shankColor = { 0.2, 0.85, 0.3 },         -- Shank now
    spendColor = { 1, 0.42, 0.1 },           -- near the cap: spend now
    normalColor = { 1, 1, 0 },               -- Build: nothing else applies, spend freely
    leeway = 3,              -- energy past an edge before the color changes back
    offGCD = {},             -- [spellID] = true: your spells seen not to trigger the global cooldown
    cds = {},                -- cooldowns seen out of combat (talents included), e.g. shank = 8
    extras = true,           -- buff and proc icons beside the Cooldown Manager
    offsets = { player = { x = 0, y = 0 }, target = { x = 0, y = 0 } },   -- moved from beside it
    timers = { snd = false, venom = false, rupture = false, garrote = false },
    procs = { crusader = true },
    custom = {},             -- { { text = "Juju Flurry" or "12345", on = true } }
    learned = {},            -- [key] = { [spellID] = true }, found by name out of combat
    stateText = true,        -- the word for the color on the bar: Shank, Spend
    introDone = false,       -- the Combat tab's opening note was closed
}

---------------------------------------------------------------------------
-- Spells: names and the IDs to watch
---------------------------------------------------------------------------
local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    return GetSpellInfo and (GetSpellInfo(id))
end

-- The spell ID for a name, but only for spells you know (by-name lookups
-- don't find other spells).
local function KnownSpellID(name)
    if not name or name == "" then return nil end
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(name)
        return info and not issecret(info.spellID) and info.spellID or nil
    end
    return GetSpellInfo and select(7, GetSpellInfo(name))
end

local function CustomKey(entry) return "custom:" .. entry.text:lower() end

-- The name an aura shows (localized where the spell ID is known).
local function AuraName(entry)
    if entry.text then                            -- a buff you added
        local id = tonumber(entry.text)
        return id and (SpellName(id) or entry.text) or entry.text
    end
    return (entry.ids[1] and SpellName(entry.ids[1])) or entry.aura or entry.title
end

local function EntryKey(entry) return entry.key or CustomKey(entry) end

-- Spell IDs the game should match for an entry: its known IDs, the ones
-- learned by name, and the spell's own ID if you know it by name.
local function AddIDs(map, entry)
    for _, id in ipairs(entry.ids or {}) do map[id] = true end
    local num = entry.text and tonumber(entry.text)
    if num then map[num] = true end
    for id in pairs(DB.learned[EntryKey(entry)] or {}) do map[id] = true end
    local own = KnownSpellID(entry.aura or (not num and (entry.text or entry.title)) or nil)
    if own then map[own] = true end
    return map
end

local function HasIDs(entry) return next(AddIDs({}, entry)) ~= nil end

-- The icon for an entry: its spell's, once any of its IDs is known.
local function EntryIcon(entry)
    if not (C_Spell and C_Spell.GetSpellTexture) then return nil end
    if entry.icon then return C_Spell.GetSpellTexture(entry.icon) end
    for id in pairs(AddIDs({}, entry)) do
        local tex = C_Spell.GetSpellTexture(id)
        if tex then return tex end
    end
end

-- Everything to show on one side: buffs and procs on you, or bleeds on your target.
-- "crusader" is its own group: Holy Strength, which can be up twice at once.
local function IDsFor(unit)
    local map = {}
    if unit == "crusader" then
        if DB.procs.crusader then AddIDs(map, PROCS[1]) end
        return map
    end
    for _, t in ipairs(TIMERS) do
        if t.unit == unit and DB.timers[t.key] then AddIDs(map, t) end
    end
    if unit == "player" then
        for _, p in ipairs(PROCS) do
            if DB.procs[p.key] and p.key ~= "crusader" then AddIDs(map, p) end
        end
        for _, c in ipairs(DB.custom) do
            if c.on then AddIDs(map, c) end
        end
    end
    return map
end

local function CanReadAuras()
    if InCombatLockdown() then return false end
    if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then return false end
    return C_UnitAuras and C_UnitAuras.GetAuraDataByIndex ~= nil
end

---------------------------------------------------------------------------
-- Energy colors on the game's Personal Resource Display
---------------------------------------------------------------------------
-- The bands, lowest first. Kept sorted so each tab row stays on its band.
local bandsSorted = false                         -- cleared whenever the colors change
local function ByLevel(a, b) return a.at < b.at end
local function SortedBands()
    if not bandsSorted then
        table.sort(DB.bands, ByLevel)
        DB.bands[1].at = 0                        -- the lowest color always starts at 0
        bandsSorted = true
    end
    return DB.bands
end

local function MaxEnergy()
    local m = UnitPowerMax("player", ENERGY)
    if issecret(m) or not m or m <= 0 then return 100 end
    return m
end

local function BandColor(power)
    local bands = SortedBands()
    local color = bands[1].color
    for _, b in ipairs(bands) do
        if power >= b.at then color = b.color end
    end
    return color
end

---------------------------------------------------------------------------
-- Smart colors: Shank and Spend
-- Shank costs 5 energy and gives 15 back; the only risk is pressing it too
-- close to the cap. So:
--   * Shank color: Shank is ready (by your next press, or within the global
--     cooldown after it), and pressing it won't overcap. With Boot Knife
--     (Shank gives 2 combo points), only at 3 combo points or fewer, when
--     the game shows them.
--   * Spend color: near the cap. If you don't press something at your next
--     press, you'd be wasting energy by the end of the global cooldown after.
--   * Otherwise Build: spend freely.
-- Shank's cooldown is hidden from addons in combat, but your own casts
-- aren't: its timer runs from your casts and is synced with the real one
-- whenever you're out of combat. Adrenaline Rush (double regen) and
-- Eureka! (cheaper abilities) are counted while they're up.
---------------------------------------------------------------------------
local SHANK_GAIN = 15
local TRACK = {
    shank      = { names = { "Shank" },                   cost = 5,  cd = 10 },
    -- not Shank, but they change the energy math while they're up
    adrenaline = { names = { "Adrenaline Rush" },         cost = 0 },
    eureka     = { names = { "Eureka!", "Eureka" },       cost = 0 },
}
local AR_TIME, AR_REGEN = 15, 2                   -- Adrenaline Rush: length, regen multiplier
local smart = {
    id = {},          -- key -> your spell ID (nil when you don't know the spell)
    readyAt = {},     -- cooldowns: key -> GetTime() when it's ready
    byName = {},      -- lower-case spell name -> key, for your casts
    gcdEnd = 0,       -- when your global cooldown ends (from your casts)
    gcdLen = 1.0,     -- a rogue's global cooldown; read from the game when it can be
    regen = 10,       -- energy per second; read from the game out of combat
    arUntil = 0,      -- Adrenaline Rush runs until (from your cast)
    eurekaUntil = 0,  -- Eureka! runs until
    eurekaCut = nil,  -- Eureka!'s cost cut (0.5 = half), from its text; nil: unknown
    eurekaTime = 8,
    bootKnife = false,-- Boot Knife: Shank gives 2 combo points, so it waits for 3 or fewer
}

-- Your energy regen right now: doubled while Adrenaline Rush is up.
local function Regen(now)
    return smart.regen * (((now or GetTime()) < smart.arUntil) and AR_REGEN or 1)
end
local GCD_SPELL = 61304                           -- the game's stand-in spell for the global cooldown

-- The global cooldown as the game reports it: start, duration (nil when hidden).
local function GameGCD()
    local cd = C_Spell and C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(GCD_SPELL)
    if cd and not issecret(cd.startTime) and not issecret(cd.duration) then return cd.startTime, cd.duration end
end

-- How much energy Shank gives back. Read from its tooltip text, which the
-- game fills in with your rank and talents (Flash of Steel adds to it), so
-- it's always the real number. 15 until the text has loaded.
local function ReadShankGain()
    local id = smart.id.shank
    local text = id and C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(id)
    if issecret(text) or not text or text == "" then return nil end
    local n = text:match("[Gg]enerat%a*%s+(%d+)%s+[Ee]nergy") or text:match("(%d+)%s+[Ee]nergy")
    return n and tonumber(n)
end

local function ShankGain()
    if not smart.shankGain then smart.shankGain = ReadShankGain() end
    return smart.shankGain or SHANK_GAIN
end

local function EnergyCost(id)
    local costs = C_Spell and C_Spell.GetSpellPowerCost and C_Spell.GetSpellPowerCost(id)
    for _, c in ipairs(costs or {}) do
        if c.type == ENERGY and not issecret(c.cost) then return c.cost end
    end
end

-- Eureka!'s text: how much it cuts costs, and for how long.
local function ReadEureka()
    local id = smart.id.eureka
    local text = id and C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(id)
    if issecret(text) or not text or text == "" then return end
    local pct = tonumber(text:match("(%d+)%%"))
    if pct and pct > 0 and pct < 100 then smart.eurekaCut = pct / 100 end
    local secs = tonumber(text:match("(%d+)%s*sec"))
    if secs and secs > 0 then smart.eurekaTime = secs end
end

-- Find which of these spells you know, Shank's cost and cooldown.
local function ResolveSpells()
    wipe(smart.byName)
    for key, t in pairs(TRACK) do
        smart.id[key] = nil
        for _, name in ipairs(t.names) do
            smart.id[key] = smart.id[key] or KnownSpellID(name)
            smart.byName[name:lower()] = key
        end
        local id = smart.id[key]
        if id then
            local localName = SpellName(id)
            if localName then smart.byName[localName:lower()] = key end
            t.liveCost = EnergyCost(id)
            local base = GetSpellBaseCooldown and GetSpellBaseCooldown(id)
            if t.cd and not issecret(base) and base and base > 0 then t.cd = base / 1000 end
            -- a cooldown seen out of combat includes talents (Flash of Steel): it wins
            if t.cd and DB.cds[key] then t.cd = DB.cds[key] end
        end
    end
    smart.shankGain = ReadShankGain()             -- rank and talents may have changed
    smart.bootKnife = KnownSpellID("Boot Knife") ~= nil
    ReadEureka()
end

-- Talents changed: cooldowns seen before may no longer be right.
local function ForgetCooldowns()
    wipe(DB.cds)
end

-- What it costs right now: less while Eureka! is up.
local function Cost(key)
    local t = TRACK[key]
    local cost = t.liveCost or t.cost
    if smart.eurekaCut and GetTime() < smart.eurekaUntil then
        cost = math.floor(cost * (1 - smart.eurekaCut) + 0.5)
    end
    return cost
end

-- One of your own casts landed (this stays readable in combat).
local function OnCast(spellID)
    if issecret(spellID) or not spellID then return end
    local now = GetTime()
    -- the global cooldown: the game's own when it shows it (and then we also
    -- learn which of your spells don't trigger it); otherwise every cast
    -- triggers it unless it's been seen not to
    local start, dur = GameGCD()
    if start then
        if dur > 0 then
            smart.gcdEnd, smart.gcdLen = start + dur, dur
            DB.offGCD[spellID] = nil
        else
            DB.offGCD[spellID] = true
        end
    elseif not DB.offGCD[spellID] then
        smart.gcdEnd = now + smart.gcdLen
    end
    local name = SpellName(spellID)
    local key = name and smart.byName[name:lower()]
    if not key then return end
    if key == "adrenaline" then smart.arUntil = now + AR_TIME end
    if key == "eureka" then smart.eurekaUntil = now + smart.eurekaTime end
    local t = TRACK[key]
    if t.cd then smart.readyAt[key] = now + t.cd end
end

-- Out of combat the real regen and Shank's real cooldown can be read: use them.
local function SyncSmart()
    if InCombatLockdown() then return end
    local now = GetTime()
    if smart.id.shank and not smart.shankGain then smart.shankGain = ReadShankGain() end
    if GetPowerRegen then
        local _, active = GetPowerRegen()
        if not issecret(active) and active and active > 0 then smart.regen = active end
    end
    for key, t in pairs(TRACK) do
        local id = smart.id[key]
        if id and t.cd and C_Spell and C_Spell.GetSpellCooldown then
            local cd = C_Spell.GetSpellCooldown(id)
            if cd and not issecret(cd.startTime) and not issecret(cd.duration) then
                -- a running global cooldown isn't the spell's own cooldown
                smart.readyAt[key] = (cd.duration > 1.5) and (cd.startTime + cd.duration) or now
                if cd.duration > 1.5 then                -- its real length, talents included
                    t.cd = cd.duration
                    DB.cds[key] = cd.duration
                end
            end
        end
    end
end

-- When you can next press a button: now, or when your global cooldown ends.
local function NextPress(now)
    return math.max(now, smart.gcdEnd or 0)
end

-- What the bar should know right now: the energy range where Shank is the
-- right press, and the energy from which you'd waste some (Spend).
-- Returns floor (always 0: nothing is pooled for), lo, hi (nil when Shank
-- isn't coming up), spendAt, and whether those edges move with time.
local function SmartState()
    if not DB.smart then return 0 end
    local now = GetTime()
    local press = NextPress(now)
    -- Shank: ready by your next press, or within the global cooldown after it.
    -- Overcapping is checked at the point you can spend again after Shank:
    --   energy when you press it   = now + regen until you can press it
    --   after pressing             = that - its cost + its 15
    --   when you can spend again   = that + regen during Shank's own global
    --                                cooldown (you can't spend it any sooner)
    -- That must stay at or under your cap. The low end: enough for its cost
    -- by the time you can press it.
    local lo, hi, shankMoving
    -- with Boot Knife, Shank gives 2 combo points: at 4 or 5 they'd be wasted
    -- (only when the game shows your combo points)
    local tooManyCP = false
    if smart.bootKnife then
        local cpNow = UnitPower("player", Enum.PowerType and Enum.PowerType.ComboPoints or 4)
        tooManyCP = not issecret(cpNow) and cpNow ~= nil and cpNow > 3
    end
    local regen = Regen(now)
    if smart.id.shank and not tooManyCP then
        local ready = smart.readyAt.shank or 0
        if ready <= press + smart.gcdLen then
            local wait = math.max(ready, press) - now
            local before = regen * wait                            -- gained before you press it
            local shankGCD = DB.offGCD[smart.id.shank] and 0 or smart.gcdLen
            local after = regen * shankGCD                         -- gained during its global cooldown
            local net = ShankGain() - Cost("shank")                -- what Shank itself adds
            lo = math.max(0, Cost("shank") - before)
            hi = MaxEnergy() - net - before - after
            if hi < lo then lo, hi = nil, nil end        -- it would overcap whatever you do now
            shankMoving = wait > 0                       -- these edges rise with your energy while you wait
        end
    end
    -- Spend: near the cap. If you don't spend at your next press, by the end
    -- of the global cooldown after it you'd be over the cap and wasting energy.
    local spendAt = MaxEnergy() - regen * ((press - now) + smart.gcdLen)
    return 0, lo, hi, spendAt, shankMoving, press > now
end

---------------------------------------------------------------------------
-- Leeway, so the bar doesn't flicker on an edge.
--
-- 1. The edges themselves are steadied. One that only wobbles (by less than
--    2 energy, from timing noise) keeps its old place. When the Shank range
--    or a pooling target would vanish, it stays a moment longer (HOLD), so a
--    timer sitting right on its limit can't switch it on and off.
-- 2. When the game lets us read your energy, the bar remembers which color it
--    shows. A new color starts as soon as you cross its edge, but the old one
--    only ends once you're DB.leeway energy past it, and any color stays for
--    at least DWELL seconds.
---------------------------------------------------------------------------
local HOLD, DWELL, WOBBLE = 0.35, 0.15, 2
local held = {}                  -- steadied edges: floor, lo, hi, spendAt, and when each was last wanted
local shown, shownAt             -- the color state on the bar and when it started

-- Some edges climb with time: while you wait for your global cooldown (or
-- for Shank), the energy you'll have at your next press grows, so the edge
-- in today's energy moves at your regen rate, in step with the bar itself.
-- Those are steadied on where the line sits (the edge minus regen x time),
-- not on the edge, so the edge glides with your energy instead of jumping
-- in steps and crossing back and forth over it.
local function Steady(key, value, now, moving, at)
    at = at or now
    local slope = moving and Regen(now) or 0
    local line = value and (value - slope * now)
    local old = held[key]
    if held[key .. "Moving"] ~= (moving and true or false) then
        old = nil                                -- it started or stopped moving: take the new line
        held[key .. "Moving"] = moving and true or false
    end
    if line == nil then
        -- gone: keep it for HOLD seconds after it was last wanted
        if old ~= nil and now - (held[key .. "At"] or 0) < HOLD then return old + slope * at end
        held[key] = nil
        return nil
    end
    held[key .. "At"] = now
    if old == nil or math.abs(line - old) >= WOBBLE then held[key] = line end
    return held[key] + slope * at
end

-- `at`: the moment to place the moving edges for. When the game hides your
-- energy, that's when your energy last changed, so the edge and the energy
-- the bar shows are always measured at the same instant (between energy
-- ticks the edge would otherwise run a fraction ahead and cross it early).
local lastPowerAt = 0
local function SteadyState(hidden)
    local floor, lo, hi, spendAt, shankMoving, spendMoving = SmartState()
    if not spendAt then return floor end
    local now = GetTime()
    local at = (hidden and now - lastPowerAt < 1) and lastPowerAt or now
    floor = Steady("floor", floor > 0 and floor or nil, now, false) or 0
    lo = Steady("lo", lo, now, shankMoving, at)
    hi = Steady("hi", hi, now, shankMoving, at)
    if not (lo and hi) then lo, hi = nil, nil end
    spendAt = Steady("spendAt", spendAt, now, spendMoving, at)
    return floor, lo, hi, spendAt
end

-- Which smart color energy e gets, keeping the current one within the leeway.
-- (no inner function: this runs on every energy change in combat, and a new
-- function each time would only make garbage)
local function StateAt(e, floor, lo, hi, spendAt, cur, m)
    m = m or 0
    local shankKeep = (cur == "shank") and m or 0
    if lo and e >= lo - shankKeep and e <= hi + shankKeep then return "shank" end
    if e >= spendAt - ((cur == "spend") and m or 0) then return "spend" end
    return "normal"
end

local STATE_COLOR = { shank = "shankColor", spend = "spendColor", normal = "normalColor" }
local BAR_WORDS = { "shank", "spend" }   -- the states named on the bar (Build isn't: the bar just looks as usual)
local WORD_TEXT = { shank = "Shank", spend = "Spend" }

-- The color for energy we can read: with leeway and a minimum time on each color.
local function ReadableColor(e, floor, lo, hi, spendAt)
    if not spendAt then return BandColor(e) end
    local now = GetTime()
    local state = StateAt(e, floor, lo, hi, spendAt, shown, DB.leeway)
    if shown and state ~= shown and now - (shownAt or 0) < DWELL then state = shown end
    if state ~= shown then shown, shownAt = state, now end
    return DB[STATE_COLOR[state]]
end

-- The color for one energy value, given the state above.
-- With smart colors: Shank, then Spend, then Build ("normal").
-- Without: your own energy levels.
local function StateFor(e, floor, lo, hi, spendAt)
    if lo and e >= lo and e <= hi then return "shank" end
    if e >= spendAt then return "spend" end
    return "normal"
end

local function ColorAt(e, floor, lo, hi, spendAt)
    if not spendAt then return BandColor(e) end
    return DB[STATE_COLOR[StateFor(e, floor, lo, hi, spendAt)]]
end

-- When energy is hidden from us, the game picks the color from a step curve
-- over 0..1 of your energy. It's sampled from ColorAt, rebuilt only when the
-- state changes.
local curve, curveKey
local curveLabels                                 -- state -> curve: the state's word shows (alpha 1) only in its range

local curveCache, curveCount = {}, 0             -- curves by state key

local function BuildCurve()                       -- settings changed: re-sort and rebuild on next paint
    curveKey, curveLabels, bandsSorted = nil, nil, false
    curveCache, curveCount = {}, 0
end

local function CurveFor(floor, lo, hi, spendAt, max)
    if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor and Enum.LuaCurveType) then return nil end
    -- the Shank range moves as you wait, so it's rounded to whole energy
    local rlo, rhi = lo and math.floor(lo) or -1, hi and math.floor(hi) or -1
    local rspend = spendAt and math.max(-1, math.floor(spendAt)) or -1
    -- one key for the whole state
    local key = ("%d:%d:%d:%d:%d"):format(math.floor(floor), max, rlo, rhi, rspend)
    if curve and key == curveKey then return curve end
    -- the edges glide with your energy, so the same few states come round
    -- again every global cooldown: keep the curves already made
    local cached = curveCache[key]
    if cached then curve, curveLabels, curveKey = cached.color, cached.labels, key; return curve end
    local c = C_CurveUtil.CreateColorCurve()
    c:SetType(Enum.LuaCurveType.Step)
    local last
    for e = 0, max do
        local col = ColorAt(e, floor, lo, hi, spendAt)
        if col ~= last then
            c:AddPoint(e / max, CreateColor(col[1], col[2], col[3], 1))
            last = col
        end
    end
    -- the words on the bar: one curve per word, white where it applies,
    -- clear everywhere else (smart colors only)
    local labels
    if spendAt then
        labels = {}
        for _, state in ipairs(BAR_WORDS) do
            local lc = C_CurveUtil.CreateColorCurve()
            lc:SetType(Enum.LuaCurveType.Step)
            local was
            for e = 0, max do
                local on = StateFor(e, floor, lo, hi, spendAt) == state
                if on ~= was then
                    lc:AddPoint(e / max, CreateColor(1, 1, 1, on and 1 or 0))
                    was = on
                end
            end
            labels[state] = lc
        end
    end
    curve, curveLabels, curveKey = c, labels, key
    curveCount = curveCount + 1
    if curveCount > 200 then curveCache, curveCount = {}, 0 end    -- settings or talents changed a lot: start over
    curveCache[key] = { color = c, labels = labels }
    return c
end

local function PRD() return _G.PersonalResourceDisplayFrame end

local function UsesEnergy()
    local pType = UnitPowerType("player")
    return not issecret(pType) and pType == ENERGY
end

-- Paint the game's energy bar. It only sets its own color when your power
-- type changes, so painting it on every energy change sticks.
local painting = false                           -- we're setting the color ourselves
local function Paint(bar, r, g, b)
    painting = true
    bar:SetStatusBarColor(r, g, b)
    painting = false
end

-- The word on the bar (Shank, Spend): one font string per word,
-- centered on the bar. Only one is ever visible.
local words, wordsFailed
local function Words(bar)
    if words then return words end
    if not CreateFont then return nil end
    local font = CreateFont("ThickAsThievesFontBarWord")
    font:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
    font:SetTextColor(1, 1, 1)
    local holder = CreateFrame("Frame", nil, bar)
    holder:SetAllPoints(bar)
    holder:SetFrameLevel(bar:GetFrameLevel() + 3)
    words = { holder = holder }
    for _, state in ipairs(BAR_WORDS) do
        local fs = holder:CreateFontString(nil, "OVERLAY", "ThickAsThievesFontBarWord")
        fs:SetPoint("CENTER", holder, "CENTER", 0, 0)
        fs:SetText(WORD_TEXT[state])
        fs:SetAlpha(0)
        words[state] = fs
    end
    return words
end

local function HideWords()
    if not words then return end
    for _, state in ipairs(BAR_WORDS) do words[state]:SetAlpha(0) end
end

-- Show the word for a state we know (energy readable).
local function ShowWord(bar, state)
    local w = DB.stateText and Words(bar)
    if not w then return HideWords() end
    for _, s in ipairs(BAR_WORDS) do
        w[s]:SetTextColor(1, 1, 1, 1)
        w[s]:SetAlpha(s == state and 1 or 0)
    end
end

-- Paint the bar, or one word, from a curve when energy is hidden. Kept out
-- here (and called through pcall with arguments) so no new function is made
-- on every energy tick in combat.
local function PaintFromCurve(bar, c)
    local color = UnitPowerPercent("player", ENERGY, false, c)
    bar:SetStatusBarColor(color:GetRGBA())
end

local function WordFromCurve(fs, c)
    local col = UnitPowerPercent("player", ENERGY, false, c)
    fs:SetAlpha(1)
    fs:SetTextColor(col:GetRGBA())
end

local function ColorEnergy()
    local frame = PRD()
    local bar = frame and frame.PowerBar
    if not DB or not DB.colorEnergy or not bar or not UsesEnergy() then HideWords() return end
    local max = MaxEnergy()
    local power = UnitPower("player", ENERGY)
    local floor, lo, hi, spendAt = SteadyState(issecret(power))
    if not issecret(power) then
        local c = ReadableColor(power, floor, lo, hi, spendAt)
        Paint(bar, c[1], c[2], c[3])
        if spendAt then ShowWord(bar, shown) else HideWords() end
    elseif UnitPowerPercent then
        -- energy is hidden from us: the game picks the color from the curve
        local c = CurveFor(floor, lo, hi, spendAt, max)
        if c then
            painting = true
            pcall(PaintFromCurve, bar, c)
            painting = false
        end
        -- and each word's own curve says whether it shows
        local w = curveLabels and DB.stateText and not wordsFailed and Words(bar)
        if w then
            for _, s in ipairs(BAR_WORDS) do
                local fs = w[s]
                local ok = pcall(WordFromCurve, fs, curveLabels[s])
                if not ok then wordsFailed = true; HideWords(); break end
            end
        else
            HideWords()
        end
    end
end

-- Give the bar back its own color (out of combat).
-- The bar's own color, as the game last set it (recorded by the hook below).
-- Restoring sets that color back directly. It must never call the game's own
-- UpdatePowerBar: running the game's code from an addon marks everything it
-- touches as the addon's, and the game's power bar then errors on hidden
-- (secret) energy values for the rest of the session.
local ownColor

local function RestoreEnergyColor()
    HideWords()
    local frame = PRD()
    local bar = frame and frame.PowerBar
    if bar and ownColor then
        painting = true
        bar:SetStatusBarColor(ownColor[1], ownColor[2], ownColor[3])
        painting = false
    end
end

local prdHooked = false
local function HookPRD()
    local frame = PRD()
    if prdHooked or not frame or not frame.UpdatePowerBar then return end
    hooksecurefunc(frame, "UpdatePowerBar", ColorEnergy)
    -- if anything else colors the bar between our paints (the game's own
    -- updates), put ours straight back, so it never shows for a frame
    local bar = frame.PowerBar
    if bar and bar.SetStatusBarColor then
        local function Remember()
            local r, g, b = bar:GetStatusBarColor()
            if not (issecret(r) or issecret(g) or issecret(b)) and r then ownColor = { r, g, b } end
        end
        Remember()                                     -- before we ever paint it
        hooksecurefunc(bar, "SetStatusBarColor", function()
            if painting then return end
            Remember()                                 -- the game's color, for when you turn ours off
            if DB and DB.colorEnergy then ColorEnergy() end
        end)
    end
    prdHooked = true
    BuildCurve()
    ColorEnergy()
end

---------------------------------------------------------------------------
-- Buff and proc icons beside the Cooldown Manager's Tracked Buffs
---------------------------------------------------------------------------
local SIZE, SPACING = 40, 5                       -- the Cooldown Manager's buff icon size and spacing
local CDM_MASK, CDM_OVERLAY = "UI-HUD-CoolDownManager-Mask", "UI-HUD-CoolDownManager-IconOverlay"
local CDM_SWIPE = "Interface\\HUD\\UI-HUD-CoolDownManager-Icon-Swipe"
local CDM_EDGE  = "Interface\\Cooldown\\UI-HUD-ActionBar-SecondaryCooldown"

local boxes = {}                                  -- the game's aura containers: player (right), target (left)
local auraAPI = false                             -- containers are available in this client
local pending = false                             -- a change is waiting for combat to end
local Layout

local function Viewer() return _G.BuffIconCooldownViewer end

-- One icon as the Cooldown Manager draws a tracked buff: the icon cut by its
-- mask, its frame over the top, its dark sweep and the game's countdown.
local function InitIcon(button)
    button:EnableMouse(false)
    button:SetSize(SIZE, SIZE)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    local mask = button:CreateMaskTexture()
    mask:SetAtlas(CDM_MASK)
    mask:SetAllPoints(icon)
    icon:AddMaskTexture(mask)
    button:SetIcon(icon)
    local cd = CreateFrame("Cooldown", nil, button)
    cd:SetAllPoints(icon)
    cd:SetReverse(true)
    cd:SetSwipeTexture(CDM_SWIPE)
    cd:SetSwipeColor(0, 0, 0, 0.7)
    cd:SetEdgeTexture(CDM_EDGE)
    cd:SetDrawBling(false)
    if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(false) end
    button:SetDurationCooldown(cd)
    local over = CreateFrame("Frame", nil, button)          -- the frame art sits above the sweep
    over:SetAllPoints()
    over:SetFrameLevel(cd:GetFrameLevel() + 1)
    local overlay = over:CreateTexture(nil, "OVERLAY")
    overlay:SetAtlas(CDM_OVERLAY)
    overlay:SetPoint("TOPLEFT", -8, 7)
    overlay:SetPoint("BOTTOMRIGHT", 8, -7)
end

local function NewContainer(unit, name, filter)
    local ok, box = pcall(CreateFrame, "AuraContainer", name, UIParent, "CustomAuraContainerTemplate")
    if not ok or not box then
        TAT.Debug(MODULE, "no aura containers:", box)
        return nil
    end
    box:SetFrameStrata("MEDIUM")
    box:SetPoint("CENTER")
    box:SetUnit(unit)
    local added, err = pcall(box.AddAuraGroup, box, "auras", filter, {
        maxFrameCount = 8,
        initializeFrame = InitIcon,
        candidateFilters = { includeSpellIDs = IDsFor(unit) },
        layout = { elementSpacing = SPACING },
    })
    if not added then TAT.Debug(MODULE, "group", name, err) return nil end
    box:SetEnabled(true)
    return box
end

-- The game's containers. Out of combat only (they can't be set up in a fight).
---------------------------------------------------------------------------
-- Crusader: one icon that turns green while both weapons' Holy Strength is up.
-- The game won't tell us how many are up in combat, so it draws up to two
-- Holy Strength icons side by side inside a window only one icon wide.
-- The second icon is out of sight; the only part of it that shows is a green
-- tint it carries one icon to its left, which lands on the first icon. So the
-- icon goes green exactly while a second Holy Strength is up.
---------------------------------------------------------------------------
local EDGE_X, EDGE_Y = 8, 7                       -- the icon frame art reaches this far past the icon
local CRUSADER_GAP = 2 * EDGE_X                   -- keeps the hidden second icon's frame art out of the window
local GREEN = { 0.25, 1, 0.35 }
local crusaderClip

local function InitCrusaderIcon(button)
    InitIcon(button)
    local tint = CreateFrame("Frame", nil, button)
    tint:SetSize(SIZE, SIZE)
    tint:SetPoint("RIGHT", button, "LEFT", -CRUSADER_GAP, 0)   -- over the icon before this one
    tint:SetFrameLevel(button:GetFrameLevel() + 20)
    local wash = tint:CreateTexture(nil, "ARTWORK")
    wash:SetAllPoints()
    wash:SetColorTexture(GREEN[1], GREEN[2], GREEN[3], 0.45)
    local mask = tint:CreateMaskTexture()
    mask:SetAtlas(CDM_MASK)
    mask:SetAllPoints(wash)
    wash:AddMaskTexture(mask)
    local frameArt = tint:CreateTexture(nil, "OVERLAY")
    frameArt:SetAtlas(CDM_OVERLAY)
    frameArt:SetPoint("TOPLEFT", -EDGE_X, EDGE_Y)
    frameArt:SetPoint("BOTTOMRIGHT", EDGE_X, -EDGE_Y)
    frameArt:SetVertexColor(GREEN[1], GREEN[2], GREEN[3])
end

local function CreateCrusader()
    -- the one-icon window (with room for the icon's frame art); it can sit
    -- after the other buffs because it opts in to following their size
    local ok, clip = pcall(CreateFrame, "Frame", nil, UIParent, "DisableUntrustedLayoutScriptsTemplate")
    if not ok then return end
    clip:SetSize(SIZE + 2 * EDGE_X, SIZE + 2 * EDGE_Y)
    clip:SetClipsChildren(true)
    clip:SetFrameStrata("MEDIUM")
    local made, box = pcall(CreateFrame, "AuraContainer", "ThickAsThievesCombatCrusader", clip, "CustomAuraContainerTemplate")
    if not made or not box then return end
    box:SetPoint("TOPLEFT", EDGE_X, -EDGE_Y)
    box:SetUnit("player")
    local added = pcall(box.AddAuraGroup, box, "auras", "HELPFUL", {
        maxFrameCount = 2,
        initializeFrame = InitCrusaderIcon,
        candidateFilters = { includeSpellIDs = IDsFor("crusader") },
        layout = { elementSpacing = CRUSADER_GAP },
        -- the longest-lasting one shows, so its timer is how long you have any
        sortMethod = AuraContainerSortMethod.ExpirationOnly,
        sortDirection = AuraContainerSortDirection.Reverse,
    })
    if not added then return end
    box:SetEnabled(true)
    boxes.crusader, crusaderClip = box, clip
end

local function CreateContainers()
    boxes.player = NewContainer("player", "ThickAsThievesCombatBuffs", "HELPFUL")
    boxes.target = boxes.player and NewContainer("target", "ThickAsThievesCombatBleeds", "HARMFUL|PLAYER")
    auraAPI = boxes.target ~= nil
    if auraAPI then CreateCrusader() end
end

-- Where each side sits: beside the Tracked Buffs (buffs and procs to the
-- right, bleeds to the left), moved by the offset you dragged it to.
-- Without the Cooldown Manager they sit below the middle of the screen.
-- The bleeds side is anchored by its right edge, so its icons grow leftward.
local SIDES = {
    player = { point = "LEFT",  rel = "RIGHT", x = SPACING,  fallback = 4 },
    target = { point = "RIGHT", rel = "LEFT",  x = -SPACING, fallback = -4 },
}

local function Anchor(frame, unit, scale)
    local side, off, v = SIDES[unit], DB.offsets[unit], Viewer()
    frame:SetScale(scale)
    frame:ClearAllPoints()
    if v then
        frame:SetPoint(side.point, v, side.rel, side.x + off.x, off.y)
    else
        frame:SetPoint(side.point, UIParent, "CENTER", side.fallback + off.x, -180 + off.y)
    end
end

local function IconScale()
    local v = Viewer()
    local s = v and v.iconScale
    return (not issecret(s) and type(s) == "number" and s > 0) and s or 1
end

local previews = {}                               -- unit -> sample icons shown while testing

local function PlaceIcons()
    local scale = IconScale()
    for unit, box in pairs(boxes) do
        if unit ~= "crusader" then Anchor(box, unit, scale) end
    end
    -- Crusader follows the other buffs and procs
    if crusaderClip and boxes.player then
        crusaderClip:SetScale(scale)
        crusaderClip:ClearAllPoints()
        crusaderClip:SetPoint("LEFT", boxes.player, "RIGHT", SPACING - EDGE_X, 0)
    end
    for unit, p in pairs(previews) do Anchor(p, unit, scale) end
end

-- Shown whenever they're turned on (safe in combat: these aren't secure frames).
local function UpdateShown()
    if not auraAPI then return end
    local show = isRogue and DB.extras
    for _, box in pairs(boxes) do box:SetShown(show and true or false) end
    if crusaderClip then crusaderClip:SetShown(show and true or false) end
end

---------------------------------------------------------------------------
-- Test: sample icons where the real ones will sit. Drag them to move that
-- side; right-click to put it back. Ends when combat starts.
---------------------------------------------------------------------------
local SAMPLES = {
    player = { 1329328, 5171, 20007 },            -- Venom, Slice and Dice, Holy Strength (two up: green)
    target = { 11275, 11290 },                    -- Rupture, Garrote
}
local testing = false

local function SampleIcon(parent, spellID)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetSize(SIZE, SIZE)
    local tex = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(spellID)
    icon:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark")
    local mask = parent:CreateMaskTexture()
    mask:SetAtlas(CDM_MASK)
    mask:SetAllPoints(icon)
    icon:AddMaskTexture(mask)
    local overlay = parent:CreateTexture(nil, "OVERLAY")
    overlay:SetAtlas(CDM_OVERLAY)
    overlay:SetPoint("TOPLEFT", icon, -8, 7)
    overlay:SetPoint("BOTTOMRIGHT", icon, 8, -7)
    return icon
end

local function CreatePreview(unit)
    local ids = SAMPLES[unit]
    local p = CreateFrame("Frame", nil, UIParent)
    p:SetFrameStrata("HIGH")
    p:SetSize(#ids * SIZE + (#ids - 1) * SPACING, SIZE)
    for i, id in ipairs(ids) do
        local icon = SampleIcon(p, id)
        icon:SetPoint("LEFT", (i - 1) * (SIZE + SPACING), 0)
        if id == 20007 then
            local wash = p:CreateTexture(nil, "OVERLAY")
            wash:SetAllPoints(icon)
            wash:SetColorTexture(GREEN[1], GREEN[2], GREEN[3], 0.45)
        end
    end
    -- a faint highlight so it reads as "being placed"
    local glow = p:CreateTexture(nil, "BACKGROUND")
    glow:SetColorTexture(C.rogue[1], C.rogue[2], C.rogue[3], 0.12)
    glow:SetPoint("TOPLEFT", -4, 4)
    glow:SetPoint("BOTTOMRIGHT", 4, -4)
    p:EnableMouse(true)
    p:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        local off = DB.offsets[unit]
        local cx, cy = GetCursorPosition()
        local sx, sy, ox, oy = cx, cy, off.x, off.y
        GameTooltip:Hide()
        self:SetScript("OnUpdate", function(frame)
            local x, y = GetCursorPosition()
            local s = frame:GetEffectiveScale()
            off.x = math.floor(ox + (x - sx) / s + 0.5)
            off.y = math.floor(oy + (y - sy) / s + 0.5)
            PlaceIcons()
        end)
    end)
    p:SetScript("OnMouseUp", function(self, button)
        self:SetScript("OnUpdate", nil)
        if button == "RightButton" then
            DB.offsets[unit].x, DB.offsets[unit].y = 0, 0
            PlaceIcons()
        end
    end)
    p:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(unit == "player" and "Buffs and procs" or "Bleeds on your target")
        GameTooltip:AddLine("Drag to move. Right-click to reset.", 1, 1, 1)
        GameTooltip:Show()
    end)
    p:SetScript("OnLeave", GameTooltip_Hide)
    p:Hide()
    return p
end

local function SetTesting(on)
    if on and InCombatLockdown() then return end
    testing = on and true or false
    if testing and not next(previews) then
        previews.player = CreatePreview("player")
        previews.target = CreatePreview("target")
    end
    PlaceIcons()
    for _, p in pairs(previews) do p:SetShown(testing) end
    TAT.UpdateWindow()
end

-- Give the game the current spell lists and place the icons. Waits for
-- combat to end if needed.
function Layout()
    if InCombatLockdown() then pending = true return end
    pending = false
    if auraAPI then
        for unit, box in pairs(boxes) do
            local ids = IDsFor(unit)
            pcall(box.SetAuraGroupCandidateFilters, box, "auras", { includeSpellIDs = ids })
            pcall(box.SetAuraGroupEnabled, box, "auras", next(ids) ~= nil)
        end
        PlaceIcons()
        UpdateShown()
    end
    BuildCurve()
    if DB.colorEnergy then ColorEnergy() else RestoreEnergyColor() end
end

local viewerHooked = false
local function HookViewer()
    local v = Viewer()
    if viewerHooked or not v then return end
    -- its size setting (Edit Mode) changes iconScale; follow it
    if v.RefreshLayout then
        hooksecurefunc(v, "RefreshLayout", function()
            if InCombatLockdown() then pending = true else PlaceIcons() end
        end)
    end
    viewerHooked = true
end

---------------------------------------------------------------------------
-- Learning spell IDs by name (out of combat, while auras can be read)
---------------------------------------------------------------------------
-- Lower-case aura name -> { key, custom entry or nil }. Lower case because
-- chat commands reach us lower-cased ("/tat combat add juju flurry").
local function TrackedNames()
    local names = {}
    for _, t in ipairs(TIMERS) do names[AuraName(t):lower()] = { key = t.key } end
    for _, p in ipairs(PROCS) do names[AuraName(p):lower()] = { key = p.key } end
    for _, c in ipairs(DB.custom) do names[AuraName(c):lower()] = { key = CustomKey(c), custom = c } end
    return names
end

local function Learn(unit, filter)
    if not CanReadAuras() or not UnitExists(unit) then return false end
    local names, changed = TrackedNames(), false
    for i = 1, 40 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, filter)
        if not ok or not aura then break end
        local name, id = aura.name, aura.spellId
        if not issecret(name) and not issecret(id) and name and id and names[name:lower()] then
            local found = names[name:lower()]
            DB.learned[found.key] = DB.learned[found.key] or {}
            if not DB.learned[found.key][id] then
                DB.learned[found.key][id] = true
                changed = true
                TAT.Debug(MODULE, "learned", name, id)
            end
            -- a buff you added by name: show it with the game's capitals
            if found.custom and not tonumber(found.custom.text) then found.custom.text = name end
        end
    end
    return changed
end

local function LearnAll()
    local a = Learn("player", "HELPFUL")
    local b = Learn("target", "HARMFUL|PLAYER")
    if a or b then Layout() end
end

---------------------------------------------------------------------------
-- Combat tab
---------------------------------------------------------------------------
local PAGE_W = UI.PAGE_W
local checks, customRows, bandRows = {}, {}, {}
local addBox, addColor, testButton
local smartSwatches, smartSteppers = {}, {}
local lower, combatPage, groupY                   -- the group under the energy settings
local smartGroup, bandsGroup, smartHeight         -- smart colors, or your own levels

-- A setting changed: the bar's colors update at once, even in combat (Layout
-- waits for combat to end before touching the icons).
local function Changed()
    BuildCurve()
    if DB.colorEnergy then ColorEnergy() else RestoreEnergyColor() end
    Layout()
    TAT.UpdateWindow()
end

local function Check(page, def, x, y)
    local cb = UI.Check(page, def, x, y)
    checks[#checks + 1] = cb
    return cb
end

-- A text box with placeholder text while it's empty.
local function TextBox(parent, width)
    local box = UI.TextBox(parent, width)
    local hint = box:CreateFontString(nil, "ARTWORK", UI.FONT_HINT)
    hint:SetPoint("LEFT", 8, 0)
    box.hint = hint
    box:HookScript("OnTextChanged", function(self) hint:SetShown(self:GetText() == "") end)
    return box
end

-- A color swatch like the game's own (chat colors): click for the color picker.
local function Swatch(parent, get, set, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(18, 18)
    local frame = b:CreateTexture(nil, "BACKGROUND")
    frame:SetTexture("Interface\\ChatFrame\\ChatFrameColorSwatch")
    frame:SetAllPoints()
    local fill = b:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 3, -3)
    fill:SetPoint("BOTTOMRIGHT", -3, 3)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    function b:Refresh()
        local c = get()
        if c then fill:SetColorTexture(c[1], c[2], c[3]) end
    end
    b:SetScript("OnClick", function()
        local c, old = get(), { unpack(get()) }
        local function Apply(r, g, bl) set({ r, g, bl }); b:Refresh() end
        ColorPickerFrame:SetupColorPickerAndShow({
            r = c[1], g = c[2], b = c[3], hasOpacity = false,
            swatchFunc = function() Apply(ColorPickerFrame:GetColorRGB()) end,
            cancelFunc = function() Apply(old[1], old[2], old[3]) end,
        })
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(COLOR or "Color")
        GameTooltip:AddLine(tip or "The bar's color from this energy up.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    return b
end

local function AddCustom(text)
    text = strtrim(text or "")
    if text == "" then return end
    if #DB.custom >= MAX_CUSTOM then
        TAT.Msg(("You can add up to %d buffs. Remove one first."):format(MAX_CUSTOM), MODULE)
        return
    end
    for _, c in ipairs(DB.custom) do
        if c.text:lower() == text:lower() then return end
    end
    DB.custom[#DB.custom + 1] = { text = text, on = true }
    if not tonumber(text) and not KnownSpellID(text) then
        TAT.Msg(("Added %s. It shows once it has been up out of combat once, so its spell ID can be learned. Or add its spell ID instead."):format(text), MODULE)
    end
    LearnAll()
    Changed()
end

local function RemoveCustom(index)
    local c = table.remove(DB.custom, index)
    if c then DB.learned[CustomKey(c)] = nil end
    Changed()
end

-- The tab is laid out on a grid: every row the same height, two columns
-- (each control right-aligned in its half) or three for lists of checkboxes.
local R = 28                                      -- row height
local COL2 = { 16, 252 }                          -- left edges of the two columns
local COL3 = { 16, 168, 320 }                     -- left edges of the three columns
local STEP_RIGHT = { 228, PAGE_W - 12 }           -- right edge of a stepper in each column

-- "Label ........ [-] 4s [+]" in one of the two columns.
local function StepperCell(parent, col, y, label, get, set, step, min, max, fmt)
    UI.Label(parent, label, COL2[col], y - 1)
    local st = UI.Stepper(parent, STEP_RIGHT[col], y - 1, get, set, step, min, max, fmt)
    smartSteppers[#smartSteppers + 1] = st
    return st
end

-- A color swatch with its name, in one of the two columns.
local function SwatchCell(parent, col, y, label, get, set, tip)
    local sw = Swatch(parent, get, set, tip)
    sw:SetPoint("TOPLEFT", COL2[col] + 2, y)
    sw.label = UI.Label(parent, label, COL2[col] + 30, y - 1)
    smartSwatches[#smartSwatches + 1] = sw
    return sw
end

local intro, introNote, body                     -- the opening note, and everything under it
local resetColors
local wordCheck

local function BuildTab(page)
    local W = PAGE_W
    if not isRogue then
        UI.Label(page, "The combat options are for rogues.", 16, -14, UI.FONT_SMALL):SetTextColor(0.61, 0.56, 0.45)
        return
    end
    page.tatCards = page.tatCards or {}           -- the sections below sit on `body`, but belong to the page

    -- A note on what this tab is for, until you close it.
    intro = CreateFrame("Frame", nil, page)
    intro:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -8)
    intro:SetSize(W, 30)
    introNote = UI.Label(intro, "Your energy bar turns orange when you should spend before you waste energy, and green when to press Shank; "
        .. "hover a color below to see what it means. It colors the game's Personal Resource Display, "
        .. "so turn that on in Edit Mode.", 16, 0, UI.FONT_HINT)
    introNote:SetWidth(W - 60)
    introNote:SetWordWrap(true)
    local close = UI.RemoveButton(intro, function() DB.introDone = true; TAT.UpdateWindow() end, "Close")
    close:SetPoint("TOPRIGHT", intro, "TOPRIGHT", -16, 2)
    body = CreateFrame("Frame", nil, page)
    body:SetPoint("TOPLEFT", page, "TOPLEFT", 0, 0)
    body:SetSize(W, 1)
    local page = body                             -- luacheck: ignore (shadows on purpose)

    -- Energy bar ---------------------------------------------------------
    local y = UI.Header(page, "Energy Bar", -10, W)
    Check(page, { label = "Color the Energy Bar",
        tooltip = "Colors the energy bar of the game's Personal Resource Display. Turn the display on in Edit Mode.",
        get = function() return DB.colorEnergy end, set = function(v) DB.colorEnergy = v; Changed() end }, 16, y)
    y = y - R
    Check(page, { label = "Smart Colors",
        tooltip = function(tt)
            tt:AddLine("Smart Colors")
            tt:AddLine("Shank: Shank is ready and pressing it won't overcap.", 1, 1, 1, true)
            tt:AddLine("Spend: you're near the cap and would waste energy if you don't press something now.", 1, 1, 1, true)
            tt:AddLine("Build: nothing else applies, so spend freely.", 1, 1, 1, true)
            tt:AddLine("Off: your own energy levels instead.", 0.6, 0.6, 0.6, true)
            tt:AddLine(" ")
            if smart.id.shank then
                tt:AddLine(("Shank: %d energy back, %g sec cooldown"):format(ShankGain(), TRACK.shank.cd), 0.6, 0.6, 0.6)
            end
        end,
        get = function() return DB.smart end, set = function(v) DB.smart = v; Changed() end }, 16, y)
    wordCheck = Check(page, { label = "Label the Bar",
        tooltip = "Writes Shank or Spend on the energy bar while it shows that color.",
        get = function() return DB.stateText end,
        set = function(v) DB.stateText = v; if not v then HideWords() end; Changed() end }, COL2[2], y)
    addColor = UI.Button(page, "Add Color", 110, function()
        local bands = SortedBands()
        local top = bands[#bands].at
        if #bands >= MAX_BANDS or top + STEP > MAX_AT then return end
        bands[#bands + 1] = { at = math.min(top + 20, MAX_AT), color = { 0.4, 0.8, 1 } }
        Changed()
    end, "Adds a color for a higher energy level.")
    addColor:SetPoint("TOPRIGHT", page, "TOPLEFT", W - 12, y + 3)
    y = y - R
    groupY = y
    combatPage = page

    -- With smart colors: the three colors and the leeway.
    smartGroup = CreateFrame("Frame", nil, page)
    smartGroup:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
    smartGroup:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, y)
    smartGroup:SetHeight(1)
    local g, gy = smartGroup, 0
    SwatchCell(g, 1, gy, "Build", function() return DB.normalColor end,
        function(c) DB.normalColor = c; Changed() end, "Nothing else applies: spend freely.")
    SwatchCell(g, 2, gy, "Spend", function() return DB.spendColor end,
        function(c) DB.spendColor = c; Changed() end, "Near the cap: press something now.")
    gy = gy - R
    SwatchCell(g, 1, gy, "Shank", function() return DB.shankColor end,
        function(c) DB.shankColor = c; Changed() end, "Shank is ready and pressing it won't overcap.")
    StepperCell(g, 2, gy, "Leeway (Energy)",
        function() return DB.leeway end, function(v) DB.leeway = v; Changed() end,
        1, 0, 10)
    gy = gy - R
    resetColors = UI.Button(g, "Reset Colors", 120, function()
        for _, key in ipairs({ "normalColor", "spendColor", "shankColor" }) do
            DB[key] = CopyTable(DEFAULTS[key])
        end
        Changed()
    end, "Puts the smart colors back to their defaults.")
    resetColors:SetPoint("TOPRIGHT", g, "TOPLEFT", W - 12, gy + 3)
    gy = gy - R
    smartHeight = -gy

    -- Without: your own energy levels, one row per color, lowest first:
    -- swatch, name, [- 35 +], remove.
    bandsGroup = CreateFrame("Frame", nil, page)
    bandsGroup:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
    bandsGroup:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, y)
    bandsGroup:SetHeight(1)
    g = bandsGroup
    for i = 1, MAX_BANDS do
        local ry = -(i - 1) * R
        local r = {}
        local function band() return SortedBands()[i] end
        r.swatch = Swatch(g, function() return band() and band().color end,
            function(c) if band() then band().color = c; Changed() end end)
        r.swatch:SetPoint("TOPLEFT", COL2[1] + 2, ry)
        r.label = UI.Label(g, nil, COL2[1] + 30, ry - 1)
        -- each level stays between its neighbours, so the rows never swap
        r.stepper = UI.Stepper(g, STEP_RIGHT[1], ry - 1,
            function() return band() and band().at or 0 end,
            function(v)
                local bands = SortedBands()
                if not bands[i] or i == 1 then return end
                local low = bands[i - 1].at + STEP
                local high = bands[i + 1] and bands[i + 1].at - STEP or MAX_AT
                bands[i].at = math.max(low, math.min(high, v))
                Changed()
            end, STEP, STEP, MAX_AT)
        r.remove = UI.RemoveButton(g, function()
            if band() and i > 1 then table.remove(DB.bands, i) end
            Changed()
        end, "Remove this color")
        r.remove:SetPoint("LEFT", g, "TOPLEFT", STEP_RIGHT[1] + 12, ry - 8)
        bandRows[i] = r
    end

    -- Everything below sits in one group placed right after whichever of
    -- the two is showing, so there's never a gap.
    lower = CreateFrame("Frame", nil, page)
    lower:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y - smartHeight)
    lower:SetWidth(W)                            -- (anchoring its RIGHT would tie it to the page's middle)
    lower:SetHeight(1)
    local page = lower                            -- luacheck: ignore (shadows on purpose)
    y = 0

    -- Buff and proc icons -------------------------------------------------
    y = UI.Header(page, "Buff and Proc Icons", y, W)
    Check(page, { label = "Show Buff and Proc Icons",
        tooltip = "Icons beside the game's Cooldown Manager for buffs it doesn't track: procs and buffs to the right of its Tracked Buffs, your bleeds on the target to the left.",
        get = function() return DB.extras end, set = function(v) DB.extras = v; Changed() end }, 16, y)
    testButton = UI.Button(page, "Test", 110, function() SetTesting(not testing) end,
        "Shows sample icons where the buff and proc icons sit. Drag them to move them; right-click to reset.")
    testButton:SetPoint("TOPRIGHT", page, "TOPLEFT", W - 12, y + 3)
    y = y - R
    local items = {}
    for _, t in ipairs(TIMERS) do items[#items + 1] = { entry = t, tbl = "timers" } end
    for _, p in ipairs(PROCS) do items[#items + 1] = { entry = p, tbl = "procs" } end
    for i, it in ipairs(items) do
        local e = it.entry
        local col, line = (i - 1) % 3 + 1, math.floor((i - 1) / 3)
        local tip
        if it.tbl == "procs" then
            tip = ("Shows while %s is up."):format(e.aura or e.title)
        elseif e.unit == "target" then
            tip = ("Shows while your %s is on your target."):format(e.title)
        else
            tip = ("Shows while %s is up."):format(e.title)
        end
        if e.key == "venom" then
            tip = tip .. "\n\nVenom's buff is learned the first time it's still up when a fight ends."
        elseif e.key == "crusader" then
            tip = tip .. " Turns green while both weapons' Holy Strength is up."
        end
        Check(page, { label = e.title, tooltip = tip, icon = function() return EntryIcon(e) end,
            get = function() return DB[it.tbl][e.key] end,
            set = function(v) DB[it.tbl][e.key] = v; Changed() end }, COL3[col], y - line * R)
    end
    y = y - 2 * R
    local common = MenuUtil and MenuUtil.CreateContextMenu
    addBox = TextBox(page, W - 12 - 110 - 12 - 22 - (common and 92 or 0))
    addBox:SetPoint("TOPLEFT", 22, y)
    addBox.hint:SetText("Another buff: name or spell ID")
    addBox:SetScript("OnEnterPressed", function(self)
        AddCustom(self:GetText()); self:SetText(""); self:ClearFocus()
    end)
    local add = UI.Button(page, "Add Buff", 110, function()
        AddCustom(addBox:GetText()); addBox:SetText(""); addBox:ClearFocus()
    end, "Shows an icon beside the Cooldown Manager while this buff is up, like a trinket, a potion or an enchant's proc.")
    add:SetPoint("TOPRIGHT", page, "TOPLEFT", W - 12, y)
    if common then
        -- a few buffs rogues often want, one click each
        local pick = UI.Button(page, "Common", 80, function(self)
            MenuUtil.CreateContextMenu(self, function(_, root)
                root:CreateTitle("Common Buffs")
                for _, name in ipairs(COMMON_BUFFS) do
                    local have = false
                    for _, cu in ipairs(DB.custom) do
                        if cu.text:lower() == name:lower() then have = true end
                    end
                    local b = root:CreateButton(name, function() AddCustom(name) end)
                    if have or #DB.custom >= MAX_CUSTOM then b:SetEnabled(false) end
                end
            end)
        end, "Pick from buffs rogues often track: trinkets, Juju Flurry, racials.")
        pick:SetPoint("TOPRIGHT", add, "TOPLEFT", -12, 0)
    end
    y = y - R - 4
    for i = 1, MAX_CUSTOM do
        local col, line = (i - 1) % 2 + 1, math.floor((i - 1) / 2)
        local cb = Check(page, { label = "",
            icon = function() return DB.custom[i] and EntryIcon(DB.custom[i]) end,
            get = function() return DB.custom[i] and DB.custom[i].on end,
            set = function(v) if DB.custom[i] then DB.custom[i].on = v; Changed() end end }, COL2[col], y - line * R)
        local remove = UI.RemoveButton(page, function() RemoveCustom(i) end, REMOVE or "Remove")
        customRows[i] = { check = cb, remove = remove }
    end
end

local function UpdateTab()
    if not DB or not isRogue then return end
    for _, cb in ipairs(checks) do cb:Refresh() end
    for i, r in ipairs(customRows) do
        local c = DB.custom[i]
        r.check:SetShown(c ~= nil)
        r.remove:SetShown(c ~= nil)
        if c then
            local name = AuraName(c)
            -- gray until its spell ID is known (it shows once it's been up out of combat)
            r.check.Text:SetText(HasIDs(c) and name or ("|cff808080" .. name .. "|r"))
            r.check:SetHitRectInsets(0, -(r.check.Text:GetStringWidth() + 6 + 24), 0, 0)
            r.remove:ClearAllPoints()
            r.remove:SetPoint("LEFT", r.check.Text, "RIGHT", 6, 0)
        end
    end
    local bands = SortedBands()
    for i, r in ipairs(bandRows) do
        local on = bands[i] ~= nil
        r.swatch:SetShown(on)
        r.label:SetShown(on)
        for _, part in ipairs(r.stepper.parts) do part:SetShown(on and i > 1) end
        r.remove:SetShown(on and i > 1)
        if on then
            r.swatch:Refresh()
            r.stepper:Refresh()
            if i > 1 then
                r.label:SetText("From Energy")
            elseif bands[2] then
                r.label:SetText(("Below %d Energy"):format(bands[2].at))
            else
                r.label:SetText("Any Energy")
            end
        end
    end
    for _, sw in ipairs(smartSwatches) do sw:Refresh() end
    for _, st in ipairs(smartSteppers) do st:Refresh() end
    -- the opening note, until it's closed: everything else sits under it
    local noteOn = not DB.introDone
    intro:SetShown(noteOn)
    local noteH = noteOn and math.ceil(introNote:GetStringHeight() or 26) + 6 or 0
    intro:SetHeight(math.max(1, noteH))
    body:SetPoint("TOPLEFT", combatPage:GetParent(), "TOPLEFT", 0, -noteH)
    -- smart colors, or your own levels: show one, and put the rest after it
    wordCheck:SetShown(DB.smart)
    smartGroup:SetShown(DB.smart)
    bandsGroup:SetShown(not DB.smart)
    addColor:SetShown(not DB.smart)
    local used = DB.smart and smartHeight or #bands * R
    lower:SetPoint("TOPLEFT", combatPage, "TOPLEFT", 0, groupY - used)
    local canAdd = #bands < MAX_BANDS and bands[#bands].at + STEP <= MAX_AT
    addColor:SetEnabled(canAdd)
    addColor:SetAlpha(canAdd and 1 or 0.4)

    testButton:SetText(testing and "Stop Test" or "Test")
end

---------------------------------------------------------------------------
-- Events and registration
---------------------------------------------------------------------------
local ready = false
local function Setup()
    if ready or not isRogue then return end
    ready = true
    CreateContainers()
    HookViewer()
    HookPRD()
    ResolveSpells()
    SyncSmart()
    LearnAll()
    Layout()
    -- Time passes even when energy doesn't change (at the cap), so repaint on
    -- a timer too: 4 times a second in combat (cheap: no game lookups, just
    -- the color), once a second out of combat, when it also reads the real
    -- cooldowns and timers. Nothing runs while the bar is hidden or off.
    local tick = 0
    C_Timer.NewTicker(0.25, function()
        if not DB.colorEnergy then return end
        local frame = PRD()
        if not (frame and frame:IsVisible()) then return end
        if UnitAffectingCombat("player") then
            ColorEnergy()
        else
            tick = tick + 1
            if tick % 4 == 0 then SyncSmart(); ColorEnergy() end
        end
    end)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:SetScript("OnEvent", function(self, event, arg1, arg2, arg3)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON then
            ThickAsThieves_CombatDB = ThickAsThieves_CombatDB or {}
            DB = TAT.SetupDB(ThickAsThieves_CombatDB, DB_VERSION, MIGRATIONS, DEFAULTS)
            for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED",
                "PLAYER_REGEN_ENABLED", "PLAYER_TARGET_CHANGED", "SPELLS_CHANGED", "ADDON_RESTRICTION_STATE_CHANGED",
                "CHARACTER_POINTS_CHANGED", "PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED" }) do
                pcall(self.RegisterEvent, self, e)
            end
            -- unit events only for the units we care about, so other players,
            -- party members and nameplates don't wake this up
            for _, e in ipairs({ "UNIT_SPELLCAST_SUCCEEDED", "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }) do
                pcall(self.RegisterUnitEvent, self, e, "player")
            end
            pcall(self.RegisterUnitEvent, self, "UNIT_AURA", "player", "target")
        elseif ready then
            -- the game's displays can load after us
            HookViewer()
            HookPRD()
            if not InCombatLockdown() then Layout() end
        end
        return
    end
    if event == "PLAYER_LOGIN" then
        isRogue = select(2, UnitClass("player")) == "ROGUE"
        if not InCombatLockdown() then Setup() end
        return
    end
    if not ready then
        if event == "PLAYER_REGEN_ENABLED" then Setup() end      -- logged in during a fight
        return
    end
    if issecret(arg1) or issecret(arg2) then
        if event == "UNIT_POWER_FREQUENT" then lastPowerAt = GetTime(); ColorEnergy() end  -- can't tell whose: paint anyway
        return
    end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        OnCast(arg3)
        ColorEnergy()
    elseif event == "UNIT_POWER_FREQUENT" then
        if arg1 == "player" and (arg2 == "ENERGY" or arg2 == nil) then lastPowerAt = GetTime(); ColorEnergy() end
        -- with Boot Knife, Shank waits for 3 combo points or fewer
        if arg1 == "player" and arg2 == "COMBO_POINTS" and smart.bootKnife then ColorEnergy() end
    elseif event == "UNIT_MAXPOWER" or event == "UNIT_DISPLAYPOWER" then
        if arg1 == "player" then BuildCurve(); ColorEnergy() end
    elseif event == "PLAYER_TARGET_CHANGED" then
        if boxes.target then pcall(boxes.target.UpdateAllAuras, boxes.target) end
        LearnAll()
        if not UnitAffectingCombat("player") then SyncSmart() end
        ColorEnergy()
    elseif event == "PLAYER_REGEN_DISABLED" then
        if testing then SetTesting(false) end
    elseif event == "PLAYER_REGEN_ENABLED" or event == "ADDON_RESTRICTION_STATE_CHANGED" then
        -- auras can be read again (a moment after combat ends, if not at once)
        LearnAll()
        C_Timer.After(1, LearnAll)
        if pending then Layout() end
    elseif event == "UNIT_AURA" then
        -- in combat this event carries hidden values: don't even look
        if not CanReadAuras() then return end
        if (arg1 == "player" or arg1 == "target") and Learn(arg1, arg1 == "player" and "HELPFUL" or "HARMFUL|PLAYER") then
            Layout()
        end
    elseif event == "CHARACTER_POINTS_CHANGED" or event == "PLAYER_TALENT_UPDATE" or event == "TRAIT_CONFIG_UPDATED" then
        ForgetCooldowns()
        ResolveSpells()
        BuildCurve()
    elseif event == "SPELLS_CHANGED" or event == "PLAYER_ENTERING_WORLD" then
        ResolveSpells()
        HookViewer()
        HookPRD()
        Layout()
    end
end)

local function RunCommand(args)
    args = strtrim(args or "")
    local word, rest = args:match("^(%S*)%s*(.-)$")
    word = (word or ""):lower()
    if not isRogue then TAT.Msg("The combat options are for rogues.", MODULE) return end
    if word == "" then
        TAT.OpenWindow("combat")
    elseif word == "test" then
        SetTesting(not testing)
    elseif word == "add" then
        AddCustom(rest)
    elseif word == "remove" then
        for i, c in ipairs(DB.custom) do
            if c.text:lower() == rest:lower() then RemoveCustom(i) return end
        end
        TAT.Msg(("%s isn't in your list."):format(rest), MODULE)
    else
        TAT.Msg("Unknown command. Type /tat help to see all commands.")
    end
end

-- The suite's Status tab: a button to preview the buff and proc icons.
local function StatusActions()
    if not DB or not isRogue or not DB.extras then return nil end
    return { { text = testing and "Stop Test" or "Test Icons", onClick = function() SetTesting(not testing) end,
               tooltip = "Shows sample icons where the buff and proc icons sit, so you can drag them into place." } }
end

TAT.RegisterModule("combat", {
    actions = StatusActions,
    title = MODULE,
    order = 30,
    icon = "Interface\\Icons\\Ability_Rogue_SliceDice",
    description = "Energy bar colors and extra buff icons.",
    tabs = {
        { key = "combat", title = MODULE, build = function(page) BuildTab(page) end, update = UpdateTab,
          dynamic = true },                       -- fine-tuning and the note change its height
    },
    settings = {
        { label = "Color the Energy Bar", tooltip = "Colors the Personal Resource Display's energy bar by how much energy you have. Set the colors on the Combat tab (/tat combat).",
          get = function() return DB.colorEnergy end, set = function(v) DB.colorEnergy = v; Changed() end },
        { label = "Show Buff and Proc Icons", tooltip = "Procs, and buffs the Cooldown Manager doesn't track. Pick them on the Combat tab.",
          get = function() return DB.extras end, set = function(v) DB.extras = v; Changed() end },
    },
    commands = {
        { word = "combat", usage = "/tat combat", help = "Open the Combat tab",
          run = function(args) RunCommand(args) end },
        { word = "combat test", usage = "/tat combat test", help = "Show sample buff and proc icons to see and move where they sit",
          run = function() RunCommand("test") end },
        { word = "combat add", usage = "/tat combat add <buff>", help = "Show an icon for a buff beside the Cooldown Manager (name or spell ID)",
          run = function(args) RunCommand("add " .. args) end },
        { word = "combat remove", usage = "/tat combat remove <buff>", help = "Stop showing a buff you added",
          run = function(args) RunCommand("remove " .. args) end },
    },
})
