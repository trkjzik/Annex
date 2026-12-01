-- Annex - Core.lua
-- What this addon does (and nothing else):
--   1. Shrinks the 3D world (WorldFrame) and, optionally, the UI canvas (UIParent)
--      to the main monitor - out of combat only.
--   2. Re-anchors chosen windows (map, character, professions, bags, Questie tracker...)
--      onto the second monitor area after their owner has shown/positioned them.
--   3. Never opens, closes or re-registers Blizzard windows (that taints them).
--   4. Draws an outline of both monitors while the layout is unlocked / in Edit Mode.
-- It never presses keys, never touches protected frames in combat, never sends
-- addon messages. If the game window is not stretched over both monitors, Annex does nothing.

local ADDON, ns = ...
local L = ns.L

local floor, abs, max, min = math.floor, math.abs, math.max, math.min

------------------------------------------------------------------------
-- Safety net: every callback Annex hangs on the game runs through Safe().
-- If one part breaks (e.g. after a game patch) the player gets one short
-- message, the part is listed in /annex, and the rest of Annex keeps working.
------------------------------------------------------------------------
ns.errors = {}
-- Journal: a short history in AnnexDB.log (saved at /reload and logout) - what opened, what
-- closed which window and why, errors. Read with /annex log, or from SavedVariables\Annex.lua.
ns.LOG_MAX = 400
function ns:Log(fmt, ...)
    local db = self.db
    if not db then return end
    if type(db.log) ~= "table" then db.log = {} end
    local ok, msg = pcall(string.format, fmt, ...)
    local log = db.log
    log[#log + 1] = date("%m-%d %H:%M:%S") .. "  " .. (ok and msg or tostring(fmt))
    while #log > self.LOG_MAX do table.remove(log, 1) end
end

function ns:ReportError(part, err)
    if self.errors[part] then return end
    self.errors[part] = tostring(err)
    self:Log("ERROR %s: %s", tostring(part), tostring(err))
    print("|cff66ccffAnnex|r: " .. (ns.L.ERR_PART or "%s failed"):format(part))
    if ns.RefreshOptions then ns.RefreshOptions() end
end

local function Safe(part, fn)
    return function(...)
        local ok, err = pcall(fn, ...)
        if not ok then ns:ReportError(part, err) end
    end
end
ns.Safe = Safe

-- hooksecurefunc / HookScript / C_Timer.After with the safety net
local function SafeHook(a, b, c)
    if c then hooksecurefunc(a, b, Safe(tostring(b), c)) else hooksecurefunc(a, Safe(tostring(a), b)) end
end
local function HS(frame, script, fn)
    frame:HookScript(script, Safe((frame.GetName and frame:GetName() or "frame") .. ":" .. script, fn))
end
local function After(t, fn)
    C_Timer.After(t, Safe("timer", fn))
end

ns.version = (C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata)(ADDON, "Version") or "?"

------------------------------------------------------------------------
-- Defaults
------------------------------------------------------------------------
ns.defaults = {
    lang       = "EN",
    paused     = false,
    mainW      = 2560, mainH = 1440,
    secW       = 1920, secH  = 1080,
    side       = "RIGHT",   -- second monitor is RIGHT or LEFT of the main one
    align      = "TOP",     -- vertical alignment of the shorter monitor
    secOffsetY = 0,         -- extra px shift of the second monitor (positive = down)
    background = true,      -- dark WoW backdrop on the second monitor
    charButton = true,      -- Monitor 2 on/off button in the character window
    escKeep    = true,      -- Esc closes the other windows first, Annex windows stay
    clicks     = {},        -- own button per restore entry: /annex click <window> <ButtonName>
    firstRun   = true,
    panels = {
        map = true, character = true, professions = true, bags = true, questie = true,
        chat = true, questlog = false, spellbook = false, talents = true, minimap = false,
        guild = false, groupfinder = false, collections = false,
    },
    scale = {
        map = 0.8, character = 1, professions = 1, bags = 1, questie = 1,
        questlog = 1, spellbook = 1, talents = 1, minimap = 1, chat = 1,
        guild = 1, groupfinder = 1, collections = 1,
    },
    -- windows the Open / close key opens (from the bottom bar; on the second monitor)
    keyOpen = { map = true, character = true, bags = true },
    -- top-left position of each window inside the second monitor, in pixels
    pos = {
        map         = { x = 20,   y = 20  },
        character   = { x = 1000, y = 20  },
        questie     = { x = 1620, y = 20  },
        professions = { x = 20,   y = 560 },
        bags        = { x = 1000, y = 560 },
        questlog    = { x = 1300, y = 560 },
        spellbook   = { x = 600,  y = 560 },
        talents     = { x = 600,  y = 300 },
        minimap     = { x = 1700, y = 850 },
        chat        = { x = 40,   y = 760 },
        guild       = { x = 60,   y = 120 },
        groupfinder = { x = 400,  y = 160 },
        collections = { x = 700,  y = 200 },
    },
}

-- Windows Annex can move. First frame name that exists wins.
--   strip   = draggable title bar overlay
--   pinned  = owner re-places it often; re-anchor after every SetPoint
--   keep    = may be taken out of the panel manager (keepOpen)
ns.PANELS = {
    { key = "map",         names = { "WorldMapFrame" },                        strip = true, keep = true },
    { key = "character",   names = { "CharacterFrame" },                       strip = true, keep = true },
    { key = "questie",     names = { "Questie_BaseFrame" },                    pinned = true },
    { key = "chat",        names = { "ChatFrame1" },                           pinned = true, noScale = true },
    { key = "professions", names = { "ProfessionsFrame", "TradeSkillFrame" },  strip = true, keep = true },
    { key = "bags",        names = { "ContainerFrameCombinedBags" },           bags = true },
    { key = "questlog",    names = { "QuestLogFrame" },                        strip = true, keep = true },
    { key = "spellbook",   names = { "PlayerSpellsFrame", "SpellBookFrame" },  strip = true },
    { key = "talents",     names = { "PlayerTalentFrame", "ClassTalentFrame", "TalentFrame", "PlayerSpellsFrame" }, strip = true },
    { key = "minimap",     names = { "MinimapCluster" },                       pinned = true },
    { key = "guild",       names = { "CommunitiesFrame", "GuildFrame" },       strip = true },
    { key = "groupfinder", names = { "PVEFrame" },                             strip = true },
    { key = "collections", names = { "CollectionsJournal" },                   strip = true },
}
ns.PANELBYKEY = {}
for _, p in ipairs(ns.PANELS) do ns.PANELBYKEY[p.key] = p end

local function CopyDefaults(src, dst)
    if type(dst) ~= "table" then dst = {} end
    for k, v in pairs(src) do
        if type(v) == "table" then
            dst[k] = CopyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
    return dst
end
ns.CopyDefaults = CopyDefaults

function ns:Print(msg)
    print("|cff66ccffAnnex|r: " .. tostring(msg))
end

-- Short status lines in chat: once each per session, never repeated.
ns.told = {}
function ns:Tell(key, msg)
    if self.told[key] then return end
    self.told[key] = true
    self:Print(msg)
end

function ns:ChatStatus()
    if not self.greeted then return end
    if self.db.paused then
        self.told.ready, self.told.span = nil, nil
        return
    end
    if self.layoutOK then
        self.told.span = nil
        self:Tell("ready", L.CHAT_READY:format(self.db.mainW, self.db.mainH, self.db.secW, self.db.secH))
    elseif self.inWorld then
        self.told.ready = nil
        self:Tell("span", L.CHAT_SPAN)
    end
end

local function AddonLoaded(name)
    local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if not f then return false end
    local ok, on = pcall(f, name)
    return ok and on and true or false
end

-- OpenMap places and saves the map itself (and hooks its SetPoint). Two addons
-- placing the same frame would fight forever, so Annex stands down for the map.
-- Exception: "/openmap bisect windowplace" switches OpenMap's own placement off
-- (it then lays the map out like Blizzard does) - then Annex can place the map.
function ns:OpenMapPlaces()
    if not AddonLoaded("OpenMap") then return false end
    local db = type(OpenMapDB) == "table" and OpenMapDB.worldmap
    local version = (C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata)("OpenMap", "Version")
    if type(db) == "table" and type(db.bisect) == "table" and db.bisect.WindowPlace
       and db.bisectVersion == version then
        return false
    end
    return true
end

function ns:Skipped(key)
    return key == "map" and self:OpenMapPlaces()
end

------------------------------------------------------------------------
-- Pixel <-> UI unit conversion (at effective scale 1 the screen is 768 units tall)
------------------------------------------------------------------------
local function PxToUnits(px, frame)
    return px * 768 / ns.physH / frame:GetEffectiveScale()
end

local function UnitsToPx(u, frame)
    return u * frame:GetEffectiveScale() * ns.physH / 768
end

------------------------------------------------------------------------
-- Layout: where is each monitor inside the game window (in pixels)
------------------------------------------------------------------------
function ns:ComputeLayout()
    local db = self.db
    local H = max(db.mainH, db.secH)
    local function alignY(h)
        if db.align == "BOTTOM" then return H - h
        elseif db.align == "CENTER" then return floor((H - h) / 2) end
        return 0
    end
    local main = { w = db.mainW, h = db.mainH }
    local sec  = { w = db.secW,  h = db.secH  }
    if db.side == "LEFT" then sec.x, main.x = 0, db.secW else main.x, sec.x = 0, db.mainW end
    if db.mainH >= db.secH then
        main.y, sec.y = 0, alignY(db.secH)
    else
        sec.y, main.y = 0, alignY(db.mainH)
    end
    sec.y = sec.y + (db.secOffsetY or 0)
    return main, sec, db.mainW + db.secW, H
end

------------------------------------------------------------------------
-- Own frames: monitor areas (outline) and window handles
------------------------------------------------------------------------
local function MakeOutline(frame, r, g, b)
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(r, g, b, 0.08)
    local e = {}
    for i = 1, 4 do
        e[i] = frame:CreateTexture(nil, "BORDER")
        e[i]:SetColorTexture(r, g, b, 0.9)
    end
    e[1]:SetPoint("TOPLEFT");    e[1]:SetPoint("TOPRIGHT");    e[1]:SetHeight(3)
    e[2]:SetPoint("BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT"); e[2]:SetHeight(3)
    e[3]:SetPoint("TOPLEFT");    e[3]:SetPoint("BOTTOMLEFT");  e[3]:SetWidth(3)
    e[4]:SetPoint("TOPRIGHT");   e[4]:SetPoint("BOTTOMRIGHT"); e[4]:SetWidth(3)
    local label = frame:CreateFontString(nil, "OVERLAY")
    label:SetFont("Fonts\\ARIALN.TTF", 28, "OUTLINE")
    label:SetTextColor(r, g, b, 1)
    label:SetPoint("TOP", 0, -12)
    frame.label = label
end

function ns:CreateFrames()
    self.mainArea = CreateFrame("Frame", "AnnexMainArea", UIParent)
    self.mainArea:SetFrameStrata("BACKGROUND")
    MakeOutline(self.mainArea, 0.3, 1, 0.3)
    self.mainArea:Hide()

    self.secArea = CreateFrame("Frame", "AnnexSecondArea", UIParent)

    -- backdrop for the empty parts of the second monitor (Blizzard's own UI textures)
    local bgf = CreateFrame("Frame", nil, self.secArea)
    bgf:SetAllPoints()
    bgf:SetFrameStrata("BACKGROUND")
    bgf:SetFrameLevel(0)
    local base = bgf:CreateTexture(nil, "BACKGROUND", nil, -8)
    base:SetAllPoints()
    base:SetColorTexture(0.10, 0.09, 0.08, 1)
    local tile = bgf:CreateTexture(nil, "BACKGROUND", nil, -7)
    tile:SetAllPoints()
    -- the same stone Blizzard uses behind its framed windows (and Annex's settings)
    tile:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock", "REPEAT", "REPEAT")
    tile:SetHorizTile(true)
    tile:SetVertTile(true)
    tile:SetAlpha(1)
    local shade = bgf:CreateTexture(nil, "BACKGROUND", nil, -6)  -- soft vignette from the edges
    shade:SetAllPoints()
    shade:SetColorTexture(0, 0, 0, 1)
    if shade.SetGradient and CreateColor then
        shade:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.35), CreateColor(0, 0, 0, 0))
    else
        shade:SetAlpha(0.15)
    end
    bgf:Hide()
    self.bgFrame = bgf

    self.secGuide = CreateFrame("Frame", nil, self.secArea)
    self.secGuide:SetAllPoints()
    self.secGuide:SetFrameStrata("BACKGROUND")
    self.secGuide:SetFrameLevel(5)
    MakeOutline(self.secGuide, 0.3, 0.7, 1)
    self.secGuide:Hide()

    self.holders = {}
    for _, p in ipairs(self.PANELS) do
        local key = p.key
        local h = CreateFrame("Frame", nil, self.secArea)
        h:SetSize(170, 26)
        h:SetFrameStrata("FULLSCREEN_DIALOG")
        h:SetMovable(true)
        h:SetClampedToScreen(true)
        h:RegisterForDrag("LeftButton")
        h:EnableMouse(false)
        local bg = h:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(1, 0.6, 0.1, 0.85)
        local txt = h:CreateFontString(nil, "OVERLAY")
        txt:SetFont("Fonts\\ARIALN.TTF", 14, "OUTLINE")
        txt:SetPoint("CENTER")
        h.bg, h.txt = bg, txt
        bg:Hide(); txt:Hide()
        h:SetScript("OnDragStart", function(self)
            if InCombatLockdown() then return end
            ns.dragging = key
            self:StartMoving()
        end)
        h:SetScript("OnDragStop", function(self)
            if ns.dragging ~= key then return end
            ns.dragging = nil
            self:StopMovingOrSizing()
            ns:SaveHolder(key)
        end)
        self.holders[key] = h
    end
end

function ns:PlaceAreas()
    local m, s, o = self.main, self.sec, self.origin or { x = 0, y = 0 }
    local a = self.mainArea
    a:ClearAllPoints()
    a:SetPoint("TOPLEFT", UIParent, "TOPLEFT", PxToUnits(m.x - o.x, a), -PxToUnits(m.y - o.y, a))
    a:SetSize(PxToUnits(m.w, a), PxToUnits(m.h, a))
    local b = self.secArea
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", PxToUnits(s.x - o.x, b), -PxToUnits(s.y - o.y, b))
    b:SetSize(PxToUnits(s.w, b), PxToUnits(s.h, b))
    self.mainArea.label:SetText(L.GUIDE_MAIN)
    self.secGuide.label:SetText(L.GUIDE_SECOND)
end

-- a window placed by Annex sits on monitor 2 unless you dragged it over to the main one
function ns:MonitorOf(key)
    return (self.db.mon and self.db.mon[key] == 1) and 1 or 2
end

function ns:PlaceHolder(key)
    local h = self.holders[key]
    local p = self.db.pos[key] or self.defaults.pos[key]
    local area = self:MonitorOf(key) == 1 and self.mainArea or self.secArea
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", area, "TOPLEFT", PxToUnits(p.x, h), -PxToUnits(p.y, h))
    h.txt:SetText(L["P_" .. key])
end

function ns:SaveHolder(key)
    local h = self.holders[key]
    -- the monitor under the handle's top-left corner (a bit inside it) is the window's monitor now
    local px, py = h:GetLeft() + 20, h:GetTop() - 10
    local ma = self.mainArea
    local onMain = ma:GetLeft() and px >= ma:GetLeft() and px <= ma:GetRight()
        and py <= ma:GetTop() and py >= ma:GetBottom()
    local mon = onMain and 1 or 2
    local area, size = onMain and ma or self.secArea, onMain and self.main or self.sec
    local dx = UnitsToPx(h:GetLeft() - area:GetLeft(), h)
    local dy = UnitsToPx(area:GetTop() - h:GetTop(), h)
    dx = min(max(floor(dx + 0.5), 0), size.w - 40)
    dy = min(max(floor(dy + 0.5), 0), size.h - 20)
    if type(self.db.mon) ~= "table" then self.db.mon = {} end
    if self:MonitorOf(key) ~= mon then self:Log("move %s to monitor %d", key, mon) end
    self.db.mon[key] = (mon == 1) and 1 or nil
    self.db.pos[key] = { x = dx, y = dy }
    self:PlaceHolder(key)
    self:Reanchor(key)
end

------------------------------------------------------------------------
-- HUD on main monitor: UIParent covers only the main monitor
------------------------------------------------------------------------
function ns:ApplyUIParent()
    if InCombatLockdown() then self.pending = true; return end
    UIParent:ClearAllPoints()
    if self.active then
        local m = self.main
        UIParent:SetPoint("TOPLEFT", PxToUnits(m.x, UIParent), -PxToUnits(m.y, UIParent))
        UIParent:SetPoint("BOTTOMRIGHT", -PxToUnits(self.totalW - (m.x + m.w), UIParent),
            PxToUnits(self.totalH - (m.y + m.h), UIParent))
        self.origin = { x = m.x, y = m.y }
    else
        UIParent:SetPoint("TOPLEFT", 0, 0)
        UIParent:SetPoint("BOTTOMRIGHT", 0, 0)
        self.origin = { x = 0, y = 0 }
    end
end

------------------------------------------------------------------------
-- 3D world (viewport)
------------------------------------------------------------------------
function ns:ApplyViewport()
    if InCombatLockdown() then self.pending = true; return end
    WorldFrame:ClearAllPoints()
    if self.active then
        local m = self.main
        WorldFrame:SetPoint("TOPLEFT", PxToUnits(m.x, WorldFrame), -PxToUnits(m.y, WorldFrame))
        WorldFrame:SetPoint("BOTTOMRIGHT", -PxToUnits(self.totalW - (m.x + m.w), WorldFrame),
            PxToUnits(self.totalH - (m.y + m.h), WorldFrame))
    else
        WorldFrame:SetPoint("TOPLEFT", 0, 0)
        WorldFrame:SetPoint("BOTTOMRIGHT", 0, 0)
    end
end

------------------------------------------------------------------------
-- Anchoring helpers
------------------------------------------------------------------------
function ns:GetPanelFrame(key)
    local p = self.PANELBYKEY[key]
    if not p then return end
    for _, name in ipairs(p.names) do
        local f = _G[name]
        if type(f) == "table" and f.GetObjectType then return f end
    end
end

function ns:Enabled(key)
    return self.active and self.db.panels[key] and not self:Skipped(key)
end

-- Anchor f; returns true when done. Never touches a protected frame in combat.
ns.origScale = {}
ns.origPoints = {}
function ns:AnchorFrame(f, point, rel, relPoint, x, y, scale)
    if InCombatLockdown() and f:IsProtected() then
        self.pending = true
        return false
    end
    if not self.origPoints[f] then
        local pts = {}
        for i = 1, f:GetNumPoints() do pts[i] = { f:GetPoint(i) } end
        self.origPoints[f] = pts
    end
    self.busy = true
    if scale and abs((f:GetScale() or 1) - scale) > 0.001 then
        if not self.origScale[f] then self.origScale[f] = f:GetScale() or 1 end
        f:SetScale(scale)
    end
    f:ClearAllPoints()
    f:SetPoint(point, rel, relPoint, x, y)
    self.busy = false
    return true
end

------------------------------------------------------------------------
-- Drag strips: invisible bar over the title of a moved window
------------------------------------------------------------------------
ns.strips = {}      -- [frame] = strip
function ns:HideStrips(key)
    for _, st in pairs(self.strips) do
        if st.key == key then st:Hide() end
    end
end

function ns:GetStrip(key, f)
    local st = self.strips[f]
    if st then return st end
    st = CreateFrame("Frame", nil, self.secArea)
    st.key = key
    st:SetFrameStrata("DIALOG")
    st:SetHeight(24)
    st:SetPoint("TOPLEFT", f, "TOPLEFT", 60, 0)
    st:SetPoint("TOPRIGHT", f, "TOPRIGHT", -90, 0)  -- keep close/maximize buttons clickable
    st:EnableMouse(true)
    st:RegisterForDrag("LeftButton")
    local hl = st:CreateTexture(nil, "OVERLAY")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 0.6, 0.1, 0.25)
    hl:Hide()
    st:SetScript("OnEnter", function() hl:Show() end)
    st:SetScript("OnLeave", function() hl:Hide() end)
    st:SetScript("OnDragStart", function(self)
        if InCombatLockdown() then return end
        ns.dragging = self.key
        ns.holders[self.key]:StartMoving()
    end)
    st:SetScript("OnDragStop", function(self)
        local k = ns.dragging
        if not k then return end
        ns.dragging = nil
        ns.holders[k]:StopMovingOrSizing()
        ns:SaveHolder(k)
    end)
    HS(f, "OnHide", function() st:Hide() end)
    st:Hide()
    self.strips[f] = st
    return st
end

------------------------------------------------------------------------
-- Bags: combined bag, or the separate bags in a row
------------------------------------------------------------------------
function ns:PlaceBags()
    local h, sc = self.holders.bags, self.db.scale.bags
    local combined = _G.ContainerFrameCombinedBags
    if combined and combined:IsShown() then
        if self:AnchorFrame(combined, "TOPLEFT", h, "TOPLEFT", 0, 0, sc) then
            self:GetStrip("bags", combined):Show()
        end
        return
    end
    local prev
    for i = 1, 13 do
        local f = _G["ContainerFrame" .. i]
        if f and f:IsShown() then
            if prev then
                self:AnchorFrame(f, "TOPLEFT", prev, "TOPRIGHT", 8, 0, sc)
            elseif self:AnchorFrame(f, "TOPLEFT", h, "TOPLEFT", 0, 0, sc) then
                self:GetStrip("bags", f):Show()
            end
            prev = f
        end
    end
end

------------------------------------------------------------------------
-- Re-anchor one window
------------------------------------------------------------------------
ns.moved = {}
function ns:Reanchor(key)
    if self.busy then return end
    if not self:Enabled(key) then
        self:HideStrips(key)
        if self.moved[key] then self:Restore(key) end
        return
    end
    self.moved[key] = true
    if self.dragging == key then return end
    local p = self.PANELBYKEY[key]
    if p.bags then return self:PlaceBags() end
    local f = self:GetPanelFrame(key)
    if not f or not f:IsShown() then return end
    if self:IsSpellsFrame(f) then return self:PlaceSpells(f) end
    if self:AnchorFrame(f, "TOPLEFT", self.holders[key], "TOPLEFT", 0, 0, self.db.scale[key]) then
        if p.strip then self:GetStrip(key, f):Show() end
        if key == "map" then self:HideMapBlackout(f) end
    end
end

------------------------------------------------------------------------
-- Give a window back to its owner (turned off, or Annex paused)
------------------------------------------------------------------------
local function RestoreScale(f)
    local o = ns.origScale[f]
    if o then f:SetScale(o); ns.origScale[f] = nil end
end

-- put the frame back exactly where it was before Annex first moved it
local function RestorePoints(f)
    local pts = ns.origPoints[f]
    ns.origPoints[f] = nil
    if not pts or #pts == 0 then return false end
    f:ClearAllPoints()
    for _, pt in ipairs(pts) do pcall(f.SetPoint, f, unpack(pt)) end
    return true
end

function ns:Restore(key)
    if InCombatLockdown() then self.pending = true; return end
    self.moved[key] = nil
    local p = self.PANELBYKEY[key]
    local sf = _G.PlayerSpellsFrame
    if (key == "spellbook" or key == "talents") and sf and self:GetPanelFrame(key) == sf then
        if sf:IsShown() then self:PlaceSpells(sf) end
        return
    end
    self.busy = true
    if p.bags then
        if _G.ContainerFrameCombinedBags then RestoreScale(_G.ContainerFrameCombinedBags); ns.origPoints[_G.ContainerFrameCombinedBags] = nil end
        for i = 1, 13 do
            local b = _G["ContainerFrame" .. i]
            if b then RestoreScale(b); ns.origPoints[b] = nil end
        end
        self.busy = false
        if type(UpdateContainerFrameAnchors) == "function" then UpdateContainerFrameAnchors() end
        return
    end
    local f = self:GetPanelFrame(key)
    if not f then self.busy = false; return end
    RestoreScale(f)
    local restored = RestorePoints(f)
    self.busy = false
    if key == "minimap" or key == "chat" then
        -- and let Edit Mode re-apply your layout, if this client offers it
        if type(f.ApplySystemAnchor) == "function" then pcall(f.ApplySystemAnchor, f) end
    elseif key == "questie" then
        if not restored then
            local q = Questie and Questie.db and Questie.db.profile
            local loc = q and q.TrackerLocation
            if type(loc) == "table" and loc[1] then
                f:ClearAllPoints()
                pcall(f.SetPoint, f, unpack(loc))
            end
        end
    end
    -- (UI panels: their old anchor is back; Blizzard lays them out anew on the next open)
end

function ns:RestoreAll()
    for k in pairs(self.moved) do self:Restore(k) end
end

------------------------------------------------------------------------
-- Spellbook and talents: on this client one window (PlayerSpellsFrame) with
-- two tabs. Each tab gets its own place and size, like two separate windows.
------------------------------------------------------------------------
function ns:IsSpellsFrame(f)
    return f == _G.PlayerSpellsFrame
end

function ns:SpellsTabKey(f)
    local sb = f.SpellBookFrame
    if sb and sb:IsShown() then return "spellbook" end
    return "talents"
end

function ns:PlaceSpells(f)
    local key = self:SpellsTabKey(f)
    if self.dragging == "spellbook" or self.dragging == "talents" then return end
    if self:Enabled(key) then
        self.moved.spellbook, self.moved.talents = true, true
        if self:AnchorFrame(f, "TOPLEFT", self.holders[key], "TOPLEFT", 0, 0, self.db.scale[key]) then
            local st = self:GetStrip(key, f)
            st.key = key
            st:Show()
        end
    elseif self.origPoints[f] then
        -- this tab belongs on the main monitor
        if InCombatLockdown() and f:IsProtected() then self.pending = true; return end
        self.busy = true
        local o = self.origScale[f]
        if o then f:SetScale(o); self.origScale[f] = nil end
        local pts = self.origPoints[f]
        self.origPoints[f] = nil
        f:ClearAllPoints()
        for _, pt in ipairs(pts) do pcall(f.SetPoint, f, unpack(pt)) end
        self.busy = false
        if self.strips[f] then self.strips[f]:Hide() end
    end
end

local spellsHooked = false
function ns:HookSpells()
    local f = _G.PlayerSpellsFrame
    if spellsHooked or not f then return end
    spellsHooked = true
    local function again() if f:IsShown() then ns:PlaceSpells(f) end end
    for _, child in ipairs({ f.SpellBookFrame, f.TalentsFrame }) do
        if child and child.HookScript then
            HS(child, "OnShow", again)
            HS(child, "OnHide", again)
        end
    end
    if type(f.SetTab) == "function" then SafeHook(f, "SetTab", again) end
end

function ns:ReanchorAll()
    for _, p in ipairs(self.PANELS) do self:Reanchor(p.key) end
end

-- The maximized world map shows a full-screen black curtain (BlackoutFrame).
local blackoutHooked = false
function ns:HideMapBlackout(map)
    local bo = map and map.BlackoutFrame
    if not bo then return end
    if not blackoutHooked then
        blackoutHooked = true
        HS(bo, "OnShow", function(self)
            if ns:Enabled("map") and not (InCombatLockdown() and self:IsProtected()) then self:Hide() end
        end)
    end
    if bo:IsShown() and not (InCombatLockdown() and bo:IsProtected()) then bo:Hide() end
end

------------------------------------------------------------------------
-- A map on the second monitor opens in its small (windowed) form.
-- Annex never opens, closes or re-registers Blizzard windows itself: on this
-- client (Midnight rules, "secret" values) code an addon touched may not read
-- secrets, and a window opened/closed by an addon breaks the player frame.
------------------------------------------------------------------------
function ns:ApplyKeepOpen()
    if self:Enabled("map") and GetCVar and GetCVar("miniWorldMap") ~= "1" and not self.miniSet then
        self.miniSet = true
        SetCVar("miniWorldMap", "1")
    end
end

------------------------------------------------------------------------
-- Hooks
------------------------------------------------------------------------
local hookedFrames = {}
local function HookFrame(f, key, pinned)
    if not f or hookedFrames[f] then return end
    hookedFrames[f] = true
    HS(f, "OnShow", function()
        ns:Log("show %s", key)
        ns:NoteShow(key)
        ns:Reanchor(key)
        After(0, function() ns:Reanchor(key) end)
    end)
    HS(f, "OnHide", function()
        local by = (abs((ns.forceStamp or -10) - GetTime()) < 0.1 and ns.forceBy) or "you / its owner"
        ns:Log("hide %s (by %s)", key, by)
        ns:NoteHide(key)
    end)
    if pinned then
        -- the owner (Questie, Edit Mode) re-places this frame often: follow right after
        SafeHook(f, "SetPoint", function()
            if not ns.busy and ns.dragging ~= key then ns:Reanchor(key) end
        end)
    end
end

function ns:HookPanels()
    self:HookSpells()
    for _, p in ipairs(self.PANELS) do
        if p.bags then
            HookFrame(_G.ContainerFrameCombinedBags, p.key)
            for i = 1, 13 do HookFrame(_G["ContainerFrame" .. i], p.key) end
        elseif not self:Skipped(p.key) and (not p.pinned or self.db.panels[p.key]) then
            -- pinned frames (Questie, minimap) are only hooked once you turn them on
            HookFrame(self:GetPanelFrame(p.key), p.key, p.pinned)
        end
    end
end

local globalHooksDone = false
function ns:HookGlobals()
    if globalHooksDone then return end
    globalHooksDone = true
    -- Post-hooks run after Blizzard's own code and do not taint it.
    if type(UpdateUIPanelPositions) == "function" then
        SafeHook("UpdateUIPanelPositions", function() ns:ReanchorAll() end)
    end
    if type(ShowUIPanel) == "function" then
        SafeHook("ShowUIPanel", function() ns:ReanchorAll() end)
    end
    if type(UpdateContainerFrameAnchors) == "function" then
        SafeHook("UpdateContainerFrameAnchors", function() ns:Reanchor("bags") end)
    end
    if type(UpdateUIParentPosition) == "function" then
        SafeHook("UpdateUIParentPosition", function()
            if ns.main then ns:ApplyUIParent(); ns:PlaceAreas() end
        end)
    end
    local map = WorldMapFrame
    if map and not self:Skipped("map") then
        for _, m in ipairs({ "SynchronizeDisplayState", "Maximize", "Minimize" }) do
            if type(map[m]) == "function" then
                SafeHook(map, m, function()
                    ns:ApplyKeepOpen()
                    ns:Reanchor("map")
                end)
            end
        end
    end
    -- Esc / a vendor window closing other windows: remember that it was the game, not you
    for _, fname in ipairs({ "CloseAllWindows", "CloseSpecialWindows", "ToggleGameMenu", "ShowUIPanel" }) do
        if type(_G[fname]) == "function" then
            SafeHook(fname, function(frame)
                ns.forceStamp = GetTime()
                local n = type(frame) == "table" and frame.GetName and frame:GetName()
                ns.forceBy = fname .. (type(n) == "string" and ("(" .. n .. ")") or "")
            end)
        end
    end
    self:HookTooltips()
    self:HookStrays()
    C_Timer.NewTicker(0.5, Safe("strays", function() ns:TuckStrays() end))
    C_Timer.NewTicker(0.1, Safe("esc", function() ns:UpdateEsc() end))
    -- Edit Mode open = layout unlocked
    if EditModeManagerFrame then
        HS(EditModeManagerFrame, "OnShow", function() ns:SetUnlocked(true) end)
        HS(EditModeManagerFrame, "OnHide", function() ns:SetUnlocked(false) end)
    end
end


------------------------------------------------------------------------
-- Restore key. Esc, or a vendor window, closes windows that Annex keeps on
-- the second monitor; the game's own panel code does that and Annex must not
-- touch it (OpenMap tried and tainted it). So instead of preventing it, one key
-- opens everything again where you had it. The key press runs a SECURE button
-- that clicks the game's own micro-menu buttons - Annex code never opens a window.
-- Bind it in Game menu > Options > Keybindings > Annex, or use the macro
-- /click AnnexRestoreButton
------------------------------------------------------------------------
local TRACK    = { map = "map", character = "character", bags = "bags",
                   questlog = "questlog", spellbook = "spells", talents = "spells",
                   professions = "professions", guild = "guild", groupfinder = "groupfinder",
                   collections = "collections" }
local PANEL_OF = { map = "map", character = "character", bags = "bags",
                   questlog = "questlog", spells = "spellbook",
                   professions = "professions", guild = "guild", groupfinder = "groupfinder",
                   collections = "collections" }
ns.TRACK = TRACK
-- order = order of opening; first existing button of cands wins
ns.RESTORE = {
    { key = "map",         cands = { "WorldMapMicroButton", "MiniMapWorldMapButton", "QuestLogMicroButton" } },
    { key = "character",   cands = { "CharacterMicroButton" } },
    { key = "spells",      cands = { "PlayerSpellsMicroButton", "SpellbookMicroButton", "TalentMicroButton" } },
    { key = "questlog",    cands = { "QuestLogMicroButton" } },
    { key = "professions", cands = { "ProfessionMicroButton" } },
    { key = "guild",       cands = { "GuildMicroButton", "SocialsMicroButton" } },
    { key = "groupfinder", cands = { "LFDMicroButton", "LFGMicroButton" } },
    { key = "collections", cands = { "CollectionsMicroButton" } },
    { key = "bags",        cands = { "MainMenuBarBackpackButton" } },
}
ns.wanted = {}
ns.defaultWanted = { map = true, character = true, bags = true }

function ns:RestoreEnabled(tk)
    if not self.active then return false end
    if tk == "spells" then return self.db.panels.spellbook or self.db.panels.talents end
    return self.db.panels[PANEL_OF[tk]]
end

function ns:RestoreShown(tk)
    if tk == "bags" then
        local c = _G.ContainerFrameCombinedBags
        if c and c:IsShown() then return true end
        for i = 1, 13 do
            local f = _G["ContainerFrame" .. i]
            if f and f:IsShown() then return true end
        end
        return false
    end
    local f = self:GetPanelFrame(PANEL_OF[tk])
    return f and f:IsShown() or false
end

function ns:NoteShow(key)
    local tk = TRACK[key]
    if tk and self.db and self:RestoreEnabled(tk) then self.wanted[tk] = true end
end

-- A window that hides together with others, or right after Esc / a vendor opening,
-- was closed by the game: it stays on the "wanted" list. Closed by you: it goes off it.
function ns:NoteHide(key)
    local tk = TRACK[key]
    if not tk then return end
    local batch = self.hideBatch
    if not batch then
        batch = { t = GetTime() }
        self.hideBatch = batch
        After(0, function()
            ns.hideBatch = nil
            local n = 0
            for k in pairs(batch) do if k ~= "t" then n = n + 1 end end
            local forced = n >= 2 or abs((ns.forceStamp or -10) - batch.t) < 0.1
            if forced then return end
            for k in pairs(batch) do
                if k ~= "t" and not ns:RestoreShown(k) then ns.wanted[k] = nil end
            end
        end)
    end
    batch[tk] = true
end

function ns:ResolveButton(r)
    local own = self.db.clicks and self.db.clicks[r.key]
    local list = own and { own } or r.cands
    for _, name in ipairs(list) do
        local f = _G[name]
        if type(f) == "table" and type(f.Click) == "function" then return name end
    end
end

-- the frames of one restore entry that are open right now
function ns:RestoreFrames(tk)
    local out = {}
    if tk == "bags" then
        local c = _G.ContainerFrameCombinedBags
        if c and c:IsShown() then out[1] = c end
        for i = 1, 13 do
            local f = _G["ContainerFrame" .. i]
            if f and f:IsShown() then out[#out + 1] = f end
        end
    else
        local f = self:GetPanelFrame(PANEL_OF[tk])
        if f and f:IsShown() then out[1] = f end
    end
    return out
end

-- is this frame open? Forbidden frames (the shop, Blizzard's secure UI) are never ours to read
local function IsUp(f)
    if type(f) ~= "table" then return false end
    local okF, forbidden = pcall(function() return f.IsForbidden and f:IsForbidden() end)
    if not okF or forbidden then return false end
    local ok, shown = pcall(f.IsShown, f)
    return ok and shown and true or false
end
ns.IsUp = IsUp

-- a window's own close button (clicking it is the game closing its window)
local function CloseButtonOf(f)
    if not IsUp(f) then return end
    local c = f.CloseButton or (f.BorderFrame and f.BorderFrame.CloseButton)
    local name = f.GetName and f:GetName()
    if not c and name then c = _G[name .. "CloseButton"] end
    if IsUp(c) and c.Click and c:IsVisible() then return c end
end

local function KeyDownMode()
    return GetCVarBool and GetCVarBool("ActionButtonUseKeyDown") or false
end

-- Our own secure buttons that click a given button. A macro line "/click AnnexProxyR1"
-- runs the click from the secure key press, so the game's own close code stays untainted.
local function MakeProxies(prefix, n)
    local list = {}
    for i = 1, n do
        local b = CreateFrame("Button", prefix .. i, UIParent, "SecureActionButtonTemplate")
        b:SetSize(1, 1)
        b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
        b:RegisterForClicks("AnyUp", "AnyDown")
        b:SetAttribute("type", "click")
        list[i] = b
    end
    return list
end

-- macro lines that click these buttons (a named button directly, others through a proxy)
local function ClickLines(buttons, proxies, lines)
    local used, suffix = 0, KeyDownMode() and " LeftButton 1" or ""
    for _, btn in ipairs(buttons) do
        local name = btn.GetName and btn:GetName()
        if name and _G[name] == btn then
            lines[#lines + 1] = "/click " .. name
        elseif used < #proxies then
            used = used + 1
            proxies[used]:SetAttribute("clickbutton", btn)
            lines[#lines + 1] = "/click " .. proxies[used]:GetName() .. suffix
        end
    end
    return lines
end

-- One key press may reach the button twice (key down and key up). The macro must run
-- exactly once: the first event that really changes the windows ends the press.
local function SecureMacroButton(name, build, sig)
    local b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
    b:SetSize(1, 1)
    b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("type", "macro")
    b:SetAttribute("macrotext", "")
    b:SetScript("PreClick", Safe(name, function(self)
        if InCombatLockdown() then return end
        local now, pnd = GetTime(), self.pending
        if not (pnd and now - pnd.t < 0.4) then
            pnd = { t = now, text = build() or "" }
            self.pending = pnd
        end
        pnd.sig = sig()
        self:SetAttribute("macrotext", pnd.done and "" or pnd.text)
    end))
    b:SetScript("PostClick", Safe(name, function(self)
        if InCombatLockdown() then return end
        local pnd = self.pending
        if pnd and not pnd.done and sig() ~= pnd.sig then pnd.done = true end
        self:SetAttribute("macrotext", "")
    end))
    return b
end

------------------------------------------------------------------------
-- Toggle key: windows of Annex open -> close them (and remember them);
-- none open -> open the remembered ones (micro-menu buttons, as the game does).
------------------------------------------------------------------------
function ns:ToggleSig()
    local t = {}
    for _, r in ipairs(self.RESTORE) do t[#t + 1] = self:RestoreShown(r.key) and "1" or "0" end
    return table.concat(t)
end

function ns:BuildToggle()
    ns.forceStamp = GetTime()            -- what closes now is closed by the key, not by you
    local open = {}
    for _, r in ipairs(self.RESTORE) do
        if self:RestoreEnabled(r.key) and self:RestoreShown(r.key) then open[#open + 1] = r end
    end
    local lines, names = {}, {}
    if #open > 0 then
        -- close: remember exactly these for the next press
        wipe(self.wanted)
        local buttons, seen = {}, {}
        for _, r in ipairs(open) do
            self.wanted[r.key] = true
            names[#names + 1] = L[r.key == "spells" and "P_spellbook" or ("P_" .. r.key)]
            local all = true
            for _, f in ipairs(self:RestoreFrames(r.key)) do
                if not seen[f] then
                    seen[f] = true
                    local cb = CloseButtonOf(f)
                    if cb then buttons[#buttons + 1] = cb else all = false end
                end
            end
            if not all then                 -- no close button: its micro button toggles it
                local mb = self:ResolveButton(r)
                if mb then lines[#lines + 1] = "/click " .. mb end
            end
        end
        ClickLines(buttons, self.toggleProxies, lines)
        self:Print(L.CLOSING:format(table.concat(names, ", ")))
        return table.concat(lines, "\n")
    end
    local want = self.db.keyOpen or self.defaultWanted
    local seen = {}
    for _, r in ipairs(self.RESTORE) do
        if want[r.key] and self:RestoreEnabled(r.key) then
            local btn = self:ResolveButton(r)
            if btn and not seen[btn] then
                seen[btn] = true
                lines[#lines + 1] = "/click " .. btn
                names[#names + 1] = L[r.key == "spells" and "P_spellbook" or ("P_" .. r.key)]
            end
        end
    end
    self:Print(#names > 0 and L.RESTORING:format(table.concat(names, ", ")) or L.RESTORE_NONE)
    return table.concat(lines, "\n")
end

------------------------------------------------------------------------
-- Esc while Annex windows are open (out of combat):
--   another window open (vendor, trainer, quest log, mail...) -> close only that one
--   a target                                                    -> clear the target
--   nothing else                                                -> nothing; Esc twice = game menu
-- Never touched: combat, casting, spell targeting, popups, game menu / settings / Edit Mode open.
-- How: a key catcher (as DialogueUI does) swallows the "nothing" press; everything
-- else runs through a secure button bound to Esc, which clicks the windows' own
-- close buttons - the game closes its windows itself, nothing gets tainted.
------------------------------------------------------------------------
local ESC_NORMAL = { "GameMenuFrame", "SettingsPanel", "EditModeManagerFrame", "KeyBindingFrame",
                     "StoreFrame", "CinematicFrame", "MovieFrame", "SplashFrame" }
local DOUBLE_ESC = 1.0      -- seconds: a second Esc within this opens the game menu

local function Casting()
    local ok, yes = pcall(function()
        return UnitCastingInfo("player") ~= nil or UnitChannelInfo("player") ~= nil
    end)
    return (not ok) or yes        -- unsure = treat as casting (the game handles Esc)
end

local function HasTarget()
    local ok, yes = pcall(function() return UnitExists("target") and true or false end)
    return ok and yes
end

-- returns nil (leave Esc to the game) or a plan: { kind = "close"|"target"|"idle", buttons = {...} }
function ns:EscPlan()
    if not (self.active and self.db.escKeep) or InCombatLockdown() then return end
    if SpellIsTargeting and SpellIsTargeting() then return end
    if Casting() then return end
    for i = 1, 4 do
        if IsUp(_G["StaticPopup" .. i]) then return end
    end
    for _, n in ipairs(ESC_NORMAL) do
        if IsUp(_G[n]) then return end
    end
    -- Annex's own windows (left alone)
    local mine, any = {}, false
    for _, r in ipairs(self.RESTORE) do
        if self:RestoreEnabled(r.key) then
            for _, f in ipairs(self:RestoreFrames(r.key)) do mine[f] = true; any = true end
        end
    end
    if not any then return end
    for _, pnl in ipairs(self.PANELS) do
        if self:Enabled(pnl.key) then
            local f = self:GetPanelFrame(pnl.key)
            if f then mine[f] = true end
        end
    end
    local targets, seen, bad = {}, {}, false
    local function consider(name)
        local f = type(name) == "string" and _G[name]
        if type(f) ~= "table" or seen[f] then return end
        seen[f] = true
        if mine[f] or not IsUp(f) then return end
        local cb = CloseButtonOf(f)
        if cb then targets[#targets + 1] = cb else bad = true end
    end
    if type(UIPanelWindows) == "table" then
        for name in pairs(UIPanelWindows) do consider(name) end
    end
    if type(UISpecialFrames) == "table" then
        for _, name in ipairs(UISpecialFrames) do consider(name) end
    end
    if bad then return end                      -- something we can't close: the game's Esc
    if #targets > 0 then return { kind = "close", buttons = targets } end
    if HasTarget() then return { kind = "target" } end
    return { kind = "idle" }
end

local function SecondEsc()
    return ns.lastIdleEsc and GetTime() - ns.lastIdleEsc < DOUBLE_ESC
end

function ns:BuildEsc()
    local plan = self:EscPlan()
    if not plan then return "" end
    if plan.kind == "close" then
        return table.concat(ClickLines(plan.buttons, self.escProxies, {}), "\n")
    elseif plan.kind == "target" then
        return "/cleartarget"
    end
    if SecondEsc() then
        self.lastIdleEsc = nil
        return _G.MainMenuMicroButton and "/click MainMenuMicroButton" or ""
    end
    self.lastIdleEsc = GetTime()
    return ""
end

function ns:EscSig()
    local plan = self:EscPlan()
    if not plan then return "-" end
    return plan.kind .. (plan.buttons and #plan.buttons or 0) .. (IsUp(_G.GameMenuFrame) and "m" or "")
end

-- key catcher: swallows the "nothing to do" Esc so the game's Esc never closes Annex windows
local catcher = CreateFrame("Frame", "AnnexEscCatcher", UIParent)
catcher:SetFrameStrata("BACKGROUND")
catcher:SetSize(1, 1)
catcher:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
if not InCombatLockdown() then
    catcher:EnableKeyboard(true)
    catcher:SetPropagateKeyboardInput(true)
end
catcher:SetScript("OnKeyDown", function(self, key)
    if InCombatLockdown() then return end
    local swallow = false
    if key == "ESCAPE" then
        local ok, plan = pcall(ns.EscPlan, ns)
        if ok and plan and plan.kind == "idle" and not SecondEsc() then
            swallow = true
            ns.lastIdleEsc = GetTime()
        end
    end
    self:SetPropagateKeyboardInput(not swallow)
    if swallow then
        -- only this one key: let every other key through again right away
        C_Timer.After(0, function()
            if not InCombatLockdown() then pcall(catcher.SetPropagateKeyboardInput, catcher, true) end
        end)
    end
end)
ns.escCatcher = catcher

local escOwner = CreateFrame("Frame")
ns.escBound = false
function ns:UpdateEsc()
    if InCombatLockdown() or not self.escBtn then return end
    local want = self:EscPlan() ~= nil
    if want ~= self.escBound then
        self.escBound = want
        if want then
            SetOverrideBindingClick(escOwner, true, "ESCAPE", "AnnexEscButton")
        else
            ClearOverrideBindings(escOwner)
        end
    end
end

function ns:ReleaseEsc()        -- PLAYER_REGEN_DISABLED: still allowed, combat starts after it
    pcall(catcher.SetPropagateKeyboardInput, catcher, true)
    if self.escBound then
        self.escBound = false
        pcall(ClearOverrideBindings, escOwner)
    end
end

if not InCombatLockdown() then
    ns.toggleProxies = MakeProxies("AnnexProxyR", 10)
    ns.escProxies = MakeProxies("AnnexProxyE", 10)
    ns.restoreBtn = SecureMacroButton("AnnexRestoreButton",
        function() return ns:BuildToggle() end, function() return ns:ToggleSig() end)
    ns.escBtn = SecureMacroButton("AnnexEscButton",
        function() return ns:BuildEsc() end, function() return ns:EscSig() end)
end

function ns:UpdateBindingNames()
    _G["BINDING_NAME_CLICK AnnexRestoreButton:LeftButton"] = L.BIND_RESTORE
end
ns:UpdateBindingNames()

------------------------------------------------------------------------
-- Tooltips of windows on the second monitor stay on that monitor. The game
-- clamps tooltips to the main monitor only, so next to a window at the edge
-- of monitor 2 they ran over the seam and the compare tooltip landed on top.
------------------------------------------------------------------------
local TIPS = { "GameTooltip", "ShoppingTooltip1", "ShoppingTooltip2" }

local function Plain(v)
    if type(v) ~= "number" then return nil end
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

-- left, right, top, bottom of a frame in scale-1 units (nil if unknown)
local function RectOf(f)
    local l, r, t, b = Plain(f:GetLeft()), Plain(f:GetRight()), Plain(f:GetTop()), Plain(f:GetBottom())
    local s = Plain(f:GetEffectiveScale())
    if not (l and r and t and b and s) then return end
    return l * s, r * s, t * s, b * s
end

function ns:FitTooltips()
    if not self.active or self.dragging then return end
    local tip = _G.GameTooltip
    if not tip or not tip:IsShown() then return end
    local atype = tip.GetAnchorType and tip:GetAnchorType()
    if type(atype) == "string" and atype:find("CURSOR") then return end
    local sl, sr, st, sb = RectOf(self.secArea)
    if not sl then return end
    local owner = tip:GetOwner()
    if not (owner and owner.GetCenter) then return end
    local ox, oy = owner:GetCenter()
    local os = Plain(owner:GetEffectiveScale())
    ox, oy = Plain(ox), Plain(oy)
    if not (ox and oy and os) then return end
    ox, oy = ox * os, oy * os
    if ox < sl or ox > sr or oy < sb or oy > st then return end   -- on the main monitor: the game handles it
    local shown, set, l, r, t, b = {}, {}, nil, nil, nil, nil
    for _, name in ipairs(TIPS) do
        local f = _G[name]
        if f and f:IsShown() then
            local fl, fr, ft, fb = RectOf(f)
            if fl then
                shown[#shown + 1] = f
                set[f] = true
                l = l and min(l, fl) or fl; r = r and max(r, fr) or fr
                t = t and max(t, ft) or ft; b = b and min(b, fb) or fb
            end
        end
    end
    if not l then return end
    local M, dx, dy = 4, 0, 0
    local owl, owr = RectOf(owner)
    if r - l <= sr - sl then
        if r > sr - M then
            -- runs over the right edge: put it left of the item if it fits there, else just inside
            dx = sr - M - r
            if owl and owl - 2 - (r - l) >= sl + M then dx = min(dx, owl - 2 - r) end
        elseif l < sl + M then
            dx = sl + M - l
            if owr and owr + 2 + (r - l) <= sr - M then dx = max(dx, owr + 2 - l) end
        end
    end
    if t - b <= st - sb then
        if t > st - M then dy = st - M - t elseif b < sb + M then dy = sb + M - b end
    end
    if dx == 0 and dy == 0 then return end
    for _, f in ipairs(shown) do
        if f:GetNumPoints() == 1 then
            local p, rel, rp, x, y = f:GetPoint(1)
            x, y = Plain(x or 0), Plain(y or 0)
            if x and y and not (rel and set[rel]) then   -- tooltips anchored to another one follow it
                local s = f:GetEffectiveScale()
                f:ClearAllPoints()
                f:SetPoint(p, rel, rp, x + dx / s, y + dy / s)
            end
        end
    end
end

local tipDriver
function ns:HookTooltips()
    local gt = _G.GameTooltip
    if tipDriver or not gt then return end
    tipDriver = CreateFrame("Frame")
    tipDriver:Hide()
    tipDriver:SetScript("OnUpdate", Safe("tooltips", function() ns:FitTooltips() end))
    HS(gt, "OnShow", function() tipDriver:Show() end)
    HS(gt, "OnHide", function() tipDriver:Hide() end)
    if gt:IsShown() then tipDriver:Show() end
end

------------------------------------------------------------------------
-- Parts of Blizzard panels that slide out past the edge of the main monitor
-- (the collapsed raid manager) would show up on the second monitor. Fully
-- outside the main monitor = invisible; back inside = as before.
------------------------------------------------------------------------
ns.tucked = {}
-- the parts (textures and child frames) of the raid manager, without its toggle tab
local function StrayParts()
    local m = _G.CompactRaidFrameManager
    if not m then return {} end
    local parts, keep = {}, m.toggleButton or _G.CompactRaidFrameManagerToggleButton
    for _, r in ipairs({ m:GetRegions() }) do parts[#parts + 1] = r end
    for _, c in ipairs({ m:GetChildren() }) do
        if c ~= keep then parts[#parts + 1] = c end
    end
    return parts
end

function ns:TuckStrays()
    local on = self.active
    local ul, ur
    if on then ul, ur = RectOf(UIParent) end
    for _, f in ipairs(StrayParts()) do
        local out = false
        if ul and IsUp(f) then
            local l, r = RectOf(f)
            if l then out = (r <= ul + 6) or (l >= ur - 6) end   -- wholly off the main monitor
        end
        if out and self.tucked[f] == nil then
            self.tucked[f] = f:GetAlpha() or 1
            f:SetAlpha(0)
        elseif not out and self.tucked[f] ~= nil then
            f:SetAlpha(self.tucked[f])
            self.tucked[f] = nil
        end
    end
end

local straysHooked = false
function ns:HookStrays()
    if straysHooked then return end
    straysHooked = true
    -- react at once when the manager opens / closes (the ticker is the fallback)
    for _, fname in ipairs({ "CompactRaidFrameManager_Expand", "CompactRaidFrameManager_Collapse",
                             "CompactRaidFrameManager_Toggle" }) do
        if type(_G[fname]) == "function" then
            SafeHook(fname, function() ns:TuckStrays() end)
        end
    end
    local m = _G.CompactRaidFrameManager
    if m then
        for _, meth in ipairs({ "Expand", "Collapse", "Toggle" }) do
            if type(m[meth]) == "function" then SafeHook(m, meth, function() ns:TuckStrays() end) end
        end
    end
end

-- list frames that stick out of the main monitor (to find what shows on monitor 2)
function ns:ListStrays()
    local ul, ur = RectOf(UIParent)
    if not ul then return end
    local n = 0
    for _, f in ipairs({ UIParent:GetChildren() }) do
        pcall(function()
            if f:IsShown() and n < 15 then
                local l, r = RectOf(f)
                if l and (l < ul - 1 or r > ur + 1) and f ~= self.secArea and f ~= self.mainArea then
                    n = n + 1
                    self:Print("  " .. tostring(f:GetName() or f:GetDebugName())
                        .. string.format("  %d..%d  (main monitor %d..%d)", l, r, ul, ur))
                end
            end
        end)
    end
    if n == 0 then self:Print("no frames outside the main monitor") end
end

------------------------------------------------------------------------
-- Unlock mode (outline + draggable handles)
------------------------------------------------------------------------
function ns:SetUnlocked(on)
    self.unlocked = on and self.active or false
    local show = self.unlocked
    self.mainArea:SetShown(show)
    self.secGuide:SetShown(show)
    for key, h in pairs(self.holders) do
        local vis = (show and self:Enabled(key)) and true or false
        h:EnableMouse(vis)
        h.bg:SetShown(vis)
        h.txt:SetShown(vis)
    end
    if ns.RefreshOptions then ns.RefreshOptions() end
end

------------------------------------------------------------------------
-- Apply everything
------------------------------------------------------------------------
function ns:ApplyAll()
    local pw, ph = GetPhysicalScreenSize()
    if not pw or not ph or ph == 0 then return end
    self.physW, self.physH = pw, ph
    self.main, self.sec, self.totalW, self.totalH = self:ComputeLayout()
    self.layoutOK = abs(pw - self.totalW) <= 8 and abs(ph - self.totalH) <= 8
    self.active = self.layoutOK and not self.db.paused

    if InCombatLockdown() then
        self.pending = true
        if ns.RefreshOptions then ns.RefreshOptions() end
        return
    end

    self:ApplyUIParent()
    self:PlaceAreas()
    for _, p in ipairs(self.PANELS) do self:PlaceHolder(p.key) end
    self:ApplyViewport()
    self:HookPanels()
    self:ApplyKeepOpen()
    self:ReanchorAll()
    self:SetUnlocked(self.unlocked)
    self.bgFrame:SetShown(self.active and self.db.background and true or false)
    self:UpdateCharButton()
    self:UpdateBindingNames()
    self:TuckStrays()
    self:ChatStatus()
end

------------------------------------------------------------------------
-- Second monitor on/off. Off = the game as without Annex: everything back on
-- the main monitor, and the game window back to "Windowed (Fullscreen)" there.
------------------------------------------------------------------------
function ns:SetSecondMonitor(on)
    if InCombatLockdown() then self:Print(L.COMBAT); return end
    self.db.paused = not on
    self.unlocked = false
    self:ApplyAll()
    -- display mode: 1 = windowed fullscreen (one monitor), 0 = plain window (to be stretched)
    pcall(SetCVar, "gxMaximize", on and "0" or "1")
    if type(RestartGx) == "function" then pcall(RestartGx) end
    self:Print(on and L.ONMSG or L.OFFMSG)
end

------------------------------------------------------------------------
-- Setup helper: guess both monitors from the game window size
------------------------------------------------------------------------
local COMMON = {
    { 3840, 2160 }, { 3440, 1440 }, { 3840, 1600 }, { 2560, 1600 }, { 2560, 1440 },
    { 2560, 1080 }, { 1920, 1200 }, { 1920, 1080 }, { 1680, 1050 }, { 1600, 900 },
    { 1440, 900 },  { 1366, 768 },  { 1280, 1024 }, { 1280, 720 },
}
function ns:SuggestLayouts()
    local W, H = self.physW or 0, self.physH or 0
    local sizes = {}
    for _, r in ipairs(COMMON) do
        sizes[#sizes + 1] = { r[1], r[2] }
        sizes[#sizes + 1] = { r[2], r[1] }   -- turned to portrait
    end
    local out, seen = {}, {}
    for _, m in ipairs(sizes) do
        if m[1] > m[2] then                   -- the game monitor is landscape
            for _, sc in ipairs(sizes) do
                local id = m[1] .. "x" .. m[2] .. "+" .. sc[1] .. "x" .. sc[2]
                if not seen[id] and m[1] + sc[1] == W and max(m[2], sc[2]) == H then
                    seen[id] = true
                    out[#out + 1] = { m = m, s = sc }
                end
            end
        end
    end
    table.sort(out, function(a, b) return a.m[1] * a.m[2] > b.m[1] * b.m[2] end)
    return out
end

function ns:ApplySuggestion(i)
    local list = self:SuggestLayouts()
    if #list == 0 then return 0, 0 end
    i = ((i - 1) % #list) + 1
    local c = list[i]
    local db = self.db
    db.mainW, db.mainH, db.secW, db.secH = c.m[1], c.m[2], c.s[1], c.s[2]
    db.secOffsetY = 0
    self:ApplyAll()
    return i, #list
end

------------------------------------------------------------------------
-- Monitor 2 on/off button in the character window (next to its close button).
-- Our own button: clicking it only runs Annex code, never Blizzard's.
------------------------------------------------------------------------
function ns:CreateCharButton()
    local cf = _G.CharacterFrame
    if self.charBtn or not cf then return end
    local b = CreateFrame("Button", "AnnexCharacterButton", cf)
    b:SetSize(24, 24)
    local close = cf.CloseButton or _G.CharacterFrameCloseButton
    if close then
        b:SetPoint("RIGHT", close, "LEFT", -4, 0)
    else
        b:SetPoint("TOPRIGHT", cf, "TOPRIGHT", -30, -4)
    end
    b:SetFrameLevel((close and close:GetFrameLevel() or cf:GetFrameLevel()) + 2)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexture("Interface\\AddOns\\Annex\\Media\\AnnexIcon")
    b.icon = icon
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 0.82, 0, 0.25)
    b:SetScript("OnClick", function() ns:SetSecondMonitor(ns.db.paused) end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:SetText("Annex " .. ns.version)
        GameTooltip:AddLine(ns.db.paused and L.SECOND_OFF or L.SECOND_ON, 1, 1, 1)
        GameTooltip:AddLine(ns.db.paused and L.TIP_TURN_ON or L.TIP_TURN_OFF, 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.charBtn = b
end

function ns:UpdateCharButton()
    if not self.charBtn then self:CreateCharButton() end
    local b = self.charBtn
    if not b then return end
    b:SetShown(self.db.charButton and true or false)
    b.icon:SetDesaturated(self.db.paused and true or false)
    b.icon:SetAlpha(self.db.paused and 0.6 or 1)
end

------------------------------------------------------------------------
-- Login screen and character select run before any addon loads, so Annex
-- can only choose the window mode around them: one monitor (Windowed
-- Fullscreen) when you leave the world, a plain window - ready to be stretched -
-- when you enter it.
------------------------------------------------------------------------
local function GxRestart(maximize)
    pcall(SetCVar, "gxMaximize", maximize and "1" or "0")
    if type(RestartGx) == "function" then pcall(RestartGx) end
end

function ns:OnEnterWorld()
    if self.db.paused then return end
    if GetCVar and GetCVar("gxMaximize") == "1" and not InCombatLockdown() then
        GxRestart(false)
    end
end

-- /reload also fires PLAYER_LOGOUT. A reload is no logout: the window stays as it is
-- (otherwise it fell back to one monitor and Annex-Span.bat had to be run again).
local reloadHooked = false
function ns:HookReload()
    if reloadHooked then return end
    reloadHooked = true
    local function mark() ns.reloading = true end
    if C_UI and type(C_UI.Reload) == "function" then SafeHook(C_UI, "Reload", mark) end
    if type(ReloadUI) == "function" and ReloadUI ~= (C_UI and C_UI.Reload) then SafeHook("ReloadUI", mark) end
    -- you asked to log out / quit: that always wins (it may reload the UI on its way out)
    for _, fname in ipairs({ "Logout", "Quit", "ForceLogout", "ForceQuit" }) do
        if type(_G[fname]) == "function" then
            SafeHook(fname, function() ns.leaving = fname end)
        end
    end
    if type(CancelLogout) == "function" then
        SafeHook("CancelLogout", function() ns.leaving = nil end)
    end
end

function ns:OnLogout()
    -- remembered for /annex debug at the next login
    self.db.lastExit = (self.leaving and ("logout via " .. self.leaving))
        or (self.reloading and "reload") or "logout (other)"
    if self.reloading and not self.leaving then return end
    if not self.db.paused then
        GxRestart(true)
    end
end

function ns:ResetLayout()
    self.db.pos = CopyDefaults(self.defaults.pos, {})
    self.db.mon = {}
    self:Log("layout reset")
    self:ApplyAll()
end

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("DISPLAY_SIZE_CHANGED")
ev:RegisterEvent("UI_SCALE_CHANGED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_LOGOUT")
-- NPC windows, only for the journal (which window closed what)
local NPC_EVENTS = {}
for _, e in ipairs({ "GOSSIP_SHOW", "QUEST_DETAIL", "QUEST_GREETING", "QUEST_PROGRESS", "QUEST_COMPLETE",
                     "MERCHANT_SHOW", "TRAINER_SHOW", "TAXIMAP_OPENED", "BANKFRAME_OPENED", "MAIL_SHOW" }) do
    if pcall(ev.RegisterEvent, ev, e) then NPC_EVENTS[e] = true end
end
ev:SetScript("OnEvent", Safe("events", function(_, event, arg1, arg2)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON then
            AnnexDB = CopyDefaults(ns.defaults, AnnexDB)
            ns.db = AnnexDB
            -- switches that are gone (always on since 0.8.1) and old leftovers
            for _, k in ipairs({ "viewport", "hudMain", "splitInWorld", "fitTooltips", "tuckStrays",
                                 "keepOpen", "openAtLogin" }) do AnnexDB[k] = nil end
            -- WoW Forever's profession button opens the crafting window: one "Professions" row (0.8.1)
            if AnnexDB.keyOpen.profbook then AnnexDB.keyOpen.professions = true end
            for _, t in ipairs({ AnnexDB.keyOpen, AnnexDB.panels, AnnexDB.scale, AnnexDB.pos, AnnexDB.clicks }) do
                t.profbook = nil
            end
            local c = AnnexDB.pos.chat
            if c and c.x == 20 and c.y == 780 then c.x, c.y = 40, 760 end
        elseif ns.ready then
            -- load-on-demand Blizzard UI (professions, spellbook) and other addons
            ns:HookPanels()
            ns:ApplyKeepOpen()
        end
    elseif event == "PLAYER_LOGIN" then
        ns:CreateFrames()
        ns:HookGlobals()
        ns:HookReload()
        if ns.RegisterSettings then ns:RegisterSettings() end
        ns.ready = true
        ns:ApplyAll()
        local state = ns.db.paused
            and ("|cffff6666" .. L.SECOND_OFF .. "|r (" .. L.CHAT_OFFHINT .. ")")
            or ("|cff66ff66" .. L.SECOND_ON .. "|r")
        ns:Print(L.LOADED:format(ns.version, state))
        ns:Log("login: Annex %s, window %sx%s, layout %s, active %s, paused %s, map by %s",
            ns.version, tostring(ns.physW), tostring(ns.physH), tostring(ns.layoutOK),
            tostring(ns.active), tostring(ns.db.paused), ns:Skipped("map") and "OpenMap" or "Annex")
        ns.greeted = true
        ns:ChatStatus()
        if ns.db.firstRun then
            ns.db.firstRun = false
            if not ns.layoutOK then ns:ApplySuggestion(1) end
            After(2, function() ns:ShowOptions() end)
        end
    elseif not ns.ready then
        return
    elseif event == "PLAYER_LOGOUT" then
        ns:OnLogout()
        ns:Log("exit: %s", tostring(ns.db.lastExit))
    elseif event == "PLAYER_ENTERING_WORLD" then
        if not ns.enteredOnce then
            ns.enteredOnce = true
            -- arg2 = isReloadingUi: after /reload the window is already as it should be
            if not arg2 then After(1, function() ns:OnEnterWorld() end) end
            After(6, function()
                ns.inWorld = true; ns:ChatStatus()
                -- an OpenMap update forgets "/openmap bisect windowplace": then OpenMap places the
                -- map again, relative to the main monitor, and Annex stands down - say so once
                if ns.active and ns.db.panels.map and ns:Skipped("map") then ns:Tell("openmap", L.OPENMAP_AGAIN) end
            end)
        end
        -- Questie builds its tracker a few seconds after login
        for _, t in ipairs({ 1, 4, 10 }) do
            After(t, function()
                ns:HookPanels()
                ns:ReanchorAll()
            end)
        end
    elseif NPC_EVENTS[event] then
        ns:Log("npc: %s", event)
    elseif event == "PLAYER_REGEN_DISABLED" then
        ns:ReleaseEsc()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if ns.pending then
            ns.pending = false
            ns:ApplyAll()
        end
    else -- DISPLAY_SIZE_CHANGED / UI_SCALE_CHANGED
        After(0.2, function() ns:ApplyAll() end)
    end
end))

------------------------------------------------------------------------
-- Slash commands
------------------------------------------------------------------------
SLASH_ANNEX1 = "/annex"
SlashCmdList.ANNEX = Safe("slash", function(msg)
    local raw = msg or ""
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if not ns.ready then return end
    if msg == "off" then
        ns:SetSecondMonitor(false)
    elseif msg == "on" then
        ns:SetSecondMonitor(true)
    elseif msg == "unlock" then
        ns:SetUnlocked(not ns.unlocked)
    elseif msg == "reset" then
        ns:ResetLayout()
    elseif msg == "debug" then
        ns:Print("Annex " .. ns.version .. ", window " .. tostring(ns.physW) .. "x" .. tostring(ns.physH)
            .. ", layout " .. tostring(ns.layoutOK) .. ", active " .. tostring(ns.active))
        local any = false
        for part, err in pairs(ns.errors) do any = true; ns:Print(part .. ": " .. err) end
        if not any then ns:Print("no errors") end
        ns:Print("last exit: " .. tostring(ns.db.lastExit) .. ", gxMaximize " .. tostring(GetCVar and GetCVar("gxMaximize")))
    elseif msg == "strays" then
        ns:ListStrays()
    elseif msg == "restore" then
        ns:Print("key mode: " .. (KeyDownMode() and "key down" or "key up") .. ", Esc taken over: " .. tostring(ns.escBound))
        for _, r in ipairs(ns.RESTORE) do
            ns:Print("  " .. r.key .. " -> " .. tostring(ns:ResolveButton(r)) .. (ns.wanted[r.key] and "  (wanted)" or ""))
        end
    elseif msg:match("^click ") then
        local key, btn = raw:match("^%s*[Cc][Ll][Ii][Cc][Kk]%s+(%S+)%s*(%S*)")
        key = key and key:lower()
        local known
        for _, r in ipairs(ns.RESTORE) do if r.key == key then known = true end end
        if not known then
            ns:Print("/annex click <map|character|spells|questlog|professions|guild|groupfinder|collections|bags> <ButtonName|reset>")
        elseif btn == "" or btn:lower() == "reset" then
            ns.db.clicks[key] = nil
            ns:Print(key .. ": default button")
        else
            ns.db.clicks[key] = btn
            ns:Print(key .. " -> " .. btn)
        end
    elseif msg == "log" or msg == "log clear" then
        local log = ns.db.log or {}
        if msg == "log clear" then ns.db.log = {}; ns:Print("log cleared"); return end
        ns:Print(("log: %d entries (saved in SavedVariables\\Annex.lua at /reload or logout)"):format(#log))
        for i = max(1, #log - 19), #log do print("  " .. log[i]) end
    elseif msg == "help" then
        ns:Print(L.HELP)
    else
        ns:ToggleOptions()
    end
end)

function Annex_OnCompartmentClick()
    if ns.ready then ns:ToggleOptions() end
end
