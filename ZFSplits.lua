-- ZF Splits: speedrun split timer + autosplitter for the Zul'Farrak gold farm.
-- Route: Theka the Martyr -> Antu'sul -> Witch Doctor Zum'rah -> Chief Ukorz Sandscalp
--        -> Hydromancer Velratha -> Gahz'rilla
-- Optional rare elites: Zerillis, Dustwraith, Sandarr Dunereaver. Each combination of
-- rares killed (and the order they died in) is its own run category with its own PB.

local ADDON_NAME = ...
local VERSION = "1.2.2"
local DATA_VERSION = 2   -- 2: Hydromancer Velratha added as split 5, Gahz'rilla moved to 6
local ZF_INSTANCE_ID = 209   -- Zul'Farrak instance map ID (8th return of GetInstanceInfo)
local MAX_RUNS = 500
local NO_RARES = "No rares"

---------------------------------------------------------------------------
-- Route definition
--   match: lowercase letters-only fragment used to match unit / encounter names
--   npc:   creature ID
---------------------------------------------------------------------------
local BOSSES = {
    { name = "Theka the Martyr",      match = "theka",     npc = 7272 },
    { name = "Antu'sul",              match = "antusul",   npc = 8127 },
    { name = "Witch Doctor Zum'rah",  match = "zumrah",    npc = 7271 },
    { name = "Chief Ukorz Sandscalp", match = "ukorz",     npc = 7267 },
    { name = "Hydromancer Velratha",  match = "velratha",  npc = 7795 },
    { name = "Gahz'rilla",            match = "gahzrilla", npc = 7273 },
}
local NUM = #BOSSES

local RARE_KEYS = { "zerillis", "dustwraith", "sandarr" }
local RARES = {
    zerillis   = { name = "Zerillis",           short = "Zerillis",   match = "zerillis",   npc = 10082, order = 1 },
    dustwraith = { name = "Dustwraith",         short = "Dustwraith", match = "dustwraith", npc = 10081, order = 2 },
    sandarr    = { name = "Sandarr Dunereaver", short = "Sandarr",    match = "sandarr",    npc = 10080, order = 3 },
}
-- Rares that can still be up after Gahz'rilla dies.
local POST_GAHZ = { "dustwraith", "sandarr" }

-- Lookup tables: npc ID -> info, and name fragments -> info
local NPCS, NAME_MATCH = {}, {}
for i, b in ipairs(BOSSES) do
    local info = { kind = "boss", index = i, match = b.match }
    NPCS[b.npc] = info
    table.insert(NAME_MATCH, info)
end
for _, k in ipairs(RARE_KEYS) do
    local info = { kind = "rare", key = k, match = RARES[k].match }
    NPCS[RARES[k].npc] = info
    table.insert(NAME_MATCH, info)
end

---------------------------------------------------------------------------
-- Saved variables
---------------------------------------------------------------------------
local DEFAULTS = {
    point = { "CENTER", "CENTER", 0, 150 },
    locked = false,
    autoStart = true,
    startOnPull = false,
    autoSave = true,
    rareAlert = true,
    scale = 1,
    hidden = false,
    histMode = "category",
    runs = {},
    encounterMap = {},
}

local function DeepCopy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = DeepCopy(x) end
    return t
end

local function ApplyDefaults(t, d)
    for k, v in pairs(d) do
        if t[k] == nil then t[k] = DeepCopy(v) end
    end
end

local db
local state = "idle"        -- idle | running | paused | finished
local run                   -- current run table
local armed = false         -- waiting for first pull (startOnPull mode)
local wasInZF = false
local alerted = {}          -- rares already announced this instance visit
local stats                 -- derived PBs / categories, rebuilt from db.runs
local runStats              -- snapshot of stats at run start (comparison target)

local UI = {}
local Start, Stop, Reset, Finish, Save, SplitBoss, UpdateDisplay, Layout

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local function Print(msg)
    print("|cff33ff99ZF Splits|r: " .. tostring(msg))
end

local function FormatTime(t)
    if not t then return "-" end
    local neg = t < 0
    t = math.floor(math.abs(t) * 10) / 10
    local h = math.floor(t / 3600)
    local m = math.floor((t % 3600) / 60)
    local s = t % 60
    local str
    if h > 0 then
        str = string.format("%d:%02d:%04.1f", h, m, s)
    else
        str = string.format("%d:%04.1f", m, s)
    end
    return neg and ("-" .. str) or str
end

local function FormatDelta(d)
    if not d then return "" end
    local sign = d < 0 and "-" or "+"
    local a = math.floor(math.abs(d) * 10) / 10
    if a < 60 then
        return string.format("%s%.1f", sign, a)
    end
    return sign .. FormatTime(a)
end

local function Normalize(s)
    return (string.gsub(string.lower(s or ""), "[^%a]", ""))
end

local function MatchName(name)
    local ok, n = pcall(Normalize, name)
    if not ok or n == "" then return nil end
    for _, info in ipairs(NAME_MATCH) do
        if string.find(n, info.match, 1, true) then return info end
    end
end

local function NpcIDFromGUID(guid)
    if type(guid) ~= "string" then return nil end
    local unitType, _, _, _, _, npcID = strsplit("-", guid)
    if unitType == "Creature" or unitType == "Vehicle" then
        return tonumber(npcID)
    end
end

-- Secret values: on the Midnight-based client, the game hides hostile NPC identity
-- (UnitGUID, UnitName, ...) from addons inside dungeons. A secret can be printed but
-- not compared or parsed, so treat any secret as "unknown".
local function IsSecret(v)
    if issecretvalue then
        local ok, secret = pcall(issecretvalue, v)
        return not ok or secret == true
    end
    return false
end

local function Readable(v)
    if v == nil or IsSecret(v) then return nil end
    return v
end

local function CallReadable(fn, ...)
    if not fn then return nil end
    local ok, v = pcall(fn, ...)
    if not ok then return nil end
    return Readable(v)
end

-- Returns boss/rare info for a unit token from its real identity, or nil when the
-- identity is unknown or hidden by the game.
local function Identify(unit)
    local guid = CallReadable(UnitGUID, unit)
    if type(guid) == "string" then
        local ok, npc = pcall(NpcIDFromGUID, guid)
        if ok and npc and NPCS[npc] then return NPCS[npc] end
    end
    local name = CallReadable(UnitName, unit)
    if type(name) == "string" then
        return MatchName(name)
    end
end

local function IsDead(unit)
    return CallReadable(UnitIsDead, unit) == true
end

local function InZF()
    local instanceID = select(8, GetInstanceInfo())
    return instanceID == ZF_INSTANCE_ID
end

local function SetState(s)
    state = s
    db.state = s
    db.current = run
end

local function Elapsed()
    if not run then return 0 end
    if state == "running" then
        return GetTime() - run.start - run.pausedTotal
    elseif state == "paused" then
        return run.pauseAt - run.start - run.pausedTotal
    end
    return run.total or 0
end

-- Time since the run started, including overtime after the run finished.
local function OvertimeNow()
    if not run or not run.finishAt then return Elapsed() end
    return run.total + (GetTime() - run.finishAt)
end

local function AllSplit(r)
    for i = 1, NUM do
        if not r.splits[i] then return false end
    end
    return true
end

local function CurrentIndex()
    if not run then return 1 end
    for i = 1, NUM do
        if not run.splits[i] then return i end
    end
end

local function MissingPostGahz(r)
    local list = {}
    for _, k in ipairs(POST_GAHZ) do
        if not (r.rares and r.rares[k]) then table.insert(list, RARES[k].short) end
    end
    return list
end

---------------------------------------------------------------------------
-- Categories
---------------------------------------------------------------------------
-- Category = the rares killed, in the order they died. Dustwraith is labelled by
-- where it died: with Zum'rah (before Gahz'rilla) or at the end (after Gahz'rilla).
local function CategoryOf(r)
    local list = {}
    if r.rares then
        for _, k in ipairs(RARE_KEYS) do
            local t = r.rares[k]
            if t then table.insert(list, { k = k, t = t, o = RARES[k].order }) end
        end
    end
    if #list == 0 then return NO_RARES, 0 end
    table.sort(list, function(a, b)
        if a.t ~= b.t then return a.t < b.t end
        return a.o < b.o
    end)
    local gahz = r.splits and r.splits[NUM]
    local labels = {}
    for _, e in ipairs(list) do
        local label = RARES[e.k].short
        if e.k == "dustwraith" then
            label = label .. ((gahz and e.t > gahz) and " (end)" or " (Zum'rah)")
        end
        table.insert(labels, label)
    end
    return table.concat(labels, " > "), #list
end

local function FullTime(r)
    local t = r.total or 0
    if r.rares then
        for _, k in ipairs(RARE_KEYS) do
            if r.rares[k] and r.rares[k] > t then t = r.rares[k] end
        end
    end
    return t
end

local function AddSegments(bestSeg, r)
    for i = 1, NUM do
        local cur = r.splits[i]
        local prev = (i == 1) and 0 or r.splits[i - 1]
        if cur and prev then
            local seg = cur - prev
            if seg > 0 and (not bestSeg[i] or seg < bestSeg[i]) then bestSeg[i] = seg end
        end
    end
end

-- Rebuild PBs, best segments and categories from the saved history.
local function RebuildStats()
    local st = { cats = {}, route = nil, routeBestSeg = {}, completed = 0 }
    for idx, r in ipairs(db.runs) do
        r.splits = r.splits or {}
        r.rares = r.rares or {}
        r.category, r.rareCount = CategoryOf(r)
        r.fullTime = FullTime(r)
        if r.completed then
            st.completed = st.completed + 1
            local c = st.cats[r.category]
            if not c then
                c = { key = r.category, rareCount = r.rareCount, count = 0, sum = 0, bestSeg = {}, runs = {} }
                st.cats[r.category] = c
            end
            c.count = c.count + 1
            c.sum = c.sum + r.fullTime
            table.insert(c.runs, idx)
            if not c.pb or r.fullTime < c.pb.fullTime then c.pb = r end
            if not st.route or r.total < st.route.total then st.route = r end
            AddSegments(c.bestSeg, r)
            AddSegments(st.routeBestSeg, r)
        end
    end
    stats = st
end

local function SumOfBest(bestSeg)
    local sum = 0
    for i = 1, NUM do
        if not bestSeg[i] then return nil end
        sum = sum + bestSeg[i]
    end
    return sum
end

-- What the current run is compared against: the PB of the category so far,
-- falling back to the fastest boss route of any category.
local function Comparison()
    local st = runStats or stats
    if not st then return nil, {}, NO_RARES end
    local cat = run and CategoryOf(run) or NO_RARES
    local c = st.cats[cat]
    if c then return c.pb, c.bestSeg, cat end
    return st.route, st.routeBestSeg, cat
end

local function FindRecord(r)
    for i = #db.runs, 1, -1 do
        local rec = db.runs[i]
        if rec.date == r.wall and rec.char == r.char then return rec end
    end
end

---------------------------------------------------------------------------
-- Run control
---------------------------------------------------------------------------
local function EndOvertime()
    if run and run.overtime then
        run.overtime = false
        db.current = run
        UpdateDisplay()
    end
end

local function NewRun()
    run = {
        start = GetTime(),
        wall = time(),
        pausedTotal = 0,
        splits = {},
        rares = {},
        seen = {},
        char = UnitName("player"),
    }
    runStats = stats
    SetState("running")
end

function Start()
    armed = false
    if state == "running" then return end
    if state == "paused" then
        run.pausedTotal = run.pausedTotal + (GetTime() - run.pauseAt)
        run.pauseAt = nil
        SetState("running")
    else
        if run and state == "finished" and not run.saved and run.completed then
            Print("Previous completed run was not saved and has been discarded.")
        end
        EndOvertime()
        NewRun()
    end
    UpdateDisplay()
end

function Stop()
    if state ~= "running" then return end
    run.pauseAt = GetTime()
    SetState("paused")
    UpdateDisplay()
end

function Reset()
    run = nil
    runStats = nil
    armed = false
    SetState("idle")
    UpdateDisplay()
end

function Finish(skipAutoSave)
    if state == "finished" then
        -- Pressing End during overtime stops looking for rares.
        EndOvertime()
        return
    end
    if state ~= "running" and state ~= "paused" then return end
    run.total = Elapsed()
    run.finishAt = GetTime()
    run.completed = AllSplit(run) or (run.splits[NUM] ~= nil)
    SetState("finished")
    Print(string.format("Run finished: %s", FormatTime(run.total)))

    if run.completed and InZF() then
        local missing = MissingPostGahz(run)
        if #missing > 0 then
            run.overtime = true
            Print("|cffaaaaaaCheck for " .. table.concat(missing, " and ") ..
                ". Kills are added to this run. Leave the instance or press End to stop.|r")
        end
    end

    if db.autoSave and run.completed and not skipAutoSave then
        Save()
    end
    UpdateDisplay()
end

function Save()
    if state == "running" or state == "paused" then
        Finish(true)
    end
    if not run or state ~= "finished" then
        Print("Nothing to save. Finish a run first.")
        return
    end
    if run.saved then
        Print("This run is already saved.")
        return
    end
    local record = {
        date = run.wall,
        total = run.total,
        splits = DeepCopy(run.splits),
        rares = DeepCopy(run.rares),
        completed = run.completed,
        char = run.char,
    }
    table.insert(db.runs, record)
    while #db.runs > MAX_RUNS do table.remove(db.runs, 1) end
    run.saved = true
    db.current = run

    local cat = CategoryOf(record)
    local prev = stats and stats.cats[cat] and stats.cats[cat].pb
    RebuildStats()
    local isPB = record.completed and (not prev or record.fullTime < prev.fullTime)
    if isPB then
        Print(string.format("|cffffd100New PB for [%s]:|r %s%s", cat, FormatTime(record.fullTime),
            prev and (" (" .. FormatDelta(record.fullTime - prev.fullTime) .. ")") or ""))
    end
    Print(string.format("Run #%d saved in [%s].", #db.runs, cat))
    UpdateDisplay()
    if UI.history and UI.history:IsShown() then UI.history:Refresh() end
end

function SplitBoss(i)
    if state ~= "running" or not run or not i then return end
    if run.splits[i] then return end
    run.splits[i] = Elapsed()
    UpdateDisplay()
    if AllSplit(run) or i == NUM then
        Finish()
    end
end

local function ManualSplit()
    if state ~= "running" then
        Print("Timer is not running.")
        return
    end
    SplitBoss(CurrentIndex())
end

-- After a post-Gahz rare kill, update the already saved record too.
local function SyncSavedRecord()
    if not run or not run.saved then return end
    local rec = FindRecord(run)
    if rec then
        rec.rares = DeepCopy(run.rares)
        RebuildStats()
        if UI.history and UI.history:IsShown() then UI.history:Refresh() end
    end
end

local function KillTime(manual)
    if state == "running" or state == "paused" then
        return Elapsed()
    elseif state == "finished" and (run.overtime or manual) then
        return OvertimeNow()
    end
end

local function RareKilled(key, manual)
    if not run or run.rares[key] then return end
    local t = KillTime(manual)
    if not t then return end
    -- A rare that died while we couldn't tell which one it was: use the time it died,
    -- not the time its tag was clicked.
    if manual and run.pendingRareT then
        t = run.pendingRareT
        run.pendingRareT = nil
    end
    run.rares[key] = t
    run.seen[key] = true
    db.current = run
    Print(string.format("%s killed at %s%s", RARES[key].name, FormatTime(t), manual and " (manual)" or ""))

    if state == "finished" then
        SyncSavedRecord()
        if #MissingPostGahz(run) == 0 then EndOvertime() end
    end
    UpdateDisplay()
end

local function ClearRare(key)
    if not run or not run.rares[key] then return end
    run.rares[key] = nil
    db.current = run
    if state == "finished" then SyncSavedRecord() end
    Print(RARES[key].name .. " kill cleared.")
    UpdateDisplay()
end

local function Announce(msg)
    Print("|cffc080ff" .. msg .. "|r")
    pcall(RaidNotice_AddMessage, RaidWarningFrame, msg, ChatTypeInfo and ChatTypeInfo["RAID_WARNING"])
    pcall(PlaySound, SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959)
end

local function RareSeen(key)
    if run and not run.seen[key] then
        run.seen[key] = true
        UpdateDisplay()
    end
    if db.rareAlert and not alerted[key] then
        alerted[key] = true
        Announce("Rare elite spotted: " .. RARES[key].name)
    end
end

-- After Gahz'rilla, a rare could be Dustwraith or Sandarr and the game won't say which.
local function AmbiguousSeen()
    for _, k in ipairs(POST_GAHZ) do
        if run and not run.rares[k] then run.seen[k] = true end
    end
    UpdateDisplay()
    if db.rareAlert and not alerted.ambiguous then
        alerted.ambiguous = true
        Announce("Rare elite spotted: Dustwraith or Sandarr")
    end
end

local function AmbiguousKilled()
    if not run then return end
    local t = KillTime(false)
    if not t then return end
    run.pendingRareT = t
    db.current = run
    Announce("Rare elite killed - click the Dustwraith or Sandarr tag")
    Print("Click the tag of the rare you killed. It will be recorded at " .. FormatTime(t) .. ".")
end

-- When the game hides who a unit is, guess the rare from its classification and
-- where you are in the route:
--   no boss killed yet          -> Zerillis
--   before Gahz'rilla           -> Dustwraith (next to Zum'rah)
--   after Gahz'rilla            -> Dustwraith or Sandarr (whichever is still missing,
--                                  otherwise ambiguous)
local function InferRare(unit)
    local c = CallReadable(UnitClassification, unit)
    if c ~= "rare" and c ~= "rareelite" then return nil end
    local splits = run and run.splits or {}
    local rares = run and run.rares or {}
    local anyBoss = false
    for i = 1, NUM do
        if splits[i] then anyBoss = true; break end
    end
    if not anyBoss then
        return { kind = "rare", key = "zerillis", inferred = true }
    elseif not splits[NUM] then
        return { kind = "rare", key = "dustwraith", inferred = true }
    elseif rares.dustwraith and not rares.sandarr then
        return { kind = "rare", key = "sandarr", inferred = true }
    elseif rares.sandarr and not rares.dustwraith then
        return { kind = "rare", key = "dustwraith", inferred = true }
    end
    return { kind = "rare", ambiguous = true, inferred = true }
end

---------------------------------------------------------------------------
-- Detection
---------------------------------------------------------------------------
local function NpcDied(info)
    if not info then return end
    if info.kind == "boss" then
        SplitBoss(info.index)
    else
        RareKilled(info.key)
    end
end

local function OnBossKilled(encounterID, encounterName)
    local idx = encounterID and db.encounterMap[encounterID]
    if not idx then
        local info = MatchName(encounterName)
        idx = info and info.kind == "boss" and info.index
    end
    if idx then
        if encounterID then db.encounterMap[encounterID] = idx end
        SplitBoss(idx)
    end
end

local function OnCombatLog()
    local _, sub, _, _, _, _, _, destGUID, destName = CombatLogGetCurrentEventInfo()
    if sub == "UNIT_DIED" or sub == "PARTY_KILL" then
        local info = NPCS[NpcIDFromGUID(destGUID) or 0] or MatchName(destName)
        NpcDied(info)
    end
end

-- Rares seen alive, per unit token. A kill only counts for a unit we saw alive,
-- so targeting an old corpse later can't record a wrong rare.
local liveRare = {}

local function RareDied(info)
    if info.ambiguous then AmbiguousKilled() else RareKilled(info.key) end
end

-- Seen / dead checks on a unit token (target, mouseover, nameplateN).
-- seenOnly: the token can change silently (mouseover), so never count deaths from it.
local function ScanUnit(unit, seenOnly)
    if not wasInZF then return end
    local info = Identify(unit) or InferRare(unit)
    if not info then
        liveRare[unit] = nil
        return
    end
    local dead = IsDead(unit)
    if info.kind == "boss" then
        if dead then NpcDied(info) end
        return
    end
    if dead then
        local was = liveRare[unit]
        liveRare[unit] = nil
        if was and not seenOnly then
            RareDied(was)
        elseif not info.inferred and not seenOnly then
            RareKilled(info.key)
        end
        return
    end
    if not seenOnly and not liveRare[unit] then liveRare[unit] = info end
    if info.ambiguous then AmbiguousSeen() else RareSeen(info.key) end
end

local function IsWatchedUnit(unit)
    return unit == "target"
        or (type(unit) == "string" and string.sub(unit, 1, 9) == "nameplate")
end

local function CheckZone(isReload)
    local inZF = InZF()
    if inZF and not wasInZF then
        if not isReload then alerted = {} end
        if not isReload and db.autoStart and (state == "idle" or state == "finished") then
            if db.startOnPull then
                if state == "finished" then Reset() end
                armed = true
                UpdateDisplay()
            else
                Reset()
                Start()
            end
        end
    end
    if not inZF then
        if armed then armed = false; UpdateDisplay() end
        EndOvertime()
    end
    wasInZF = inZF
end

---------------------------------------------------------------------------
-- Main frame
---------------------------------------------------------------------------
local WIDTH = 250
local ROW_H = 16
local MAX_ROWS = NUM + #RARE_KEYS
local COLOR_AHEAD = "|cff33dd55"
local COLOR_BEHIND = "|cffee4444"
local COLOR_GOLD = "|cffffd100"
local COLOR_GREY = "|cff888888"
local COLOR_RARE = "|cffc080ff"

local function MakeButton(parent, text, width, tooltip, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 20)
    b:SetText(text)
    b:SetNormalFontObject("GameFontNormalSmall")
    b:SetHighlightFontObject("GameFontHighlightSmall")
    b:SetScript("OnClick", onClick)
    if tooltip then
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(tooltip, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", GameTooltip_Hide)
    end
    return b
end

local function SavePosition(frame)
    local p, _, rp, x, y = frame:GetPoint()
    db.point = { p, rp, x, y }
end

-- Rows: killed bosses and rares in the order they died, then remaining bosses in route order.
local function BuildRows()
    local rows = {}
    if run then
        for i = 1, NUM do
            if run.splits[i] then table.insert(rows, { kind = "boss", i = i, t = run.splits[i], ord = i }) end
        end
        for _, k in ipairs(RARE_KEYS) do
            local t = run.rares[k]
            if t then table.insert(rows, { kind = "rare", key = k, t = t, ord = 10 + RARES[k].order }) end
        end
        table.sort(rows, function(a, b)
            if a.t ~= b.t then return a.t < b.t end
            return a.ord < b.ord
        end)
    end
    for i = 1, NUM do
        if not (run and run.splits[i]) then table.insert(rows, { kind = "boss", i = i }) end
    end
    return rows
end

local function CreateMainFrame()
    local f = CreateFrame("Frame", "ZFSplitsFrame", UIParent, "BackdropTemplate")
    UI.main = f
    f:SetSize(WIDTH, 200)
    f:SetFrameStrata("MEDIUM")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(0, 0, 0, 0.75)
    f:SetBackdropBorderColor(0.35, 0.3, 0.15, 0.9)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) if not db.locked then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SavePosition(self) end)

    local fontPath = GameFontNormal:GetFont()

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", 8, -6)
    f.title:SetText("Zul'Farrak")

    f.count = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.count:SetPoint("LEFT", f.title, "RIGHT", 6, 0)

    f.optBtn = MakeButton(f, "O", 20, "Options", function() UI.ToggleOptions() end)
    f.optBtn:SetPoint("TOPRIGHT", -4, -3)
    f.optBtn:SetHeight(16)
    f.histBtn = MakeButton(f, "H", 20, "Run history", function() UI.ToggleHistory() end)
    f.histBtn:SetPoint("RIGHT", f.optBtn, "LEFT", -2, 0)
    f.histBtn:SetHeight(16)

    f.rows = {}
    for i = 1, MAX_ROWS do
        local r = {}
        r.name = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.name:SetJustifyH("LEFT")
        r.name:SetWidth(140)
        r.name:SetWordWrap(false)
        r.delta = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.delta:SetJustifyH("RIGHT")
        r.delta:SetWidth(46)
        r.time = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.time:SetJustifyH("RIGHT")
        r.time:SetWidth(52)
        r.hl = f:CreateTexture(nil, "ARTWORK")
        r.hl:SetColorTexture(0.3, 0.5, 1, 0.18)
        r.hl:SetHeight(ROW_H)
        f.rows[i] = r
    end

    f.sep = f:CreateTexture(nil, "ARTWORK")
    f.sep:SetColorTexture(0.5, 0.5, 0.5, 0.4)
    f.sep:SetHeight(1)

    f.timer = f:CreateFontString(nil, "OVERLAY")
    f.timer:SetFont(fontPath, 24, "OUTLINE")
    f.timer:SetJustifyH("RIGHT")

    f.status = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.status:SetJustifyH("LEFT")

    -- Small grey counter that keeps going after Gahz'rilla while you look for rares
    f.overtime = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.overtime:SetJustifyH("LEFT")
    f.overtime:SetWidth(WIDTH - 16)
    f.overtime:SetWordWrap(false)

    f.category = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.category:SetJustifyH("LEFT")
    f.category:SetWidth(WIDTH - 16)
    f.category:SetWordWrap(false)

    -- Rare tags: grey = not seen, yellow = seen, green = killed. Click to mark/clear.
    f.tags = {}
    for i, k in ipairs(RARE_KEYS) do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(76, 14)
        b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.text:SetAllPoints()
        b.text:SetJustifyH(i == 1 and "LEFT" or (i == #RARE_KEYS and "RIGHT" or "CENTER"))
        b.key = k
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetScript("OnClick", function(self, button)
            if button == "RightButton" then ClearRare(self.key) else RareKilled(self.key, true) end
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(RARES[self.key].name, 1, 1, 1)
            GameTooltip:AddLine("Grey: not seen  Yellow: seen  Green: killed", 0.8, 0.8, 0.8)
            GameTooltip:AddLine("Left-click: mark killed now", 0.8, 0.8, 0.8)
            GameTooltip:AddLine("Right-click: clear kill", 0.8, 0.8, 0.8)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", GameTooltip_Hide)
        f.tags[i] = b
    end

    f.info = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.info:SetJustifyH("LEFT")

    local bw = 46
    f.buttons = {
        MakeButton(f, "Start", bw, "Start or resume the timer", function() Start() end),
        MakeButton(f, "Stop", bw, "Pause the timer", function() Stop() end),
        MakeButton(f, "Reset", bw, "Discard the current run", function() Reset() end),
        MakeButton(f, "End", bw, "End the run now (or stop looking for rares after Gahz'rilla)", function() Finish() end),
        MakeButton(f, "Save", bw, "Save the run to history", function() Save() end),
    }

    local since = 0
    f:SetScript("OnUpdate", function(_, dt)
        since = since + dt
        if since >= 0.05 then
            since = 0
            if state == "running" or (run and run.overtime) then UpdateDisplay() end
        end
    end)
end

local layoutSig
function Layout(numRows, showOvertime)
    local f = UI.main
    if not f then return end
    local sig = tostring(numRows) .. tostring(showOvertime) .. tostring(db.scale)
    if sig == layoutSig then return end
    layoutSig = sig

    local y = -24
    for i = 1, MAX_ROWS do
        local r = f.rows[i]
        if i <= numRows then
            r.name:ClearAllPoints();  r.name:SetPoint("TOPLEFT", 8, y - 2)
            r.time:ClearAllPoints();  r.time:SetPoint("TOPRIGHT", -8, y - 2)
            r.delta:ClearAllPoints(); r.delta:SetPoint("TOPRIGHT", -62, y - 2)
            r.hl:ClearAllPoints()
            r.hl:SetPoint("TOPLEFT", 2, y + 1)
            r.hl:SetPoint("TOPRIGHT", -2, y + 1)
            r.name:Show(); r.time:Show(); r.delta:Show()
            y = y - ROW_H
        else
            r.name:Hide(); r.time:Hide(); r.delta:Hide(); r.hl:Hide()
        end
    end
    y = y - 4
    f.sep:ClearAllPoints()
    f.sep:SetPoint("TOPLEFT", 6, y)
    f.sep:SetPoint("TOPRIGHT", -6, y)
    y = y - 4
    f.timer:ClearAllPoints(); f.timer:SetPoint("TOPRIGHT", -8, y)
    f.status:ClearAllPoints(); f.status:SetPoint("TOPLEFT", 8, y - 8)
    y = y - 30
    if showOvertime then
        f.overtime:ClearAllPoints(); f.overtime:SetPoint("TOPLEFT", 8, y)
        f.overtime:Show()
        y = y - 14
    else
        f.overtime:Hide()
    end
    f.category:ClearAllPoints(); f.category:SetPoint("TOPLEFT", 8, y)
    y = y - 14
    local x = 8
    for _, b in ipairs(f.tags) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", x, y)
        x = x + b:GetWidth() + 4
    end
    y = y - 16
    f.info:ClearAllPoints(); f.info:SetPoint("TOPLEFT", 8, y)
    y = y - 18
    x = 8
    for _, b in ipairs(f.buttons) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", x, y)
        x = x + b:GetWidth() + 1
    end
    y = y - 24
    f:SetHeight(-y + 2)
    f:SetScale(db.scale or 1)
end

function UpdateDisplay()
    local f = UI.main
    if not f then return end

    local cmp, best, cat = Comparison()
    local elapsed = Elapsed()
    local cur = (state == "running" or state == "paused") and CurrentIndex() or nil
    local rows = BuildRows()
    local overtime = run and run.overtime or false

    Layout(#rows, overtime)
    f.count:SetText(string.format("%d runs", #db.runs))

    for n, e in ipairs(rows) do
        local r = f.rows[n]
        r.hl:Hide()
        if e.kind == "rare" then
            r.name:SetText(COLOR_RARE .. RARES[e.key].name .. "|r")
            r.time:SetText(FormatTime(e.t))
            local pbT = cmp and cmp.rares and cmp.rares[e.key]
            if pbT then
                local d = e.t - pbT
                r.delta:SetText((d < 0 and COLOR_AHEAD or COLOR_BEHIND) .. FormatDelta(d) .. "|r")
            else
                r.delta:SetText("")
            end
        else
            local i = e.i
            local split = e.t
            local pbSplit = cmp and cmp.splits and cmp.splits[i]
            r.name:SetText(BOSSES[i].name)
            if i == cur then r.hl:Show() end
            if split then
                r.name:SetTextColor(1, 1, 1)
                local prev = (i == 1) and 0 or run.splits[i - 1]
                local seg = prev and (split - prev)
                local isBestSeg = seg and seg > 0 and (not best[i] or seg < best[i])
                r.time:SetText(FormatTime(split))
                if pbSplit then
                    local d = split - pbSplit
                    local col = isBestSeg and COLOR_GOLD or (d < 0 and COLOR_AHEAD or COLOR_BEHIND)
                    r.delta:SetText(col .. FormatDelta(d) .. "|r")
                elseif isBestSeg then
                    r.delta:SetText(COLOR_GOLD .. "best|r")
                else
                    r.delta:SetText("")
                end
            else
                if i == cur then r.name:SetTextColor(1, 1, 1) else r.name:SetTextColor(0.65, 0.65, 0.65) end
                r.time:SetText(COLOR_GREY .. (pbSplit and FormatTime(pbSplit) or "-") .. "|r")
                if i == cur and pbSplit and elapsed > pbSplit then
                    r.delta:SetText(COLOR_BEHIND .. FormatDelta(elapsed - pbSplit) .. "|r")
                else
                    r.delta:SetText("")
                end
            end
        end
    end

    -- Big timer
    f.timer:SetText(FormatTime(elapsed))
    if state == "running" then
        f.timer:SetTextColor(1, 1, 1)
        f.status:SetText("Running")
    elseif state == "paused" then
        f.timer:SetTextColor(1, 0.8, 0.2)
        f.status:SetText("Paused")
    elseif state == "finished" then
        if run and run.completed and (not cmp or run.total < cmp.total) then
            f.timer:SetTextColor(1, 0.82, 0)
        elseif run and run.completed then
            f.timer:SetTextColor(0.3, 0.9, 0.4)
        else
            f.timer:SetTextColor(0.8, 0.8, 0.8)
        end
        f.status:SetText(run and run.saved and "Finished (saved)" or "Finished")
    else
        f.timer:SetTextColor(0.6, 0.6, 0.6)
        f.status:SetText(armed and "|cff33dd55Ready - starts on pull|r" or "Idle")
    end

    if overtime then
        f.overtime:SetText(string.format("%s+%s  check for %s|r", COLOR_GREY,
            FormatTime(GetTime() - run.finishAt), table.concat(MissingPostGahz(run), " / ")))
    end

    local catText = run and cat or NO_RARES
    f.category:SetText(COLOR_GREY .. "Category:|r " .. catText)

    for _, b in ipairs(f.tags) do
        local k = b.key
        local col
        if run and run.rares[k] then col = COLOR_AHEAD
        elseif (run and run.seen[k]) or alerted[k] then col = COLOR_GOLD
        else col = COLOR_GREY end
        b.text:SetText(col .. "* " .. RARES[k].short .. "|r")
    end

    local catPB = stats and stats.cats[catText] and stats.cats[catText].pb
    local route = stats and stats.route
    f.info:SetText(string.format("Cat PB: %s   Route PB: %s",
        catPB and FormatTime(catPB.fullTime) or "-", route and FormatTime(route.total) or "-"))
end

---------------------------------------------------------------------------
-- History window
---------------------------------------------------------------------------
local function CreateHistory()
    local h = CreateFrame("Frame", "ZFSplitsHistoryFrame", UIParent, "BackdropTemplate")
    UI.history = h
    h:SetSize(480, 380)
    h:SetPoint("CENTER")
    h:SetFrameStrata("DIALOG")
    h:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    h:SetBackdropColor(0, 0, 0, 0.9)
    h:SetBackdropBorderColor(0.35, 0.3, 0.15, 1)
    h:SetClampedToScreen(true)
    h:SetMovable(true)
    h:EnableMouse(true)
    h:RegisterForDrag("LeftButton")
    h:SetScript("OnDragStart", h.StartMoving)
    h:SetScript("OnDragStop", h.StopMovingOrSizing)
    h:Hide()
    tinsert(UISpecialFrames, "ZFSplitsHistoryFrame")

    local title = h:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 10, -8)
    title:SetText("ZF Splits - Run History")

    local close = CreateFrame("Button", nil, h, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)

    h.stats = h:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    h.stats:SetPoint("TOPLEFT", 10, -28)
    h.stats:SetJustifyH("LEFT")
    h.stats:SetWidth(460)

    local scroll = CreateFrame("ScrollFrame", nil, h, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 8, -62)
    scroll:SetPoint("BOTTOMRIGHT", -28, 36)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(440, 10)
    scroll:SetScrollChild(content)
    h.content = content
    h.lines = {}

    local mode = MakeButton(h, "", 120, "Switch between category groups and a plain list", function(self)
        db.histMode = (db.histMode == "category") and "recent" or "category"
        h:Refresh()
    end)
    mode:SetPoint("BOTTOMLEFT", 10, 10)
    h.modeBtn = mode

    local delLast = MakeButton(h, "Delete last", 90, "Delete the most recent saved run", function()
        StaticPopup_Show("ZFSPLITS_DELETE_LAST")
    end)
    delLast:SetPoint("LEFT", mode, "RIGHT", 6, 0)

    local clear = MakeButton(h, "Clear history", 100, "Delete all saved runs", function()
        StaticPopup_Show("ZFSPLITS_CLEAR")
    end)
    clear:SetPoint("LEFT", delLast, "RIGHT", 6, 0)

    local n, y
    local function AddLine(text)
        n = n + 1
        local l = h.lines[n]
        if not l then
            l = h.content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            l:SetJustifyH("LEFT")
            l:SetWidth(440)
            l:SetWordWrap(false)
            h.lines[n] = l
        end
        l:ClearAllPoints()
        l:SetPoint("TOPLEFT", 2, -y)
        l:SetText(text)
        l:Show()
        y = y + 14
    end

    local function RunLine(prefix, idx, r)
        local timeStr = FormatTime(r.fullTime)
        if r.fullTime ~= r.total then
            timeStr = timeStr .. COLOR_GREY .. " (route " .. FormatTime(r.total) .. ")|r"
        end
        return string.format("%s%s  %s  %s  %s", prefix, COLOR_GREY .. "#" .. idx .. "|r",
            date("%m/%d %H:%M", r.date or 0), r.char or "?", timeStr)
    end

    function h:Refresh()
        if not stats then RebuildStats() end
        local runs = db.runs
        local numCats, avgSum = 0, 0
        for _, c in pairs(stats.cats) do numCats = numCats + 1 end
        local routeAvg
        if stats.completed > 0 then
            for _, r in ipairs(runs) do if r.completed then avgSum = avgSum + r.total end end
            routeAvg = avgSum / stats.completed
        end
        local sob = SumOfBest(stats.routeBestSeg)
        self.stats:SetText(string.format(
            "Saved runs: %d (%d completed)   Categories: %d\nRoute PB: %s   Route average: %s   Sum of best: %s",
            #runs, stats.completed, numCats,
            stats.route and FormatTime(stats.route.total) or "-", routeAvg and FormatTime(routeAvg) or "-",
            sob and FormatTime(sob) or "-"))
        self.modeBtn:SetText(db.histMode == "category" and "View: Categories" or "View: Recent")

        for _, l in ipairs(self.lines) do l:Hide() end
        n, y = 0, 0

        if db.histMode == "recent" then
            for idx = #runs, 1, -1 do
                local r = runs[idx]
                local line = RunLine("", idx, r)
                if r.completed then
                    local c = stats.cats[r.category]
                    if c and c.pb == r then line = line .. "  " .. COLOR_GOLD .. "PB|r" end
                    line = line .. "  " .. COLOR_RARE .. "[" .. r.category .. "]|r"
                else
                    line = line .. "  " .. COLOR_GREY .. "(incomplete)|r"
                end
                AddLine(line)
            end
        else
            -- Grouped: fewest rares first, then by order of rares.
            local groups = {}
            for _, c in pairs(stats.cats) do table.insert(groups, c) end
            table.sort(groups, function(a, b)
                if a.rareCount ~= b.rareCount then return a.rareCount < b.rareCount end
                return a.key < b.key
            end)
            for _, c in ipairs(groups) do
                AddLine(string.format("%s%s|r  %s- %d run%s, PB %s, avg %s|r",
                    c.rareCount > 0 and COLOR_RARE or COLOR_GOLD, c.key, COLOR_GREY,
                    c.count, c.count == 1 and "" or "s", FormatTime(c.pb.fullTime), FormatTime(c.sum / c.count)))
                local sorted = {}
                for _, idx in ipairs(c.runs) do table.insert(sorted, idx) end
                table.sort(sorted, function(a, b) return runs[a].fullTime < runs[b].fullTime end)
                for rank, idx in ipairs(sorted) do
                    AddLine(RunLine(string.format("   %2d. ", rank), idx, runs[idx]))
                end
                y = y + 6
            end
            local inc = {}
            for idx = #runs, 1, -1 do
                if not runs[idx].completed then table.insert(inc, idx) end
            end
            if #inc > 0 then
                AddLine(COLOR_GREY .. "Incomplete (" .. #inc .. ")|r")
                for _, idx in ipairs(inc) do AddLine(COLOR_GREY .. RunLine("       ", idx, runs[idx]) .. "|r") end
            end
        end
        self.content:SetHeight(math.max(y, 10))
    end

    h:SetScript("OnShow", h.Refresh)
end

StaticPopupDialogs["ZFSPLITS_CLEAR"] = {
    text = "Delete ALL saved Zul'Farrak runs and PBs?",
    button1 = YES, button2 = NO,
    OnAccept = function()
        db.runs = {}
        RebuildStats()
        UpdateDisplay()
        if UI.history then UI.history:Refresh() end
        Print("History cleared.")
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

StaticPopupDialogs["ZFSPLITS_DELETE_LAST"] = {
    text = "Delete the most recent saved run?",
    button1 = YES, button2 = NO,
    OnAccept = function()
        if #db.runs > 0 then
            table.remove(db.runs)
            RebuildStats()
            UpdateDisplay()
            if UI.history then UI.history:Refresh() end
            Print("Last run deleted.")
        end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

function UI.ToggleHistory()
    if not UI.history then CreateHistory() end
    if UI.history:IsShown() then UI.history:Hide() else UI.history:Show() end
end

---------------------------------------------------------------------------
-- Options window
---------------------------------------------------------------------------
local function CreateOptions()
    local o = CreateFrame("Frame", "ZFSplitsOptionsFrame", UIParent, "BackdropTemplate")
    UI.options = o
    o:SetSize(300, 210)
    o:SetPoint("CENTER", 0, 100)
    o:SetFrameStrata("DIALOG")
    o:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    o:SetBackdropColor(0, 0, 0, 0.9)
    o:SetBackdropBorderColor(0.35, 0.3, 0.15, 1)
    o:SetClampedToScreen(true)
    o:SetMovable(true)
    o:EnableMouse(true)
    o:RegisterForDrag("LeftButton")
    o:SetScript("OnDragStart", o.StartMoving)
    o:SetScript("OnDragStop", o.StopMovingOrSizing)
    o:Hide()
    tinsert(UISpecialFrames, "ZFSplitsOptionsFrame")

    local title = o:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 10, -8)
    title:SetText("ZF Splits - Options")

    local close = CreateFrame("Button", nil, o, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)

    local checks = {}
    local function AddCheck(key, label, y)
        local cb = CreateFrame("CheckButton", nil, o, "UICheckButtonTemplate")
        cb:SetSize(24, 24)
        cb:SetPoint("TOPLEFT", 10, y)
        local text = o:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        text:SetPoint("LEFT", cb, "RIGHT", 2, 0)
        text:SetText(label)
        cb:SetScript("OnClick", function(self)
            db[key] = self:GetChecked() and true or false
        end)
        cb.key = key
        table.insert(checks, cb)
    end

    AddCheck("locked", "Lock window position", -32)
    AddCheck("autoStart", "Auto-start when entering Zul'Farrak", -56)
    AddCheck("startOnPull", "Wait for first pull instead of zone-in", -80)
    AddCheck("autoSave", "Auto-save completed runs", -104)
    AddCheck("rareAlert", "Alert when a rare elite is spotted", -128)

    local scaleLabel = o:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    scaleLabel:SetPoint("TOPLEFT", 14, -166)
    local function UpdateScaleLabel() scaleLabel:SetText(string.format("Scale: %.2f", db.scale)) end
    local function ApplyScale()
        layoutSig = nil
        UpdateDisplay()
        UpdateScaleLabel()
    end
    local minus = MakeButton(o, "-", 24, nil, function()
        db.scale = math.max(0.5, (db.scale or 1) - 0.05); ApplyScale()
    end)
    minus:SetPoint("LEFT", scaleLabel, "RIGHT", 10, 0)
    local plus = MakeButton(o, "+", 24, nil, function()
        db.scale = math.min(2, (db.scale or 1) + 0.05); ApplyScale()
    end)
    plus:SetPoint("LEFT", minus, "RIGHT", 2, 0)
    local resetPos = MakeButton(o, "Reset position", 100, nil, function()
        db.point = DeepCopy(DEFAULTS.point)
        UI.main:ClearAllPoints()
        UI.main:SetPoint(db.point[1], UIParent, db.point[2], db.point[3], db.point[4])
    end)
    resetPos:SetPoint("LEFT", plus, "RIGHT", 10, 0)

    o:SetScript("OnShow", function()
        for _, cb in ipairs(checks) do cb:SetChecked(db[cb.key]) end
        UpdateScaleLabel()
    end)
end

function UI.ToggleOptions()
    if not UI.options then CreateOptions() end
    if UI.options:IsShown() then UI.options:Hide() else UI.options:Show() end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")

local function SafeRegister(event)
    return pcall(ev.RegisterEvent, ev, event)
end

local function RestoreRun()
    local saved = db.current
    if not saved or not db.state or db.state == "idle" then
        run, state = nil, "idle"
        return
    end
    saved.splits = saved.splits or {}
    saved.rares = saved.rares or {}
    saved.seen = saved.seen or {}
    if db.state == "finished" then
        run, state = saved, "finished"
        -- Overtime timestamps don't survive a client restart.
        if run.finishAt and run.finishAt > GetTime() then run.overtime = false end
        return
    end
    -- Running/paused: GetTime() survives /reload but not a client restart.
    local drift = math.abs((GetTime() - saved.start) - (time() - saved.wall))
    if saved.start <= GetTime() and drift < 10 then
        run, state = saved, db.state
    else
        Print("Previous run could not be resumed after a client restart and was reset.")
        run, state = nil, "idle"
        db.current, db.state = nil, "idle"
    end
end

-- Upgrade saved data from older versions. Not part of DEFAULTS on purpose:
-- an old database has no dataVersion, and that is how we know to migrate it.
local function MigrateData()
    local from = db.dataVersion or 1
    if from < 2 then
        -- Version 1 had Gahz'rilla as split 5. Move it to 6; Velratha (5) stays empty.
        local function shift(r)
            if r and r.splits and r.splits[5] and not r.splits[6] then
                r.splits[6] = r.splits[5]
                r.splits[5] = nil
            end
        end
        for _, r in ipairs(db.runs) do shift(r) end
        shift(db.current)
        for id, idx in pairs(db.encounterMap) do
            if idx == 5 then db.encounterMap[id] = 6 end
        end
    end
    db.dataVersion = DATA_VERSION
end

ev:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= ADDON_NAME then return end
        ZFSplitsDB = ZFSplitsDB or {}
        db = ZFSplitsDB
        ApplyDefaults(db, DEFAULTS)
        -- Clean up settings from 1.0 (gold tracking, stored PBs)
        db.showGold, db.pb, db.bestSeg = nil, nil, nil
        MigrateData()
        RebuildStats()
        RestoreRun()
        runStats = stats
        ev:UnregisterEvent("ADDON_LOADED")

    elseif event == "PLAYER_LOGIN" then
        CreateMainFrame()
        UI.main:ClearAllPoints()
        UI.main:SetPoint(db.point[1], UIParent, db.point[2], db.point[3], db.point[4])
        if db.hidden then UI.main:Hide() end
        UpdateDisplay()

    elseif event == "PLAYER_ENTERING_WORLD" then
        local _, isReload = ...
        CheckZone(isReload)

    elseif event == "ZONE_CHANGED_NEW_AREA" then
        CheckZone(false)

    elseif event == "PLAYER_REGEN_DISABLED" then
        if armed and state == "idle" and InZF() then
            Start()
        end

    elseif event == "ENCOUNTER_END" then
        local encounterID, encounterName, _, _, success = ...
        if Readable(success) == 1 then OnBossKilled(Readable(encounterID), Readable(encounterName)) end

    elseif event == "BOSS_KILL" then
        local encounterID, encounterName = ...
        OnBossKilled(Readable(encounterID), Readable(encounterName))

    elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
        if wasInZF then pcall(OnCombatLog) end

    elseif event == "PLAYER_TARGET_CHANGED" then
        liveRare.target = nil
        ScanUnit("target")

    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        ScanUnit("mouseover", true)

    elseif event == "NAME_PLATE_UNIT_ADDED" then
        local unit = ...
        liveRare[unit] = nil
        ScanUnit(unit)

    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        local unit = ...
        ScanUnit(unit)          -- counts the kill if it was removed because it died
        liveRare[unit] = nil

    elseif event == "UNIT_HEALTH" then
        local unit = ...
        if wasInZF and IsWatchedUnit(unit) then ScanUnit(unit) end
    end
end)

ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
SafeRegister("ENCOUNTER_END")
SafeRegister("BOSS_KILL")
SafeRegister("PLAYER_TARGET_CHANGED")
SafeRegister("UPDATE_MOUSEOVER_UNIT")
SafeRegister("NAME_PLATE_UNIT_ADDED")
SafeRegister("NAME_PLATE_UNIT_REMOVED")
SafeRegister("UNIT_HEALTH")
-- The combat log is closed to addons on clients with secret values (Midnight-based,
-- including WoW Forever); registering it there is a forbidden action.
if CombatLogGetCurrentEventInfo and not issecretvalue then
    SafeRegister("COMBAT_LOG_EVENT_UNFILTERED")
end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local function FindRareKey(arg)
    local n = Normalize(arg)
    if n == "" then return nil end
    for _, k in ipairs(RARE_KEYS) do
        if string.find(RARES[k].match, n, 1, true) or string.find(n, RARES[k].match, 1, true) then return k end
    end
end

SLASH_ZFSPLITS1 = "/zfs"
SLASH_ZFSPLITS2 = "/zfsplits"
SlashCmdList["ZFSPLITS"] = function(msg)
    local cmd, arg = string.match(msg or "", "^%s*(%S*)%s*(.-)%s*$")
    cmd = string.lower(cmd or "")
    if cmd == "" or cmd == "toggle" then
        if UI.main:IsShown() then UI.main:Hide(); db.hidden = true
        else UI.main:Show(); db.hidden = false; UpdateDisplay() end
    elseif cmd == "hide" then
        UI.main:Hide(); db.hidden = true
        Print("Window hidden. Type /zfs show to bring it back (the timer keeps running).")
    elseif cmd == "show" then
        UI.main:Show(); db.hidden = false
        UpdateDisplay()
    elseif cmd == "start" then Start()
    elseif cmd == "stop" or cmd == "pause" then Stop()
    elseif cmd == "reset" then Reset()
    elseif cmd == "end" or cmd == "finish" then Finish()
    elseif cmd == "save" then Save()
    elseif cmd == "split" then ManualSplit()
    elseif cmd == "rare" or cmd == "unrare" then
        local k = FindRareKey(arg)
        if not k then
            Print("Usage: /zfs rare zerillis|dustwraith|sandarr   (/zfs unrare <name> to clear)")
        elseif cmd == "rare" then
            RareKilled(k, true)
        else
            ClearRare(k)
        end
    elseif cmd == "history" then UI.ToggleHistory()
    elseif cmd == "options" or cmd == "config" then UI.ToggleOptions()
    elseif cmd == "lock" then
        db.locked = not db.locked
        Print(db.locked and "Window locked." or "Window unlocked.")
    elseif cmd == "scale" then
        local s = tonumber(arg)
        if s and s >= 0.5 and s <= 2 then
            db.scale = s; layoutSig = nil; UpdateDisplay()
        else
            Print("Usage: /zfs scale 0.5-2")
        end
    elseif cmd == "debug" then
        local name, instType, _, _, _, _, _, instID = GetInstanceInfo()
        Print(string.format("Zone: %s (%s) instanceID=%s  inZF=%s  state=%s  armed=%s  overtime=%s",
            tostring(name), tostring(instType), tostring(instID), tostring(InZF()), state,
            tostring(armed), tostring(run and run.overtime)))
        if UnitExists("target") then
            -- What the game lets addons read about the target. "secret" means hidden:
            -- the value can be shown but not compared, so it can't be used for detection.
            local function Probe(label, fn, ...)
                if not fn then return label .. "=n/a" end
                local ok, v = pcall(fn, ...)
                if not ok then return label .. "=error" end
                if IsSecret(v) then
                    local ok2, s = pcall(string.format, "%s", v)
                    return label .. "=secret(" .. (ok2 and s or "?") .. ")"
                end
                return label .. "=" .. tostring(v)
            end
            Print("Target: " .. Probe("name", UnitName, "target") .. "  " .. Probe("guid", UnitGUID, "target"))
            Print("  " .. table.concat({
                Probe("class", UnitClassification, "target"),
                Probe("type", UnitCreatureType, "target"),
                Probe("level", UnitLevel, "target"),
                Probe("dead", UnitIsDead, "target"),
            }, "  "))
            local hidden = C_Secrets and C_Secrets.ShouldUnitIdentityBeSecret
            Print("  " .. Probe("identityHidden", hidden, "target") .. "  " .. Probe("inCombat", UnitAffectingCombat, "player"))
            local known = Identify("target")
            local guess = not known and InferRare("target")
            local match = "none"
            if known then
                match = known.kind .. ":" .. tostring(known.index or known.key)
            elseif guess then
                match = "guess:" .. (guess.ambiguous and "dustwraith/sandarr" or guess.key)
            end
            Print("  match=" .. match)
        end
    else
        Print("v" .. VERSION .. " commands:")
        print("  /zfs - toggle window   /zfs hide | show")
        print("  /zfs start | stop | reset | end | save")
        print("  /zfs split - manual split for the current boss")
        print("  /zfs rare <name> | unrare <name> - mark/clear a rare kill")
        print("  /zfs history | options | lock | scale <n> | debug")
    end
end
