-- Herald UI: a spellbook-style grid (main window) and a separate settings
-- dialog. Built lazily so ElvUI and the spell data are ready first.

local addonName, H = ...

local lower, format, ceil = string.lower, string.format, math.ceil

local PAD = 16
local COLS = 4
local VROWS = 10
local ROW_H = 46
local CELL_H = 42
local CELL_W = 160
local GAP = 6
local LIST_W = 8 + 24 + COLS * CELL_W + (COLS - 1) * GAP -- + scroll bar
local LIST_H = VROWS * ROW_H + 8
local FRAME_W = LIST_W + PAD * 2
local FRAME_H = LIST_H + 72 + 50

local CLASS_ORDER, SPELL_CLASS = H.CLASS_ORDER, H.SPELL_CLASS

local CLASS_RANK = {}
for i, class in ipairs(CLASS_ORDER) do
    CLASS_RANK[class] = i
end

local CHANNEL_SHORT = {}
for _, c in ipairs(H.CHANNELS) do
    CHANNEL_SHORT[c.key] = c.short or c.key
end

H.state = H.state or { search = "" }

local COLOR_ON  = { 0.25, 0.85, 0.35 }
local COLOR_OFF = { 0.25, 0.25, 0.25 }
local COLOR_MUTED = { 1, 0.6, 0.1 } -- tracked, but its whisper is muted

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local skinFailed
local function Skin(kind, ...)
    if not H.Skin or skinFailed then return end
    local ok, err = pcall(H.Skin, kind, ...)
    if not ok then
        skinFailed = true
        H.Print("skin error: " .. tostring(err))
    end
end

local function NewButton(parent, text, w, h)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetWidth(w)
    b:SetHeight(h)
    b:SetText(text)
    Skin("button", b)
    return b
end

local function NewDropdown(parent, name, width)
    local dd = CreateFrame("Frame", name, parent, "UIDropDownMenuTemplate")
    UIDropDownMenu_SetWidth(dd, width)
    return dd
end

local function NewWindow(name, w, h, titleText)
    local f = CreateFrame("Frame", name, UIParent)
    f:SetWidth(w)
    f:SetHeight(h)
    f:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    f:Hide()
    tinsert(UISpecialFrames, name)

    f.header = f:CreateTexture(nil, "ARTWORK")
    f.header:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
    f.header:SetWidth(256)
    f.header:SetHeight(64)
    f.header:SetPoint("TOP", f, "TOP", 0, 12)

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOP", f.header, "TOP", 0, -14)
    f.title:SetText(titleText)

    f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)

    return f
end

local function Tip(frame, title, text)
    frame:EnableMouse(true)
    frame:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1)
        GameTooltip:AddLine(text, 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function NewCheck(parent, text, x, y, key, tip)
    local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    c:SetWidth(24)
    c:SetHeight(24)
    c:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    c.text = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    c.text:SetPoint("LEFT", c, "RIGHT", 4, 0)
    c.text:SetText(text)
    c:SetScript("OnClick", function(self)
        if HeraldDB then HeraldDB[key] = self:GetChecked() and true or false end
    end)
    Skin("check", c)
    Tip(c, text, tip)
    return c
end

---------------------------------------------------------------------------
-- View
---------------------------------------------------------------------------
local function BuildView()
    -- every word typed must appear in the spell name or the class name
    local words = {}
    for w in (H.state.search or ""):gmatch("%S+") do
        words[#words + 1] = lower(w)
    end

    local view = {}
    for id, e in pairs(HeraldDB.spells) do
        local class = SPELL_CLASS[id]
        local include = true

        if #words > 0 then
            local hay = lower((e.name or "") .. " " ..
                (class and (LOCALIZED_CLASS_NAMES_MALE[class] or "") .. " " .. class or ""))
            for _, w in ipairs(words) do
                if not hay:find(w, 1, true) then include = false break end
            end
        end

        if include then
            view[#view + 1] = { id = id, entry = e, class = class }
        end
    end

    -- class order first, then alphabetical, so the grid stays put while
    -- toggling spells
    table.sort(view, function(a, b)
        local ra = a.class and CLASS_RANK[a.class] or 99
        local rb = b.class and CLASS_RANK[b.class] or 99
        if ra ~= rb then return ra < rb end
        return lower(a.entry.name or "") < lower(b.entry.name or "")
    end)

    -- lay the view out as display rows: a header row per class, then its
    -- spells COLS to a row
    local rows, current = {}, nil
    for _, d in ipairs(view) do
        if not current or current.class ~= d.class then
            current = { class = d.class }
            rows[#rows + 1] = { header = d.class or "OTHER" }
        end
        if not current.row or #current.row.cells >= COLS then
            current.row = { cells = {} }
            rows[#rows + 1] = current.row
        end
        current.row.cells[#current.row.cells + 1] = d
    end

    H.view, H.rows = view, rows
end

local function StyleCell(cell)
    local d = cell.data
    if not d then return end
    local on = d.entry.enabled and true or false
    local col = COLOR_OFF
    if on then col = d.entry.noWhisper and COLOR_MUTED or COLOR_ON end

    cell:SetBackdropColor(0.06, 0.06, 0.06, on and 0.9 or 0.6)
    cell:SetBackdropBorderColor(col[1], col[2], col[3], 1)
    cell.icon:SetDesaturated(not on)
    cell.icon:SetAlpha(on and 1 or 0.55)

    local c = d.class and RAID_CLASS_COLORS[d.class]
    if not on then
        cell.name:SetTextColor(0.55, 0.55, 0.55)
    elseif c then
        cell.name:SetTextColor(c.r, c.g, c.b)
    else
        cell.name:SetTextColor(1, 0.82, 0)
    end
end

local function UpdateCellText(cell)
    local e = cell.data.entry
    cell.sub:SetText(e.mode == "target" and "Target" or "Self")
end

local function UpdateGrid()
    local f = H.frame
    if not f then return end
    local rows = H.rows or {}

    FauxScrollFrame_Update(f.scroll, #rows, VROWS, ROW_H)
    local offset = FauxScrollFrame_GetOffset(f.scroll)

    for r = 1, VROWS do
        local row = rows[offset + r]
        local header = f.headers[r]

        if row and row.header then
            local class = row.header
            local c = RAID_CLASS_COLORS[class]
            header.text:SetText(LOCALIZED_CLASS_NAMES_MALE[class] or "Other")
            if c then
                header.text:SetTextColor(c.r, c.g, c.b)
                header.line:SetVertexColor(c.r, c.g, c.b, 0.8)
            else
                header.text:SetTextColor(1, 0.82, 0)
                header.line:SetVertexColor(1, 0.82, 0, 0.8)
            end
            header:Show()
        else
            header:Hide()
        end

        for c = 1, COLS do
            local cell = f.cells[(r - 1) * COLS + c]
            local d = row and row.cells and row.cells[c]
            if d then
                cell.data = d
                cell.icon:SetTexture(select(3, GetSpellInfo(d.id)) or "Interface\\Icons\\INV_Misc_QuestionMark")
                cell.name:SetText(d.entry.name or tostring(d.id))
                UpdateCellText(cell)
                StyleCell(cell)
                cell:Show()
            else
                cell.data = nil
                cell:Hide()
            end
        end
    end

    if #rows == 0 then f.empty:Show() else f.empty:Hide() end
end

local function UpdateFooter()
    local f = H.frame
    if not f or not HeraldDB then return end

    local on, total = 0, 0
    for _, e in pairs(HeraldDB.spells) do
        total = total + 1
        if e.enabled then on = on + 1 end
    end
    f.status:SetText(format("%d of %d spells tracked", on, total))
end

local function RefreshSettings()
    local s = H.settings
    local db = HeraldDB
    if not s or not s:IsShown() or not db then return end

    s.enabled:SetChecked(db.enabled)
    s.whisper:SetChecked(db.whisper)
    s.grouped:SetChecked(db.onlyGrouped)
    s.watchGroup:SetChecked(db.watchGroup)
    s.groupWhisper:SetChecked(db.groupWhisper)
    UIDropDownMenu_SetText(s.channel, CHANNEL_SHORT[db.channel] or db.channel)
end

local function Refresh()
    local f = H.frame
    if f and f:IsShown() and HeraldDB then
        BuildView()
        UpdateGrid()
        UpdateFooter()
    end
    RefreshSettings()
end
H.Refresh = Refresh

---------------------------------------------------------------------------
-- Grid cell
---------------------------------------------------------------------------
local function CellTooltip(self)
    local d = self.data
    if not d then return end

    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    -- the stock spell tooltip, exactly as the spellbook shows it
    GameTooltip:SetHyperlink("spell:" .. d.id)
    if GameTooltip:NumLines() == 0 then
        GameTooltip:SetText(d.entry.name or "?", 1, 1, 1)
    end

    GameTooltip:AddLine(" ")
    if d.entry.enabled then
        GameTooltip:AddLine("Tracked", 0.25, 0.85, 0.35)
    else
        GameTooltip:AddLine("Not tracked", 0.6, 0.6, 0.6)
    end
    if d.entry.mode ~= "target" then
        GameTooltip:AddLine("Announced only.", 0.8, 0.8, 0.8, true)
    elseif d.entry.noWhisper then
        GameTooltip:AddLine("Announced only: whispers to the target are muted.", 0.8, 0.8, 0.8, true)
    else
        GameTooltip:AddLine("Announced; the player it lands on is whispered.", 0.8, 0.8, 0.8, true)
    end
    GameTooltip:AddLine("Click to toggle.", 0.5, 0.7, 1)
    if d.entry.mode == "target" then
        GameTooltip:AddLine("Ctrl-click to " .. (d.entry.noWhisper and "unmute" or "mute") .. " the whisper.", 0.5, 0.7, 1)
    end
    GameTooltip:Show()
end

-- One physical screen pixel in UI units, and a helper to land on whole
-- pixels. A 1-unit border on a fractional UI scale otherwise vanishes on
-- some columns.
local function Pixel()
    local h = tonumber((GetCVar("gxResolution") or ""):match("x(%d+)")) or 768
    return 768 / h / UIParent:GetEffectiveScale()
end

local function NewCell(list, i)
    local px = Pixel()
    local function snap(v) return math.floor(v / px + 0.5) * px end

    local cell = CreateFrame("Button", nil, list)
    cell:SetWidth(snap(CELL_W))
    cell:SetHeight(snap(CELL_H))
    cell:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = px,
    })

    local icon = cell:CreateTexture(nil, "ARTWORK")
    icon:SetWidth(CELL_H - 8)
    icon:SetHeight(CELL_H - 8)
    icon:SetPoint("LEFT", 4, 0)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    cell.icon = icon

    local name = cell:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, -2)
    name:SetPoint("RIGHT", cell, "RIGHT", -4, 0)
    name:SetHeight(14) -- one line; the tooltip carries the full name
    name:SetJustifyH("LEFT")
    cell.name = name

    local sub = cell:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    sub:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 8, 2)
    sub:SetPoint("RIGHT", cell, "RIGHT", -4, 0)
    sub:SetHeight(12)
    sub:SetJustifyH("LEFT")
    cell.sub = sub

    local hl = cell:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetTexture("Interface\\Buttons\\WHITE8X8")
    hl:SetVertexColor(1, 1, 1, 0.12)

    cell:SetScript("OnClick", function(self)
        local d = self.data
        if not d then return end
        if IsControlKeyDown() then
            if d.entry.mode ~= "target" then return end -- nothing to mute
            d.entry.noWhisper = (not d.entry.noWhisper) or nil
        else
            d.entry.enabled = not d.entry.enabled
        end
        UpdateCellText(self)
        StyleCell(self)
        UpdateFooter()
        CellTooltip(self)
    end)
    cell:SetScript("OnEnter", CellTooltip)
    cell:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
    cell:SetPoint("TOPLEFT", list, "TOPLEFT", snap(4 + col * (CELL_W + GAP)), -snap(4 + row * ROW_H))
    return cell
end

---------------------------------------------------------------------------
-- Settings dialog
---------------------------------------------------------------------------
local function CreateSettings()
    if H.settings then return end

    local s = NewWindow("HeraldSettings", 340, 270, "Herald Settings")
    s:SetFrameStrata("DIALOG")
    s:SetPoint("TOPLEFT", H.frame, "TOPRIGHT", -4, 0)
    s:RegisterForDrag() -- docked to the main window
    s:SetScript("OnShow", RefreshSettings)
    H.settings = s

    s.enabled      = NewCheck(s, "Enabled",               22, -44,  "enabled",
        "Master switch. When off, Herald announces and whispers nothing.")
    s.whisper      = NewCheck(s, "Whisper the target",    22, -72,  "whisper",
        "Whisper the player a targeted cooldown lands on (Innervate, Hand of Protection, ...) when you cast it.")
    s.watchGroup   = NewCheck(s, "Watch group casts",     22, -100, "watchGroup",
        "Also announce cooldowns cast by your party and raid members, not just yours.")
    s.groupWhisper = NewCheck(s, "Whisper their targets", 22, -128, "groupWhisper",
        "Whisper the target of a group member's cooldown, telling them who cast it.")
    s.grouped      = NewCheck(s, "Groups only (auto channel)", 22, -156, "onlyGrouped",
        "Only for the Auto channel: stay quiet while you are not in a party or raid.")

    -- channel -----------------------------------------------------------
    local clabel = s:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    clabel:SetPoint("TOPLEFT", s, "TOPLEFT", 24, -194)
    clabel:SetText("Announce to:")

    local chan = NewDropdown(s, "HeraldChannelDropdown", 120)
    chan:SetPoint("TOPLEFT", s, "TOPLEFT", 120, -188)
    UIDropDownMenu_Initialize(chan, function(self, level)
        for _, c in ipairs(H.CHANNELS) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = c.short or c.key
            info.checked = HeraldDB and HeraldDB.channel == c.key
            info.func = function()
                if not HeraldDB then return end
                HeraldDB.channel = c.key
                UIDropDownMenu_SetText(chan, c.short or c.key)
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)
    UIDropDownMenu_SetText(chan, CHANNEL_SHORT[HeraldDB and HeraldDB.channel] or "Self")
    Skin("dropdown", chan, 120)
    s.channel = chan
    local tipTitle, tipText = "Announce to",
        "Where announcements go. Self prints only in your own chat frame. Auto picks raid, then party, then say. Whispers are unaffected."
    Tip(chan, tipTitle, tipText)
    Tip(_G["HeraldChannelDropdownButton"], tipTitle, tipText)

    -- reset -------------------------------------------------------------
    local reset = NewButton(s, "Reset defaults", 110, 22)
    reset:SetPoint("BOTTOMLEFT", s, "BOTTOMLEFT", 22, 20)
    reset:SetScript("OnClick", function()
        H.Reset()
        Refresh()
    end)

    Tip(reset, "Reset defaults",
        "Restore every setting and the spell list to their defaults.")

    Skin("window", s, s.close)
end

local function ToggleSettings()
    if not HeraldDB then return end
    CreateSettings()
    if H.settings:IsShown() then H.settings:Hide() else H.settings:Show() end
end
H.ToggleSettings = ToggleSettings

---------------------------------------------------------------------------
-- Main window
---------------------------------------------------------------------------
local function CreateUI()
    if H.frame then return end
    local db = HeraldDB

    local f = NewWindow("HeraldFrame", FRAME_W, FRAME_H, "Herald")
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        if HeraldDB then HeraldDB.pos = { p, rp, x, y } end
    end)
    f:SetScript("OnShow", function() Refresh() end)
    f:SetScript("OnHide", function() GameTooltip:Hide() end)
    H.frame = f

    if db and db.pos then
        -- older versions saved "UIParent" where the relative point belongs
        local p, rp = db.pos[1], db.pos[2]
        if rp == "UIParent" then rp = p end
        f:SetPoint(p, UIParent, rp, db.pos[3], db.pos[4])
    else
        f:SetPoint("CENTER")
    end

    -- search ------------------------------------------------------------
    local search = CreateFrame("EditBox", "HeraldSearch", f, "InputBoxTemplate")
    search:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 8, -42)
    search:SetPoint("RIGHT", f, "RIGHT", -PAD - 110, 0)
    search:SetHeight(20)
    search:SetAutoFocus(false)
    search:SetMaxLetters(40)
    Skin("edit", search)
    f.search = search

    local hint = search:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    hint:SetPoint("LEFT", search, "LEFT", 4, 0)
    hint:SetText("Search by spell or class...")

    search:SetScript("OnTextChanged", function(self)
        local text = self:GetText()
        if text == "" then hint:Show() else hint:Hide() end
        if text == (H.state.search or "") then return end
        H.state.search = text
        local bar = _G["HeraldGridScrollScrollBar"]
        if bar then bar:SetValue(0) end
        Refresh()
    end)
    search:SetScript("OnEscapePressed", function(self)
        if self:GetText() ~= "" then self:SetText("") end
        self:ClearFocus()
    end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    local settingsBtn = NewButton(f, "Settings", 90, 22)
    settingsBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD - 4, -41)
    settingsBtn:SetScript("OnClick", ToggleSettings)

    -- spell grid --------------------------------------------------------
    local list = CreateFrame("Frame", nil, f)
    list:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -72)
    list:SetWidth(LIST_W)
    list:SetHeight(LIST_H)
    list:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = false, edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    list:SetBackdropColor(0, 0, 0, 0.55)
    list:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)
    f.list = list
    Skin("panel", list)

    local scroll = CreateFrame("ScrollFrame", "HeraldGridScroll", list, "FauxScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", list, "TOPLEFT", 2, -4)
    scroll:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", -24, 4)
    scroll:SetScript("OnVerticalScroll", function(self, offset)
        FauxScrollFrame_OnVerticalScroll(self, offset, ROW_H, UpdateGrid)
    end)
    f.scroll = scroll
    Skin("scroll", _G["HeraldGridScrollScrollBar"])

    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta)
        local bar = _G["HeraldGridScrollScrollBar"]
        if bar then bar:SetValue(bar:GetValue() - delta * ROW_H * 2) end
    end)

    f.cells = {}
    for i = 1, VROWS * COLS do
        f.cells[i] = NewCell(list, i)
    end

    f.headers = {}
    local px = Pixel()
    for r = 1, VROWS do
        local h = CreateFrame("Frame", nil, list)
        h:SetWidth(COLS * CELL_W + (COLS - 1) * GAP)
        h:SetHeight(CELL_H)
        h:SetPoint("TOPLEFT", list, "TOPLEFT", 4, -4 - (r - 1) * ROW_H)

        h.text = h:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        h.text:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 2, 8)

        h.line = h:CreateTexture(nil, "ARTWORK")
        h.line:SetTexture("Interface\\Buttons\\WHITE8X8")
        h.line:SetHeight(px)
        h.line:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 0, 4)
        h.line:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", 0, 4)

        f.headers[r] = h
    end

    f.empty = list:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    f.empty:SetPoint("CENTER")
    f.empty:SetText("No spells match your search.")
    f.empty:Hide()

    -- footer ------------------------------------------------------------
    local status = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    status:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", PAD + 4, 20)
    f.status = status

    local tip = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -PAD - 4, 20)
    tip:SetText("Click: toggle  |  Ctrl-click: mute whisper")

    Skin("window", f, f.close)
end

local function Toggle()
    if not HeraldDB then
        H.Print("Herald is still loading.")
        return
    end
    if not H.frame then
        local ok, err = pcall(CreateUI)
        if not ok then
            -- don't leave a half-built window behind to fail again on the next try
            if H.frame then H.frame:Hide() end
            H.frame = nil
            H.Print("could not build the window: " .. tostring(err))
            return
        end
    end
    if H.frame:IsShown() then
        H.frame:Hide()
    else
        H.frame:Show()
    end
end
H.Toggle = Toggle
