--[[
  Best Route  -  "Which way is the best path?"  -  "Right direction!"
  Travel planner for WoW Forever (Alliance): pick a destination and the addon
  finds the fastest mix of walking, flying, boats and the Deeprun Tram,
  using only the flight points YOU have unlocked. An arrow shows the way.
]]

local ADDON_NAME = ...
local BR = {}
_G.BestRoute = BR

local sqrt, abs, pi, floor = math.sqrt, math.abs, math.pi, math.floor
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
local tinsert, tremove = table.insert, table.remove

local PREFIX = "|cff33ccffBest Route|r: "
local function say(msg) print(PREFIX .. msg) end

local DEFAULTS = {
    scale = 1, locked = false, arrive = 25, hidden = false,
    point = "CENTER", relPoint = "CENTER", x = 0, y = 180, mmAngle = 225,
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
local BOAT_WAIT     = 150   -- average wait for a boat
local TRAM_WAIT     = 45
local ISLAND_WALK   = 1200  -- island nodes can only be walked to within this range

------------------------------------------------------------------------
-- Static data (Alliance + neutral, WoW Forever). x,y = zone map coords 0-100.
-- Coordinates are approximate: they are only used to estimate times.
------------------------------------------------------------------------
local NODE_LIST = {
    -- Eastern Kingdoms
    { id="sw",  name="Stormwind",           zone="Stormwind City",          x=66.3, y=62.2, cont="EK", fp=true },
    { id="swh", name="Stormwind Harbor",    zone="Stormwind City",          x=22.0, y=22.0, cont="EK", dock=true },
    { id="swt", name="Deeprun Tram (Stormwind)", zone="Stormwind City",     x=69.0, y=30.0, cont="EK", dock=true },
    { id="if",  name="Ironforge",           zone="Ironforge",               x=55.5, y=47.8, cont="EK", fp=true },
    { id="ift", name="Deeprun Tram (Ironforge)", zone="Ironforge",          x=75.0, y=52.0, cont="EK", dock=true },
    { id="mh",  name="Menethil Harbor",     zone="Wetlands",                x=9.5,  y=59.7, cont="EK", fp=true },
    { id="ss",  name="Southshore",          zone="Hillsbrad Foothills",     x=49.4, y=52.2, cont="EK", fp=true },
    { id="ap",  name="Aerie Peak",          zone="The Hinterlands",         x=11.1, y=46.1, cont="EK", fp=true },
    { id="th",  name="Thelsamar",           zone="Loch Modan",              x=33.9, y=50.9, cont="EK", fp=true },
    { id="dk",  name="Darkshire",           zone="Duskwood",                x=77.5, y=44.3, cont="EK", fp=true },
    { id="sh",  name="Sentinel Hill",       zone="Westfall",                x=56.5, y=52.6, cont="EK", fp=true },
    { id="lk",  name="Lakeshire",           zone="Redridge Mountains",      x=30.6, y=59.4, cont="EK", fp=true },
    { id="cw",  name="Chillwind Camp",      zone="Western Plaguelands",     x=43.0, y=85.1, cont="EK", fp=true },
    { id="lh",  name="Light's Hope Chapel", zone="Eastern Plaguelands",     x=80.7, y=57.9, cont="EK", fp=true },
    { id="rp",  name="Refuge Pointe",       zone="Arathi Highlands",        x=45.8, y=46.1, cont="EK", fp=true },
    { id="mv",  name="Morgan's Vigil",      zone="Burning Steppes",         x=84.1, y=68.3, cont="EK", fp=true },
    { id="tp",  name="Thorium Point",       zone="Searing Gorge",           x=37.9, y=30.6, cont="EK", fp=true },
    { id="bb",  name="Booty Bay",           zone="Stranglethorn Vale",      zone2="Cape of Stranglethorn", x=27.5, y=77.8, x2=40.5, y2=73.5, cont="EK", fp=true },
    { id="ng",  name="Nethergarde Keep",    zone="Blasted Lands",           x=65.5, y=24.3, cont="EK", fp=true },
    { id="fk",  name="Farholde Keep",       zone="Riverglades",             nocoords=true, cont="EK", fp=true },
    -- Kalimdor
    { id="ab",  name="Auberdine",           zone="Darkshore",               x=36.3, y=44.4, cont="KAL", fp=true },
    { id="ru",  name="Rut'theran Village",  zone="Teldrassil",              x=58.4, y=94.0, cont="KAL", fp=true, isl="teldrassil" },
    { id="as",  name="Astranaar",           zone="Ashenvale",               x=34.4, y=48.0, cont="KAL", fp=true },
    { id="st",  name="Stonetalon Peak",     zone="Stonetalon Mountains",    x=36.4, y=7.2,  cont="KAL", fp=true },
    { id="nj",  name="Nijel's Point",       zone="Desolace",                x=64.8, y=10.2, cont="KAL", fp=true },
    { id="fm",  name="Feathermoon Stronghold", zone="Feralas",              x=30.2, y=43.2, cont="KAL", fp=true, isl="feathermoon" },
    { id="ta",  name="Thalanaar",           zone="Thousand Needles",        x=89.5, y=46.1, cont="KAL", fp=true },
    { id="tm",  name="Theramore",           zone="Dustwallow Marsh",        x=67.5, y=51.3, cont="KAL", fp=true, isl="theramore" },
    { id="gz",  name="Gadgetzan",           zone="Tanaris",                 x=51.0, y=29.3, cont="KAL", fp=true },
    { id="mr",  name="Marshal's Refuge",    zone="Un'Goro Crater",          x=45.2, y=5.8,  cont="KAL", fp=true },
    { id="ch",  name="Cenarion Hold",       zone="Silithus",                x=48.8, y=36.5, cont="KAL", fp=true },
    { id="tg",  name="Talonbranch Glade",   zone="Felwood",                 x=62.5, y=24.2, cont="KAL", fp=true },
    { id="tl",  name="Talrendis Point",     zone="Azshara",                 x=11.9, y=77.6, cont="KAL", fp=true },
    { id="mg",  name="Moonglade",           zone="Moonglade",               x=48.1, y=67.4, cont="KAL", fp=true },
    { id="nh",  name="Nighthaven",          zone="Moonglade",               x=52.0, y=40.0, cont="KAL", fp=true },
    { id="ev",  name="Everlook",            zone="Winterspring",            x=62.3, y=36.6, cont="KAL", fp=true },
    { id="rt",  name="Ratchet",             zone="The Barrens",             x=63.1, y=37.2, cont="KAL", fp=true },
    { id="tf",  name="Tainted Foothills",   zone="Mount Hyjal",             nocoords=true, cont="KAL", fp=true },
    { id="se",  name="Summit of Eternity",  zone="Mount Hyjal",             nocoords=true, cont="KAL", fp=true },
}

local NODES = {}
for _, n in ipairs(NODE_LIST) do NODES[n.id] = n end

-- Direct flight connections (from the WoW Forever flight master tables).
local FLIGHT_SRC = {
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
local FLY = {}
for a, list in pairs(FLIGHT_SRC) do
    for b in list:gmatch("%S+") do
        FLY[a] = FLY[a] or {}; FLY[b] = FLY[b] or {}
        FLY[a][b] = true; FLY[b][a] = true
    end
end

-- Boats and tram: { from, to, ride seconds, kind, wait seconds, label }
local TRANSPORT = {
    { "swh", "ab", 200, "boat", BOAT_WAIT, "Boat" },
    { "ab",  "swh", 200, "boat", BOAT_WAIT, "Boat" },
    { "ab",  "mh", 200, "boat", BOAT_WAIT, "Boat (loop)" },
    { "mh",  "ss", 120, "boat", BOAT_WAIT, "Boat (loop)" },
    { "ss",  "ab", 240, "boat", BOAT_WAIT, "Boat (loop)" },
    { "mh",  "tm", 180, "boat", BOAT_WAIT, "Boat" },
    { "tm",  "mh", 180, "boat", BOAT_WAIT, "Boat" },
    { "ru",  "ab", 120, "boat", BOAT_WAIT, "Boat" },
    { "ab",  "ru", 120, "boat", BOAT_WAIT, "Boat" },
    { "bb",  "rt", 150, "boat", BOAT_WAIT, "Boat" },
    { "rt",  "bb", 150, "boat", BOAT_WAIT, "Boat" },
    { "swt", "ift", 90, "tram", TRAM_WAIT, "Deeprun Tram" },
    { "ift", "swt", 90, "tram", TRAM_WAIT, "Deeprun Tram" },
}
local TRANS_FROM = {}
for _, t in ipairs(TRANSPORT) do
    TRANS_FROM[t[1]] = TRANS_FROM[t[1]] or {}
    tinsert(TRANS_FROM[t[1]], t)
end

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
                if not silent then say("Learned flight point: " .. NODES[id].name) end
            end
        end
    end
    return added
end

local function KnownCount()
    local c = 0
    for _, n in ipairs(NODE_LIST) do if n.fp and charDB.known[n.id] then c = c + 1 end end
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

local function Plan(destId, known, startW)
    local dist, prev, done = { ["@"] = 0 }, {}, {}
    local startNode = { w = startW }

    local function worldOf(id)
        if id == "@" then return startW end
        return NodeWorld(NODES[id])
    end
    local function nodeOf(id) return id == "@" and startNode or NODES[id] end

    local function relax(u, v, cost, kind, extra)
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
            for _, v in ipairs(NODE_LIST) do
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
    for _, n in ipairs(NODE_LIST) do if n.fp then k[n.id] = true end end
    return k
end

local function StepText(s)
    local a = s.a ~= "@" and NODES[s.a].name or "here"
    local b = NODES[s.b].name
    if s.kind == "walk" then return "Walk to " .. b
    elseif s.kind == "fly" then return "Fly: " .. a .. " -> " .. b
    elseif s.kind == "boat" then return (s.label or "Boat") .. ": " .. a .. " -> " .. b
    else return "Deeprun Tram: " .. a:gsub("Deeprun Tram %((.-)%)", "%1") .. " -> " .. b:gsub("Deeprun Tram %((.-)%)", "%1") end
end

local route -- active route (runtime copy of db.route)

local function Replan(destId, quiet)
    local inst, px, py = PlayerWorld()
    if not inst then say("Can't read your position here (maybe inside an instance).") return end
    local steps, total = Plan(destId, charDB.known, { inst = inst, x = px, y = py })
    if not steps then
        say("No route found to " .. NODES[destId].name .. ".")
        return
    end

    -- tip: what unlocking more flight points would save
    local tip
    local ideal, idealTotal = Plan(destId, AllKnown(), { inst = inst, x = px, y = py })
    if ideal and idealTotal < total - 30 then
        local missing, seen = {}, {}
        for _, s in ipairs(ideal) do
            if s.kind == "fly" then
                for _, id in ipairs({ s.a, s.b }) do
                    if id ~= "@" and not charDB.known[id] and not seen[id] then
                        seen[id] = true; tinsert(missing, NODES[id].name)
                    end
                end
            end
        end
        if #missing > 0 then
            tip = string.format("Unlock %s to cut the trip to ~%s.", table.concat(missing, ", "), FmtTime(idealTotal))
        end
    end

    -- drop zero-length first walk
    if steps[1] and steps[1].kind == "walk" and steps[1].t < 3 and #steps > 1 then tremove(steps, 1) end

    route = { dest = destId, steps = steps, cur = 1, total = total, tip = tip }
    db.route = { dest = destId }
    if not quiet then
        say(string.format("Route to %s: ~%s, %d step(s).", NODES[destId].name, FmtTime(total), #steps))
    end
    BR:Refresh()
end

function BR:Go(destId) Replan(destId) end

function BR:Stop()
    route = nil
    db.route = nil
    say("Route cleared.")
    self:Refresh()
end

local function Advance()
    if not route then return end
    route.cur = route.cur + 1
    if route.cur > #route.steps then
        say("You have arrived at " .. NODES[route.dest].name .. "!")
        route = nil
        db.route = nil
    end
end

------------------------------------------------------------------------
-- Arrow frame
------------------------------------------------------------------------

local RefreshMenu

local frame = CreateFrame("Frame", "BestRouteFrame", UIParent)
frame:SetSize(190, 110)
frame:SetFrameStrata("MEDIUM")
frame:SetMovable(true)
frame:SetClampedToScreen(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")
frame:Hide()

local arrow = frame:CreateTexture(nil, "ARTWORK")
arrow:SetSize(56, 56)
arrow:SetPoint("TOP", frame, "TOP", 0, 0)
arrow:SetTexture("Interface\\AddOns\\BestRoute\\arrow")

local nameText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
nameText:SetPoint("TOP", arrow, "BOTTOM", 0, -2)
nameText:SetWidth(190)

local distText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
distText:SetPoint("TOP", nameText, "BOTTOM", 0, -2)

local infoText = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
infoText:SetPoint("TOP", distText, "BOTTOM", 0, -2)

frame:SetScript("OnDragStart", function(self) if not db.locked then self:StartMoving() end end)
frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    db.point, db.relPoint, db.x, db.y = p, rp, x, y
end)
frame:SetScript("OnMouseUp", function(_, button)
    if button == "RightButton" then
        if IsShiftKeyDown() then BR:Stop() else Advance(); BR:Refresh() end
    end
end)
frame:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Best Route", 0.2, 0.8, 1)
    GameTooltip:AddLine("Drag: move", 1, 1, 1)
    GameTooltip:AddLine("Right-click: skip this step", 1, 1, 1)
    GameTooltip:AddLine("Shift+Right-click: cancel the route", 1, 1, 1)
    GameTooltip:Show()
end)
frame:SetScript("OnLeave", function() GameTooltip:Hide() end)

local function SetArrowColor(rel)
    local a = abs(((rel + pi) % (2 * pi)) - pi)
    if a < 0.35 then arrow:SetVertexColor(0.2, 1, 0.2)
    elseif a < 1.1 then arrow:SetVertexColor(1, 0.9, 0.2)
    else arrow:SetVertexColor(1, 0.4, 0.2) end
end

local function RemainingTime()
    if not route then return 0 end
    local t = 0
    for i = route.cur, #route.steps do t = t + route.steps[i].t end
    return t
end

local wasTaxi = false
local function UpdateArrow()
    if not route or db.hidden then frame:Hide() return end
    local st = route.steps[route.cur]
    if not st then frame:Hide() return end
    frame:Show()

    nameText:SetText(StepText(st))
    infoText:SetText(string.format("Step %d of %d  -  ~%s left  -  to %s",
        route.cur, #route.steps, FmtTime(RemainingTime()), NODES[route.dest].name))

    local onTaxi = UnitOnTaxi and UnitOnTaxi("player")
    if onTaxi then
        wasTaxi = true
        arrow:SetVertexColor(0.5, 0.7, 1)
        distText:SetText("In flight - sit back!")
        return
    elseif wasTaxi then
        wasTaxi = false
        if st.kind == "fly" then Advance(); return UpdateArrow() end
    end

    local inst, px, py, mapID = PlayerWorld()
    if not inst then
        distText:SetText("...")
        return
    end

    -- transport / flight step complete when we reach its destination
    if st.kind ~= "walk" then
        local bw = NodeWorld(NODES[st.b])
        local radius = (st.kind == "fly") and 60 or 150
        if bw and bw.inst == inst and Dist(px, py, bw.x, bw.y) <= radius then
            Advance(); return UpdateArrow()
        end
    end

    local tgt = NODES[(st.kind == "walk") and st.b or st.a]
    local tw = NodeWorld(tgt)
    if not tw or tw.inst ~= inst then
        arrow:SetVertexColor(0.6, 0.6, 0.6)
        distText:SetText("Follow the instructions above")
        return
    end

    local dx, dy = tw.x - px, tw.y - py
    local dist = sqrt(dx * dx + dy * dy)

    if st.kind == "walk" and dist <= db.arrive then
        Advance(); return UpdateArrow()
    end

    if st.kind ~= "walk" and dist <= 45 then
        arrow:SetVertexColor(1, 0.82, 0)
        local what = (st.kind == "fly") and ("Talk to the flight master and fly to " .. NODES[st.b].name)
            or (st.kind == "tram") and "Take the tram now" or "Board the boat now"
        distText:SetText(what)
        return
    end

    local ax = Axes(mapID)
    if not ax then return end
    local north = dx * ax.nx + dy * ax.ny
    local west = dx * ax.wx + dy * ax.wy
    local bearing = atan2(west, north)
    local facing = GetPlayerFacing and GetPlayerFacing()
    local rel = bearing - (facing or 0)
    arrow:SetRotation(rel)
    SetArrowColor(rel)

    local speed = GetUnitSpeed("player")
    if speed and speed > 0 then
        distText:SetText(string.format("%d yd  (%s)", floor(dist + 0.5), FmtTime(dist / speed)))
    else
        distText:SetText(string.format("%d yd", floor(dist + 0.5)))
    end
end

local elapsedAcc = 0
frame:SetScript("OnUpdate", function(_, elapsed)
    elapsedAcc = elapsedAcc + elapsed
    if elapsedAcc < 0.03 then return end
    elapsedAcc = 0
    UpdateArrow()
end)

function BR:Refresh()
    if not db then return end
    UpdateArrow()
    if RefreshMenu then RefreshMenu() end
end

local function ApplyFrameSettings()
    frame:SetScale(db.scale)
    frame:ClearAllPoints()
    frame:SetPoint(db.point, UIParent, db.relPoint, db.x, db.y)
end

------------------------------------------------------------------------
-- Menu window
------------------------------------------------------------------------

local LIST_ROWS, LIST_H, STEP_LINES = 9, 20, 8
local menu, lrows, srows = nil, {}, {}
local listOffset = 0
local filterText = ""

local function MakeButton(parent, text, w, h)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, h or 22)
    b:SetText(text)
    return b
end

local function MakeCheck(parent, name, label, get, set)
    local c = CreateFrame("CheckButton", name, parent, "UICheckButtonTemplate")
    c:SetSize(24, 24)
    local t = _G[name .. "Text"]
    if t then t:SetText(label) end
    c:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
    c.sync = function() c:SetChecked(get()) end
    return c
end

local function Destinations()
    local list, f = {}, filterText:lower()
    for _, n in ipairs(NODE_LIST) do
        if n.fp then
            if f == "" or n.name:lower():find(f, 1, true) or n.zone:lower():find(f, 1, true) then
                tinsert(list, n)
            end
        end
    end
    table.sort(list, function(a, b)
        if a.cont ~= b.cont then return a.cont < b.cont end
        return a.name < b.name
    end)
    return list
end

local function BuildMenu()
    menu = CreateFrame("Frame", "BestRouteMenu", UIParent, "BackdropTemplate")
    menu:SetSize(340, 520)
    menu:SetPoint("CENTER", UIParent, "CENTER", -260, 0)
    menu:SetFrameStrata("DIALOG")
    menu:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    menu:SetBackdropColor(0.05, 0.07, 0.10, 0.96)
    menu:SetBackdropBorderColor(0.2, 0.8, 1, 1)
    menu:SetMovable(true)
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    menu:EnableMouseWheel(true)
    menu:RegisterForDrag("LeftButton")
    menu:SetScript("OnDragStart", menu.StartMoving)
    menu:SetScript("OnDragStop", menu.StopMovingOrSizing)
    tinsert(UISpecialFrames, "BestRouteMenu")
    menu:Hide()

    local title = menu:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 12, -10)
    title:SetText("|cff33ccffBest Route|r  |cff888888- where to?|r")

    local close = CreateFrame("Button", nil, menu, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)

    local sl = menu:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sl:SetPoint("TOPLEFT", 12, -42); sl:SetText("Search")
    local eb = CreateFrame("EditBox", "BestRouteEditSearch", menu, "InputBoxTemplate")
    eb:SetSize(240, 20)
    eb:SetPoint("LEFT", sl, "RIGHT", 10, 0)
    eb:SetAutoFocus(false)
    eb:SetMaxLetters(24)
    eb:SetScript("OnEscapePressed", eb.ClearFocus)
    eb:SetScript("OnEnterPressed", eb.ClearFocus)
    eb:SetScript("OnTextChanged", function(self)
        filterText = self:GetText() or ""
        listOffset = 0
        RefreshMenu()
    end)

    for i = 1, LIST_ROWS do
        local r = CreateFrame("Button", nil, menu)
        r:SetSize(316, LIST_H)
        r:SetPoint("TOPLEFT", 12, -68 - (i - 1) * LIST_H)
        r.bg = r:CreateTexture(nil, "BACKGROUND")
        r.bg:SetAllPoints()
        r.bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.04 or 0.08)
        r.hl = r:CreateTexture(nil, "HIGHLIGHT")
        r.hl:SetAllPoints()
        r.hl:SetColorTexture(0.2, 0.8, 1, 0.18)
        r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        r.text:SetPoint("LEFT", 6, 0)
        r.text:SetJustifyH("LEFT")
        r.zone = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        r.zone:SetPoint("RIGHT", -6, 0)
        r:SetScript("OnClick", function(self)
            if self.node then Replan(self.node.id) end
        end)
        lrows[i] = r
    end

    menu.listInfo = menu:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    menu.listInfo:SetPoint("TOPLEFT", 12, -68 - LIST_ROWS * LIST_H - 2)

    menu:SetScript("OnMouseWheel", function(_, delta)
        local maxOff = math.max(0, #Destinations() - LIST_ROWS)
        listOffset = math.min(maxOff, math.max(0, listOffset - delta))
        RefreshMenu()
    end)

    local yRoute = -68 - LIST_ROWS * LIST_H - 20
    local rh = menu:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    rh:SetPoint("TOPLEFT", 12, yRoute)
    menu.routeHead = rh

    for i = 1, STEP_LINES do
        local fs = menu:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", 14, yRoute - 18 - (i - 1) * 15)
        fs:SetWidth(312)
        fs:SetJustifyH("LEFT")
        srows[i] = fs
    end
    menu.tip = menu:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    menu.tip:SetPoint("TOPLEFT", 14, yRoute - 18 - STEP_LINES * 15 - 4)
    menu.tip:SetWidth(312)
    menu.tip:SetJustifyH("LEFT")
    menu.tip:SetTextColor(1, 0.82, 0)

    local stop = MakeButton(menu, "Cancel route", 100, 22)
    stop:SetPoint("BOTTOMLEFT", 10, 60)
    stop:SetScript("OnClick", function() if route then BR:Stop() end end)
    local re = MakeButton(menu, "Re-plan", 70, 22)
    re:SetPoint("LEFT", stop, "RIGHT", 4, 0)
    re:SetScript("OnClick", function() if route then Replan(route.dest) end end)
    local learn = MakeButton(menu, "Scan flight map", 110, 22)
    learn:SetPoint("LEFT", re, "RIGHT", 4, 0)
    learn:SetScript("OnClick", function()
        local n = ScanTaxi()
        if n == 0 then say("Nothing new. Open a flight master's map first, then press this.") end
        BR:Refresh()
    end)

    menu.cHide = MakeCheck(menu, "BestRouteCheckHide", "Hide arrow",
        function() return db.hidden end, function(v) db.hidden = v; BR:Refresh() end)
    menu.cHide:SetPoint("BOTTOMLEFT", 8, 34)
    menu.cLock = MakeCheck(menu, "BestRouteCheckLock", "Lock arrow",
        function() return db.locked end, function(v) db.locked = v end)
    menu.cLock:SetPoint("LEFT", menu.cHide, "RIGHT", 90, 0)

    menu.known = menu:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    menu.known:SetPoint("BOTTOMLEFT", 12, 8)
    menu.known:SetWidth(316)
    menu.known:SetJustifyH("LEFT")

    menu:SetScript("OnShow", function()
        menu.cHide.sync(); menu.cLock.sync()
        RefreshMenu()
    end)
end

RefreshMenu = function()
    if not menu or not menu:IsShown() or not db then return end
    local list = Destinations()
    for i = 1, LIST_ROWS do
        local n = list[i + listOffset]
        local r = lrows[i]
        r.node = n
        if n then
            r.text:SetText(n.name)
            if charDB.known[n.id] then r.text:SetTextColor(0.6, 1, 0.6) else r.text:SetTextColor(1, 1, 1) end
            r.zone:SetText(n.zone)
            r:Show()
        else
            r:Hide()
        end
    end
    if #list > LIST_ROWS then
        menu.listInfo:SetText(string.format("%d-%d of %d  (mouse wheel to scroll; green = flight point unlocked)",
            listOffset + 1, math.min(#list, listOffset + LIST_ROWS), #list))
    else
        menu.listInfo:SetText("Green = flight point unlocked")
    end

    if route then
        menu.routeHead:SetText(string.format("Route to %s  |cff888888~%s total|r",
            NODES[route.dest].name, FmtTime(route.total)))
        for i = 1, STEP_LINES do
            local s = route.steps[i]
            if s then
                local mark = (i < route.cur) and "|cff666666" or (i == route.cur and "|cffffd100> " or "|cffffffff")
                srows[i]:SetText(string.format("%s%d. %s  (%s)|r", mark, i, StepText(s), FmtTime(s.t)))
            else
                srows[i]:SetText("")
            end
        end
        if #route.steps > STEP_LINES then srows[STEP_LINES]:SetText("... and more steps (follow the arrow)") end
        menu.tip:SetText(route.tip or "")
    else
        menu.routeHead:SetText("Pick a destination above")
        for i = 1, STEP_LINES do srows[i]:SetText("") end
        menu.tip:SetText("")
    end

    local kc = KnownCount()
    if kc == 0 then
        menu.known:SetText("No flight points learned yet: open any flight master's map once.")
    else
        menu.known:SetText(string.format("Flight points unlocked: %d. Walking speed: %d yd/s (/br speed N).", kc, db.walk))
    end
end

function BR:ToggleMenu()
    if not menu then BuildMenu() end
    if menu:IsShown() then menu:Hide() else menu:Show() end
end

------------------------------------------------------------------------
-- Minimap button
------------------------------------------------------------------------

local function BuildMinimapButton()
    local mb = CreateFrame("Button", "BestRouteMinimapButton", Minimap)
    mb:SetSize(31, 31)
    mb:SetFrameStrata("MEDIUM")
    mb:SetFrameLevel(8)
    mb:RegisterForClicks("LeftButtonUp")
    mb:RegisterForDrag("LeftButton")
    local bg = mb:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(20, 20); bg:SetPoint("CENTER")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    local icon = mb:CreateTexture(nil, "ARTWORK")
    icon:SetSize(17, 17); icon:SetPoint("CENTER")
    icon:SetTexture("Interface\\AddOns\\BestRoute\\arrow")
    icon:SetVertexColor(0.2, 0.8, 1)
    local border = mb:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53); border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    local function Place()
        local a = math.rad(db.mmAngle or 225)
        mb:ClearAllPoints()
        mb:SetPoint("CENTER", Minimap, "CENTER", 80 * math.cos(a), 80 * math.sin(a))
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
        GameTooltip:AddLine("Best Route", 0.2, 0.8, 1)
        GameTooltip:AddLine("Click: where do you want to go?", 1, 1, 1)
        GameTooltip:AddLine("Drag: move button", 1, 1, 1)
        GameTooltip:Show()
    end)
    mb:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

------------------------------------------------------------------------
-- Slash commands
------------------------------------------------------------------------

local function FindNode(text)
    text = text:lower()
    local exact, part
    for _, n in ipairs(NODE_LIST) do
        if n.fp then
            local nm = n.name:lower()
            if nm == text or ALIAS[text] == n.id then exact = n
            elseif not part and (nm:find(text, 1, true) or n.zone:lower():find(text, 1, true)) then part = n end
        end
    end
    return exact or part
end

local function Help()
    say("Pick a destination and I find the fastest way (walk / fly / boat / tram). Commands (/br):")
    print("  |cffffff00/br|r  - open the window")
    print("  |cffffff00/br to|r <place>  - plan a route, e.g. /br to everlook")
    print("  |cffffff00/br stop|r, |cffffff00/br replan|r, |cffffff00/br skip|r")
    print("  |cffffff00/br known|r  - list unlocked flight points; |cffffff00/br learn|r <place>, |cffffff00/br unlearn|r <place>, |cffffff00/br knowall|r")
    print("  |cffffff00/br speed|r <yd/s>  - your walking speed (7 no mount, 11 with 60% mount)")
    print("  |cffffff00/br scale|r, |cffffff00lock|r/|cffffff00unlock|r, |cffffff00hide|r/|cffffff00show|r, |cffffff00reset|r, |cffffff00debug|r, |cffffff00taxi|r")
end

SLASH_BESTROUTE1 = "/br"
SLASH_BESTROUTE2 = "/bestroute"
SLASH_BESTROUTE3 = "/route"
SlashCmdList["BESTROUTE"] = function(msg)
    if not db then return end
    if not HasMapAPI() then say("This client has no C_Map API; the addon can't work here.") return end
    msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local cmd, rest = msg:match("^(%S+)%s*(.*)$")
    cmd = cmd and cmd:lower() or ""

    if cmd == "" or cmd == "menu" then BR:ToggleMenu()
    elseif cmd == "help" then Help()
    elseif cmd == "to" or cmd == "go" then
        local n = FindNode(rest)
        if not n then say("Unknown place: " .. rest .. ". Open /br to see the list.") return end
        Replan(n.id)
    elseif cmd == "stop" or cmd == "clear" then BR:Stop()
    elseif cmd == "replan" then if route then Replan(route.dest) else say("No active route.") end
    elseif cmd == "skip" or cmd == "next" then Advance(); BR:Refresh()
    elseif cmd == "route" or cmd == "steps" then
        if not route then say("No active route.") return end
        say(string.format("Route to %s (~%s):", NODES[route.dest].name, FmtTime(route.total)))
        for i, st in ipairs(route.steps) do
            print(string.format("  %s%d. %s  (%s)", i == route.cur and "> " or "", i, StepText(st), FmtTime(st.t)))
        end
        if route.tip then print("  " .. route.tip) end
    elseif cmd == "known" then
        local out = {}
        for _, n in ipairs(NODE_LIST) do if n.fp and charDB.known[n.id] then tinsert(out, n.name) end end
        say(#out == 0 and "No flight points learned yet." or ("Unlocked: " .. table.concat(out, ", ")))
    elseif cmd == "learn" or cmd == "unlearn" then
        local n = FindNode(rest)
        if not n then say("Unknown place: " .. rest) return end
        charDB.known[n.id] = (cmd == "learn") or nil
        say(n.name .. (cmd == "learn" and " marked as unlocked." or " marked as locked."))
        BR:Refresh()
    elseif cmd == "knowall" then
        for _, n in ipairs(NODE_LIST) do if n.fp then charDB.known[n.id] = true end end
        say("All flight points marked as unlocked.")
        BR:Refresh()
    elseif cmd == "speed" then
        local s = tonumber(rest)
        if not s or s < 3 or s > 30 then say("Speed must be 3-30 yards/second (7 = no mount).") return end
        db.walk = s; say("Walking speed: " .. s .. " yd/s"); BR:Refresh()
    elseif cmd == "scale" then
        local s = tonumber(rest)
        if not s or s < 0.5 or s > 3 then say("Scale must be between 0.5 and 3.") return end
        db.scale = s; ApplyFrameSettings()
    elseif cmd == "lock" then db.locked = true; say("Arrow locked.")
    elseif cmd == "unlock" then db.locked = false; say("Arrow unlocked (drag to move).")
    elseif cmd == "show" then db.hidden = false; BR:Refresh()
    elseif cmd == "hide" then db.hidden = true; BR:Refresh()
    elseif cmd == "reset" then
        db.scale, db.point, db.relPoint, db.x, db.y = 1, "CENTER", "CENTER", 0, 180
        ApplyFrameSettings(); say("Arrow position reset.")
    elseif cmd == "taxi" then
        if not NumTaxiNodes then say("No taxi API.") return end
        local n = NumTaxiNodes() or 0
        say("Taxi map nodes: " .. n .. " (open a flight master first)")
        for i = 1, n do print(string.format("  %d: %s [%s]", i, tostring(TaxiNodeName(i)), tostring(TaxiNodeGetType(i)))) end
    elseif cmd == "debug" then
        local bad = {}
        for _, n in ipairs(NODE_LIST) do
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
ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        BestRouteDB = BestRouteDB or {}
        db = BestRouteDB
        for k, v in pairs(DEFAULTS) do
            if db[k] == nil then db[k] = (type(v) == "table") and {} or v end
        end
        db.waypoints = nil -- old versions
        ApplyFrameSettings()
    elseif event == "PLAYER_LOGIN" then
        if not HasMapAPI() then
            say("Warning: this client lacks the C_Map API; Best Route can't work.")
            return
        end
        local key = CharKey()
        db.chars[key] = db.chars[key] or {}
        charDB = db.chars[key]
        charDB.known = charDB.known or {}
        pcall(BuildMinimapButton)
        if db.route and db.route.dest and NODES[db.route.dest] then
            pcall(Replan, db.route.dest, true)
        end
        BR:Refresh()
        say("loaded. Click the minimap button or type |cffffff00/br|r.")
    elseif event == "TAXIMAP_OPENED" then
        if charDB then
            ScanTaxi()
            BR:Refresh()
        end
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        BR:Refresh()
    end
end)
