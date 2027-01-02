-- Herald UI: one window dressed as the spellbook, with a side tab per class and
-- one for the settings. Built lazily so ElvUI and the spell data are ready first.

local addonName, H = ...
local Follow -- defined below, called by the OnShow handlers above it

local lower, format = string.lower, string.format

-- the visible art of the spellbook; ElvUI's spellbook backdrop is a bit smaller
local WIDTH, HEIGHT = 345, 436
local DROP = ElvUI and 8 or 0 -- ...and starts 8 lower
local TOP = 81 - DROP -- where the parchment's content starts
local LEFT = 27
local PER_PAGE, COL_W, ROW_H = 12, 157, 51 -- the spellbook's two columns of six
local ICON = 37
local TAB_TOP, TAB_STEP = 61, 49 -- the spellbook's side tabs
-- they alternate between two touching columns, the second half a step lower. The
-- default tab art is about 39 wide around its 32 icon; ElvUI's border is inside the
-- 32, and the first column overlaps the window's by 1 as its spellbook tabs do
local TAB_X, TAB_COL = ElvUI and -1 or 0, ElvUI and 32 or 39

local CLASS_ORDER = H.CLASS_ORDER

local CHANNEL_SHORT = {}
for _, c in ipairs(H.CHANNELS) do
    CHANNEL_SHORT[c.key] = c.short or c.key
end

local tab -- a class token or "SETTINGS"; the player's class until a tab is clicked
local page = 1
local bookTab, withBook -- the spellbook's side tab, and whether it opened the window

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

-- black, shadowless text for the bare parchment; ElvUI keeps its light text
local function Ink(fs)
    if ElvUI then return end
    fs:SetTextColor(0, 0, 0)
    fs:SetShadowColor(0, 0, 0, 0)
end

-- the spellbook's art, cut so its straight parts stretch to our size
-- columns: file side, texture pixels from and to, file width, width on screen
local COLUMNS = {
    { "Left", 7, 80, 256, 73 },
    { "Left", 80, 256, 256, WIDTH - 73 - 96 },
    { "Right", 0, 96, 128, 96 },
}
-- rows: file side, texture pixels from and to, height on screen
local STRETCH = (HEIGHT - 84 - 40) / (168 + 144)
local ROWS = {
    { "Top", 4, 88, 84 },
    { "Top", 88, 256, 168 * STRETCH },
    { "Bot", 0, 144, 144 * STRETCH },
    { "Bot", 144, 184, 40 },
}

local function NewBook(name)
    local f = CreateFrame("Frame", name, UIParent)
    f:SetWidth(ElvUI and 341 or WIDTH)
    f:SetHeight(ElvUI and 424 or HEIGHT)
    f.art = {}
    -- the art stays on BACKGROUND, under every layer of the spell cells: if the
    -- client leaves a cell on the window's frame level, only layers order them
    local y = 0
    for _, r in ipairs(ROWS) do
        local x = 0
        for _, c in ipairs(COLUMNS) do
            local t = f:CreateTexture(nil, "BACKGROUND")
            t:SetTexture("Interface\\Spellbook\\UI-SpellbookPanel-" .. r[1] .. c[1])
            t:SetTexCoord(c[2] / c[4], c[3] / c[4], r[2] / 256, r[3] / 256)
            t:SetWidth(c[5])
            t:SetHeight(r[4])
            t:SetPoint("TOPLEFT", f, "TOPLEFT", x, -y)
            f.art[#f.art + 1] = t
            x = x + c[5]
        end
        y = y + r[4]
    end
    local portrait = f:CreateTexture(name .. "Portrait", "BACKGROUND") -- shows through the ring
    SetPortraitToTexture(name .. "Portrait", "Interface\\Icons\\INV_Misc_Book_09")
    portrait:SetWidth(58)
    portrait:SetHeight(58)
    portrait:SetPoint("TOPLEFT", f, "TOPLEFT", 3, -4)
    f.art[#f.art + 1] = portrait

    f:EnableMouse(true)
    f:SetToplevel(true)
    f:HookScript("OnShow", function(self) Follow(self, SpellBookFrame) end)
    f:Hide()

    -- docked and pushed like the game's own panels; the extra width is the side tabs.
    -- ElvUI's panels start 8 lower than the spellbook's art
    UIPanelWindows[name] = { area = "left", pushable = 5, whileDead = 1,
        width = f:GetWidth() + TAB_COL + 32, xoffset = ElvUI and 11 or 7, yoffset = -4 - DROP }
    tinsert(UISpecialFrames, name) -- Escape also closes one opened in combat

    -- centred in the art's title bar, right of the ring
    local shift = ElvUI and 0 or 20
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOP", f, "TOP", shift, -14)
    f.subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.subtitle:SetPoint("TOP", f, "TOP", shift, -46)

    f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.close:SetPoint("CENTER", f, "TOPRIGHT", ElvUI and -14 or -12, ElvUI and -14 or -20)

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

local function NewCheck(parent, text, y, key, tip)
    local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    c:SetWidth(24)
    c:SetHeight(24)
    c:SetPoint("TOPLEFT", parent, "TOPLEFT", LEFT, y)
    c.text = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    c.text:SetPoint("LEFT", c, "RIGHT", 4, 0)
    c.text:SetText(text)
    Ink(c.text)
    c:SetHitRectInsets(0, -200, 0, 0) -- the label is clickable too
    c:SetScript("OnClick", function(self)
        if HeraldDB then HeraldDB[key] = self:GetChecked() and true or false end
    end)
    Skin("check", c)
    Tip(c, text, tip)
    return c
end

---------------------------------------------------------------------------
-- Class pages
---------------------------------------------------------------------------
-- the class's spells that survived loading, alphabetical so the page stays put
local function ClassSpells(class)
    local list = {}
    for _, v in pairs(H.CATALOG[class]) do
        local e = HeraldDB.spells[v[2]]
        if e then list[#list + 1] = { id = v[2], entry = e } end
    end
    table.sort(list, function(a, b)
        return lower(a.entry.name or "") < lower(b.entry.name or "")
    end)
    return list
end

local function StyleCell(cell)
    local e = cell.data.entry
    local on = e.enabled and true or false

    cell.icon:SetDesaturated(not on)
    cell.icon:SetAlpha(on and 1 or 0.55)
    if on then
        cell.name:SetTextColor(1, 0.82, 0)
    else
        cell.name:SetTextColor(0.6, 0.6, 0.6)
    end
end

local function UpdateCount(list)
    local on = 0
    for _, d in ipairs(list) do
        if d.entry.enabled then on = on + 1 end
    end
    H.frame.subtitle:SetText(format("%d of %d spells tracked", on, #list))
end

local function CellTooltip(self)
    local d = self.data
    if not d then return end

    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    -- the stock spell tooltip, exactly as the spellbook shows it
    GameTooltip:SetHyperlink("spell:" .. d.id)
    if GameTooltip:NumLines() == 0 then
        GameTooltip:SetText(d.entry.name or "?", 1, 1, 1)
    end

    local e, db = d.entry, HeraldDB
    local function Row(label, value, r, g, b)
        GameTooltip:AddDoubleLine(label, value, 0.8, 0.8, 0.8, r or 1, g or 1, b or 1)
    end

    GameTooltip:AddLine(" ")
    if e.enabled then
        Row("Herald", "Tracked", 0.25, 0.85, 0.35)
    else
        Row("Herald", "Not tracked", 0.6, 0.6, 0.6)
    end
    Row("Type", e.mode == "target" and "Cast on a player" or "Self")
    Row("Announced to", CHANNEL_SHORT[db.channel] or db.channel)
    if e.mode == "target" then
        -- your casts and your group's have separate whisper settings
        local function Whisper(on)
            if e.noWhisper then return "Muted", 1, 0.6, 0.1 end
            if on then return "On" end
            return "Off in settings", 0.6, 0.6, 0.6
        end
        Row("Whisper (your casts)", Whisper(db.whisper))
        Row("Whisper (group casts)", Whisper(db.watchGroup and db.groupWhisper))
    end
    if not db.enabled then
        GameTooltip:AddLine("Herald is disabled in settings.", 1, 0.3, 0.3)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click to toggle.", 0.5, 0.7, 1)
    if d.entry.mode == "target" then
        GameTooltip:AddLine("Ctrl-click to " .. (d.entry.noWhisper and "unmute" or "mute") .. " the whisper.", 0.5, 0.7, 1)
    end
    GameTooltip:Show()
end

local function NewCell(parent, i)
    local cell = CreateFrame("Button", nil, parent)
    cell:SetWidth(ICON)
    cell:SetHeight(ICON)
    cell:SetHitRectInsets(0, ICON - COL_W + 8, 0, 0) -- the name is clickable too
    local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
    cell:SetPoint("TOPLEFT", parent, "TOPLEFT", LEFT + col * COL_W, -row * ROW_H)

    local icon = cell:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    cell.icon = icon

    if not ElvUI then -- the spellbook's slot behind the icon and border around it
        local slot = cell:CreateTexture(nil, "BORDER")
        slot:SetTexture("Interface\\Spellbook\\UI-Spellbook-SpellBackground")
        slot:SetWidth(64)
        slot:SetHeight(64)
        slot:SetPoint("TOPLEFT", cell, "TOPLEFT", -3, 3)
        local border = cell:CreateTexture(nil, "OVERLAY")
        border:SetTexture("Interface\\Buttons\\UI-Quickslot2")
        border:SetWidth(64)
        border:SetHeight(64)
        border:SetPoint("CENTER", cell, "CENTER", 0, 0)
    end

    local name = cell:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    name:SetPoint("LEFT", cell, "RIGHT", 5, 0)
    name:SetWidth(103) -- long names wrap, as in the spellbook
    name:SetJustifyH("LEFT")
    cell.name = name

    local hl = cell:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    hl:SetBlendMode("ADD")
    cell.hl = hl
    Skin("slot", cell)

    cell:SetScript("OnClick", function(self)
        local d = self.data
        if not d then return end
        if IsControlKeyDown() then
            if d.entry.mode ~= "target" then return end -- nothing to mute
            d.entry.noWhisper = (not d.entry.noWhisper) or nil
        else
            d.entry.enabled = not d.entry.enabled
        end
        StyleCell(self)
        UpdateCount(ClassSpells(tab))
        CellTooltip(self)
    end)
    cell:SetScript("OnEnter", CellTooltip)
    cell:SetScript("OnLeave", function() GameTooltip:Hide() end)

    return cell
end

---------------------------------------------------------------------------
-- Import and export dialogs
---------------------------------------------------------------------------
-- the game's own popups, so ElvUI skins them without help from us
local function Popup(name, text, button, fill, accept)
    local function Box(dialog) return _G[dialog:GetName() .. "WideEditBox"] end
    StaticPopupDialogs[name] = {
        text = text, button1 = button, button2 = accept and CANCEL or nil,
        hasEditBox = 1, hasWideEditBox = 1, timeout = 0, whileDead = 1, hideOnEscape = 1,
        OnShow = function(self)
            local box = Box(self)
            box:SetMaxLetters(0) -- an export is far longer than the default limit
            box:SetText(fill())
            box:HighlightText()
            box:SetFocus()
        end,
        OnAccept = accept and function(self) accept(Box(self):GetText()) end,
        EditBoxOnEnterPressed = function(self)
            if accept then accept(self:GetText()) end
            self:GetParent():Hide()
        end,
        EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    }
end

Popup("HERALD_EXPORT", "Herald settings: press Ctrl-C to copy.", OKAY,
    function() return H.Export() end)
Popup("HERALD_IMPORT", "Paste a Herald export string. It replaces your settings and spell choices.", ACCEPT,
    function() return "" end, function(text) H.Import(text) end)

---------------------------------------------------------------------------
-- Settings page
---------------------------------------------------------------------------
local function BuildSettings(s)
    s.enabled      = NewCheck(s, "Enabled",                      0, "enabled",
        "Master switch. When off, Herald announces and whispers nothing.")
    s.whisper      = NewCheck(s, "Whisper the target",         -28, "whisper",
        "Whisper the player a targeted cooldown lands on (Innervate, Hand of Protection, ...) when you cast it.")
    s.watchGroup   = NewCheck(s, "Watch group casts",          -56, "watchGroup",
        "Also announce cooldowns cast by your party and raid members, not just yours.")
    s.groupWhisper = NewCheck(s, "Whisper their targets",      -84, "groupWhisper",
        "Whisper the target of a group member's cooldown, telling them who cast it.")
    s.grouped      = NewCheck(s, "Groups only (auto channel)", -112, "onlyGrouped",
        "Only for the Auto channel: stay quiet while you are not in a party or raid.")

    -- channel -----------------------------------------------------------
    local clabel = s:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    clabel:SetPoint("TOPLEFT", s, "TOPLEFT", LEFT + 2, -160)
    clabel:SetText("Announce to:")
    Ink(clabel)

    local chan = NewDropdown(s, "HeraldChannelDropdown", 120)
    chan:SetPoint("TOPLEFT", s, "TOPLEFT", LEFT + 96, -154)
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

    -- reset, export, import ---------------------------------------------
    local reset = NewButton(s, "Reset defaults", 110, 22)
    reset:SetPoint("TOPLEFT", s, "TOPLEFT", LEFT, -204)
    reset:SetScript("OnClick", function() H.Reset() end) -- Reset refreshes the UI

    Tip(reset, "Reset defaults",
        "Restore every setting and the spell list to their defaults.")

    local export = NewButton(s, "Export", 80, 22)
    export:SetPoint("LEFT", reset, "RIGHT", 6, 0)
    export:SetScript("OnClick", function() StaticPopup_Show("HERALD_EXPORT") end)
    Tip(export, "Export", "Show your settings and spell choices as a string to copy.")

    local import = NewButton(s, "Import", 80, 22)
    import:SetPoint("LEFT", export, "RIGHT", 6, 0)
    import:SetScript("OnClick", function() StaticPopup_Show("HERALD_IMPORT") end)
    Tip(import, "Import", "Paste an exported string to replace your settings and spell choices.")
end

local function RefreshSettings(s)
    local db = HeraldDB
    s.enabled:SetChecked(db.enabled)
    s.whisper:SetChecked(db.whisper)
    s.grouped:SetChecked(db.onlyGrouped)
    s.watchGroup:SetChecked(db.watchGroup)
    s.groupWhisper:SetChecked(db.groupWhisper)
    UIDropDownMenu_SetText(s.channel, CHANNEL_SHORT[db.channel] or db.channel)
end

---------------------------------------------------------------------------
-- Window and tabs
---------------------------------------------------------------------------
local function TabTitle(key)
    return key == "SETTINGS" and "Settings" or LOCALIZED_CLASS_NAMES_MALE[key] or key
end

-- 3.3.5 can leave children beneath their parent: take the leader's strata and level (one up
-- if it is the parent) and restack them all. leader == frame restacks in place.
function Follow(frame, leader)
    local function Place(f, strata, level)
        local old, children, offsets = f:GetFrameLevel(), { f:GetChildren() }, {}
        for i, child in ipairs(children) do -- read before moving anything
            offsets[i] = child:GetFrameLevel() - old
            -- backdrops (ElvUI's, or marked .below) belong underneath
            if child ~= f.backdrop and not child.below then offsets[i] = math.max(offsets[i], 1) end
        end
        f:SetFrameStrata(strata)
        f:SetFrameLevel(level)
        for i, child in ipairs(children) do Place(child, strata, math.max(level + offsets[i], 0)) end
    end
    local strata, level = leader:GetFrameStrata(), leader:GetFrameLevel()
    if leader ~= frame then -- above everything in the leader's window, not only its panel
        local function Top(f)
            for _, child in ipairs({ f:GetChildren() }) do
                if child ~= frame and child:IsShown() and child:GetFrameStrata() == strata then
                    level = math.max(level, child:GetFrameLevel())
                    Top(child)
                end
            end
        end
        Top(leader)
        level = level + 1
    end
    Place(frame, strata, level)
end

local function Refresh()
    local f = H.frame
    if not f or not f:IsShown() or not HeraldDB then return end

    for key, button in pairs(f.tabs) do button:SetChecked(key == tab) end
    f.title:SetText("Herald - " .. TabTitle(tab))

    if tab == "SETTINGS" then
        f.spells:Hide()
        f.settings:Show()
        f.subtitle:SetText("")
        RefreshSettings(f.settings)
        Follow(f, f)
        return
    end

    f.settings:Hide()
    f.spells:Show()
    local list = ClassSpells(tab)
    local pages = math.max(1, math.ceil(#list / PER_PAGE))
    page = math.min(page, pages)
    f.pageText:SetText(format("Page %d of %d", page, pages))
    if page > 1 then f.prev:Enable() else f.prev:Disable() end
    if page < pages then f.next:Enable() else f.next:Disable() end
    for i = 1, PER_PAGE do
        local d = list[(page - 1) * PER_PAGE + i]
        if d then
            local cell = f.cells[i] or NewCell(f.spells, i)
            f.cells[i] = cell
            cell.data = d
            cell.icon:SetTexture(select(3, GetSpellInfo(d.id)) or "Interface\\Icons\\INV_Misc_QuestionMark")
            cell.name:SetText(d.entry.name or tostring(d.id))
            StyleCell(cell)
            cell:Show()
        elseif f.cells[i] then
            f.cells[i].data = nil
            f.cells[i]:Hide()
        end
    end
    UpdateCount(list)
    Follow(f, f)
end
H.Refresh = Refresh

-- a spellbook-style icon tab on the window's right edge
local function SideTab(f, key, i)
    local b = CreateFrame("CheckButton", nil, f)
    b:SetWidth(32)
    b:SetHeight(32)
    local col = (i - 1) % 2
    b:SetPoint("TOPLEFT", f, "TOPRIGHT", TAB_X + col * TAB_COL, DROP - TAB_TOP - (i - 1) * TAB_STEP / 2)
    if col == 1 then
        -- fills the first column's gap level with this tab. A texture of the window,
        -- not a frame: a frame can end up drawn over the tabs
        local plate = f:CreateTexture(nil, "BACKGROUND")
        plate:SetPoint("TOPLEFT", f, "TOPRIGHT", TAB_X, DROP - TAB_TOP - (i - 1) * TAB_STEP / 2)
        plate:SetWidth(TAB_COL)
        plate:SetHeight(32)
        plate:SetTexture(0.1, 0.08, 0.05, 1)
        Skin("plate", plate)
    end

    b.back = b:CreateTexture(nil, "BACKGROUND")
    b.back:SetTexture("Interface\\SpellBook\\SpellBook-SkillLineTab")
    b.back:SetWidth(64)
    b.back:SetHeight(64)
    b.back:SetPoint("TOPLEFT", b, "TOPLEFT", -3, 11)

    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    if key == "SETTINGS" then
        b.icon:SetTexture("Interface\\Icons\\INV_Misc_Gear_01")
        b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    else
        local c = CLASS_ICON_TCOORDS[key]
        b.icon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
        b.icon:SetTexCoord(c[1] + 0.02, c[2] - 0.02, c[3] + 0.02, c[4] - 0.02) -- trim the round rim
    end

    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetCheckedTexture("Interface\\Buttons\\CheckButtonHilight")
    b:GetCheckedTexture():SetBlendMode("ADD")
    b:SetScript("OnClick", function()
        PlaySound("igCharacterInfoTab")
        CloseDropDownMenus()
        GameTooltip:Hide()
        tab, page = key, 1
        Refresh() -- also puts the tick back on a tab clicked twice
    end)
    Skin("tab", b)
    Tip(b, TabTitle(key), key == "SETTINGS" and "Channel, whispers and group watching." or "This class's cooldowns.")
    return b
end

-- the spellbook's page arrows
local function PageButton(f, kind, x, step)
    local b = CreateFrame("Button", nil, f.spells)
    b:SetWidth(32)
    b:SetHeight(32)
    b:SetPoint("CENTER", f, "TOPLEFT", x, DROP - 403)
    local path = "Interface\\Buttons\\UI-SpellbookIcon-" .. kind .. "Page-"
    b:SetNormalTexture(path .. "Up")
    b:SetPushedTexture(path .. "Down")
    b:SetDisabledTexture(path .. "Disabled")
    b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    b:SetScript("OnClick", function()
        PlaySound("igAbiliityPageTurn") -- sic: the game's own sound name
        GameTooltip:Hide()
        page = page + step
        Refresh()
    end)
    Skin("page", b, step < 0 and "left" or "right")
    return b
end

local function NewPage(f)
    local p = CreateFrame("Frame", nil, f)
    p:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -TOP)
    p:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    p:Hide()
    return p
end

local function CreateUI()
    if H.frame then return end
    local f = NewBook("HeraldFrame")
    f:SetScript("OnShow", function() Refresh() end)
    f:SetScript("OnHide", function()
        withBook = nil
        if bookTab then bookTab:SetChecked(nil) end
        GameTooltip:Hide(); CloseDropDownMenus()
    end)
    H.frame = f

    f.spells = NewPage(f)
    f.cells = {}
    f.prev = PageButton(f, "Prev", 43, -1)
    f.next = PageButton(f, "Next", 307, 1)
    f.pageText = f.spells:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.pageText:SetPoint("CENTER", f, "TOPLEFT", 175, DROP - 403)
    Ink(f.pageText)

    f.settings = NewPage(f)
    BuildSettings(f.settings)

    f.tabs = {}
    for i, class in ipairs(CLASS_ORDER) do
        f.tabs[class] = SideTab(f, class, i)
    end
    f.tabs.SETTINGS = SideTab(f, "SETTINGS", #CLASS_ORDER + 1)

    if not tab then
        local _, class = UnitClass("player")
        tab = H.CATALOG[class] and class or CLASS_ORDER[1]
    end

    Skin("window", f, f.close)
end

local function Slotted(f)
    return GetUIPanel("left") == f or GetUIPanel("center") == f or GetUIPanel("right") == f
end

-- a plain Hide() (the only kind allowed in combat) leaves us in a panel slot, and
-- the next ShowUIPanel would then put the window mid screen, beside its own ghost
local function Unslot()
    local f = H.frame
    if f and not f:IsShown() and not InCombatLockdown() and Slotted(f) then
        f:Show()
        HideUIPanel(f)
    end
end

-- the panel manager places nothing in combat, or when it finds no room beside the
-- spellbook (narrow screens); left alone the window would cover the book
local function Place(f)
    if Slotted(f) and not InCombatLockdown() then return end
    local info = UIPanelWindows.HeraldFrame
    f:ClearAllPoints()
    if SpellBookFrame:IsShown() then
        f:SetPoint("TOPLEFT", SpellBookFrame, "TOPRIGHT", info.xoffset, info.yoffset)
    else
        f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16 + info.xoffset, -104 + info.yoffset)
    end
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
    -- the panel manager moves other panels, which addon code may not do in combat
    local f, combat = H.frame, InCombatLockdown()
    if f:IsShown() then
        if combat then f:Hide() else HideUIPanel(f) end
    else
        if combat then
            f:Show()
        else
            Unslot()
            ShowUIPanel(f)
        end
        Place(f)
    end
end
H.Toggle = Toggle

local function Close(f)
    if InCombatLockdown() then f:Hide() else HideUIPanel(f) end
end

-- a side tab low on the spellbook, under the skill lines; made late so ElvUI is ready
local function BookTab()
    local b = CreateFrame("CheckButton", nil, SpellBookFrame)
    b:SetWidth(32)
    b:SetHeight(32)
    -- measured from the first skill line tab, which ElvUI moves; Sentinel's sits below
    b:SetPoint("TOPLEFT", SpellBookSkillLineTab1, "TOPLEFT", 0, -245)
    b.back = b:CreateTexture(nil, "BACKGROUND")
    b.back:SetTexture("Interface\\SpellBook\\SpellBook-SkillLineTab")
    b.back:SetWidth(64)
    b.back:SetHeight(64)
    b.back:SetPoint("TOPLEFT", b, "TOPLEFT", -3, 11)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexture("Interface\\Icons\\Ability_Warrior_BattleShout")
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetCheckedTexture("Interface\\Buttons\\CheckButtonHilight")
    b:GetCheckedTexture():SetBlendMode("ADD")
    b:SetScript("OnClick", function()
        PlaySound("igCharacterInfoTab")
        GameTooltip:Hide()
        if SentinelSettings and SentinelSettings:IsShown() then Close(SentinelSettings) end -- one docked at a time
        Toggle()
        withBook = H.frame and H.frame:IsShown()
        b:SetChecked(withBook)
    end)
    Skin("tab", b)
    Tip(b, "Herald", "Cooldown announcements.")
    return b
end

SpellBookFrame:HookScript("OnShow", function()
    bookTab = bookTab or BookTab()
    bookTab:SetChecked(H.frame and H.frame:IsShown())
    if H.frame and H.frame:IsShown() then Place(H.frame) end
end)
SpellBookFrame:HookScript("OnHide", function()
    -- only close a window opened from the spellbook
    if withBook then Close(H.frame) end
end)

local regen = CreateFrame("Frame") -- free the slot a combat close left behind
regen:RegisterEvent("PLAYER_REGEN_ENABLED")
regen:SetScript("OnEvent", Unslot)
