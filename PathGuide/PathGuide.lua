--[[
  Path Guide  -  travel planner for WoW Forever (Alliance and Horde): pick a destination and the addon
  Travel planner for WoW Forever (Alliance): pick a destination and the addon
  finds the fastest mix of walking, flying, boats and the Deeprun Tram,
  using only the flight points YOU have unlocked.
]]

local ADDON_NAME = ...
local BR = {}
_G.PathGuide = BR

local sqrt, abs, pi, floor = math.sqrt, math.abs, math.pi, math.floor
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
local tinsert, tremove = table.insert, table.remove

local PREFIX = "|cff33ccffPath Guide|r: "
local function say(msg) print(PREFIX .. msg) end

local DEFAULTS = {
    locked = false, hidden = false,
    point = "CENTER", relPoint = "CENTER", x = 0, y = 120, mmAngle = 225,
    walk = 7, -- yards per second you move on foot (7 = no mount, 11 = 60% mount)
    chars = {},
}

local db, charDB

------------------------------------------------------------------------
-- Tunables for time estimates (seconds / yards)
------------------------------------------------------------------------
local WALK_FACTOR   = 1.35  -- real paths are longer than a straight line
local FLY_SPEED     = 28    -- yards/second on a flight path
local FLY_FACTOR    = 1.15
local FLY_OVERHEAD  = 25    -- talk to master + take off + landing
local FLY_FIXED     = 120   -- used when a node has no usable coordinates
local ZEP_WAIT   = 150   -- average wait for a zeppelin
local BOAT_WAIT     = 150   -- average wait for a boat
local TRAM_WAIT     = 45
local ISLAND_WALK   = 1200  -- island nodes can only be walked to within this range

------------------------------------------------------------------------
-- Static data (Alliance, Horde and neutral nodes, WoW Forever). x,y = zone map coords 0-100.
-- Coordinates are approximate: they are only used to estimate times.
------------------------------------------------------------------------
local NODE_LIST = {
    -- Eastern Kingdoms
    { id="sw", f="A",  name="Stormwind",           zone="Stormwind City",          x=66.3, y=62.2, cont="EK", fp=true },
    { id="swh", f="A", name="Stormwind Harbor",    zone="Stormwind City",          x=22.0, y=22.0, cont="EK", dock=true },
    { id="swt", f="A", name="Deeprun Tram (Stormwind)", zone="Stormwind City",     x=69.0, y=30.0, cont="EK", dock=true },
    { id="if", f="A",  name="Ironforge",           zone="Ironforge",               x=55.5, y=47.8, cont="EK", fp=true },
    { id="ift", f="A", name="Deeprun Tram (Ironforge)", zone="Ironforge",          x=75.0, y=52.0, cont="EK", dock=true },
    { id="mh", f="A",  name="Menethil Harbor",     zone="Wetlands",                x=9.5,  y=59.7, cont="EK", fp=true },
    { id="ss", f="A",  name="Southshore",          zone="Hillsbrad Foothills",     x=49.4, y=52.2, cont="EK", fp=true },
    { id="ap", f="A",  name="Aerie Peak",          zone="The Hinterlands",         x=11.1, y=46.1, cont="EK", fp=true },
    { id="th", f="A",  name="Thelsamar",           zone="Loch Modan",              x=33.9, y=50.9, cont="EK", fp=true },
    { id="dk", f="A",  name="Darkshire",           zone="Duskwood",                x=77.5, y=44.3, cont="EK", fp=true },
    { id="sh", f="A",  name="Sentinel Hill",       zone="Westfall",                x=56.5, y=52.6, cont="EK", fp=true },
    { id="lk", f="A",  name="Lakeshire",           zone="Redridge Mountains",      x=30.6, y=59.4, cont="EK", fp=true },
    { id="cw", f="A",  name="Chillwind Camp",      zone="Western Plaguelands",     x=43.0, y=85.1, cont="EK", fp=true },
    { id="lh",  name="Light's Hope Chapel", zone="Eastern Plaguelands",     x=80.7, y=57.9, cont="EK", fp=true },
    { id="rp", f="A",  name="Refuge Pointe",       zone="Arathi Highlands",        x=45.8, y=46.1, cont="EK", fp=true },
    { id="mv", f="A",  name="Morgan's Vigil",      zone="Burning Steppes",         x=84.1, y=68.3, cont="EK", fp=true },
    { id="tp",  name="Thorium Point",       zone="Searing Gorge",           x=37.9, y=30.6, cont="EK", fp=true },
    { id="bb",  name="Booty Bay",           zone="Stranglethorn Vale",      zone2="Cape of Stranglethorn", x=27.5, y=77.8, x2=40.5, y2=73.5, cont="EK", fp=true },
    { id="ng", f="A",  name="Nethergarde Keep",    zone="Blasted Lands",           x=65.5, y=24.3, cont="EK", fp=true },
    { id="fk", f="A",  name="Farholde Keep",       zone="Riverglades",             nocoords=true, cont="EK", fp=true },
    -- Kalimdor
    { id="ab", f="A",  name="Auberdine",           zone="Darkshore",               x=36.3, y=44.4, cont="KAL", fp=true },
    { id="ru", f="A",  name="Rut'theran Village",  zone="Teldrassil",              x=58.4, y=94.0, cont="KAL", fp=true, isl="teldrassil" },
    { id="as", f="A",  name="Astranaar",           zone="Ashenvale",               x=34.4, y=48.0, cont="KAL", fp=true },
    { id="st", f="A",  name="Stonetalon Peak",     zone="Stonetalon Mountains",    x=36.4, y=7.2,  cont="KAL", fp=true },
    { id="nj", f="A",  name="Nijel's Point",       zone="Desolace",                x=64.8, y=10.2, cont="KAL", fp=true },
    { id="fm", f="A",  name="Feathermoon Stronghold", zone="Feralas",              x=30.2, y=43.2, cont="KAL", fp=true, isl="feathermoon" },
    { id="ta", f="A",  name="Thalanaar",           zone="Thousand Needles",        x=89.5, y=46.1, cont="KAL", fp=true },
    { id="tm", f="A",  name="Theramore",           zone="Dustwallow Marsh",        x=67.5, y=51.3, cont="KAL", fp=true, isl="theramore" },
    { id="gz",  name="Gadgetzan",           zone="Tanaris",                 x=51.0, y=29.3, cont="KAL", fp=true },
    { id="mr",  name="Marshal's Refuge",    zone="Un'Goro Crater",          x=45.2, y=5.8,  cont="KAL", fp=true },
    { id="ch",  name="Cenarion Hold",       zone="Silithus",                x=48.8, y=36.5, cont="KAL", fp=true },
    { id="tg", f="A",  name="Talonbranch Glade",   zone="Felwood",                 x=62.5, y=24.2, cont="KAL", fp=true },
    { id="tl", f="A",  name="Talrendis Point",     zone="Azshara",                 x=11.9, y=77.6, cont="KAL", fp=true },
    { id="mg",  name="Moonglade",           zone="Moonglade",               x=48.1, y=67.4, cont="KAL", fp=true },
    { id="nh",  name="Nighthaven",          zone="Moonglade",               x=52.0, y=40.0, cont="KAL", fp=true },
    { id="ev",  name="Everlook",            zone="Winterspring",            x=62.3, y=36.6, cont="KAL", fp=true },
    { id="rt",  name="Ratchet",             zone="The Barrens",             x=63.1, y=37.2, cont="KAL", fp=true },
    { id="tf",  name="Tainted Foothills",   zone="Mount Hyjal",             nocoords=true, cont="KAL", fp=true },
    { id="se",  name="Summit of Eternity",  zone="Mount Hyjal",             nocoords=true, cont="KAL", fp=true },
    -- Horde (Eastern Kingdoms)
    { id="ug",  f="H", name="Undercity",           zone="Undercity",               x=63.3, y=48.6, cont="EK", fp=true },
    { id="ugz", f="H", name="Undercity Zeppelin Tower", zone="Tirisfal Glades",    x=60.4, y=58.7, cont="EK", dock=true },
    { id="tmil",f="H", name="Tarren Mill",         zone="Hillsbrad Foothills",     zone2="Alterac Mountains", x=60.1, y=18.6, cont="EK", fp=true },
    { id="hf",  f="H", name="Hammerfall",          zone="Arathi Highlands",        x=73.8, y=32.7, cont="EK", fp=true },
    { id="kg",  f="H", name="Kargath",             zone="Badlands",                x=3.9,  y=44.8, cont="EK", fp=true },
    { id="fc",  f="H", name="Flame Crest",         zone="Burning Steppes",         x=65.2, y=24.2, cont="EK", fp=true },
    { id="rm",  f="H", name="Rog'mar",             zone="Riverglades",             nocoords=true, cont="EK", fp=true },
    { id="sep", f="H", name="The Sepulcher",       zone="Silverpine Forest",       x=45.5, y=42.6, cont="EK", fp=true },
    { id="sn",  f="H", name="Stonard",             zone="Swamp of Sorrows",        x=45.1, y=57.2, cont="EK", fp=true },
    { id="rv",  f="H", name="Revantusk Village",   zone="The Hinterlands",         x=78.1, y=81.1, cont="EK", fp=true },
    { id="gg",  f="H", name="Grom'gol",            zone="Stranglethorn Vale",      x=32.3, y=29.3, cont="EK", fp=true },
    { id="ggz", f="H", name="Grom'gol Zeppelin Tower", zone="Stranglethorn Vale",  x=31.5, y=28.9, cont="EK", dock=true },
    -- Horde (Kalimdor)
    { id="og",  f="H", name="Orgrimmar",           zone="Orgrimmar",               x=45.1, y=63.9, cont="KAL", fp=true },
    { id="ogz", f="H", name="Orgrimmar Zeppelin Tower", zone="Durotar",            x=50.9, y=13.8, cont="KAL", dock=true },
    { id="tb",  f="H", name="Thunder Bluff",       zone="Thunder Bluff",           x=47.0, y=49.8, cont="KAL", fp=true },
    { id="spt", f="H", name="Splintertree Post",   zone="Ashenvale",               x=73.2, y=61.0, cont="KAL", fp=true },
    { id="zg",  f="H", name="Zoram'gar Outpost",   zone="Ashenvale",               x=12.2, y=33.7, cont="KAL", fp=true },
    { id="vm",  f="H", name="Valormok",            zone="Azshara",                 x=22.1, y=52.0, cont="KAL", fp=true },
    { id="sp",  f="H", name="Shadowprey Village",  zone="Desolace",                x=24.2, y=68.2, cont="KAL", fp=true },
    { id="bw",  f="H", name="Brackenwall Village", zone="Dustwallow Marsh",        x=35.6, y=56.4, cont="KAL", fp=true },
    { id="bv",  f="H", name="Bloodvenom Post",     zone="Felwood",                 x=34.4, y=53.9, cont="KAL", fp=true },
    { id="cm",  f="H", name="Camp Mojache",        zone="Feralas",                 x=75.4, y=44.4, cont="KAL", fp=true },
    { id="sr",  f="H", name="Sun Rock Retreat",    zone="Stonetalon Mountains",    x=45.2, y=59.5, cont="KAL", fp=true },
    { id="ct",  f="H", name="Camp Taurajo",        zone="The Barrens",             x=44.4, y=59.1, cont="KAL", fp=true },
    { id="cr",  f="H", name="Crossroads",          zone="The Barrens",             x=51.5, y=30.4, cont="KAL", fp=true },
    { id="fw",  f="H", name="Freewind Post",       zone="Thousand Needles",        x=45.1, y=49.1, cont="KAL", fp=true },
}

local NODES = {}
for _, n in ipairs(NODE_LIST) do NODES[n.id] = n end


-- Display names: zone / city (what players know), village kept as a hint.
local LABEL = {
    sw = "Stormwind", swh = "Stormwind Harbor", swt = "Deeprun Tram", ["if"] = "Ironforge", ift = "Deeprun Tram",
    mh = "Wetlands", ss = "Hillsbrad Foothills", ap = "The Hinterlands", th = "Loch Modan", dk = "Duskwood",
    sh = "Westfall", lk = "Redridge Mountains", cw = "Western Plaguelands", lh = "Eastern Plaguelands",
    rp = "Arathi Highlands", mv = "Burning Steppes", tp = "Searing Gorge", bb = "Stranglethorn Vale",
    ng = "Blasted Lands", fk = "Riverglades",
    ab = "Darkshore", ru = "Teldrassil", as = "Ashenvale", st = "Stonetalon Mountains", nj = "Desolace",
    fm = "Feralas", ta = "Thousand Needles", tm = "Dustwallow Marsh", gz = "Tanaris", mr = "Un'Goro Crater",
    ch = "Silithus", tg = "Felwood", tl = "Azshara", mg = "Moonglade", nh = "Moonglade", ev = "Winterspring",
    rt = "The Barrens", tf = "Mount Hyjal", se = "Mount Hyjal",
    ug = "Undercity", ugz = "Undercity Zeppelin", tmil = "Hillsbrad Foothills", hf = "Arathi Highlands",
    kg = "Badlands", fc = "Burning Steppes", rm = "Riverglades", sep = "Silverpine Forest",
    sn = "Swamp of Sorrows", rv = "The Hinterlands", gg = "Stranglethorn Vale", ggz = "Grom'gol Zeppelin",
    og = "Orgrimmar", ogz = "Orgrimmar Zeppelin", tb = "Thunder Bluff", spt = "Ashenvale", zg = "Ashenvale",
    vm = "Azshara", sp = "Desolace", bw = "Dustwallow Marsh", bv = "Felwood", cm = "Feralas",
    sr = "Stonetalon Mountains", ct = "The Barrens", cr = "The Barrens", fw = "Thousand Needles",
}
local SHORT = { ugz = "Undercity", ggz = "Grom'gol", ogz = "Orgrimmar" }
for id, n in pairs(NODES) do n.label = LABEL[id] or n.name; n.short = SHORT[id] end

-- Direct flight connections (from the WoW Forever flight master tables), per faction.
local FLIGHT_A = {
    rp = "ap if mh ss th",      ng = "dk mv sw",          mv = "fk lk ng sw tp",
    ["if"] = "ap cw lh mh rp ss sw th tp",                dk = "bb lk ng sh sw",
    lh = "ap cw if",           ss = "ap cw if mh rp",     th = "fk if mh rp",
    lk = "dk fk mv sh sw",     fk = "lk mv th",           tp = "if mv",
    sw = "bb dk if lk mv ng sh", bb = "dk sh sw",         ap = "cw if lh rp ss",
    cw = "ap if lh ss",        sh = "bb dk lk sw",        mh = "if rp ss th",
    as = "ab st tl",           tl = "as ab ev rt tg tm",
    ab = "as fm mg nj ru st tg tl tm",                    nj = "ab fm st tm",
    tm = "ab gz nj rt tl ta",  tg = "ab ev mg tl",        fm = "ab ch nj ta",
    ta = "fm gz tm",           mg = "ab ev tg",           nh = "ru",
    st = "as ab nj",           gz = "ch mr ta tm",        ru = "ab",
    ch = "fm gz mr",           ev = "mg tf tg tl",        rt = "tl tm",
    mr = "ch gz",              se = "tf",                 tf = "ev se",
}
local FLIGHT_H = {
    tmil = "hf rv sep ug",     hf = "kg rv rm tmil ug",   kg = "bb fc gg hf rm sn tp ug",
    fc = "kg rm sn tp",        lh = "rv ug",              rm = "fc hf kg sn",
    tp = "fc kg",              sep = "tmil ug",           bb = "gg kg sn",
    gg = "bb kg sn",           sn = "bb fc gg kg rm",     rv = "hf lh tmil ug",
    ug = "hf kg lh rv tmil sep",
    spt = "cr og vm zg",       zg = "cr spt",             vm = "bv cr ev og spt tb",
    sp = "cm sr tb",           og = "bv bw cr ev gz spt tb vm", bw = "cr gz og tb",
    bv = "cr ev mg og vm",     cm = "ch cr fw gz sp tb",  mg = "bv ev",
    nh = "tb",                 tb = "bw cm ct cr fw gz og sp sr vm", ch = "cm gz mr",
    sr = "cr sp tb",           gz = "bw cm ch cr fw mr og tb", ct = "cr fw tb",
    cr = "bv bw cm ct fw gz og rt spt sr tb vm zg",       fw = "cm ct cr gz tb",
    ev = "bv mg og tf vm",     rt = "cr",                 mr = "ch gz",
    se = "tf",                 tf = "ev se",
}

-- Boats, zeppelins and tram: { from, to, ride seconds, kind, wait seconds, label, faction (nil = both) }
local TRANSPORT = {
    { "swh", "ab", 200, "boat", BOAT_WAIT, "Boat", "A" },
    { "ab",  "swh", 200, "boat", BOAT_WAIT, "Boat", "A" },
    { "ab",  "mh", 200, "boat", BOAT_WAIT, "Boat (loop)", "A" },
    { "mh",  "ss", 120, "boat", BOAT_WAIT, "Boat (loop)", "A" },
    { "ss",  "ab", 240, "boat", BOAT_WAIT, "Boat (loop)", "A" },
    { "mh",  "tm", 180, "boat", BOAT_WAIT, "Boat", "A" },
    { "tm",  "mh", 180, "boat", BOAT_WAIT, "Boat", "A" },
    { "ru",  "ab", 120, "boat", BOAT_WAIT, "Boat", "A" },
    { "ab",  "ru", 120, "boat", BOAT_WAIT, "Boat", "A" },
    { "bb",  "rt", 150, "boat", BOAT_WAIT, "Boat" },
    { "rt",  "bb", 150, "boat", BOAT_WAIT, "Boat" },
    { "swt", "ift", 90, "tram", TRAM_WAIT, "Deeprun Tram", "A" },
    { "ift", "swt", 90, "tram", TRAM_WAIT, "Deeprun Tram", "A" },
    { "ogz", "ugz", 240, "zep", ZEP_WAIT, "Zeppelin", "H" },
    { "ugz", "ogz", 240, "zep", ZEP_WAIT, "Zeppelin", "H" },
    { "ugz", "ggz", 240, "zep", ZEP_WAIT, "Zeppelin", "H" },
    { "ggz", "ugz", 240, "zep", ZEP_WAIT, "Zeppelin", "H" },
    { "ogz", "ggz", 300, "zep", ZEP_WAIT, "Zeppelin", "H" },
    { "ggz", "ogz", 300, "zep", ZEP_WAIT, "Zeppelin", "H" },
}

-- Faction-dependent data. Rebuilt in place by SetFaction so every reference stays valid.
local FACTION = "A"
local ACTIVE = {}      -- nodes the current faction can use
local DEST = {}        -- destination groups (one per zone)
local FLY = {}         -- flight adjacency
local TRANS_FROM = {}  -- boats / zeppelins / tram by origin

local function wipe(t) for k in pairs(t) do t[k] = nil end end

local function SetFaction(code)
    FACTION = (code == "H") and "H" or "A"
    wipe(ACTIVE); wipe(DEST); wipe(FLY); wipe(TRANS_FROM)
    local byLabel = {}
    for _, n in ipairs(NODE_LIST) do
        if not n.f or n.f == FACTION then
            tinsert(ACTIVE, n)
            if n.fp then
                local g = byLabel[n.label]
                if not g then
                    g = { label = n.label, nodes = {}, cont = n.cont, zone = n.zone, villages = {} }
                    byLabel[n.label] = g
                    tinsert(DEST, g)
                end
                tinsert(g.nodes, n)
                if n.name ~= n.label then tinsert(g.villages, n.name) end
            end
        end
    end
    for _, g in ipairs(DEST) do g.village = table.concat(g.villages, " / ") end
    table.sort(DEST, function(a, b)
        if a.cont ~= b.cont then return a.cont < b.cont end
        return a.label < b.label
    end)
    local src = (FACTION == "H") and FLIGHT_H or FLIGHT_A
    for a, list in pairs(src) do
        for b in list:gmatch("%S+") do
            FLY[a] = FLY[a] or {}; FLY[b] = FLY[b] or {}
            FLY[a][b] = true; FLY[b][a] = true
        end
    end
    for _, t in ipairs(TRANSPORT) do
        if not t[7] or t[7] == FACTION then
            TRANS_FROM[t[1]] = TRANS_FROM[t[1]] or {}
            tinsert(TRANS_FROM[t[1]], t)
        end
    end
end

local function DetectFaction()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    if f == "Horde" then return "H" end
    return "A"
end
SetFaction(DetectFaction())

-- Taxi map names -> node ids ("Stormwind, Elwynn Forest" -> "stormwind")
local function Norm(s)
    s = (s or ""):lower()
    s = s:match("^([^,]+)") or s
    s = s:gsub("^the ", ""):gsub("^%s+", ""):gsub("%s+$", "")
    return s
end
local ALIAS = {}
for _, n in ipairs(NODE_LIST) do
    if n.fp then ALIAS[Norm(n.name)] = n.id end
end
local EXTRA_ALIAS = {
    ["theramore isle"] = "tm", ["feathermoon"] = "fm", ["feathermoon stronghold"] = "fm",
    ["thal'darah overlook"] = "st", ["stonetalon peak"] = "st", ["south of lake elune'ara"] = "mg",
    ["stormwind city"] = "sw", ["trade district"] = "sw", ["the great forge"] = "if",
    ["rut'theran"] = "ru", ["grom'gol base camp"] = "gg", ["tarren mill"] = "tmil", ["the sepulcher"] = "sep",
    ["rut'theran"] = "ru", ["marshal's refuge"] = "mr", ["marshals refuge"] = "mr",
}
for k, v in pairs(EXTRA_ALIAS) do ALIAS[k] = v end

------------------------------------------------------------------------
-- Map / world coordinates
------------------------------------------------------------------------

local function HasMapAPI()
    return C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition
        and C_Map.GetWorldPosFromMapPos and C_Map.GetMapInfo and CreateVector2D
end

local function PlayerMapPos()
    local mapID = C_Map.GetBestMapForUnit("player")
    if not mapID then return end
    local pos = C_Map.GetPlayerMapPosition(mapID, "player")
    if not pos then return end
    local x, y = pos:GetXY()
    if not x or (x == 0 and y == 0) then return end
    return mapID, x, y
end

local function ToWorld(mapID, x, y)
    local inst, v = C_Map.GetWorldPosFromMapPos(mapID, CreateVector2D(x, y))
    if not v then return end
    local wx, wy = v:GetXY()
    return inst, wx, wy
end

local axesCache = {}
local function Axes(mapID)
    local a = axesCache[mapID]
    if a then return a end
    local _, x0, y0 = ToWorld(mapID, 0.5, 0.5)
    local _, x1, y1 = ToWorld(mapID, 0.6, 0.5)
    local _, x2, y2 = ToWorld(mapID, 0.5, 0.6)
    if not (x0 and x1 and x2) then return end
    local ex, ey = x1 - x0, y1 - y0
    local sx, sy = x2 - x0, y2 - y0
    local el, sl = sqrt(ex * ex + ey * ey), sqrt(sx * sx + sy * sy)
    if el == 0 or sl == 0 then return end
    a = { nx = -sx / sl, ny = -sy / sl, wx = -ex / el, wy = -ey / el }
    axesCache[mapID] = a
    return a
end

local function PlayerWorld()
    local mapID, x, y = PlayerMapPos()
    if not mapID then return end
    local inst, wx, wy = ToWorld(mapID, x, y)
    if not wx then return end
    return inst, wx, wy, mapID
end

local function Dist(ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    return sqrt(dx * dx + dy * dy)
end

-- zone name -> uiMapID (built once)
local mapIndex
local function BuildMapIndex()
    mapIndex = {}
    for id = 1, 2500 do
        local ok, info = pcall(C_Map.GetMapInfo, id)
        if ok and info and info.name then
            local key = info.name:lower()
            local prefer = (info.mapType == 3) -- Zone
            local cur = mapIndex[key]
            if not cur or (prefer and not cur.zone) then
                mapIndex[key] = { id = id, zone = prefer }
            end
        end
    end
end

local function NodeWorld(n)
    if n.w ~= nil then return n.w or nil end
    n.w = false
    if n.nocoords then return nil end
    if not mapIndex then BuildMapIndex() end
    local tries = { { n.zone, n.x, n.y } }
    if n.zone2 then tinsert(tries, { n.zone2, n.x2 or n.x, n.y2 or n.y }) end
    for _, t in ipairs(tries) do
        local e = mapIndex[t[1]:lower()]
        if e then
            local inst, wx, wy = ToWorld(e.id, t[2] / 100, t[3] / 100)
            if wx then
                n.w = { inst = inst, x = wx, y = wy, map = e.id }
                return n.w
            end
        end
    end
    return nil
end

------------------------------------------------------------------------
-- Known flight points (learned when you open any flight master map)
------------------------------------------------------------------------

local function CharKey()
    return (UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "?")
end

local function Known() return charDB.known end

local function ScanTaxi(silent)
    if not (NumTaxiNodes and TaxiNodeName and TaxiNodeGetType) then return 0 end
    local n = NumTaxiNodes() or 0
    local added = 0
    for i = 1, n do
        local ty = TaxiNodeGetType(i)
        if ty and ty ~= "NONE" then
            local id = ALIAS[Norm(TaxiNodeName(i))]
            if id and not charDB.known[id] then
                charDB.known[id] = true
                added = added + 1
                if not silent then
                    local nd = NODES[id]
                    say("Learned flight point: " .. nd.label .. (nd.name ~= nd.label and (" (" .. nd.name .. ")") or ""))
                end
            end
        end
    end
    return added
end

local function KnownCount()
    local c = 0
    for _, n in ipairs(ACTIVE) do if n.fp and charDB.known[n.id] then c = c + 1 end end
    return c
end

------------------------------------------------------------------------
-- Planner (Dijkstra over walk / fly / boat / tram edges, in seconds)
------------------------------------------------------------------------

local function FmtTime(sec)
    sec = floor(sec + 0.5)
    if sec >= 3600 then return string.format("%dh%02dm", floor(sec / 3600), floor((sec % 3600) / 60)) end
    return string.format("%d:%02d", floor(sec / 60), sec % 60)
end

local function IslandOK(u, v, d)
    local iu, iv = u.isl, v.isl
    if not iu and not iv then return true end
    if iu == iv then return true end
    return d <= ISLAND_WALK
end

local function Plan(destId, known, startW, banned)
    local dist, prev, done = { ["@"] = 0 }, {}, {}
    local startNode = { w = startW }

    local function worldOf(id)
        if id == "@" then return startW end
        return NodeWorld(NODES[id])
    end
    local function nodeOf(id) return id == "@" and startNode or NODES[id] end

    local function relax(u, v, cost, kind, extra)
        if banned and kind ~= "walk" and banned[kind .. "|" .. u .. "|" .. v] then return end
        local nd = dist[u] + cost
        if not dist[v] or nd < dist[v] - 1e-9 then
            dist[v] = nd
            prev[v] = { from = u, kind = kind, t = cost, info = extra }
        end
    end

    while true do
        local u, ud
        for id, d in pairs(dist) do
            if not done[id] and (not ud or d < ud) then u, ud = id, d end
        end
        if not u or u == destId then break end
        done[u] = true

        local uw = worldOf(u)
        local un = nodeOf(u)

        -- walking
        if uw then
            for _, v in ipairs(ACTIVE) do
                if v.id ~= u and not done[v.id] then
                    local vw = NodeWorld(v)
                    if vw and vw.inst == uw.inst then
                        local d = Dist(uw.x, uw.y, vw.x, vw.y)
                        if IslandOK(un, v, d) then
                            relax(u, v.id, d * WALK_FACTOR / db.walk, "walk")
                        end
                    end
                end
            end
        end

        -- flying (both ends must be unlocked)
        if u ~= "@" and known[u] and FLY[u] then
            for v in pairs(FLY[u]) do
                if known[v] and not done[v] then
                    local vw = NodeWorld(NODES[v])
                    local t
                    if uw and vw and uw.inst == vw.inst then
                        t = FLY_OVERHEAD + Dist(uw.x, uw.y, vw.x, vw.y) * FLY_FACTOR / FLY_SPEED
                    else
                        t = FLY_FIXED
                    end
                    relax(u, v, t, "fly")
                end
            end
        end

        -- boats / tram
        if TRANS_FROM[u] then
            for _, tr in ipairs(TRANS_FROM[u]) do
                if not done[tr[2]] then
                    relax(u, tr[2], tr[5] + tr[3], tr[4], tr[6])
                end
            end
        end
    end

    if not dist[destId] then return nil end
    local steps, cur = {}, destId
    while cur ~= "@" do
        local p = prev[cur]
        tinsert(steps, 1, { kind = p.kind, a = p.from, b = cur, t = p.t, label = p.info })
        cur = p.from
    end
    return steps, dist[destId]
end

local function AllKnown()
    local k = {}
    for _, n in ipairs(ACTIVE) do if n.fp then k[n.id] = true end end
    return k
end


------------------------------------------------------------------------
-- Route model
------------------------------------------------------------------------

local RefreshUI -- defined below

local function Lbl(id) return NODES[id].label end

local function Place(id)
    local n = NODES[id]
    if n.fp and n.name ~= n.label then return n.label .. " (" .. n.name .. ")" end
    return n.label
end

local KIND_TAG = { walk = "WALK", fly = "FLY", boat = "BOAT", tram = "TRAM", zep = "ZEP", hearth = "HOME" }

local function StepText(s)
    if s.kind == "walk" then return "Walk to " .. Place(s.b)
    elseif s.kind == "fly" then
        local a, b = Lbl(s.a), Lbl(s.b)
        if a == b then a, b = NODES[s.a].name, NODES[s.b].name end   -- same zone: show the villages
        return "Fly: " .. a .. " > " .. b
    elseif s.kind == "boat" then return "Boat: " .. Lbl(s.a) .. " > " .. Lbl(s.b)
    elseif s.kind == "hearth" then return "Hearthstone: " .. Lbl(s.b)
    elseif s.kind == "zep" then return "Zeppelin: " .. (NODES[s.a].short or Lbl(s.a)) .. " > " .. (NODES[s.b].short or Lbl(s.b))
    else
        local from, to = "Stormwind", "Ironforge"
        if s.a == "ift" then from, to = "Ironforge", "Stormwind" end
        return "Deeprun Tram: " .. from .. " > " .. to
    end
end

-- Short text for the compact tracker: "Fly to Dustwallow Marsh".
local KIND_VERB = { walk = "Walk", fly = "Fly", boat = "Boat", tram = "Tram", zep = "Zeppelin", hearth = "Hearth" }
local function ShortDest(s)
    if s.kind == "tram" then return (s.b == "ift") and "Ironforge" or "Stormwind" end
    return NODES[s.b].short or Lbl(s.b)
end
local function ShortText(s)
    return KIND_VERB[s.kind] .. " to " .. ShortDest(s)
end

-- Sub line (grey): connections the flight makes on the way, with times.
local function StepSub(s)
    if s.kind == "hearth" then
        if s.wait and s.wait > 1 then return "Hearthstone on cooldown  -  ready in " .. FmtTime(s.wait) end
        return "Hearthstone ready"
    end
    if s.kind == "fly" and s.legs and #s.legs > 1 then
        local via, times = {}, {}
        for i, leg in ipairs(s.legs) do
            if i > 1 then tinsert(via, Lbl(leg.from)) end
            tinsert(times, FmtTime(leg.t))
        end
        return "via " .. table.concat(via, ", ") .. "  (" .. table.concat(times, " + ") .. ")"
    end
    return nil
end

-- A flight is ONE step even if the gryphon connects on the way: merge fly legs.
local function MergeFlights(steps)
    local out = {}
    for _, s in ipairs(steps) do
        local last = out[#out]
        if s.kind == "fly" and last and last.kind == "fly" then
            last.b = s.b
            last.t = last.t + s.t
            tinsert(last.legs, { from = s.a, to = s.b, t = s.t })
        else
            if s.kind == "fly" then s.legs = { { from = s.a, to = s.b, t = s.t } } end
            tinsert(out, s)
        end
    end
    return out
end

local route -- active route

local function Signature(steps)
    local t = {}
    for _, st in ipairs(steps) do
        if st.kind ~= "walk" then tinsert(t, st.kind .. ":" .. st.a .. ">" .. st.b) end
    end
    return table.concat(t, "|")
end

-- Returns the fastest route and the fastest DIFFERENT route (different flights/boats).
local function PlanOptions(group, known, startW)
    local cands, best = {}, nil
    for _, n in ipairs(group.nodes) do
        local steps, total = Plan(n.id, known, startW)
        if steps then
            local c = { raw = steps, total = total, node = n }
            tinsert(cands, c)
            if not best or total < best.total then best = c end
        end
    end
    if not best then return nil end

    local function build(c)
        local st = {}
        for i, x in ipairs(c.raw) do st[i] = { kind = x.kind, a = x.a, b = x.b, t = x.t, label = x.label } end
        if st[1] and st[1].kind == "walk" and st[1].t < 3 and #st > 1 then tremove(st, 1) end
        st = MergeFlights(st)
        return { steps = st, total = c.total, sig = Signature(st) }
    end

    local o1 = build(best)
    local alts, seen = {}, { [o1.sig] = true }
    local function consider(c)
        local o = build(c)
        if not seen[o.sig] then seen[o.sig] = true; tinsert(alts, o) end
    end

    -- ban edges and re-plan until the merged route is really different
    local function explore(node, banned)
        local ban = {}
        for k in pairs(banned) do ban[k] = true end
        for _ = 1, 6 do
            local steps, total = Plan(node.id, known, startW, ban)
            if not steps then return end
            local c = { raw = steps, total = total, node = node }
            local o = build(c)
            if not seen[o.sig] then seen[o.sig] = true; tinsert(alts, o) return end
            for _, x in ipairs(steps) do
                if x.kind ~= "walk" then ban[x.kind .. "|" .. x.a .. "|" .. x.b] = true end
            end
        end
    end

    for _, c in ipairs(cands) do if c ~= best then consider(c) end end   -- other flight point of the zone
    local all = {}
    for _, x in ipairs(best.raw) do
        if x.kind ~= "walk" then
            local key = x.kind .. "|" .. x.a .. "|" .. x.b
            all[key] = true
            explore(best.node, { [key] = true })
        end
    end
    if next(all) then explore(best.node, all) end   -- avoid every boat/flight/tram of the best route at once
    -- drop silly alternatives (much slower than the best route)
    for i = #alts, 1, -1 do
        if alts[i].total > o1.total * 2.5 + 120 then tremove(alts, i) end
    end
    table.sort(alts, function(x, y) return x.total < y.total end)
    return o1, alts[1]
end


------------------------------------------------------------------------
-- Hearthstone: where it is bound, whether it is ready, and the "Hearthstone route"
------------------------------------------------------------------------

local HS_ITEM, HS_CAST = 6948, 15   -- item id; seconds for the cast + loading screen

-- Inns that are not flight points (zone map coords, approximate).
local INNS = {
    ["goldshire"] = { "Elwynn Forest", 43.8, 65.9 }, ["kharanos"] = { "Dun Morogh", 47.3, 52.5 },
    ["dolanaar"] = { "Teldrassil", 55.7, 59.7 }, ["razor hill"] = { "Durotar", 51.5, 41.5 },
    ["sen'jin village"] = { "Durotar", 56.3, 73.3 }, ["brill"] = { "Tirisfal Glades", 59.0, 51.9 },
    ["bloodhoof village"] = { "Mulgore", 47.0, 57.2 }, ["darnassus"] = { "Darnassus", 67.2, 15.2 },
}

local function ResolveBind(text)
    local key = Norm(text)
    local w
    for _, n in ipairs(ACTIVE) do
        if n.fp and (Norm(n.name) == key or Norm(n.label) == key) then w = NodeWorld(n) break end
    end
    if not w then
        for _, n in ipairs(ACTIVE) do
            if n.fp and ((n.zone and Norm(n.zone) == key) or (n.zone2 and Norm(n.zone2) == key)) then w = NodeWorld(n) break end
        end
    end
    if not w and INNS[key] then
        local i = INNS[key]
        w = NodeWorld({ zone = i[1], x = i[2], y = i[3] })
    end
    return w
end

local function SetHearthNode()
    local b = charDB and charDB.bind
    if b and b.inst then
        NODES.hs = { id = "hs", name = b.name, label = b.name, short = b.name, w = { inst = b.inst, x = b.x, y = b.y } }
    else
        NODES.hs = nil
    end
end

-- Reads GetBindLocation(): a changed text means the player just bound somewhere new.
local function UpdateBind(manual)
    if not (charDB and GetBindLocation) then return end
    local text = GetBindLocation()
    if not text or text == "" then return end
    local inst, px, py = PlayerWorld()
    if manual then
        if not inst then say("Can't read your position here.") return end
        charDB.bind = { name = text, inst = inst, x = px, y = py }
        charDB.bindText = text
        SetHearthNode()
        say("Hearthstone location saved: " .. text .. ".")
        return
    end
    if charDB.bindText == text then return end
    local old = charDB.bindText
    charDB.bindText = text
    if old and inst then
        charDB.bind = { name = text, inst = inst, x = px, y = py }
        say("Hearthstone set to " .. text .. ".")
    else
        local w = ResolveBind(text)
        if w then
            charDB.bind = { name = text, inst = w.inst, x = w.x, y = w.y }
        else
            charDB.bind = nil
            say("Your Hearthstone is set to " .. text .. ", but I don't know where that is. Stand at your inn and type |cffffff00/pg bind|r.")
        end
    end
    SetHearthNode()
end

local function HearthState()
    if GetItemCount and GetItemCount(HS_ITEM) == 0 then return false, 0, "No Hearthstone in your bags." end
    if not NODES.hs then return false, 0, "Hearthstone location unknown - stand at your inn and type /pg bind." end
    local start, dur
    if C_Container and C_Container.GetItemCooldown then start, dur = C_Container.GetItemCooldown(HS_ITEM)
    elseif GetItemCooldown then start, dur = GetItemCooldown(HS_ITEM) end
    local cd = 0
    if start and dur and start > 0 and dur > 1.5 then cd = math.max(0, start + dur - GetTime()) end
    return true, cd
end

-- Hearth first, then the best route from the bind point.
local function PlanHearth(group, known)
    local ok, cd, reason = HearthState()
    if not ok then return nil, reason end
    local hw = NODES.hs.w
    local startW = { inst = hw.inst, x = hw.x, y = hw.y }
    local best
    for _, n in ipairs(group.nodes) do
        local steps, total = Plan(n.id, known, startW)
        if steps and (not best or total < best.total) then best = { raw = steps, total = total } end
    end
    if not best then return nil, "No route from your Hearthstone location." end
    local st = {}
    for i, x in ipairs(best.raw) do st[i] = { kind = x.kind, a = x.a, b = x.b, t = x.t, label = x.label } end
    if st[1] and st[1].kind == "walk" and st[1].t < 3 and #st > 1 then tremove(st, 1) end
    st = MergeFlights(st)
    local cost = HS_CAST + cd
    tinsert(st, 1, { kind = "hearth", a = "@", b = "hs", t = cost, wait = cd })
    return { steps = st, total = best.total + cost, sig = Signature(st), hearth = true }
end

local function SelectOption(i)
    if not route or not route.opts[i] then return end
    local o = route.opts[i]
    route.sel, route.steps, route.total, route.cur = i, o.steps, o.total, 1
    db.route = { dest = route.group.label, sel = i }
    if RefreshUI then RefreshUI() end
end
BR.SelectOption = SelectOption

local function Replan(group, quiet, sel)
    local inst, px, py = PlayerWorld()
    if not inst then say("Can't read your position here (maybe inside an instance).") return end
    local startW = { inst = inst, x = px, y = py }
    pcall(UpdateBind)
    local o1, o2 = PlanOptions(group, charDB.known, startW)
    if not o1 then
        say("No route found to " .. group.label .. ".")
        return
    end
    local o3, hsReason = PlanHearth(group, charDB.known)

    local tip
    local ideal = PlanOptions(group, AllKnown(), startW)
    if ideal and ideal.total < o1.total - 30 then
        local missing, seen = {}, {}
        for _, st in ipairs(ideal.steps) do
            if st.kind == "fly" then
                for _, leg in ipairs(st.legs) do
                    for _, id in ipairs({ leg.from, leg.to }) do
                        if id ~= "@" and not charDB.known[id] and not seen[id] then
                            seen[id] = true; tinsert(missing, Place(id))
                        end
                    end
                end
            end
        end
        if #missing > 0 then
            tip = string.format("Unlock %s to cut this trip to ~%s.", table.concat(missing, ", "), FmtTime(ideal.total))
        end
    end

    route = { group = group, opts = { o1, o2, o3 }, tip = tip, hsReason = hsReason }
    SelectOption((sel and route.opts[sel]) and sel or 1)
    if not quiet then
        say(string.format("Route to %s: best ~%s%s%s.", group.label, FmtTime(o1.total),
            o2 and (", alternative ~" .. FmtTime(o2.total)) or "",
            o3 and (", hearthstone ~" .. FmtTime(o3.total)) or ""))
    end
end

local function Advance()
    if not route then return end
    route.cur = route.cur + 1
    if route.cur > #route.steps then
        say("You have arrived at " .. route.group.label .. "!")
        route = nil
        db.route = nil
    end
    if RefreshUI then RefreshUI() end
end

function BR:Stop()
    route = nil
    db.route = nil
    say("Route cleared.")
    if RefreshUI then RefreshUI() end
end

local function RemainingTime()
    if not route then return 0 end
    local t = 0
    for i = route.cur, #route.steps do t = t + route.steps[i].t end
    return t
end

-- Progress: a step is done when you reach its end (or a flight lands).
local wasTaxi = false
local function CheckProgress()
    if not route then return end
    local st = route.steps[route.cur]
    if not st then return end

    local onTaxi = UnitOnTaxi and UnitOnTaxi("player")
    if onTaxi then wasTaxi = true return end
    if wasTaxi then
        wasTaxi = false
        if st.kind == "fly" then return Advance() end
    end

    local inst, px, py = PlayerWorld()
    if not inst then return end
    local bn = NODES[st.b]
    local bw = NodeWorld(bn)
    if not (bw and bw.inst == inst) then return end
    local radius
    if st.kind == "walk" then radius = bn.dock and 120 or 50
    elseif st.kind == "fly" then radius = 60
    elseif st.kind == "boat" or st.kind == "zep" or st.kind == "hearth" then radius = 150
    else radius = 100 end
    if Dist(px, py, bw.x, bw.y) <= radius then Advance() end
end

------------------------------------------------------------------------
-- Watchdog-style UI kit (same palette / flat borders / chips)
------------------------------------------------------------------------

local BT = BackdropTemplateMixin and "BackdropTemplate" or nil
local FONT = STANDARD_TEXT_FONT
local ICON = "Interface\\AddOns\\PathGuide\\icon"

local C = {
    bg     = { 0.043, 0.055, 0.075 },
    card   = { 0.082, 0.102, 0.137 },
    tile   = { 0.118, 0.141, 0.188 },
    border = { 0.176, 0.208, 0.271 },
    text   = { 0.953, 0.957, 0.965 },
    dim    = { 0.612, 0.639, 0.686 },
    mute   = { 0.420, 0.447, 0.502 },
    green  = { 0.063, 0.725, 0.506 },
    red    = { 0.937, 0.267, 0.267 },
    gold   = { 0.984, 0.749, 0.141 },
    purple = { 0.486, 0.227, 0.929 },
    blue   = { 0.400, 0.600, 1.000 },
}
local KIND_COLOR = { walk = C.green, fly = C.blue, boat = C.gold, tram = C.purple, zep = C.purple, hearth = C.red }

local function PixelSize(f)
    local h
    if GetPhysicalScreenSize then h = select(2, GetPhysicalScreenSize()) end
    local es = f.GetEffectiveScale and f:GetEffectiveScale()
    if type(h) ~= "number" or h < 100 or type(es) ~= "number" or es <= 0 then return 1 end
    return (768 / h) / es
end

local function Flat(f, bg, border, alpha)
    f:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = PixelSize(f),
    })
    f:SetBackdropColor(bg[1], bg[2], bg[3], alpha or 1)
    local b = border or bg
    f:SetBackdropBorderColor(b[1], b[2], b[3], 1)
end

local function FS(parent, size, color, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(FONT, size, "")
    fs:SetTextColor(color[1], color[2], color[3])
    fs:SetJustifyH(justify or "LEFT")
    return fs
end

local function MakeChip(parent, text, width)
    local b = CreateFrame("Button", nil, parent, BT)
    b:SetSize(width, 24)
    Flat(b, C.card, C.border, 0.9)
    b.text = FS(b, 12, C.dim, "CENTER")
    b.text:SetPoint("CENTER", 0, 0)
    b.text:SetText(text)
    b.SetActive = function(self, on)
        self.active = on
        if on then
            Flat(self, C.tile, C.red, 1)
            self.text:SetTextColor(1, 1, 1)
        else
            Flat(self, C.card, C.card, 0.9)
            self.text:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
        end
    end
    b:SetScript("OnEnter", function(self)
        if not self.active then self.text:SetTextColor(C.text[1], C.text[2], C.text[3]) end
    end)
    b:SetScript("OnLeave", function(self)
        if not self.active then self.text:SetTextColor(C.dim[1], C.dim[2], C.dim[3]) end
    end)
    return b
end

local function MakeClose(parent, onClick)
    local close = CreateFrame("Button", nil, parent)
    close:SetSize(26, 26)
    close.text = FS(close, 16, C.mute, "CENTER")
    close.text:SetPoint("CENTER", 0, 1)
    close.text:SetText("x")
    close:SetScript("OnEnter", function(self) self.text:SetTextColor(C.red[1], C.red[2], C.red[3]) end)
    close:SetScript("OnLeave", function(self) self.text:SetTextColor(C.mute[1], C.mute[2], C.mute[3]) end)
    close:SetScript("OnClick", onClick)
    return close
end

local function Hex(c)
    return string.format("|cff%02x%02x%02x", floor(c[1] * 255 + 0.5), floor(c[2] * 255 + 0.5), floor(c[3] * 255 + 0.5))
end

------------------------------------------------------------------------
-- Main window
------------------------------------------------------------------------

local FRAME_W, FRAME_H = 440, 684
local PAD = 20
local LIST_ROWS, ROW_H = 6, 28
local STEP_ROWS, STEP_H = 5, 32
local CARD_H = 284

local menu, lrows, srows = nil, {}, {}
local listOffset, filterText = 0, ""

local function Destinations()
    local f = filterText:lower()
    local out = {}
    for _, g in ipairs(DEST) do
        if f == "" or g.label:lower():find(f, 1, true) or g.village:lower():find(f, 1, true) then
            tinsert(out, g)
        end
    end
    return out
end

local function GroupKnown(g)
    for _, n in ipairs(g.nodes) do if charDB.known[n.id] then return true end end
    return false
end

local function BuildMenu()
    menu = CreateFrame("Frame", "PathGuideMenu", UIParent, BT)
    menu:SetSize(FRAME_W, FRAME_H)
    menu:SetPoint("CENTER", UIParent, "CENTER", -260, 0)
    Flat(menu, C.bg, C.border, 0.97)
    menu:SetFrameStrata("HIGH")
    menu:SetToplevel(true)
    menu:SetClampedToScreen(true)
    menu:SetMovable(true)
    menu:EnableMouse(true)
    menu:EnableMouseWheel(true)
    menu:RegisterForDrag("LeftButton")
    menu:SetScript("OnDragStart", menu.StartMoving)
    menu:SetScript("OnDragStop", menu.StopMovingOrSizing)
    menu:Hide()
    tinsert(UISpecialFrames, "PathGuideMenu")

    local close = MakeClose(menu, function() menu:Hide() end)
    close:SetPoint("TOPRIGHT", -10, -10)

    local icon = menu:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ICON)
    icon:SetSize(32, 32)
    icon:SetPoint("TOPLEFT", PAD, -16)

    -- logo lettering instead of plain text (kept as a hidden title in case the image is missing)
    menu.title = FS(menu, 22, C.text, "LEFT")
    menu.title:SetPoint("LEFT", icon, "RIGHT", 10, 0)
    menu.title:SetText("Path Guide")
    menu.title:Hide()
    local wm = menu:CreateTexture(nil, "ARTWORK")
    wm:SetTexture("Interface\\AddOns\\PathGuide\\wordmark")
    wm:SetSize(150, 35)
    wm:SetTexCoord(0, 1, 0, 59 / 64)
    wm:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    menu.wordmark = wm

    menu.summary = FS(menu, 12, C.dim, "LEFT")
    menu.summary:SetPoint("TOPLEFT", PAD, -56)
    menu.summary:SetPoint("RIGHT", menu, "RIGHT", -PAD, 0)
    menu.summary:SetWordWrap(false)

    -- search box
    local eb = CreateFrame("EditBox", "PathGuideSearch", menu, BT)
    eb:SetSize(FRAME_W - PAD * 2, 30)
    eb:SetPoint("TOPLEFT", PAD, -82)
    Flat(eb, C.card, C.border, 1)
    eb:SetFont(FONT, 13, "")
    eb:SetTextColor(C.text[1], C.text[2], C.text[3])
    eb:SetTextInsets(12, 12, 0, 0)
    eb:SetAutoFocus(false)
    eb:SetMaxLetters(30)
    eb.ph = FS(eb, 13, C.mute, "LEFT")
    eb.ph:SetPoint("LEFT", 12, 0)
    eb.ph:SetText("Where do you want to go?  (zone or city)")
    local function PH() eb.ph:SetShown((eb:GetText() or "") == "" and not eb:HasFocus()) end
    eb:SetScript("OnEscapePressed", eb.ClearFocus)
    eb:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        local list = Destinations()
        if #list == 1 then Replan(list[1]) end
    end)
    eb:SetScript("OnEditFocusGained", function(self) Flat(self, C.card, C.red, 1); PH() end)
    eb:SetScript("OnEditFocusLost", function(self) Flat(self, C.card, C.border, 1); PH() end)
    eb:SetScript("OnTextChanged", function(self)
        filterText = self:GetText() or ""
        listOffset = 0
        PH()
        RefreshUI()
    end)
    menu.search = eb

    -- destination list
    local top = -122
    for i = 1, LIST_ROWS do
        local r = CreateFrame("Button", nil, menu)
        r:SetHeight(ROW_H)
        r:SetPoint("TOPLEFT", PAD, top - (i - 1) * ROW_H)
        r:SetPoint("RIGHT", menu, "RIGHT", -PAD, 0)
        r.bg = r:CreateTexture(nil, "BACKGROUND")
        r.bg:SetAllPoints()
        r.bar = r:CreateTexture(nil, "ARTWORK")
        r.bar:SetPoint("TOPLEFT"); r.bar:SetPoint("BOTTOMLEFT"); r.bar:SetWidth(3)
        r.hl = r:CreateTexture(nil, "HIGHLIGHT")
        r.hl:SetAllPoints()
        r.hl:SetColorTexture(1, 1, 1, 0.06)
        r.left = FS(r, 13, C.text, "LEFT")
        r.left:SetPoint("LEFT", 14, 0)
        r.right = FS(r, 12, C.dim, "RIGHT")
        r.right:SetPoint("RIGHT", -10, 0)
        r:SetScript("OnClick", function(self) if self.group then Replan(self.group) end end)
        lrows[i] = r
    end
    menu.listInfo = FS(menu, 10, C.mute, "LEFT")
    menu.listInfo:SetPoint("TOPLEFT", PAD, top - LIST_ROWS * ROW_H - 8)
    menu:SetScript("OnMouseWheel", function(_, delta)
        local maxOff = math.max(0, #Destinations() - LIST_ROWS)
        listOffset = math.min(maxOff, math.max(0, listOffset - delta))
        RefreshUI()
    end)

    -- route card
    local cardTop = top - LIST_ROWS * ROW_H - 30
    local CW = FRAME_W - PAD * 2
    local card = CreateFrame("Frame", nil, menu, BT)
    card:SetSize(CW, CARD_H)
    card:SetPoint("TOPLEFT", PAD, cardTop)
    Flat(card, C.card, C.border, 0.95)
    menu.card = card
    local accent = card:CreateTexture(nil, "ARTWORK")
    accent:SetPoint("TOPLEFT", 1, -1); accent:SetPoint("BOTTOMLEFT", 1, 1); accent:SetWidth(3)
    accent:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 1)

    card.head = FS(card, 15, C.text, "LEFT")
    card.head:SetPoint("TOPLEFT", 18, -12)
    card.head:SetPoint("RIGHT", card, "RIGHT", -14, 0)
    card.head:SetWordWrap(false)

    -- Best route / Alternative route switch
    local third = floor((CW - 18 - 12 - 12) / 3)
    card.optBest = MakeChip(card, "Best route", third)
    card.optBest:SetPoint("TOPLEFT", 18, -38)
    card.optBest:SetScript("OnClick", function() SelectOption(1) end)
    card.optAlt = MakeChip(card, "Alternative", third)
    card.optAlt:SetPoint("LEFT", card.optBest, "RIGHT", 6, 0)
    card.optAlt:SetScript("OnClick", function() SelectOption(2) end)
    card.optHs = MakeChip(card, "Hearthstone", third)
    card.optHs:SetPoint("LEFT", card.optAlt, "RIGHT", 6, 0)
    card.optHs:SetScript("OnClick", function() SelectOption(3) end)
    card.optHs:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Hearthstone route", 0.98, 0.75, 0.14)
        if route and route.opts[3] then
            GameTooltip:AddLine("Use your Hearthstone first, then travel from where it is bound.", 1, 1, 1, true)
        else
            GameTooltip:AddLine((route and route.hsReason) or "Pick a destination first.", 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    card.optHs:HookScript("OnLeave", function() GameTooltip:Hide() end)

    card.sub = FS(card, 11, C.dim, "LEFT")
    card.sub:SetPoint("TOPLEFT", 18, -70)
    card.sub:SetPoint("RIGHT", card, "RIGHT", -14, 0)
    card.sub:SetWordWrap(false)

    for i = 1, STEP_ROWS do
        local r = CreateFrame("Frame", nil, card)
        r:SetHeight(STEP_H)
        r:SetPoint("TOPLEFT", 10, -90 - (i - 1) * STEP_H)
        r:SetPoint("RIGHT", card, "RIGHT", -10, 0)
        r.bg = r:CreateTexture(nil, "BACKGROUND")
        r.bg:SetAllPoints()
        r.num = FS(r, 12, C.mute, "CENTER")
        r.num:SetPoint("TOPLEFT", 4, -7); r.num:SetWidth(18)
        r.tag = FS(r, 10, C.dim, "LEFT")
        r.tag:SetPoint("TOPLEFT", 28, -9); r.tag:SetWidth(34)
        r.main = FS(r, 13, C.text, "LEFT")
        r.main:SetPoint("TOPLEFT", 66, -7)
        r.main:SetPoint("RIGHT", r, "RIGHT", -56, 0)
        r.main:SetWordWrap(false)
        r.time = FS(r, 12, C.dim, "RIGHT")
        r.time:SetPoint("TOPRIGHT", -8, -8)
        r.via = FS(r, 10, C.mute, "LEFT")
        r.via:SetPoint("TOPLEFT", 66, -21)
        r.via:SetPoint("RIGHT", r, "RIGHT", -8, 0)
        r.via:SetWordWrap(false)
        srows[i] = r
    end
    card.tip = FS(card, 11, C.gold, "LEFT")
    card.tip:SetPoint("BOTTOMLEFT", 18, 12)
    card.tip:SetPoint("RIGHT", card, "RIGHT", -14, 0)
    card.tip:SetJustifyH("LEFT")

    -- footer: below the card, with its own breathing room
    local footY = cardTop - CARD_H - 16
    menu.trackerChip = MakeChip(menu, "Tracker", 70)
    menu.trackerChip:SetPoint("TOPLEFT", PAD, footY)
    menu.trackerChip:SetScript("OnClick", function()
        db.hidden = not db.hidden
        RefreshUI()
    end)

    local dot = menu:CreateTexture(nil, "ARTWORK")
    dot:SetSize(7, 7)
    dot:SetPoint("TOPLEFT", PAD, footY - 24 - 18)
    dot:SetColorTexture(0.2, 0.83, 0.6, 1)
    menu.ver = FS(menu, 11, C.dim, "LEFT")
    menu.ver:SetPoint("LEFT", dot, "RIGHT", 7, 0)

    menu:SetScript("OnShow", function() RefreshUI() end)
end

------------------------------------------------------------------------
-- Compact tracker (like the Watchdog Black list window)
------------------------------------------------------------------------

local TR_ROWS = 6
local tracker, trows = nil, {}

local function BuildTracker()
    local W = 270
    tracker = CreateFrame("Frame", "PathGuideTracker", UIParent, BT)
    tracker:SetSize(W, 100)
    tracker:SetFrameStrata("MEDIUM")
    tracker:SetClampedToScreen(true)
    tracker:SetMovable(true)
    tracker:EnableMouse(true)
    tracker:RegisterForDrag("LeftButton")
    Flat(tracker, C.card, C.border, 0.96)
    tracker:SetPoint(db.point, UIParent, db.relPoint, db.x, db.y)

    local accent = tracker:CreateTexture(nil, "ARTWORK")
    accent:SetPoint("TOPLEFT", 1, -1); accent:SetPoint("BOTTOMLEFT", 1, 1); accent:SetWidth(3)
    accent:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 1)

    tracker:SetScript("OnDragStart", function(self) if not db.locked then self:StartMoving() end end)
    tracker:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        db.point, db.relPoint, db.x, db.y = p, rp, x, y
    end)
    tracker:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then
            BR:Stop()
        elseif button == "LeftButton" and IsControlKeyDown() then
            BR:ToggleMenu()
        end
    end)
    tracker:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Path Guide", 0.98, 0.75, 0.14)
        GameTooltip:AddLine("Drag: move", 1, 1, 1)
        GameTooltip:AddLine("Right-click: close", 1, 1, 1)
        GameTooltip:AddLine("Ctrl+Click: open the window", 1, 1, 1)
        GameTooltip:Show()
    end)
    tracker:SetScript("OnLeave", function() GameTooltip:Hide() end)

    tracker.title = FS(tracker, 11, C.dim, "LEFT")
    tracker.title:SetPoint("TOPLEFT", 12, -7)
    tracker.title:SetText("PATH GUIDE")
    -- route selector: click to choose Best / Alternative / Hearthstone
    local NAMES = { "Best", "Alternative", "Hearthstone" }
    local sel = CreateFrame("Button", nil, tracker, BT)
    sel:SetSize(150, 18)
    sel:SetPoint("TOPRIGHT", -8, -5)
    Flat(sel, C.tile, C.border, 1)
    sel.text = FS(sel, 11, C.text, "CENTER")
    sel.text:SetPoint("CENTER", 0, 0)
    tracker.sel = sel
    local pop = CreateFrame("Frame", nil, tracker, BT)
    pop:SetFrameStrata("DIALOG")
    pop:SetSize(150, 3 * 20 + 4)
    pop:SetPoint("TOPRIGHT", sel, "BOTTOMRIGHT", 0, -2)
    Flat(pop, C.card, C.border, 1)
    pop:Hide()
    tracker.pop = pop
    pop.items = {}
    for i = 1, 3 do
        local it = CreateFrame("Button", nil, pop)
        it:SetSize(146, 20)
        it:SetPoint("TOPLEFT", 2, -2 - (i - 1) * 20)
        it.bg = it:CreateTexture(nil, "BACKGROUND")
        it.bg:SetAllPoints()
        it.text = FS(it, 11, C.text, "LEFT")
        it.text:SetPoint("LEFT", 8, 0)
        it.time = FS(it, 11, C.gold, "RIGHT")
        it.time:SetPoint("RIGHT", -8, 0)
        it:SetScript("OnEnter", function(self) self.bg:SetColorTexture(1, 1, 1, 0.08) end)
        it:SetScript("OnLeave", function(self) self.bg:SetColorTexture(0, 0, 0, 0) end)
        it:SetScript("OnClick", function() pop:Hide(); if route and route.opts[i] then SelectOption(i) end end)
        pop.items[i] = it
    end
    sel:SetScript("OnClick", function()
        if pop:IsShown() then pop:Hide() else pop:Show() end
    end)
    tracker.SelNames = NAMES

    tracker.dest = FS(tracker, 14, C.text, "LEFT")
    tracker.dest:SetPoint("TOPLEFT", 12, -29)
    tracker.dest:SetPoint("RIGHT", tracker, "RIGHT", -80, 0)
    tracker.dest:SetWordWrap(false)
    tracker.left = FS(tracker, 12, C.gold, "RIGHT")
    tracker.left:SetPoint("TOPRIGHT", -12, -31)

    for i = 1, TR_ROWS do
        local r = CreateFrame("Frame", nil, tracker)
        r:SetHeight(18)
        r:SetPoint("TOPLEFT", 8, -52 - (i - 1) * 18)
        r:SetPoint("RIGHT", tracker, "RIGHT", -8, 0)
        r.bg = r:CreateTexture(nil, "BACKGROUND")
        r.bg:SetAllPoints()
        r.main = FS(r, 12, C.text, "LEFT")
        r.main:SetPoint("LEFT", 8, 0)
        r.main:SetPoint("RIGHT", r, "RIGHT", -44, 0)
        r.main:SetWordWrap(false)
        r.time = FS(r, 11, C.dim, "RIGHT")
        r.time:SetPoint("RIGHT", -4, 0)
        trows[i] = r
    end
end

local function RefreshTracker()
    if not route or db.hidden then
        if tracker then tracker:Hide() end
        return
    end
    if not tracker then BuildTracker() end
    tracker:Show()
    tracker.dest:SetText(route.group.label)
    tracker.left:SetText("~" .. FmtTime(RemainingTime()))
    do
        local names = tracker.SelNames
        local sel = route.sel or 1
        local o = route.opts[sel]
        tracker.sel.text:SetText(names[sel] .. "  " .. (o and FmtTime(o.total) or "-") .. "  v")
        for i = 1, 3 do
            local it, oi = tracker.pop.items[i], route.opts[i]
            it.text:SetText(names[i])
            it.time:SetText(oi and FmtTime(oi.total) or "-")
            local c = oi and (i == sel and C.gold or C.text) or C.mute
            it.text:SetTextColor(c[1], c[2], c[3])
        end
        tracker.pop:Hide()
    end
    local n = math.min(#route.steps, TR_ROWS)
    for i = 1, TR_ROWS do
        local s, r = route.steps[i], trows[i]
        if s and i <= n then
            local col = KIND_COLOR[s.kind]
            r.time:SetText(FmtTime(s.t))
            if i < route.cur then
                r.main:SetText(ShortText(s))
                r.main:SetTextColor(C.mute[1], C.mute[2], C.mute[3])
                r.time:SetTextColor(C.mute[1], C.mute[2], C.mute[3])
                r.bg:SetColorTexture(0, 0, 0, 0)
            else
                -- coloured verb + white destination
                r.main:SetText(Hex(col) .. KIND_VERB[s.kind] .. "|r to " .. ShortDest(s))
                if i == route.cur then
                    r.main:SetTextColor(1, 1, 1)
                    r.time:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
                    r.bg:SetColorTexture(1, 1, 1, 0.07)
                else
                    r.main:SetTextColor(C.text[1], C.text[2], C.text[3])
                    r.time:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
                    r.bg:SetColorTexture(0, 0, 0, 0)
                end
            end
            r:Show()
        else
            r:Hide()
        end
    end
    tracker:SetHeight(58 + n * 18)
end

------------------------------------------------------------------------
-- Refresh everything
------------------------------------------------------------------------

local function RefreshMenu()
    if not menu or not menu:IsShown() or not db then return end
    local kc = KnownCount()
    if kc == 0 then
        menu.summary:SetText("No flight points learned yet. Talk to any flight master once.")
    else
        menu.summary:SetText(string.format("Fastest way across Azeroth  -  %d flight points unlocked", kc))
    end
    menu.ver:SetText("Planner  -  v" .. (GetAddOnMetadata and GetAddOnMetadata(ADDON_NAME, "Version")
        or (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version")) or ""))
    menu.trackerChip:SetActive(not db.hidden)

    local list = Destinations()
    for i = 1, LIST_ROWS do
        local g = list[i + listOffset]
        local r = lrows[i]
        r.group = g
        if g then
            if i % 2 == 0 then r.bg:SetColorTexture(C.card[1], C.card[2], C.card[3], 0.55)
            else r.bg:SetColorTexture(C.card[1], C.card[2], C.card[3], 0.25) end
            local active = route and route.group == g
            if active then r.bar:SetColorTexture(C.red[1], C.red[2], C.red[3], 1); r.bar:Show()
            elseif GroupKnown(g) then r.bar:SetColorTexture(C.green[1], C.green[2], C.green[3], 1); r.bar:Show()
            else r.bar:Hide() end
            r.left:SetText(g.label)
            r.right:SetText(g.village)
            r:Show()
        else
            r:Hide()
        end
    end
    if #list > LIST_ROWS then
        menu.listInfo:SetText(string.format("%d-%d of %d   -   mouse wheel to scroll   -   green bar = flight point unlocked",
            listOffset + 1, math.min(#list, listOffset + LIST_ROWS), #list))
    elseif #list == 0 then
        menu.listInfo:SetText("No place matches that search.")
    else
        menu.listInfo:SetText("Green bar = flight point unlocked")
    end

    local card = menu.card
    if route then
        local o1, o2, o3 = route.opts[1], route.opts[2], route.opts[3]
        card.head:SetText(route.group.label)
        local fastest = o1.total
        if o2 and o2.total < fastest then fastest = o2.total end
        if o3 and o3.total < fastest then fastest = o3.total end
        local function T(o) return (o.total <= fastest + 0.5 and Hex(C.gold) or "") .. FmtTime(o.total) .. (o.total <= fastest + 0.5 and "|r" or "") end
        card.optBest.text:SetText("Best route  " .. T(o1))
        card.optBest:SetActive(route.sel == 1)
        if o2 then
            card.optAlt.text:SetText("Alternative  " .. T(o2))
            card.optAlt:SetActive(route.sel == 2)
        else
            card.optAlt.text:SetText("Alternative  -")
            card.optAlt:SetActive(false)
        end
        if o3 then
            card.optHs.text:SetText("Hearthstone  " .. T(o3))
            card.optHs:SetActive(route.sel == 3)
        else
            card.optHs.text:SetText("Hearthstone  -")
            card.optHs:SetActive(false)
        end
        local n = #route.steps
        if route.sel == 3 then
            local dt = o3.total - o1.total
            card.sub:SetText(string.format("Hearth to %s first  -  %s%s than the best route%s",
                NODES.hs and NODES.hs.name or "?", dt < 0 and "" or "+", FmtTime(math.abs(dt)) .. (dt < 0 and " faster" or " slower"),
                o3.total <= fastest + 0.5 and "  -  fastest" or ""))
        elseif route.sel == 2 then
            local dt = o2.total - o1.total
            local ds = #o2.steps - #o1.steps
            local steps = ds == 0 and "same number of steps" or
                (ds < 0 and (-ds .. " fewer step" .. (ds == -1 and "" or "s")) or (ds .. " more step" .. (ds == 1 and "" or "s")))
            card.sub:SetText(string.format("+%s slower than the best route  -  %s", FmtTime(dt), steps))
        else
            card.sub:SetText(string.format("%d step%s  -  walking %d yd/s", n, n == 1 and "" or "s", db.walk))
        end
        for i = 1, STEP_ROWS do
            local st, r = route.steps[i], srows[i]
            if st then
                local col = KIND_COLOR[st.kind]
                if i % 2 == 0 then r.bg:SetColorTexture(1, 1, 1, 0.03) else r.bg:SetColorTexture(1, 1, 1, 0.06) end
                r.num:SetText(i)
                r.tag:SetText(KIND_TAG[st.kind])
                r.main:SetText(StepText(st))
                r.time:SetText(FmtTime(st.t))
                r.via:SetText(StepSub(st) or "")
                local done = i < route.cur
                local cur = i == route.cur
                if done then
                    r.tag:SetTextColor(C.mute[1], C.mute[2], C.mute[3])
                    r.main:SetTextColor(C.mute[1], C.mute[2], C.mute[3])
                    r.num:SetTextColor(C.mute[1], C.mute[2], C.mute[3])
                else
                    r.tag:SetTextColor(col[1], col[2], col[3])
                    r.main:SetTextColor(cur and 1 or C.text[1], cur and 1 or C.text[2], cur and 1 or C.text[3])
                    r.num:SetTextColor(cur and C.gold[1] or C.mute[1], cur and C.gold[2] or C.mute[2], cur and C.gold[3] or C.mute[3])
                end
                local tc = cur and C.gold or C.dim
                r.time:SetTextColor(tc[1], tc[2], tc[3])
                r:Show()
            else
                r:Hide()
            end
        end
        card.tip:SetText(route.tip or "")
    else
        card.head:SetText("Pick a destination above")
        card.optBest.text:SetText("Best route")
        card.optBest:SetActive(false)
        card.optAlt.text:SetText("Alternative")
        card.optAlt:SetActive(false)
        card.optHs.text:SetText("Hearthstone")
        card.optHs:SetActive(false)
        card.sub:SetText("")
        for i = 1, STEP_ROWS do srows[i]:Hide() end
        card.tip:SetText("")
    end
end

RefreshUI = function()
    RefreshTracker()
    RefreshMenu()
end
BR.Refresh = RefreshUI

function BR:ToggleMenu()
    if not menu then BuildMenu() end
    if menu:IsShown() then menu:Hide() else menu:Show() end
end

------------------------------------------------------------------------
-- Minimap button (Watchdog style)
------------------------------------------------------------------------

local function BuildMinimapButton()
    local mb = CreateFrame("Button", "PathGuideMinimapButton", Minimap)
    mb:SetSize(31, 31)
    mb:SetFrameStrata("MEDIUM")
    mb:SetFrameLevel(8)
    mb:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    mb:RegisterForClicks("LeftButtonUp")
    mb:RegisterForDrag("LeftButton")

    local back = mb:CreateTexture(nil, "BACKGROUND")
    back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    back:SetSize(22, 22)
    back:SetPoint("TOPLEFT", 5, -4)

    local icon = mb:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ICON)
    icon:SetSize(18, 18)
    icon:SetPoint("TOPLEFT", 7, -6)

    local border = mb:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")

    local function Place()
        local a = math.rad(db.mmAngle or 225)
        mb:ClearAllPoints()
        local w = Minimap:GetWidth()
        local r = (w and w > 10) and (w / 2 + 5) or 80
        mb:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
    end
    Place()

    mb:SetScript("OnClick", function() BR:ToggleMenu() end)
    mb:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local sc = Minimap:GetEffectiveScale()
            db.mmAngle = math.deg(atan2(cy / sc - my, cx / sc - mx))
            Place()
        end)
    end)
    mb:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    mb:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Path Guide")
        GameTooltip:AddLine("Click: where do you want to go?", 1, 1, 1)
        GameTooltip:AddLine("Drag: move button", 1, 1, 1)
        GameTooltip:AddLine("Alt+Click on the world map: route to that zone", 0.98, 0.75, 0.14)
        GameTooltip:Show()
    end)
    mb:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

------------------------------------------------------------------------
-- Slash commands
------------------------------------------------------------------------

local function FindDest(text)
    text = text:lower()
    local exact, part
    for _, g in ipairs(DEST) do
        local lb, vl = g.label:lower(), g.village:lower()
        if lb == text or vl == text then exact = g
        else
            for _, n in ipairs(g.nodes) do if ALIAS[text] == n.id then exact = g end end
            if not part and (lb:find(text, 1, true) or vl:find(text, 1, true) or g.zone:lower():find(text, 1, true)) then part = g end
        end
    end
    return exact or part
end

local function Help()
    say("Pick a destination and I find the fastest way (walk / fly / boat / zeppelin / tram). Commands (/pg):")
    print("  |cffffff00/pg|r  - open the window")
    print("  |cffffff00/pg to|r <zone>  - plan a route, e.g. /pg to winterspring")
    print("  |cffffff00/pg hearth|r  - Hearthstone route;  |cffffff00/pg bind|r  - save where your Hearthstone is (stand at your inn)")
    print("  |cffffff00/pg stop|r, |cffffff00/pg replan|r, |cffffff00/pg skip|r, |cffffff00/pg alt|r / |cffffff00/pg best|r, |cffffff00/pg route|r (print the steps)")
    print("  |cffffff00/pg known|r, |cffffff00/pg learn|r <zone>, |cffffff00/pg unlearn|r <zone>, |cffffff00/pg knowall|r")
    print("  |cffffff00/pg speed|r <yd/s>  - your walking speed (7 no mount, 11 with 60% mount)")
    print("  |cffffff00Alt+Click|r anywhere on the open world map (zone or city) to route to it")
    print("  |cffffff00/pg tracker|r, |cffffff00lock|r/|cffffff00unlock|r, |cffffff00reset|r, |cffffff00debug|r, |cffffff00taxi|r")
end


------------------------------------------------------------------------
-- World map: Alt+Click anywhere on an open map to route to that zone / city
------------------------------------------------------------------------

local function SameName(a, b)
    return a and b and a:lower() == b:lower()
end

-- the destination group whose flight point sits in the zone (or city) shown on the map
local function GroupForMapName(name)
    for _, g in ipairs(DEST) do
        for _, n in ipairs(g.nodes) do
            if SameName(n.zone, name) or SameName(n.zone2, name) then return g, n end
        end
    end
end

-- no flight point in that zone: use the closest flight point to the spot that was clicked
local function NearestGroup(mapID, nx, ny)
    if not (mapID and nx and C_Map.GetWorldPosFromMapPos) then return end
    local ok, inst, pos = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(nx, ny))
    if not (ok and inst and pos) then return end
    local px, py = pos:GetXY()
    local best, bestD, bestN
    for _, g in ipairs(DEST) do
        for _, n in ipairs(g.nodes) do
            local w = NodeWorld(n)
            if w and w.inst == inst then
                local d = Dist(px, py, w.x, w.y)
                if not bestD or d < bestD then best, bestD, bestN = g, d, n end
            end
        end
    end
    return best, bestN
end

local function MapCursor()
    local sc = WorldMapFrame and WorldMapFrame.ScrollContainer
    if sc and sc.GetNormalizedCursorPosition then
        local ok, x, y = pcall(sc.GetNormalizedCursorPosition, sc)
        if ok and x and x >= 0 and x <= 1 and y >= 0 and y <= 1 then return x, y end
    end
end

local function MapAltClick()
    local mapID = WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
    local info = mapID and C_Map.GetMapInfo(mapID)
    if not info then return end
    local nx, ny = MapCursor()
    local g
    if (info.mapType or 3) >= 3 then g = GroupForMapName(info.name) end
    if g then
        db.hidden = false
        Replan(g)
        if RefreshUI then RefreshUI() end
        return
    end
    local ng, nn = NearestGroup(mapID, nx or 0.5, ny or 0.5)
    if not ng then
        say("Can't find a destination here. Open a zone or city map and Alt+Click again.")
        return
    end
    say("No flight point in " .. tostring(info.name) .. ": using the closest one, " .. nn.name .. ".")
    db.hidden = false
    Replan(ng)
    if RefreshUI then RefreshUI() end
end

local function MapMouseOver()
    local sc = WorldMapFrame.ScrollContainer
    if sc and sc.IsMouseOver then return sc:IsMouseOver() end
    return WorldMapFrame.IsMouseOver and WorldMapFrame:IsMouseOver()
end

local downWas, downAlt, downX, downY = false, false, 0, 0
local function WatchClick()
    if not (WorldMapFrame and WorldMapFrame:IsShown()) then downWas = false return end
    local down = IsMouseButtonDown and IsMouseButtonDown("LeftButton") or false
    if down and not downWas then
        downAlt = IsAltKeyDown and IsAltKeyDown() and MapMouseOver() or false
        downX, downY = GetCursorPosition()
    elseif downWas and not down then
        if downAlt then
            local x, y = GetCursorPosition()
            if math.abs(x - downX) < 12 and math.abs(y - downY) < 12 then   -- a click, not a drag
                MapAltClick()
            end
        end
        downAlt = false
    end
    downWas = down
end

local function StartMapHook()
    local f = CreateFrame("Frame")
    f:SetScript("OnUpdate", function() pcall(WatchClick) end)
end

SLASH_PATHGUIDE1 = "/pg"
SLASH_PATHGUIDE2 = "/pathguide"
SLASH_PATHGUIDE3 = "/route"
SlashCmdList["PATHGUIDE"] = function(msg)
    if not db then return end
    if not HasMapAPI() then say("This client has no C_Map API; the addon can't work here.") return end
    msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local cmd, rest = msg:match("^(%S+)%s*(.*)$")
    cmd = cmd and cmd:lower() or ""

    if cmd == "" or cmd == "menu" then BR:ToggleMenu()
    elseif cmd == "help" then Help()
    elseif cmd == "to" or cmd == "go" then
        local g = FindDest(rest)
        if not g then say("Unknown place: " .. rest .. ". Open /pg to see the list.") return end
        Replan(g)
    elseif cmd == "stop" or cmd == "clear" then BR:Stop()
    elseif cmd == "replan" then if route then Replan(route.group, false, route.sel) else say("No active route.") end
    elseif cmd == "alt" or cmd == "alternative" then
        if not route then say("No active route.") elseif route.opts[2] then SelectOption(2) else say("No alternative route available.") end
    elseif cmd == "hearth" or cmd == "hs" then
        if route and route.opts[3] then SelectOption(3)
        elseif route then say(route.hsReason or "No Hearthstone route available.")
        else
            pcall(UpdateBind)
            local ok, cd, reason = HearthState()
            say(ok and string.format("Hearthstone bound to %s, %s.", NODES.hs.name, cd > 1 and ("ready in " .. FmtTime(cd)) or "ready") or reason)
        end
    elseif cmd == "bind" then UpdateBind(true)
    elseif cmd == "best" then
        if route then SelectOption(1) else say("No active route.") end
    elseif cmd == "skip" or cmd == "next" then Advance()
    elseif cmd == "route" or cmd == "steps" then
        if not route then say("No active route.") return end
        say(string.format("%s to %s (~%s):", route.sel == 3 and "Hearthstone route" or (route.sel == 2 and "Alternative route" or "Best route"), route.group.label, FmtTime(route.total)))
        for i, st in ipairs(route.steps) do
            print(string.format("  %s%d. %s  (%s)", i == route.cur and "> " or "", i, StepText(st), FmtTime(st.t)))
            local sub = StepSub(st)
            if sub then print("       " .. sub) end
        end
        if route.tip then print("  " .. route.tip) end
    elseif cmd == "known" then
        local out = {}
        for _, n in ipairs(ACTIVE) do if n.fp and charDB.known[n.id] then tinsert(out, n.label .. " (" .. n.name .. ")") end end
        say(#out == 0 and "No flight points learned yet." or ("Unlocked: " .. table.concat(out, ", ")))
    elseif cmd == "learn" or cmd == "unlearn" then
        local g = FindDest(rest)
        if not g then say("Unknown place: " .. rest) return end
        for _, n in ipairs(g.nodes) do charDB.known[n.id] = (cmd == "learn") or nil end
        say(g.label .. (cmd == "learn" and " marked as unlocked." or " marked as locked."))
        RefreshUI()
    elseif cmd == "knowall" then
        for _, n in ipairs(ACTIVE) do if n.fp then charDB.known[n.id] = true end end
        say("All flight points marked as unlocked.")
        RefreshUI()
    elseif cmd == "speed" then
        local s = tonumber(rest)
        if not s or s < 3 or s > 30 then say("Speed must be 3-30 yards/second (7 = no mount).") return end
        db.walk = s; say("Walking speed: " .. s .. " yd/s"); RefreshUI()
    elseif cmd == "tracker" then db.hidden = not db.hidden; RefreshUI()
    elseif cmd == "lock" then db.locked = true; say("Tracker locked.")
    elseif cmd == "unlock" then db.locked = false; say("Tracker unlocked (drag to move).")
    elseif cmd == "reset" then
        db.point, db.relPoint, db.x, db.y = "CENTER", "CENTER", 0, 120
        if tracker then tracker:ClearAllPoints(); tracker:SetPoint(db.point, UIParent, db.relPoint, db.x, db.y) end
        say("Tracker position reset.")
    elseif cmd == "taxi" then
        if not NumTaxiNodes then say("No taxi API.") return end
        local n = NumTaxiNodes() or 0
        say("Taxi map nodes: " .. n .. " (open a flight master first)")
        for i = 1, n do print(string.format("  %d: %s [%s]", i, tostring(TaxiNodeName(i)), tostring(TaxiNodeGetType(i)))) end
    elseif cmd == "debug" then
        local bad = {}
        for _, n in ipairs(ACTIVE) do
            if not n.nocoords and not NodeWorld(n) then tinsert(bad, n.name .. " (" .. n.zone .. ")") end
        end
        say(#bad == 0 and "All nodes resolved to world coordinates." or ("No coordinates for: " .. table.concat(bad, "; ")))
    else
        Help()
    end
end

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("TAXIMAP_OPENED")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
ev:RegisterEvent("CHAT_MSG_SYSTEM")
pcall(ev.RegisterEvent, ev, "HEARTHSTONE_BOUND")
local acc = 0
ev:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 0.5 then return end
    acc = 0
    if route then
        CheckProgress()
        RefreshTracker()
    end
end)
ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        PathGuideDB = PathGuideDB or {}
        db = PathGuideDB
        for k, v in pairs(DEFAULTS) do
            if db[k] == nil then db[k] = (type(v) == "table") and {} or v end
        end
        db.waypoints, db.scale, db.arrive = nil, nil, nil -- old versions
        SetFaction(DetectFaction())
        if type(db.route) == "table" and not db.route.dest then db.route = nil end
    elseif event == "PLAYER_LOGIN" then
        if not HasMapAPI() then
            say("Warning: this client lacks the C_Map API; Path Guide can't work.")
            return
        end
        SetFaction(DetectFaction())
        local key = CharKey()
        db.chars[key] = db.chars[key] or {}
        charDB = db.chars[key]
        charDB.known = charDB.known or {}
        pcall(BuildMinimapButton)
        pcall(StartMapHook)
        pcall(UpdateBind)
        pcall(SetHearthNode)
        if db.route and db.route.dest then
            for _, g in ipairs(DEST) do
                if g.label == db.route.dest then pcall(Replan, g, true, db.route.sel) end
            end
        end
        RefreshUI()
        say("loaded. Click the minimap button, type |cffffff00/pg|r, or |cffffff00Alt+Click|r on the world map to route to a zone.")
    elseif event == "TAXIMAP_OPENED" then
        if charDB then
            ScanTaxi()
            RefreshUI()
        end
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        RefreshUI()
    elseif event == "CHAT_MSG_SYSTEM" or event == "HEARTHSTONE_BOUND" then
        if charDB and C_Timer then C_Timer.After(1.5, function() pcall(UpdateBind) end) end
    end
end)
