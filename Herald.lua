--[[ Herald - announce your major cooldowns in chat and whisper the player they land on.
     WoW WotLK 3.3.5 (Interface 30300)

     Detection is combat-log based: every successful SPELL_CAST_SUCCESS the
     player lands is matched against the spell list. A spell is either
       self   - announced in the chosen channel
       target - announced, and the player it was cast on gets a whisper

     /herald             toggle the options window
     /herald on|off      enable or disable
     /herald channel c   auto|raid|party|instance|say|yell|guild|off
     /herald whisper     on|off  whisper the target of targeted cooldowns
     /herald grouped     on|off  auto channel: announce only while grouped
     /herald list        print the enabled spells
     /herald test [spell]
     /herald reset
     /herald status

     File layout: data > saved variables > channels > combat log > slash.
]]

local addonName, H = ...
_G.Herald = H

local ADDON_VERSION = GetAddOnMetadata("Herald", "Version") or "?"
local TAG = "|cff33ff99Herald|r"

local format, lower, strsub = string.format, string.lower, string.sub

local function Log(msg) DEFAULT_CHAT_FRAME:AddMessage(TAG .. " " .. msg) end
local function Print(msg) Log(msg) end
H.Print = Print

local function CopyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            CopyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

---------------------------------------------------------------------------
-- Data: major cooldowns per class, ["Spell Name"] = { "self" | "target", spellID }
---------------------------------------------------------------------------
-- "target" spells are cast on a player (Innervate, the hands, Earth Shield,
-- ...), so the whisper goes to whoever received them. The name is the source
-- of truth: the spellID is only used for the icon and the stock tooltip, and
-- an entry whose ID resolves to a different name is skipped at load. `off`
-- marks noisy spells that start unticked. Ranks share the base name in the
-- combat log, which is why matching falls back to spell name.

local CATALOG = {
    DEATHKNIGHT = {
        ["Army of the Dead"] = { "self", 42650 },
        ["Summon Gargoyle"] = { "self", 49206 },
        ["Dancing Rune Weapon"] = { "self", 49028 },
        ["Vampiric Blood"] = { "self", 55233 },
        ["Lichborne"] = { "self", 49039 },
        ["Icebound Fortitude"] = { "self", 48792 },
        ["Anti-Magic Shell"] = { "self", 48707 },
        ["Anti-Magic Zone"] = { "self", 51052 },
        ["Unbreakable Armor"] = { "self", 51271 },
        ["Death Pact"] = { "self", 48743 },
        ["Hysteria"] = { "target", 49016 },
        ["Dark Command"] = { "self", 56222, off = true },
        ["Bone Shield"] = { "self", 49222 },
        ["Rune Tap"] = { "self", 48982 },
    },
    DRUID = {
        ["Innervate"] = { "target", 29166 },
        ["Rebirth"] = { "target", 20484 },
        ["Tranquility"] = { "self", 740 },
        ["Berserk"] = { "self", 50334 },
        ["Force of Nature"] = { "self", 33831 },
        ["Barkskin"] = { "self", 22812 },
        ["Survival Instincts"] = { "self", 61336 },
        ["Swiftmend"] = { "target", 18562 },
        ["Nature's Swiftness"] = { "self", 17116 },
        ["Challenging Roar"] = { "self", 5209 },
        ["Growl"] = { "target", 6795, off = true },
        ["Frenzied Regeneration"] = { "self", 22842, off = true },
    },
    HUNTER = {
        ["Bestial Wrath"] = { "self", 19574 },
        ["Rapid Fire"] = { "self", 3045 },
        ["Readiness"] = { "self", 23989 },
        ["Deterrence"] = { "self", 19263 },
        ["Feign Death"] = { "self", 5384 },
        ["Misdirection"] = { "target", 34477 },
        ["Master's Call"] = { "target", 53271 },
        ["Tranquilizing Shot"] = { "self", 19801, off = true },
        ["Disengage"] = { "self", 781, off = true },
    },
    MAGE = {
        ["Icy Veins"] = { "self", 12472 },
        ["Mirror Image"] = { "self", 55342 },
        ["Arcane Power"] = { "self", 12042 },
        ["Presence of Mind"] = { "self", 12043 },
        ["Combustion"] = { "self", 11129 },
        ["Cold Snap"] = { "self", 11958 },
        ["Ice Block"] = { "self", 45438 },
        ["Invisibility"] = { "self", 66 },
        ["Focus Magic"] = { "target", 54646 },
        ["Summon Water Elemental"] = { "self", 31687 },
        ["Spellsteal"] = { "self", 30449, off = true },
        ["Evocation"] = { "self", 12051, off = true },
        ["Ritual of Refreshment"] = { "self", 43987 },
        ["Ice Barrier"] = { "self", 43039, off = true },
        ["Blink"] = { "self", 1953, off = true },
    },
    PALADIN = {
        ["Avenging Wrath"] = { "self", 31884 },
        ["Divine Shield"] = { "self", 642 },
        ["Divine Protection"] = { "self", 498 },
        ["Hand of Protection"] = { "target", 1022 },
        ["Hand of Freedom"] = { "target", 1044 },
        ["Hand of Sacrifice"] = { "target", 6940 },
        ["Hand of Salvation"] = { "target", 1038 },
        ["Lay on Hands"] = { "target", 633 },
        ["Aura Mastery"] = { "self", 31821 },
        ["Divine Favor"] = { "self", 20216 },
        ["Divine Sacrifice"] = { "self", 64205 },
        ["Divine Intervention"] = { "target", 19752 },
        ["Divine Guardian"] = { "self", 70940 },
        ["Hand of Reckoning"] = { "self", 62124, off = true },
        ["Righteous Defense"] = { "self", 31789, off = true },
        ["Ardent Defender"] = { "self", 31850 },
    },
    PRIEST = {
        ["Power Infusion"] = { "target", 10060 },
        ["Pain Suppression"] = { "target", 33206 },
        ["Guardian Spirit"] = { "target", 47788 },
        ["Hymn of Hope"] = { "self", 64901 },
        ["Divine Hymn"] = { "self", 64843 },
        ["Shadowfiend"] = { "self", 34433 },
        ["Dispersion"] = { "self", 47585 },
        ["Fear Ward"] = { "target", 6346 },
        ["Inner Focus"] = { "self", 14751 },
        ["Lightwell"] = { "self", 724 },
        ["Desperate Prayer"] = { "self", 19236 },
        ["Mass Dispel"] = { "self", 32375 },
        ["Fade"] = { "self", 586, off = true },
        ["Psychic Scream"] = { "self", 10890, off = true },
    },
    ROGUE = {
        ["Adrenaline Rush"] = { "self", 13750 },
        ["Blade Flurry"] = { "self", 13877 },
        ["Killing Spree"] = { "self", 51690 },
        ["Shadow Dance"] = { "self", 51713 },
        ["Cold Blood"] = { "self", 14177 },
        ["Preparation"] = { "self", 14185 },
        ["Cloak of Shadows"] = { "self", 31224 },
        ["Evasion"] = { "self", 5277 },
        ["Sprint"] = { "self", 2983 },
        ["Vanish"] = { "self", 1856 },
        ["Tricks of the Trade"] = { "target", 57934 },
        ["Hunger for Blood"] = { "self", 51662 },
        ["Feint"] = { "self", 48659, off = true },
        ["Dismantle"] = { "target", 51722, off = true },
    },
    SHAMAN = {
        ["Bloodlust"] = { "self", 2825 },
        ["Heroism"] = { "self", 32182 },
        ["Elemental Mastery"] = { "self", 16166 },
        ["Nature's Swiftness"] = { "self", 16188 },
        ["Mana Tide Totem"] = { "self", 16190 },
        ["Earth Shield"] = { "target", 974 },
        ["Feral Spirit"] = { "self", 51533 },
        ["Shamanistic Rage"] = { "self", 30823 },
        ["Tremor Totem"] = { "self", 8143 },
        ["Grounding Totem"] = { "self", 8177 },
        ["Astral Shift"] = { "self", 51474 },
        ["Earth Elemental Totem"] = { "self", 2062 },
    },
    WARLOCK = {
        ["Summon Infernal"] = { "self", 1122 },
        ["Summon Doomguard"] = { "self", 18540 },
        ["Metamorphosis"] = { "self", 47241 },
        ["Fel Domination"] = { "self", 18708 },
        ["Death Coil"] = { "self", 6789 },
        ["Demonic Circle: Teleport"] = { "self", 48020 },
        ["Soulstone Resurrection"] = { "target", 47883 },
        ["Ritual of Summoning"] = { "self", 698 },
        ["Ritual of Souls"] = { "self", 29893 },
        ["Soulshatter"] = { "self", 29858, off = true },
        ["Shadow Ward"] = { "self", 47891, off = true },
        ["Howl of Terror"] = { "self", 17928, off = true },
    },
    WARRIOR = {
        ["Recklessness"] = { "self", 1719 },
        ["Retaliation"] = { "self", 20230 },
        ["Shield Wall"] = { "self", 871 },
        ["Last Stand"] = { "self", 12975 },
        ["Bladestorm"] = { "self", 46924 },
        ["Death Wish"] = { "self", 12292 },
        ["Enraged Regeneration"] = { "self", 55694 },
        ["Shattering Throw"] = { "self", 64382 },
        ["Intervene"] = { "target", 3411 },
        ["Vigilance"] = { "target", 50720 },
        ["Challenging Shout"] = { "self", 1161 },
        ["Spell Reflection"] = { "self", 23920 },
        ["Berserker Rage"] = { "self", 18499 },
        ["Sweeping Strikes"] = { "self", 12328 },
        ["Taunt"] = { "self", 355, off = true },
        ["Mocking Blow"] = { "self", 694, off = true },
        ["Shield Block"] = { "self", 2565, off = true },
        ["Disarm"] = { "target", 676 },
        ["Intimidating Shout"] = { "self", 5246, off = true },
    },
}

-- noisy or niche spells: in the list, but off until you tick them
local CLASS_ORDER = { "DEATHKNIGHT", "DRUID", "HUNTER", "MAGE", "PALADIN",
                      "PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR" }

H.CATALOG, H.CLASS_ORDER = CATALOG, CLASS_ORDER

-- reverse lookup: spellID -> class
H.SPELL_CLASS = {}
for class, spells in pairs(CATALOG) do
    for _, v in pairs(spells) do
        H.SPELL_CLASS[v[2]] = class
    end
end

---------------------------------------------------------------------------
-- Saved variables
---------------------------------------------------------------------------
local defaults = {
    enabled    = true,
    channel    = "SELF",   -- SELF|AUTO|RAID|PARTY|INSTANCE|SAY|YELL|GUILD|OFF
    whisper    = true,     -- whisper the player a targeted cooldown lands on
    watchGroup = true,     -- also announce your group members' cooldowns
    groupWhisper = true,   -- ...and whisper their targets "(from Name)"
    onlyGrouped= true,     -- AUTO channel: stay quiet while solo
    cooldown   = 2,        -- seconds before the same spell may announce again
    spells     = {},       -- [spellID] = { mode, enabled, name }
}

local function PlayerGUID()
    if not H.playerGUID then H.playerGUID = UnitGUID("player") end
    return H.playerGUID
end

-- name of the party/raid member with this GUID, or nil if it is not one of us
local function GroupMemberName(guid)
    if not guid then return nil end

    local raid = GetNumRaidMembers()
    if raid > 0 then
        for i = 1, raid do
            if UnitGUID("raid" .. i) == guid then return UnitName("raid" .. i) end
        end
    else
        for i = 1, GetNumPartyMembers() do
            if UnitGUID("party" .. i) == guid then return UnitName("party" .. i) end
        end
    end
    return nil
end

-- the names above are English; only enUS/enGB clients can check them
local CAN_VERIFY = (GetLocale() == "enUS" or GetLocale() == "enGB")

local function SeedSpells()
    local known, bad = {}, {}
    for _, class in ipairs(CLASS_ORDER) do
        for name, v in pairs(CATALOG[class]) do
            local mode, id = v[1], v[2]
            local actual = GetSpellInfo(id)
            if not actual or (CAN_VERIFY and actual ~= name) then
                bad[#bad + 1] = name
            else
                known[id] = true
                local e = HeraldDB.spells[id]
                if not e then
                    HeraldDB.spells[id] = { mode = mode, enabled = not v.off }
                else
                    e.mode = mode
                end
            end
        end
    end

    -- drop anything not in the catalog (e.g. custom spells from older versions)
    for id in pairs(HeraldDB.spells) do
        if not known[id] then HeraldDB.spells[id] = nil end
    end

    if #bad > 0 then
        table.sort(bad)
        Print("skipped (ID does not match name): " .. table.concat(bad, ", "))
    end
end

-- localised name -> class -> spellID, for rank casts; classes share some names
local nameIndex = {}

local function RebuildIndex()
    wipe(nameIndex)
    for id, e in pairs(HeraldDB.spells) do
        local name = GetSpellInfo(id) or e.name
        if name then
            e.name = name
            nameIndex[name] = nameIndex[name] or {}
            nameIndex[name][H.SPELL_CLASS[id]] = id
        end
    end
end
H.RebuildIndex = RebuildIndex

---------------------------------------------------------------------------
-- Channels and messages
---------------------------------------------------------------------------
local CHANNELS = {
    { key = "SELF",     short = "Self",     label = "Self (your chat frame only)" },
    { key = "AUTO",     short = "Auto",     label = "Auto (raid, party, then say when solo)" },
    { key = "RAID",     short = "Raid",     label = "Raid" },
    { key = "PARTY",    short = "Party",    label = "Party" },
    { key = "INSTANCE", short = "Instance", label = "Instance group" },
    { key = "SAY",      short = "Say",      label = "Say" },
    { key = "YELL",     short = "Yell",     label = "Yell" },
    { key = "GUILD",    short = "Guild",    label = "Guild" },
    { key = "OFF",      short = "Off",      label = "Off (never announce)" },
}
H.CHANNELS = CHANNELS

local CHANNEL_SEND = {
    RAID = "RAID", PARTY = "PARTY", INSTANCE = "INSTANCE_CHAT",
    SAY = "SAY", YELL = "YELL", GUILD = "GUILD",
}

local function InGroup()
    return GetNumRaidMembers() > 0 or GetNumPartyMembers() > 0
end

local function ChannelAvailable(ch)
    if ch == "RAID" then return GetNumRaidMembers() > 0 end
    if ch == "PARTY" then return GetNumPartyMembers() > 0 end
    if ch == "INSTANCE" then return InGroup() end
    if ch == "GUILD" then return IsInGuild() end
    return true -- SAY, YELL
end

-- the channel token to send to, or nil when announcements are off/unavailable
local function ResolveChannel()
    local db = HeraldDB
    if not db or not db.enabled then return nil end
    local ch = db.channel or "SELF"
    if ch == "OFF" then return nil end
    if ch == "SELF" then return "SELF" end

    if ch == "AUTO" then
        if GetNumRaidMembers() > 0 then return CHANNEL_SEND.RAID end
        if GetNumPartyMembers() > 0 then return CHANNEL_SEND.PARTY end
        if db.onlyGrouped then return nil end
        return CHANNEL_SEND.SAY
    end

    if not ChannelAvailable(ch) then return nil end
    return CHANNEL_SEND[ch]
end

-- Write one line either to the local chat frame or to a chat channel.
local function Output(msg)
    local channel = ResolveChannel()
    if not channel then return false end

    if channel == "SELF" then
        DEFAULT_CHAT_FRAME:AddMessage(TAG .. " " .. msg)
    else
        SendChatMessage(msg, channel)
    end
    return true
end

-- "Me: Spell", "Me -> Target: Spell", "Tank: Spell" or "Tank -> Target: Spell"
local function Announce(spellName, targetName, sourceName)
    sourceName = sourceName or UnitName("player") or "?"
    local msg
    if targetName then
        msg = sourceName .. " -> " .. targetName .. ": " .. spellName
    else
        msg = sourceName .. ": " .. spellName
    end
    return Output(msg)
end

-- English race tokens -> faction, same table Shush uses
local RACE_FACTION = {
    Human = "Alliance", Dwarf = "Alliance", NightElf = "Alliance",
    Gnome = "Alliance", Draenei = "Alliance",
    Orc = "Horde", Scourge = "Horde", Tauren = "Horde",
    Troll = "Horde", BloodElf = "Horde",
}

local function SameFaction(guid)
    if not guid or not GetPlayerInfoByGUID then return true end
    local _, _, _, race = GetPlayerInfoByGUID(guid)
    local faction = race and RACE_FACTION[race]
    return (not faction) or faction == UnitFactionGroup("player")
end

local function WhisperTarget(spellName, targetName, targetGUID, sourceName, entry)
    if not targetName or targetName == UnitName("player") then return end
    -- 3.3.5 GUIDs are hex ("0x06..."); creatures, pets and vehicles all start 0xF
    if not targetGUID or strupper(strsub(targetGUID, 1, 3)) == "0XF" then return end
    if targetName == sourceName then return end -- buffed themselves, nothing to report
    if not SameFaction(targetGUID) then return end

    -- spells muted with ctrl-click in the options window are announced only
    if entry and entry.noWhisper then return end

    if sourceName == UnitName("player") then
        if not HeraldDB.whisper then return end
        SendChatMessage(spellName .. " on you!", "WHISPER", nil, targetName)
    else
        if not HeraldDB.groupWhisper then return end
        SendChatMessage(spellName .. " on you (from " .. sourceName .. ")!", "WHISPER", nil, targetName)
    end
end

---------------------------------------------------------------------------
-- Combat log
---------------------------------------------------------------------------
local lastSpell = {} -- [spellID .. "|" .. destGUID] = GetTime()

local function OnCombatLog(_, subevent, srcGUID, _, _, destGUID, destName, _, spellID, spellName)
    if subevent ~= "SPELL_CAST_SUCCESS" or not HeraldDB.enabled then return end

    local entry = HeraldDB.spells[spellID]
    if not entry and spellName then
        local byClass = nameIndex[spellName]
        -- creature GUIDs start 0xF and have no player class
        if byClass and srcGUID and strupper(strsub(srcGUID, 1, 3)) ~= "0XF" then
            local _, class = GetPlayerInfoByGUID(srcGUID)
            local id = class and byClass[class]
            entry = id and HeraldDB.spells[id]
        end
    end
    if not entry or not entry.enabled then return end

    -- ourselves always; group members only when enabled. The roster scan runs
    -- after the spell match, so unrelated combat-log traffic costs nothing.
    local sourceName
    if srcGUID == PlayerGUID() then
        sourceName = UnitName("player")
    elseif HeraldDB.watchGroup then
        sourceName = GroupMemberName(srcGUID)
    end
    if not sourceName then return end

    -- rank casts share a name but not an ID; key the throttle on source,
    -- spell and destination so two different casts both fire
    local key = tostring(spellID) .. "|" .. (srcGUID or "") .. "|" .. (destGUID or "")
    local now = GetTime()
    local wait = HeraldDB.cooldown or 2
    if lastSpell[key] and now - lastSpell[key] < wait then return end
    lastSpell[key] = now

    local name = GetSpellInfo(spellID) or entry.name or spellName or tostring(spellID)

    local targetName, targetGUID
    if entry.mode == "target" and destGUID ~= srcGUID then
        targetName, targetGUID = destName, destGUID
    end

    Announce(name, targetName, sourceName)
    if targetName then
        WhisperTarget(name, targetName, targetGUID, sourceName, entry)
    end
end

---------------------------------------------------------------------------
-- Spell lookup
---------------------------------------------------------------------------
local function FindSpell(term)
    if not term or term == "" then return nil end

    local id = tonumber(term)
    if id and HeraldDB.spells[id] then return id end

    id = GetSpellInfo(term)
    if id and HeraldDB.spells[id] then return id end

    local want, partial = lower(term), nil
    for i, e in pairs(HeraldDB.spells) do
        if e.name then
            local n = lower(e.name)
            if n == want then return i end
            if not partial and n:find(want, 1, true) then partial = i end
        end
    end
    return partial
end
H.FindSpell = FindSpell

---------------------------------------------------------------------------
-- Import and export
---------------------------------------------------------------------------
-- base64 of "Herald1;enabled=1;...;channel=SELF;<spellID>=<0|1>[m];...;end"
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local FLAGS = { "enabled", "whisper", "watchGroup", "groupWhisper", "onlyGrouped" }

local function Encode(data)
    local out = {}
    for i = 1, #data, 3 do
        local a, b, c = data:byte(i, i + 2)
        local n = a * 65536 + (b or 0) * 256 + (c or 0)
        for j = 1, 4 do
            local d = math.floor(n / 64 ^ (4 - j)) % 64 + 1
            out[#out + 1] = j <= (c and 4 or b and 3 or 2) and B64:sub(d, d) or "="
        end
    end
    return table.concat(out)
end

-- nil when the text is not base64
local function Decode(text)
    if #text % 4 ~= 0 or not text:match("^[%w+/]*=?=?$") then return nil end
    local out, n, bits = {}, 0, 0
    for ch in text:gmatch("[^=]") do
        n = n * 64 + B64:find(ch, 1, true) - 1
        bits = bits + 6
        if bits >= 8 then
            bits = bits - 8
            out[#out + 1] = string.char(math.floor(n / 2 ^ bits))
            n = n % 2 ^ bits
        end
    end
    return table.concat(out)
end

function H.Export()
    local parts = { "Herald1" }
    for _, key in ipairs(FLAGS) do
        parts[#parts + 1] = key .. "=" .. (HeraldDB[key] and 1 or 0)
    end
    parts[#parts + 1] = "channel=" .. HeraldDB.channel
    for id, e in pairs(HeraldDB.spells) do
        parts[#parts + 1] = id .. "=" .. (e.enabled and 1 or 0) .. (e.noWhisper and "m" or "")
    end
    parts[#parts + 1] = "end"
    return Encode(table.concat(parts, ";"))
end

-- the string comes from another player: it is only ever matched, never run, and
-- unknown keys, spells and values are ignored
function H.Import(text)
    local data = Decode(((text or ""):gsub("%s", "")))
    local body = data and data:match("^Herald1(;.*;)end$") -- "end" catches a cut-off paste
    if not body then
        Print("Import failed: not a complete Herald export string.")
        return false
    end

    local values = {}
    for k, v in body:gmatch("([^;=]+)=([^;]*)") do values[k] = v end

    for _, key in ipairs(FLAGS) do
        if values[key] == "1" or values[key] == "0" then HeraldDB[key] = values[key] == "1" end
    end
    for _, c in ipairs(CHANNELS) do
        if c.key == values.channel then HeraldDB.channel = c.key end
    end
    for id, e in pairs(HeraldDB.spells) do
        local on, muted = (values[tostring(id)] or ""):match("^([01])(m?)$")
        if on then
            e.enabled = on == "1"
            e.noWhisper = muted == "m" or nil
        end
    end

    Print("Settings imported.")
    if H.Refresh then H.Refresh(true) end
    return true
end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local function SetChannel(key)
    key = (key or ""):upper()
    for _, c in ipairs(CHANNELS) do
        if c.key == key then
            HeraldDB.channel = key
            Print("Announce channel: " .. c.label)
            if H.Refresh then H.Refresh(true) end
            return true
        end
    end
    return false
end
H.SetChannel = SetChannel

local function BoolArg(s)
    s = lower(s or "")
    if s == "on" or s == "1" or s == "true" then return true end
    if s == "off" or s == "0" or s == "false" then return false end
end

local function ListSpells()
    local names = {}
    for _, e in pairs(HeraldDB.spells) do
        if e.enabled and e.name then
            names[#names + 1] = e.name .. (e.mode == "target" and " |cff888888(target)|r" or "")
        end
    end
    if #names == 0 then
        Print("No spells enabled.")
        return
    end
    table.sort(names)
    Print(#names .. " enabled:")
    for i = 1, #names do
        Print("  " .. names[i])
    end
end

local function Test(term)
    local name = "Herald test"
    if term and term ~= "" then
        local id = FindSpell(term) or GetSpellInfo(term)
        if id then name = GetSpellInfo(id) or name end
    end

    if Output((UnitName("player") or "?") .. ": " .. name) then
        Print("Test announcement sent.")
    else
        Print("No channel available - check /herald status and your group.")
    end
end

local function Status()
    local on, total = 0, 0
    for _, e in pairs(HeraldDB.spells) do
        total = total + 1
        if e.enabled then on = on + 1 end
    end
    local note = ""
    local ch = HeraldDB.channel
    if ch ~= "AUTO" and ch ~= "OFF" and not ChannelAvailable(ch) then
        note = " (unavailable right now)"
    end

    Print(format("v%s %s; channel: %s%s; whisper: %s; group: %s (whisper %s); auto groups only: %s; %d/%d spells on",
        ADDON_VERSION,
        HeraldDB.enabled and "|cff40ff40enabled|r" or "|cffff4040disabled|r",
        ch, note,
        HeraldDB.whisper and "on" or "off",
        HeraldDB.watchGroup and "watched" or "ignored",
        HeraldDB.groupWhisper and "on" or "off",
        HeraldDB.onlyGrouped and "yes" or "no",
        on, total))
end

local function Reset()
    wipe(HeraldDB)
    CopyDefaults(defaults, HeraldDB)
    SeedSpells()
    RebuildIndex()
    Print("Reset to defaults.")
    if H.Refresh then H.Refresh(true) end
end
H.Reset = Reset

local function Parse(input)
    local cmd, rest = (input or ""):match("^(%S*)%s*(.-)$")
    rest = rest:match("^%s*(.-)%s*$") or rest
    return lower(cmd), rest
end

SLASH_HERALD1 = "/herald"
SLASH_HERALD2 = "/hld"
SlashCmdList["HERALD"] = function(input)
    local cmd, rest = Parse(input)

    if cmd == "" then
        if H.Toggle then
            H.Toggle()
        else
            Status()
        end

    elseif cmd == "on" or cmd == "off" then
        HeraldDB.enabled = (cmd == "on")
        Print(HeraldDB.enabled and "Enabled." or "Disabled.")
        if H.Refresh then H.Refresh(true) end

    elseif cmd == "toggle" then
        HeraldDB.enabled = not HeraldDB.enabled
        Print(HeraldDB.enabled and "Enabled." or "Disabled.")
        if H.Refresh then H.Refresh(true) end

    elseif cmd == "channel" then
        if not SetChannel(rest) then
            Print("Channels: auto, raid, party, instance, say, yell, guild, off")
        end

    elseif cmd == "whisper" then
        local v = BoolArg(rest)
        if v == nil then
            Print("Usage: /herald whisper on|off")
        else
            HeraldDB.whisper = v
            Print("Target whisper: " .. (v and "on" or "off") .. ".")
            if H.Refresh then H.Refresh(true) end
        end

    elseif cmd == "grouped" then
        local v = BoolArg(rest)
        if v == nil then
            Print("Usage: /herald grouped on|off")
        else
            HeraldDB.onlyGrouped = v
            Print("Auto channel grouped only: " .. (v and "on" or "off") .. ".")
            if H.Refresh then H.Refresh(true) end
        end

    elseif cmd == "group" then
        local v = BoolArg(rest)
        if v == nil then
            Print("Usage: /herald group on|off")
        else
            HeraldDB.watchGroup = v
            Print("Watch group casts: " .. (v and "on" or "off") .. ".")
            if H.Refresh then H.Refresh(true) end
        end

    elseif cmd == "groupwhisper" then
        local v = BoolArg(rest)
        if v == nil then
            Print("Usage: /herald groupwhisper on|off")
        else
            HeraldDB.groupWhisper = v
            Print("Whisper group targets: " .. (v and "on" or "off") .. ".")
            if H.Refresh then H.Refresh(true) end
        end

    elseif cmd == "list" then
        ListSpells()

    elseif cmd == "test" then
        Test(rest)

    elseif cmd == "reset" then
        Reset()

    elseif cmd == "status" then
        Status()

    else
        Print("Commands: /herald, on|off, channel, whisper, grouped, group, groupwhisper, list, test, reset, status")
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
frame:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if select(1, ...) ~= addonName then return end

        HeraldDB = HeraldDB or {}
        CopyDefaults(defaults, HeraldDB)
        SeedSpells()
        RebuildIndex()

        Log("v" .. ADDON_VERSION .. " loaded. Type |cffffff00/herald|r to set it up.")

    elseif event == "PLAYER_LOGIN" then
        if HeraldDB then RebuildIndex() end

    elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
        if HeraldDB then OnCombatLog(...) end
    end
end)
