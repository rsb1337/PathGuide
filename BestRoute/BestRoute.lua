--[[
  Best Route  -  "Which way is the best path?"  -  "Right direction!"
  - Arrow that always points to your next waypoint
  - Optimizes the order of all waypoints (shortest route from where you stand)
  - /br add 45.2 60.1 Name   |   /br here   |   /br optimize   |   Ctrl+Right-click on the world map
]]

local ADDON_NAME = ...
local BR = {}
_G.BestRoute = BR

local sqrt, abs, pi = math.sqrt, math.abs, math.pi
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
local tinsert, tremove = table.insert, table.remove

local PREFIX = "|cff33ccffBest Route|r: "
local function say(msg) print(PREFIX .. msg) end

local DEFAULTS = {
    scale = 1, locked = false, arrive = 12, auto = true, hidden = false,
    point = "CENTER", relPoint = "CENTER", x = 0, y = 180,
    waypoints = {},
}

local db

------------------------------------------------------------------------
-- Coordinates
------------------------------------------------------------------------

local function HasMapAPI()
    return C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition
        and C_Map.GetWorldPosFromMapPos and CreateVector2D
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

-- World axes differ between clients, so we measure them: on every map
-- +x is east and +y is south, so north = -south and west = -east.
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

local function Resolve(w)
    if w.wx then return true end
    local inst, wx, wy = ToWorld(w.map, w.x, w.y)
    if not wx then return false end
    w.inst, w.wx, w.wy = inst, wx, wy
    return true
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

------------------------------------------------------------------------
-- Waypoints
------------------------------------------------------------------------

local mapNameCache = {}
local function FindMap(name)
    name = name:lower()
    if mapNameCache[name] ~= nil then return mapNameCache[name] or nil end
    local exact, partial
    for id = 1, 2500 do
        local info = C_Map.GetMapInfo(id)
        if info and info.name then
            local n = info.name:lower()
            if n == name then exact = exact or id
            elseif not partial and n:find(name, 1, true) then partial = id end
        end
    end
    local found = exact or partial
    mapNameCache[name] = found or false
    return found
end

function BR:Add(mapID, x, y, name)
    local w = { map = mapID, x = x, y = y }
    w.name = (name and name ~= "") and name or string.format("%.1f, %.1f", x * 100, y * 100)
    if not Resolve(w) then
        say("This map has no usable world coordinates (instance?). Waypoint not added.")
        return
    end
    tinsert(db.waypoints, w)
    local info = C_Map.GetMapInfo(mapID)
    say(string.format("Added #%d: %s (%s)", #db.waypoints, w.name, info and info.name or "?"))
    self:Refresh()
    return w
end

function BR:Remove(i)
    local w = db.waypoints[i]
    if not w then say("No waypoint #" .. tostring(i)) return end
    tremove(db.waypoints, i)
    say("Removed: " .. w.name)
    self:Refresh()
end

function BR:Clear()
    wipe(db.waypoints)
    say("All waypoints cleared.")
    self:Refresh()
end

function BR:Skip()
    local w = tremove(db.waypoints, 1)
    if w then tinsert(db.waypoints, w) end
    self:Refresh()
end

function BR:List()
    if #db.waypoints == 0 then say("No waypoints. Use /br add <x> <y> [name]") return end
    for i, w in ipairs(db.waypoints) do
        local info = C_Map.GetMapInfo(w.map)
        say(string.format("%d. %s  (%s %.1f, %.1f)%s", i, w.name, info and info.name or "?",
            w.x * 100, w.y * 100, i == 1 and "  <- next" or ""))
    end
end

-- Best order: nearest neighbour from where you stand, then 2-opt polishing.
local function PathLength(order, pts, sx, sy)
    local len, px, py = 0, sx, sy
    for _, idx in ipairs(order) do
        local p = pts[idx]
        len = len + Dist(px, py, p.wx, p.wy)
        px, py = p.wx, p.wy
    end
    return len
end

function BR:Optimize()
    local inst, sx, sy = PlayerWorld()
    if not inst then say("Can't read your position here.") return end

    local pts, others = {}, {}
    for _, w in ipairs(db.waypoints) do
        if Resolve(w) and w.inst == inst then tinsert(pts, w) else tinsert(others, w) end
    end
    local n = #pts
    if n < 2 then say("Need at least 2 waypoints in this area to optimize.") return end

    -- nearest neighbour
    local order, used, cx, cy = {}, {}, sx, sy
    for _ = 1, n do
        local best, bd
        for i = 1, n do
            if not used[i] then
                local d = Dist(cx, cy, pts[i].wx, pts[i].wy)
                if not bd or d < bd then best, bd = i, d end
            end
        end
        used[best] = true
        tinsert(order, best)
        cx, cy = pts[best].wx, pts[best].wy
    end

    local before = PathLength((function()
        local o = {} for i = 1, n do o[i] = i end return o
    end)(), pts, sx, sy)

    -- 2-opt (open path, fixed start)
    local improved = true
    local guard = 0
    while improved and guard < 200 do
        improved = false
        guard = guard + 1
        for i = 1, n - 1 do
            for j = i + 1, n do
                local a = (i == 1) and { wx = sx, wy = sy } or pts[order[i - 1]]
                local b, c = pts[order[i]], pts[order[j]]
                local d = order[j + 1] and pts[order[j + 1]] or nil
                local old = Dist(a.wx, a.wy, b.wx, b.wy) + (d and Dist(c.wx, c.wy, d.wx, d.wy) or 0)
                local new = Dist(a.wx, a.wy, c.wx, c.wy) + (d and Dist(b.wx, b.wy, d.wx, d.wy) or 0)
                if new < old - 1e-6 then
                    local lo, hi = i, j
                    while lo < hi do
                        order[lo], order[hi] = order[hi], order[lo]
                        lo, hi = lo + 1, hi - 1
                    end
                    improved = true
                end
            end
        end
    end

    local after = PathLength(order, pts, sx, sy)
    local result = {}
    for _, idx in ipairs(order) do tinsert(result, pts[idx]) end
    for _, w in ipairs(others) do tinsert(result, w) end
    db.waypoints = result

    local saved = before > 0 and (1 - after / before) * 100 or 0
    say(string.format("Best route found: %d points, ~%d yd total (%.0f%% shorter than the listed order).",
        n, math.floor(after + 0.5), saved))
    self:Refresh()
end

------------------------------------------------------------------------
-- Arrow frame
------------------------------------------------------------------------

local frame = CreateFrame("Frame", "BestRouteFrame", UIParent)
frame:SetSize(130, 110)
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
nameText:SetWidth(180)

local distText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
distText:SetPoint("TOP", nameText, "BOTTOM", 0, -2)

local infoText = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
infoText:SetPoint("TOP", distText, "BOTTOM", 0, -2)

frame:SetScript("OnDragStart", function(self)
    if not db.locked then self:StartMoving() end
end)
frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    db.point, db.relPoint, db.x, db.y = p, rp, x, y
end)
frame:SetScript("OnMouseUp", function(_, button)
    if button == "RightButton" then
        if IsShiftKeyDown() then BR:Clear() else BR:Skip() end
    end
end)
frame:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Best Route", 0.2, 0.8, 1)
    GameTooltip:AddLine("Drag: move", 1, 1, 1)
    GameTooltip:AddLine("Right-click: skip to next waypoint", 1, 1, 1)
    GameTooltip:AddLine("Shift+Right-click: clear all", 1, 1, 1)
    GameTooltip:Show()
end)
frame:SetScript("OnLeave", function() GameTooltip:Hide() end)

local function FormatTime(sec)
    if sec >= 3600 then return ">1h" end
    sec = math.floor(sec)
    return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

local function SetArrowColor(rel)
    local a = abs(((rel + pi) % (2 * pi)) - pi) -- 0 (straight ahead) .. pi (behind)
    if a < 0.35 then arrow:SetVertexColor(0.2, 1, 0.2)
    elseif a < 1.1 then arrow:SetVertexColor(1, 0.9, 0.2)
    else arrow:SetVertexColor(1, 0.4, 0.2) end
end

local function UpdateArrow()
    local w = db.waypoints[1]
    if not w then frame:Hide() return end
    if db.hidden then frame:Hide() return end
    frame:Show()

    nameText:SetText(w.name)
    infoText:SetText(string.format("Waypoint 1 of %d  -  Which way? This way!", #db.waypoints))

    if not Resolve(w) then
        arrow:SetVertexColor(0.6, 0.6, 0.6)
        distText:SetText("No coordinates for this map")
        return
    end

    local inst, px, py, mapID = PlayerWorld()
    if not inst or inst ~= w.inst then
        arrow:SetVertexColor(0.6, 0.6, 0.6)
        arrow:SetRotation(0)
        distText:SetText("Other continent / unknown area")
        return
    end

    local ax = Axes(mapID)
    if not ax then return end

    local dx, dy = w.wx - px, w.wy - py
    local dist = sqrt(dx * dx + dy * dy)

    if db.auto and dist <= db.arrive then
        say("Arrived at " .. w.name .. (#db.waypoints > 1 and " - next waypoint!" or "."))
        tremove(db.waypoints, 1)
        return UpdateArrow()
    end

    local north = dx * ax.nx + dy * ax.ny
    local west = dx * ax.wx + dy * ax.wy
    local bearing = atan2(west, north) -- counter-clockwise from north, like GetPlayerFacing

    local facing = GetPlayerFacing and GetPlayerFacing()
    local rel = bearing - (facing or 0)
    arrow:SetRotation(rel)
    SetArrowColor(rel)

    local speed = GetUnitSpeed("player")
    if speed and speed > 0 then
        distText:SetText(string.format("%d yd  (%s)", math.floor(dist + 0.5), FormatTime(dist / speed)))
    else
        distText:SetText(string.format("%d yd", math.floor(dist + 0.5)))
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
end

local function ApplyFrameSettings()
    frame:SetScale(db.scale)
    frame:ClearAllPoints()
    frame:SetPoint(db.point, UIParent, db.relPoint, db.x, db.y)
end

------------------------------------------------------------------------
-- Slash commands
------------------------------------------------------------------------

local function ParseCoords(msg)
    local zone, a, b, name = msg:match("^(.-)%s*(%d+%.?%d*)%s*[,%s]%s*(%d+%.?%d*)%s*(.*)$")
    if not a then return end
    a, b = tonumber(a), tonumber(b)
    if not a or not b then return end
    if a > 1 or b > 1 then a, b = a / 100, b / 100 end
    if a > 1 or b > 1 then return end
    return zone, a, b, name
end

local function AddFromText(msg)
    local zone, x, y, name = ParseCoords(msg)
    if not x then
        say("Usage: /br add [zone] <x> <y> [name]   e.g. /br add 45.2 60.1 Iron ore")
        return
    end
    local mapID
    if zone and zone ~= "" then
        mapID = FindMap(zone)
        if not mapID then say("Zone not found: " .. zone) return end
    else
        mapID = C_Map.GetBestMapForUnit("player")
        if not mapID then say("Can't tell which zone you're in. Type the zone name.") return end
    end
    BR:Add(mapID, x, y, name)
end

local function Help()
    say("Which way is the best path? Commands (/br or /bestroute):")
    print("  |cffffff00add|r [zone] <x> <y> [name]  - add a waypoint")
    print("  |cffffff00here|r [name]  - add your current position")
    print("  |cffffff00optimize|r (or |cffffff00best|r)  - reorder waypoints into the shortest route")
    print("  |cffffff00skip|r  - send the current waypoint to the end of the route")
    print("  |cffffff00list|r, |cffffff00remove|r <n>, |cffffff00clear|r")
    print("  |cffffff00scale|r <0.5-3>, |cffffff00arrive|r <yards>, |cffffff00auto|r on/off, |cffffff00lock|r/|cffffff00unlock|r, |cffffff00show|r/|cffffff00hide|r, |cffffff00reset|r")
    print("  Tip: Ctrl+Right-click on the world map adds a waypoint there.")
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

    if cmd == "" or cmd == "help" then Help()
    elseif cmd == "add" or cmd == "way" then AddFromText(rest)
    elseif cmd == "here" then
        local mapID, x, y = PlayerMapPos()
        if not mapID then say("Can't read your position here.") return end
        BR:Add(mapID, x, y, rest)
    elseif cmd == "optimize" or cmd == "opt" or cmd == "best" then BR:Optimize()
    elseif cmd == "skip" or cmd == "next" then BR:Skip()
    elseif cmd == "list" then BR:List()
    elseif cmd == "remove" or cmd == "rm" or cmd == "del" then BR:Remove(tonumber(rest))
    elseif cmd == "clear" then BR:Clear()
    elseif cmd == "scale" then
        local s = tonumber(rest)
        if not s or s < 0.5 or s > 3 then say("Scale must be between 0.5 and 3.") return end
        db.scale = s; ApplyFrameSettings(); say("Scale set to " .. s)
    elseif cmd == "arrive" then
        local y = tonumber(rest)
        if not y or y < 3 or y > 100 then say("Arrival distance must be 3-100 yards.") return end
        db.arrive = y; say("Auto-arrive distance: " .. y .. " yd")
    elseif cmd == "auto" then
        db.auto = (rest:lower() ~= "off"); say("Auto-advance: " .. (db.auto and "on" or "off"))
    elseif cmd == "lock" then db.locked = true; say("Arrow locked.")
    elseif cmd == "unlock" then db.locked = false; say("Arrow unlocked (drag to move).")
    elseif cmd == "show" then db.hidden = false; BR:Refresh()
    elseif cmd == "hide" then db.hidden = true; BR:Refresh()
    elseif cmd == "reset" then
        db.scale, db.point, db.relPoint, db.x, db.y = 1, "CENTER", "CENTER", 0, 180
        ApplyFrameSettings(); say("Arrow position reset.")
    else
        -- "/br 45.2 60.1 Name" works as a shortcut for add
        if ParseCoords(msg) then AddFromText(msg) else Help() end
    end
end

------------------------------------------------------------------------
-- World map: Ctrl+Right-click adds a waypoint
------------------------------------------------------------------------

local mapHooked = false
local function HookWorldMap()
    if mapHooked then return end
    local sc = WorldMapFrame and WorldMapFrame.ScrollContainer
    if not (sc and sc.GetNormalizedCursorPosition and sc.HookScript) then return end
    mapHooked = true
    sc:HookScript("OnMouseUp", function(self, button)
        if button ~= "RightButton" or not IsControlKeyDown() then return end
        local x, y = self:GetNormalizedCursorPosition()
        local mapID = WorldMapFrame:GetMapID()
        if mapID and x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
            BR:Add(mapID, x, y)
        end
    end)
end

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        BestRouteDB = BestRouteDB or {}
        db = BestRouteDB
        for k, v in pairs(DEFAULTS) do
            if db[k] == nil then
                db[k] = (type(v) == "table") and {} or v
            end
        end
        -- world coords are not saved; they are recomputed on demand
        for _, w in ipairs(db.waypoints) do w.inst, w.wx, w.wy = nil, nil, nil end
        ApplyFrameSettings()
    elseif event == "PLAYER_LOGIN" then
        if not HasMapAPI() then
            say("Warning: this client lacks the C_Map API; Best Route can't work.")
            return
        end
        pcall(HookWorldMap)
        if WorldMapFrame and not WorldMapFrame.ScrollContainer then
            -- map may be created lazily; try again when it first shows
            hooksecurefunc("ToggleWorldMap", function() pcall(HookWorldMap) end)
        end
        BR:Refresh()
        say("loaded. Type |cffffff00/br|r for help.")
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        BR:Refresh()
    end
end)
