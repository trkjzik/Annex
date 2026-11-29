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
function ns:ReportError(part, err)
    if self.errors[part] then return end
    self.errors[part] = tostring(err)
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
    viewport   = true,
    hudMain    = true,      -- UIParent covers only the main monitor
    background = true,      -- dark WoW backdrop on the second monitor
    charButton = true,      -- Monitor 2 on/off button in the character window
    splitInWorld = true,    -- login / character select on the main monitor, split after entering the world
    firstRun   = true,
    panels = {
        map = true, character = true, professions = true, bags = true, questie = true,
        chat = true, questlog = false, spellbook = false, talents = true, minimap = false,
    },
    scale = {
        map = 0.8, character = 1, professions = 1, bags = 1, questie = 1,
        questlog = 1, spellbook = 1, talents = 1, minimap = 1, chat = 1,
    },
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

function ns:PlaceHolder(key)
    local h = self.holders[key]
    local p = self.db.pos[key] or self.defaults.pos[key]
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", self.secArea, "TOPLEFT", PxToUnits(p.x, h), -PxToUnits(p.y, h))
    h.txt:SetText(L["P_" .. key])
end

function ns:SaveHolder(key)
    local h = self.holders[key]
    local dx = UnitsToPx(h:GetLeft() - self.secArea:GetLeft(), h)
    local dy = UnitsToPx(self.secArea:GetTop() - h:GetTop(), h)
    dx = min(max(floor(dx + 0.5), 0), self.sec.w - 40)
    dy = min(max(floor(dy + 0.5), 0), self.sec.h - 20)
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
    if self.active and self.db.hudMain then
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
    if self.active and self.db.viewport then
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
        ns:Reanchor(key)
        After(0, function() ns:Reanchor(key) end)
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
    -- Edit Mode open = layout unlocked
    if EditModeManagerFrame then
        HS(EditModeManagerFrame, "OnShow", function() ns:SetUnlocked(true) end)
        HS(EditModeManagerFrame, "OnHide", function() ns:SetUnlocked(false) end)
    end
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
    if not (self.db.splitInWorld and not self.db.paused) then return end
    if GetCVar and GetCVar("gxMaximize") == "1" and not InCombatLockdown() then
        GxRestart(false)
    end
end

function ns:OnLogout()
    if self.db.splitInWorld and not self.db.paused then
        GxRestart(true)
    end
end

function ns:ResetLayout()
    self.db.pos = CopyDefaults(self.defaults.pos, {})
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
ev:RegisterEvent("PLAYER_LOGOUT")
ev:SetScript("OnEvent", Safe("events", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON then
            AnnexDB = CopyDefaults(ns.defaults, AnnexDB)
            ns.db = AnnexDB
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
        if ns.RegisterSettings then ns:RegisterSettings() end
        ns.ready = true
        ns:ApplyAll()
        local state = ns.db.paused
            and ("|cffff6666" .. L.SECOND_OFF .. "|r (" .. L.CHAT_OFFHINT .. ")")
            or ("|cff66ff66" .. L.SECOND_ON .. "|r")
        ns:Print(L.LOADED:format(ns.version, state))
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
    elseif event == "PLAYER_ENTERING_WORLD" then
        if not ns.enteredOnce then
            ns.enteredOnce = true
            After(1, function() ns:OnEnterWorld() end)
            After(6, function() ns.inWorld = true; ns:ChatStatus() end)
        end
        -- Questie builds its tracker a few seconds after login
        for _, t in ipairs({ 1, 4, 10 }) do
            After(t, function()
                ns:HookPanels()
                ns:ReanchorAll()
            end)
        end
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
    elseif msg == "help" then
        ns:Print(L.HELP)
    else
        ns:ToggleOptions()
    end
end)

function Annex_OnCompartmentClick()
    if ns.ready then ns:ToggleOptions() end
end
