-- Annex - Options.lua
-- In-game settings window. All text (buttons too) uses Arial Narrow so that
-- Czech/Slovak diacritics render - WoW's default Friz Quadrata lacks them.

local ADDON, ns = ...
local L = ns.L

local FONT = "Fonts\\ARIALN.TTF"
local fNormal = CreateFont("AnnexFontNormal"); fNormal:SetFont(FONT, 13, "")
local fTitle  = CreateFont("AnnexFontTitle");  fTitle:SetFont(FONT, 18, "")
local fSmall  = CreateFont("AnnexFontSmall");  fSmall:SetFont(FONT, 12, "")
local fHead   = CreateFont("AnnexFontHead");   fHead:SetFont(FONT, 14, ""); fHead:SetTextColor(1, 0.82, 0)
local fBtn    = CreateFont("AnnexFontButton"); fBtn:SetFont(FONT, 13, ""); fBtn:SetTextColor(1, 0.82, 0)
local fBtnHi  = CreateFont("AnnexFontButtonHi"); fBtnHi:SetFont(FONT, 13, ""); fBtnHi:SetTextColor(1, 1, 1)

local frame
local refreshers = {}
local function OnRefresh(fn) refreshers[#refreshers + 1] = fn end

function ns.RefreshOptions()
    if not frame or not frame:IsShown() then return end
    for _, fn in ipairs(refreshers) do fn() end
end

local function Text(parent, fontObj, key)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(fontObj or fNormal)
    fs:SetJustifyH("LEFT")
    if key then OnRefresh(function() fs:SetText(L[key]) end) end
    return fs
end

local function StyleButton(b)
    b:SetNormalFontObject(fBtn)
    b:SetHighlightFontObject(fBtnHi)
    b:SetDisabledFontObject(fBtn)
end

local function Button(parent, w, textFn, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, 22)
    StyleButton(b)
    b:SetScript("OnClick", ns.Safe("settings", function() onClick(); ns.RefreshOptions() end))
    OnRefresh(function() b:SetText(textFn()) end)
    return b
end

local function NumberBox(parent, getter, allowNegative)
    local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    e:SetSize(52, 20)
    e:SetAutoFocus(false)
    e:SetMaxLetters(5)
    e:SetNumeric(not allowNegative)
    e:SetFontObject(fNormal)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    OnRefresh(function() if not e:HasFocus() then e:SetText(tostring(getter())) end end)
    return e
end

local function CheckBox(parent, labelKey, getter, setter)
    local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    c:SetSize(24, 24)
    if c.Text then c.Text:SetText("") end
    local t = Text(parent, fNormal, labelKey)
    t:SetPoint("LEFT", c, "RIGHT", 2, 0)
    c:SetScript("OnClick", ns.Safe("settings", function(self) setter(self:GetChecked() and true or false); ns:ApplyAll() end))
    OnRefresh(function() c:SetChecked(getter()) end)
    return c
end

local function NextIn(list, value)
    for i, v in ipairs(list) do
        if v == value then return list[i % #list + 1] end
    end
    return list[1]
end

local function Clamp(v, lo, hi, fallback)
    v = tonumber(v)
    if not v then return fallback end
    return math.min(math.max(math.floor(v), lo), hi)
end

local MON_H = 176   -- height of the expanded monitor section

local function Build()
    local db = ns.db
    frame = CreateFrame("Frame", "AnnexOptions", UIParent, "BasicFrameTemplateWithInset")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()
    tinsert(UISpecialFrames, "AnnexOptions") -- close with Esc

    local title = Text(frame, fTitle)
    title:SetPoint("TOP", 0, -4)
    title:SetText("Annex  |cff9d9d9d" .. ns.version .. "|r")

    local master = Button(frame, 150, function()
        if db.paused then return "|cffff6666" .. L.SECOND_OFF .. "|r" end
        return "|cff66ff66" .. L.SECOND_ON .. "|r"
    end, function() ns:SetSecondMonitor(db.paused) end)
    master:SetPoint("TOPRIGHT", -16, -30)

    local status = Text(frame, fSmall)
    status:SetPoint("TOPLEFT", 16, -32)
    status:SetWidth(270)
    status:SetWordWrap(true)
    OnRefresh(function()
        local broken = {}
        for part in pairs(ns.errors) do broken[#broken + 1] = part end
        if #broken > 0 then
            table.sort(broken)
            status:SetText("|cffff5555" .. L.ERR_STATUS:format(table.concat(broken, ", ")) .. "|r")
            return
        end
        if db.paused then
            status:SetText("|cffffaa00" .. L.STATUS_PAUSE .. "|r")
        elseif ns.layoutOK then
            status:SetText("|cff55ff55" .. L.STATUS_OK:format(ns.physW or 0, ns.physH or 0) .. "|r")
        else
            status:SetText("|cffff5555" .. L.STATUS_BAD:format(ns.physW or 0, ns.physH or 0,
                ns.totalW or 0, ns.totalH or 0) .. "|r")
        end
    end)

    -- Monitors (collapsible) ---------------------------------------------
    local monHead = Text(frame, fHead)
    monHead:SetPoint("TOPLEFT", 16, -70)
    OnRefresh(function()
        monHead:SetText(L.MONITORS .. ":  |cffffffff" .. db.mainW .. "x" .. db.mainH .. "  +  "
            .. db.secW .. "x" .. db.secH .. "  (" .. L[db.side] .. ")|r")
    end)
    local monToggle = Button(frame, 90, function()
        return ns.monOpen and L.HIDE or L.CHANGE
    end, function()
        ns.monOpen = not ns.monOpen
        ns.LayoutOptions()
    end)
    monToggle:SetPoint("TOPRIGHT", -16, -66)

    local mon = CreateFrame("Frame", nil, frame)
    mon:SetPoint("TOPLEFT", 0, -92)
    mon:SetPoint("RIGHT")
    mon:SetHeight(MON_H)

    local boxes = {}
    local function MonitorRow(labelKey, wKey, hKey, yy)
        local t = Text(mon, fNormal, labelKey); t:SetPoint("TOPLEFT", 24, yy)
        local tw = Text(mon, fNormal, "W"); tw:SetPoint("TOPLEFT", 160, yy)
        local ew = NumberBox(mon, function() return db[wKey] end); ew:SetPoint("LEFT", tw, "RIGHT", 10, 0)
        local th = Text(mon, fNormal, "H"); th:SetPoint("TOPLEFT", 250, yy)
        local eh = NumberBox(mon, function() return db[hKey] end); eh:SetPoint("LEFT", th, "RIGHT", 10, 0)
        boxes[wKey], boxes[hKey] = ew, eh
    end
    MonitorRow("MAIN", "mainW", "mainH", -4)
    MonitorRow("SECOND", "secW", "secH", -30)

    local tSide = Text(mon, fNormal, "SIDE"); tSide:SetPoint("TOPLEFT", 24, -60)
    local bSide = Button(mon, 110, function() return L[db.side] end, function()
        db.side = NextIn({ "RIGHT", "LEFT" }, db.side); ns:ApplyAll()
    end)
    bSide:SetPoint("TOPLEFT", 250, -56)

    local tAlign = Text(mon, fNormal, "ALIGN"); tAlign:SetPoint("TOPLEFT", 24, -88)
    local bAlign = Button(mon, 110, function() return L[db.align] end, function()
        db.align = NextIn({ "TOP", "CENTER", "BOTTOM" }, db.align); ns:ApplyAll()
    end)
    bAlign:SetPoint("TOPLEFT", 250, -84)

    local tOff = Text(mon, fNormal, "OFFSETY"); tOff:SetPoint("TOPLEFT", 24, -116)
    local eOff = NumberBox(mon, function() return db.secOffsetY end, true)
    eOff:SetPoint("TOPLEFT", 256, -112)

    local bApply = Button(mon, 130, function() return L.APPLY end, function()
        db.mainW = Clamp(boxes.mainW:GetText(), 640, 7680, db.mainW)
        db.mainH = Clamp(boxes.mainH:GetText(), 480, 4320, db.mainH)
        db.secW  = Clamp(boxes.secW:GetText(),  640, 7680, db.secW)
        db.secH  = Clamp(boxes.secH:GetText(),  480, 4320, db.secH)
        db.secOffsetY = Clamp(eOff:GetText(), -2000, 2000, db.secOffsetY)
        for _, e in pairs(boxes) do e:ClearFocus() end
        eOff:ClearFocus()
        ns:ApplyAll()
        if InCombatLockdown() then ns:Print(L.COMBAT) end
    end)
    bApply:SetPoint("TOPLEFT", 24, -144)

    local sugText = Text(mon, fSmall)
    local bSug = Button(mon, 150, function() return L.SUGGEST end, function()
        ns.sugIdx = (ns.sugIdx or 0) + 1
        local i, n = ns:ApplySuggestion(ns.sugIdx)
        ns.sugIdx = i
        ns.sugInfo = (n == 0) and L.NOSUGGEST or L.SUGGESTED:format(i, n)
    end)
    bSug:SetPoint("LEFT", bApply, "RIGHT", 8, 0)
    sugText:SetPoint("LEFT", bSug, "RIGHT", 8, 0)
    sugText:SetWidth(120)
    OnRefresh(function() sugText:SetText(ns.sugInfo or "") end)

    -- Everything below hangs on "body", which moves up when monitors are hidden
    local body = CreateFrame("Frame", nil, frame)
    body:SetPoint("RIGHT")
    body:SetHeight(560)

    local y = -4
    local cView = CheckBox(body, "VIEWPORT", function() return db.viewport end, function(v) db.viewport = v end)
    cView:SetPoint("TOPLEFT", 18, y)
    local cHud = CheckBox(body, "HUDMAIN", function() return db.hudMain end, function(v) db.hudMain = v end)
    cHud:SetPoint("TOPLEFT", 18, y - 26)
    local cBg = CheckBox(body, "BACKGROUND", function() return db.background end, function(v) db.background = v end)
    cBg:SetPoint("TOPLEFT", 18, y - 52)
    local cBtn = CheckBox(body, "CHARBUTTON", function() return db.charButton end, function(v) db.charButton = v end)
    cBtn:SetPoint("TOPLEFT", 18, y - 78)
    local cSplit = CheckBox(body, "SPLITWORLD", function() return db.splitInWorld end, function(v) db.splitInWorld = v end)
    cSplit:SetPoint("TOPLEFT", 18, y - 104)
    local cTips = CheckBox(body, "FITTIPS", function() return db.fitTooltips end, function(v) db.fitTooltips = v end)
    cTips:SetPoint("TOPLEFT", 18, y - 130)
    local cTuck = CheckBox(body, "TUCKSTRAYS", function() return db.tuckStrays end, function(v) db.tuckStrays = v end)
    cTuck:SetPoint("TOPLEFT", 18, y - 156)
    local cEsc = CheckBox(body, "ESCKEEP", function() return db.escKeep end, function(v) db.escKeep = v end)
    cEsc:SetPoint("TOPLEFT", 18, y - 182)

    -- Windows: monitor + size ----------------------------------------------
    local h2 = Text(body, fHead, "PANELS"); h2:SetPoint("TOPLEFT", 16, y - 218)
    local hm = Text(body, fSmall, "MONITOR"); hm:SetPoint("TOPLEFT", 180, y - 220)
    local hs = Text(body, fSmall, "SCALE"); hs:SetPoint("TOPLEFT", 340, y - 220)
    local hk = Text(body, fSmall, "KEYCOL"); hk:SetPoint("TOPLEFT", 434, y - 220)
    for i, p in ipairs(ns.PANELS) do
        local key = p.key
        local ry = y - 240 - (i - 1) * 23
        local name = Text(body, fNormal, "P_" .. key)
        name:SetPoint("TOPLEFT", 26, ry - 5)
        -- 1 = main (left to its owner), 2 = second (Annex places it)
        local b = Button(body, 120, function()
            if db.panels[key] then return "|cff66b3ff" .. L.MON_SECOND .. "|r" end
            return "|cff66ff66" .. L.MON_MAIN .. "|r"
        end, function()
            db.panels[key] = not db.panels[key]
            ns:ApplyAll()
        end)
        b:SetPoint("TOPLEFT", 180, ry)
        if not p.noScale then
        local pct = Text(body, fNormal)
        pct:SetPoint("TOPLEFT", 350, ry - 5)
        pct:SetWidth(44)
        pct:SetJustifyH("CENTER")
        OnRefresh(function() pct:SetText(math.floor((db.scale[key] or 1) * 100 + 0.5) .. "%") end)
        local minus = Button(body, 24, function() return "-" end, function()
            db.scale[key] = math.max(0.4, (db.scale[key] or 1) - 0.05); ns:ApplyAll()
        end)
        minus:SetPoint("RIGHT", pct, "LEFT", -2, 0)
        local plus = Button(body, 24, function() return "+" end, function()
            db.scale[key] = math.min(1.5, (db.scale[key] or 1) + 0.05); ns:ApplyAll()
        end)
        plus:SetPoint("LEFT", pct, "RIGHT", 2, 0)
        end
        -- opened by the Open / close key (windows from the bottom bar only)
        local tk = ns.TRACK and ns.TRACK[key]
        if tk then
            local c = CreateFrame("CheckButton", nil, body, "UICheckButtonTemplate")
            c:SetSize(22, 22)
            if c.Text then c.Text:SetText("") end
            c:SetPoint("TOPLEFT", 440, ry)
            c:SetScript("OnClick", ns.Safe("settings", function(self)
                db.keyOpen[tk] = self:GetChecked() and true or false
                ns.RefreshOptions()
            end))
            c:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(L.KEYTIP, 1, 1, 1, 1, true)
                GameTooltip:Show()
            end)
            c:SetScript("OnLeave", function() GameTooltip:Hide() end)
            OnRefresh(function() c:SetChecked(db.keyOpen[tk] and true or false) end)
        end
    end
    local rowsEnd = y - 240 - #ns.PANELS * 23

    local omNote = Text(body, fSmall)
    omNote:SetPoint("TOPLEFT", 16, rowsEnd - 4)
    omNote:SetWidth(468)
    omNote:SetWordWrap(true)
    OnRefresh(function()
        omNote:SetText((db.panels.map and ns:Skipped("map")) and ("|cffffaa00" .. L.BY_OPENMAP .. "|r") or "")
    end)

    -- Actions --------------------------------------------------------------
    local bUnlock = Button(body, 160, function() return ns.unlocked and L.LOCK or L.UNLOCK end, function()
        ns:SetUnlocked(not ns.unlocked)
    end)
    bUnlock:SetPoint("TOPLEFT", 16, rowsEnd - 34)
    local bReset = Button(body, 130, function() return L.RESET end, function() ns:ResetLayout() end)
    bReset:SetPoint("LEFT", bUnlock, "RIGHT", 8, 0)

    local hint = Text(body, fSmall, "HINT")
    hint:SetPoint("TOPLEFT", 16, rowsEnd - 66)
    hint:SetWidth(468)
    hint:SetWordWrap(true)

    local rhint = Text(body, fSmall, "RESTOREHINT")
    rhint:SetPoint("TOPLEFT", 16, rowsEnd - 136)
    rhint:SetWidth(468)
    rhint:SetWordWrap(true)

    local BODY_H = -(rowsEnd - 136) + 80

    -- Language -----------------------------------------------------------
    local tLang = Text(frame, fNormal, "LANGUAGE"); tLang:SetPoint("BOTTOMLEFT", 18, 20)
    local bLang = Button(frame, 70, function() return db.lang end, function()
        db.lang = NextIn(ns.LANGS, db.lang)
        ns:ApplyAll()
    end)
    bLang:SetPoint("LEFT", tLang, "RIGHT", 10, 0)
    local help = Text(frame, fSmall); help:SetPoint("BOTTOMRIGHT", -16, 24)
    help:SetText("/annex help")

    function ns.LayoutOptions()
        mon:SetShown(ns.monOpen)
        body:ClearAllPoints()
        body:SetPoint("RIGHT")
        if ns.monOpen then
            body:SetPoint("TOPLEFT", 0, -92 - MON_H)
        else
            body:SetPoint("TOPLEFT", 0, -98)
        end
        body:SetHeight(BODY_H)
        frame:SetSize(500, (ns.monOpen and (92 + MON_H) or 98) + BODY_H + 50)
        ns.RefreshOptions()
    end

    frame:SetScript("OnShow", function(self)
        if ns.monOpen == nil then ns.monOpen = not ns.layoutOK end -- open it only while it's not right yet
        if not self.placed then
            self.placed = true
            self:ClearAllPoints()
            self:SetPoint("CENTER", UIParent, "CENTER")
        end
        ns.LayoutOptions()
    end)
end

function ns:ToggleOptions()
    if not frame then Build() end
    frame:SetShown(not frame:IsShown())
end

function ns:ShowOptions()
    if not frame then Build() end
    frame:Show()
end

-- Entry in Game Menu -> Options -> AddOns -> Annex
function ns:RegisterSettings()
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    local panel = CreateFrame("Frame")
    local t = panel:CreateFontString(nil, "OVERLAY")
    t:SetFontObject(fTitle); t:SetPoint("TOPLEFT", 16, -16); t:SetText("Annex  |cff9d9d9d" .. ns.version .. "|r")
    local d = panel:CreateFontString(nil, "OVERLAY")
    d:SetFontObject(fNormal); d:SetPoint("TOPLEFT", 16, -48); d:SetWidth(560); d:SetJustifyH("LEFT")
    local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    b:SetSize(240, 26); b:SetPoint("TOPLEFT", 16, -110)
    StyleButton(b)
    panel:SetScript("OnShow", function()
        d:SetText(L.SUBTITLE .. "\n\n" .. L.HELP)
        b:SetText(L.OPEN_SETTINGS)
    end)
    b:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
        if GameMenuFrame and GameMenuFrame:IsShown() then HideUIPanel(GameMenuFrame) end
        ns:ShowOptions()
    end)
    local cat = Settings.RegisterCanvasLayoutCategory(panel, "Annex")
    Settings.RegisterAddOnCategory(cat)
end
