-- Zyrumi's Libram: class quest checklist
-- Every paladin class quest chain for your faction (and race, where the
-- chain differs), with what is done, what is next and who gives it.
-- Everything ticks itself off: the game tells addons which quests you have
-- completed, and which spells (Redemption, your mounts) you know.
-- The data is in QuestData.lua.

local ADDON_NAME, root = ...

local ClassQuests = {}
root.ClassQuests = ClassQuests

local Safe = root.Safe

local function Completed(id)
    local fn = (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or IsQuestFlaggedCompleted
    return Safe(fn, id) == true
end

local function InLog(id)
    local fn = C_QuestLog and C_QuestLog.GetLogIndexForQuestID
    local index = Safe(fn, id)
    return type(index) == "number" and index > 0
end

local function QuestName(step)
    local fn = C_QuestLog and C_QuestLog.GetTitleForQuestID
    local title = Safe(fn, step.ids[1])
    return type(title) == "string" and title ~= "" and title or step.name
end

local function ZoneName(zone)
    if not zone then
        return nil
    end
    local fn = C_Map and C_Map.GetAreaInfo
    local name = Safe(fn, zone)
    return type(name) == "string" and name ~= "" and name or nil
end

-- "Duthorian Rall, Stormwind City 50.5, 47.5"
function ClassQuests.Where(step)
    if not step.giver then
        return nil
    end
    local zone = ZoneName(step.zone)
    if zone and step.x then
        return ("%s, %s %.1f, %.1f"):format(step.giver, zone, step.x, step.y)
    elseif zone then
        return ("%s, %s"):format(step.giver, zone)
    end
    return step.giver
end

-- Map pins. The data has area IDs; the world map wants its own map IDs.
-- These are the usual ones, checked against the map's name when used; if a
-- client numbers its maps differently, the zone is found by name instead.
local UIMAP = {
    [1] = 1426, [11] = 1437, [12] = 1429, [15] = 1445, [28] = 1422, [38] = 1432, [40] = 1436,
    [85] = 1420, [130] = 1421, [139] = 1423, [148] = 1439, [267] = 1424, [331] = 1440,
    [361] = 1448, [405] = 1443, [1497] = 1458, [1519] = 1453, [1537] = 1455, [1637] = 1454,
}
local mapCache = {}

local function MapName(id)
    local info = Safe(C_Map and C_Map.GetMapInfo, id)
    return type(info) == "table" and info.name or nil
end

local function FindMapByName(name, parent, depth)
    local kids = Safe(C_Map and C_Map.GetMapChildrenInfo, parent)
    if type(kids) ~= "table" then
        return nil
    end
    for _, info in ipairs(kids) do
        if info.name == name then
            return info.mapID
        end
    end
    if depth > 0 then
        for _, info in ipairs(kids) do
            local found = FindMapByName(name, info.mapID, depth - 1)
            if found then
                return found
            end
        end
    end
    return nil
end

local function MapFor(zone)
    if mapCache[zone] ~= nil then
        return mapCache[zone] or nil
    end
    local name = ZoneName(zone)
    local id = UIMAP[zone]
    if id and name and MapName(id) ~= name then
        id = nil
    end
    if not id and name then
        id = FindMapByName(name, 947, 2) -- Azeroth, its continents, their zones
    end
    mapCache[zone] = id or false
    return id
end

-- Puts a pin where a step starts: the game's own map pin (with the arrow on
-- screen), and a TomTom arrow too when TomTom is installed.
function ClassQuests.PinStep(step)
    local where = ClassQuests.Where(step) or QuestName(step)
    local mapID = step.x and MapFor(step.zone)
    if not mapID then
        if step.giver then
            root.Print(("no map spot for \"%s\": it starts with %s."):format(QuestName(step), where))
        elseif step.item then
            root.Print(("no map spot for \"%s\": it starts from an item, %s. %s"):format(QuestName(step),
                step.item, step.note or ""))
        else
            root.Print(("no map spot for \"%s\": you get it when you finish the step before."):format(QuestName(step)))
        end
        return false
    end
    local x, y = step.x / 100, step.y / 100
    local pinned = pcall(function()
        if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(mapID) then
            error("no pins on this map")
        end
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(mapID, x, y))
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
            C_SuperTrack.SetSuperTrackedUserWaypoint(true)
        end
    end)
    if TomTom and TomTom.AddWaypoint then
        local ok = pcall(TomTom.AddWaypoint, TomTom, mapID, x, y, { title = step.giver, from = root.TITLE })
        pinned = pinned or ok
    end
    if pinned then
        root.Print("map pin set: " .. where .. ".")
    else
        root.Print("this client won't take a map pin there. Head to " .. where .. ".")
    end
    return pinned
end

local function StepDone(step)
    for _, id in ipairs(step.ids) do
        if Completed(id) then
            return true
        end
    end
    return false
end

local function StepInLog(step)
    for _, id in ipairs(step.ids) do
        if InLog(id) then
            return true
        end
    end
    return false
end

-- Race ID (third result of UnitRace) and race name, or nil.
-- (Safe passes on two results only, so this calls pcall itself.)
-- Remembered once read: in combat the game can hide them from addons.
local knownRaceID, knownRaceName, knownFaction
local function RaceInfo()
    local ok, name, _, raceID = pcall(UnitRace, "player")
    if ok and not root.IsSecret(raceID) and type(raceID) == "number" and raceID >= 1 then
        knownRaceID = raceID
        if type(name) == "string" and not root.IsSecret(name) then
            knownRaceName = name
        end
    end
    return knownRaceID, knownRaceName
end

local function RaceBit()
    local raceID = RaceInfo()
    return raceID and 2 ^ (raceID - 1) or nil
end

-- The faction as "Alliance" or "Horde". If the game won't say, the race
-- tells (classic races only).
local RACE_FACTION = { [1] = "Alliance", [3] = "Alliance", [4] = "Alliance", [7] = "Alliance",
    [2] = "Horde", [5] = "Horde", [6] = "Horde", [8] = "Horde" }
local function Faction()
    local f = Safe(UnitFactionGroup, "player")
    if type(f) == "string" then
        f = f:lower()
        if f == "alliance" then
            knownFaction = "Alliance"
        elseif f == "horde" then
            knownFaction = "Horde"
        end
    end
    return knownFaction or RACE_FACTION[RaceInfo() or 0]
end

-- The milestones for this character, in level order.
function ClassQuests.Mine()
    local faction = Faction()
    local bit = RaceBit()
    local out = {}
    for _, m in ipairs(root.QUEST_DATA or {}) do
        local raceOk = not m.races or not bit or math.floor(m.races / bit) % 2 == 1
        if m.faction == faction and raceOk then
            out[#out + 1] = m
        end
    end
    return out
end

-- What the checklist read, for when it comes up empty.
function ClassQuests.Diagnose()
    local raw = Safe(UnitFactionGroup, "player")
    local raceID, raceName = RaceInfo()
    return ("faction %s (game says %s), race %s (id %s), class %s, %d chains loaded"):format(
        tostring(Faction()), tostring(raw), tostring(raceName), tostring(raceID),
        tostring(root.PlayerClass()), #(root.QUEST_DATA or {}))
end

-- How a milestone stands: { state, next, nextIndex, inLog, doneCount }
-- state: "done", "progress" (begun), "locked" (another chain first, in needs),
-- "ready" (your level is high enough) or "later".
function ClassQuests.Status(m, level)
    level = level or Safe(UnitLevel, "player") or 1
    -- A later step done means the earlier ones are done too (some can't be
    -- seen as completed, like breadcrumbs from another trainer).
    local lastDone = 0
    for i, step in ipairs(m.steps) do
        if StepDone(step) then
            lastDone = i
        end
    end
    local spellKnown = false
    for _, id in ipairs(type(m.spell) == "table" and m.spell or { m.spell }) do
        if root.IsPlayerSpell(id) then
            spellKnown = true
        end
    end
    if lastDone == #m.steps or spellKnown then
        return { state = "done", doneCount = #m.steps }
    end
    local nextIndex = lastDone + 1
    local step = m.steps[nextIndex]
    local inLog = StepInLog(step)
    local state
    local needs = lastDone == 0 and not inLog and m.after and ClassQuests.Needs(m)
    if lastDone > 0 or inLog then
        state = "progress"
    elseif needs then
        state = "locked"
    elseif level >= step.level then
        state = "ready"
    else
        state = "later"
    end
    return { state = state, next = step, nextIndex = nextIndex, inLog = inLog, doneCount = lastDone, needs = needs or nil }
end

-- The chain that must be done before this one is offered, while it isn't done yet.
function ClassQuests.Needs(m)
    for _, pre in ipairs(root.QUEST_DATA or {}) do
        if pre.key == m.after and pre.faction == m.faction then
            return ClassQuests.Status(pre).state ~= "done" and pre or nil
        end
    end
end

-- For a locked chain: the chain to do now (the first one in its line of
-- prerequisites that isn't locked itself) and how that one stands.
function ClassQuests.Unlocker(st)
    local chain, cst = st.needs, ClassQuests.Status(st.needs)
    while cst.state == "locked" do
        chain, cst = cst.needs, ClassQuests.Status(cst.needs)
    end
    return chain, cst
end

-------------------------------------------------------------------------------
-- Chat note when a class quest becomes available
-------------------------------------------------------------------------------

function ClassQuests.AnnounceFor(level)
    if not root.FeatureOn("quests") or root.db.questNotes == false then
        return
    end
    for _, m in ipairs(ClassQuests.Mine()) do
        local st = ClassQuests.Status(m, level)
        if st.state == "ready" and st.next and st.next.level == level then
            local where = ClassQuests.Where(st.next)
            root.Print(("class quest ready: |cfff5c542%s|r (%s). Start with \"%s\"%s. /libram quests for the list.")
                :format(m.title, m.reward, QuestName(st.next), where and (" from " .. where) or ""))
        end
    end
end

-------------------------------------------------------------------------------
-- The Libram window: the checklist (minimap button, /libram quests, key)
-------------------------------------------------------------------------------

local STATE_TEXT = {
    done = "|cff7fd17fDone|r",
    progress = "|cfff5c542In progress|r",
    ready = "|cfff5c542Ready|r",
    locked = "|cffa0a0a0Locked|r",
    later = "|cffa0a0a0Level %d|r",
}
local ROW_H = 60
local REWARD_SIZE = 34

-- The reward icons for a chain: items from the data, or the spell it teaches.
local function Rewards(m)
    local list = {}
    for _, id in ipairs(m.items or {}) do
        list[#list + 1] = { kind = "item", id = id }
    end
    if #list == 0 and m.spell then
        for _, id in ipairs(type(m.spell) == "table" and m.spell or { m.spell }) do
            local name = Safe(C_Spell and C_Spell.GetSpellName, id)
            if type(name) == "string" and name ~= "" then
                list[1] = { kind = "spell", id = id }
                break
            end
        end
    end
    return list
end

local function RewardIcon(kind, id)
    local icon
    if kind == "item" then
        icon = Safe(C_Item and C_Item.GetItemIconByID, id) or Safe(GetItemIcon, id)
        if not icon and C_Item and C_Item.RequestLoadItemDataByID then
            pcall(C_Item.RequestLoadItemDataByID, id) -- shows next time the list fills
        end
    else
        icon = Safe(C_Spell and C_Spell.GetSpellTexture, id)
    end
    return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function RewardTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if self.kind == "item" then
        GameTooltip:SetItemByID(self.id)
    else
        GameTooltip:SetSpellByID(self.id)
    end
    if self.choice then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("You pick one of these as the reward.", 0.6, 0.6, 0.6, true)
    end
    if self.kind == "item" then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Ctrl-click: Try on", 1, 1, 1)
        GameTooltip:AddLine("Shift-click: Link in chat", 1, 1, 1)
    end
    GameTooltip:Show()
end

local function RewardButton(r, i)
    local b = r.rewards[i]
    if b then
        return b
    end
    b = CreateFrame("Frame", nil, r)
    b:SetSize(REWARD_SIZE, REWARD_SIZE)
    b:EnableMouse(true)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.border = b:CreateTexture(nil, "OVERLAY")
    b.border:SetAllPoints()
    b.border:SetTexture("Interface\\Common\\WhiteIconFrame")
    b:SetScript("OnEnter", RewardTooltip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- Ctrl-click tries an item on, shift-click links it in chat (the game's own
    -- handling, like bag items). A plain click pins the chain, like the row.
    b:SetScript("OnMouseUp", function(self, button)
        if self.kind == "item" and IsModifiedClick() then
            local _, link = Safe(C_Item and C_Item.GetItemInfo, self.id)
            if type(link) == "string" then
                HandleModifiedItemClick(link)
            elseif IsModifiedClick("DRESSUP") and DressUpItemLink then
                DressUpItemLink("item:" .. self.id) -- item not cached yet
            end
            return
        end
        local onUp = r:GetScript("OnMouseUp")
        if onUp then
            onUp(r, button)
        end
    end)
    r.rewards[i] = b
    return b
end

-- Item quality colour on the icon's border (the tooltip names the quality too).
local function QualityBorder(b, kind, id)
    local quality = kind == "item" and Safe(C_Item and C_Item.GetItemQualityByID, id)
    local c = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if c then
        b.border:SetVertexColor(c.r, c.g, c.b)
        b.border:Show()
    else
        b.border:Hide()
    end
end

local Window = {}
root.Window = Window

local win, content, summary, emptyNote
local rows = {}

-- Heads-ups: what to prepare before a chain (data in QuestData heads).
-- Names come from the game; an item not cached yet shows on the next hover.
local function AreaName(id)
    local name = Safe(C_Map and C_Map.GetAreaInfo, id)
    return type(name) == "string" and name ~= "" and name or nil
end

-- Item name and whether it can be traded (no binding, or binds when equipped).
local function ItemFacts(id)
    if not (C_Item and C_Item.GetItemInfo) then
        return nil
    end
    local ok, name, _, _, _, _, _, _, _, _, _, _, _, _, bindType = pcall(C_Item.GetItemInfo, id)
    if not ok or type(name) ~= "string" or root.IsSecret(name) then
        if C_Item.RequestLoadItemDataByID then
            pcall(C_Item.RequestLoadItemDataByID, id)
        end
        return nil
    end
    return name, bindType == 0 or bindType == 2
end

-- Short label for the row, under the state.
local function HeadsTag(m)
    local h = m.heads
    if not h then
        return ""
    end
    local n = h.dungeons and #h.dungeons or 0
    if n > 0 then
        return n == 1 and "1 dungeon" or (n .. " dungeons")
    end
    return h.gather and "Gather ahead" or "Heads-up"
end

local function HeadsTooltip(m)
    local h = m.heads
    if not h then
        return
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Heads-up", 1, 0.82, 0)
    if h.dungeons then
        local names = {}
        for _, id in ipairs(h.dungeons) do
            names[#names + 1] = AreaName(id)
        end
        if #names > 0 then
            GameTooltip:AddLine(((#h.dungeons == 1 and "Dungeon: " or "Dungeons: ") .. table.concat(names, ", ")),
                0.9, 0.9, 0.9, true)
        end
    end
    if h.gather then
        GameTooltip:AddLine("Gather ahead:", 0.9, 0.9, 0.9)
        for _, g in ipairs(h.gather) do
            local name, tradeable = ItemFacts(g[1])
            if name then
                GameTooltip:AddDoubleLine("  " .. (g[2] and (g[2] .. " " .. name) or name),
                    tradeable and "AH or farm" or "farm only", 0.9, 0.9, 0.9, 0.6, 0.6, 0.6)
            else
                GameTooltip:AddLine("  (loading item names, hover again)", 0.6, 0.6, 0.6)
                break
            end
        end
    end
    for _, note in ipairs(h.notes or {}) do
        GameTooltip:AddLine(note, 0.9, 0.9, 0.9, true)
    end
end

-- Hovering a chain lists all its steps.
local function RowTooltip(self)
    local m = self.milestone
    if not m then
        return
    end
    local st = ClassQuests.Status(m)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(m.title, 1, 1, 1)
    GameTooltip:AddLine(m.reward, 0.8, 0.8, 0.8, true)
    for i, step in ipairs(m.steps) do
        local mark
        if st.state == "done" or i <= st.doneCount then
            mark = "|cff7fd17fdone|r"
        elseif i == st.nextIndex then
            mark = "|cfff5c542next|r"
        elseif (Safe(UnitLevel, "player") or 1) < step.level then
            mark = "|cffa0a0a0from level " .. step.level .. "|r"
        else
            mark = ""
        end
        GameTooltip:AddDoubleLine(("%d. %s"):format(i, QuestName(step)), mark, 1, 1, 1)
        if step.note and st.state ~= "done" and i > st.doneCount then
            GameTooltip:AddLine("    " .. step.note, 0.7, 0.7, 0.7, true)
        end
    end
    if m.side then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Also part of it:", 0.8, 0.8, 0.8)
        for _, sq in ipairs(m.side) do
            GameTooltip:AddDoubleLine(QuestName(sq), StepDone(sq) and "|cff7fd17fdone|r" or "", 1, 1, 1)
        end
    end
    if st.state ~= "done" then
        HeadsTooltip(m)
    end
    if st.state == "locked" then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(("Offered once you finish %s."):format(st.needs.title), 0.8, 0.8, 0.8, true)
        GameTooltip:AddLine(("Left-click: Map pin for %s"):format(ClassQuests.Unlocker(st).title), 1, 1, 1, true)
    elseif st.state ~= "done" then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Left-click: Map pin for the next step", 1, 1, 1, true)
    end
    GameTooltip:Show()
end

local function Row(i)
    local r = rows[i]
    if r then
        return r
    end
    r = CreateFrame("Frame", nil, content)
    r:SetHeight(ROW_H - 4)
    r:SetPoint("TOPLEFT", 4, -(i - 1) * ROW_H)
    r:SetPoint("RIGHT", content, "RIGHT", -4, 0)
    r:EnableMouse(true)
    r:SetScript("OnEnter", RowTooltip)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnMouseUp", function(self, button)
        if button ~= "LeftButton" or not self.milestone then
            return
        end
        local st = ClassQuests.Status(self.milestone)
        if st.state == "done" then
            root.Print(("\"%s\" is done."):format(self.milestone.title))
        elseif st.state == "locked" then
            local _, ust = ClassQuests.Unlocker(st)
            ClassQuests.PinStep(ust.next)
        else
            ClassQuests.PinStep(st.next)
        end
    end)
    r.rewards = {}
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.04 or 0.08)
    r.state = r:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    r.state:SetPoint("TOPLEFT", 8, -6)
    r.state:SetWidth(92)
    r.tag = r:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    r.tag:SetPoint("TOPLEFT", 8, -23)
    r.tag:SetWidth(92)
    r.tag:SetJustifyH("LEFT")
    r.state:SetJustifyH("LEFT")
    r.title = r:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    r.title:SetPoint("TOPLEFT", 104, -6)
    r.title:SetPoint("RIGHT", -8, 0)
    r.title:SetJustifyH("LEFT")
    r.line1 = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    r.line1:SetPoint("TOPLEFT", 104, -23)
    r.line1:SetPoint("RIGHT", -8, 0)
    r.line1:SetJustifyH("LEFT")
    r.line2 = r:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    r.line2:SetPoint("TOPLEFT", 104, -38)
    r.line2:SetPoint("RIGHT", -8, 0)
    r.line2:SetJustifyH("LEFT")
    r.line2:SetWordWrap(false)
    rows[i] = r
    return r
end

function Window.Fill()
    if not win then
        return
    end
    local list = ClassQuests.Mine()
    local level = Safe(UnitLevel, "player") or 1
    local done = 0
    for i, m in ipairs(list) do
        local r = Row(i)
        r.milestone = m
        local st = ClassQuests.Status(m, level)
        if st.state == "done" then
            done = done + 1
        end
        local first = m.steps[1]
        r.state:SetText(st.state == "later" and STATE_TEXT.later:format(st.next.level) or STATE_TEXT[st.state])
        r.tag:SetText(st.state == "done" and "" or HeadsTag(m))
        local rewards = Rewards(m)
        for k, rw in ipairs(rewards) do
            local b = RewardButton(r, k)
            -- In order, left to right, ending at the row's right edge.
            b:SetPoint("RIGHT", r, "RIGHT", -8 - (#rewards - k) * (REWARD_SIZE + 6), 0)
            b.kind, b.id, b.choice = rw.kind, rw.id, m.choice and #rewards > 1
            b.icon:SetTexture(RewardIcon(rw.kind, rw.id))
            QualityBorder(b, rw.kind, rw.id)
            b:Show()
        end
        for k = #rewards + 1, #r.rewards do
            r.rewards[k]:Hide()
        end
        local right = -8 - #rewards * (REWARD_SIZE + 6)
        for _, fs in ipairs({ r.title, r.line1, r.line2 }) do
            fs:SetPoint("RIGHT", r, "RIGHT", right, 0)
        end
        if #rewards > 0 then
            local label = m.choice and #rewards > 1 and ", pick one" or ""
            r.title:SetText(("%s  |cffa0a0a0from level %d%s|r"):format(m.title, m.level, label))
        else
            r.title:SetText(("%s  |cffa0a0a0from level %d, %s|r"):format(m.title, m.level, m.reward))
        end
        if st.state == "done" then
            r.line1:SetText(#m.steps == 1 and "All steps done."
                or ("All %d steps done."):format(#m.steps))
            r.line2:SetText("")
        else
            local where = ClassQuests.Where(st.next)
            if st.state == "locked" then
                r.line1:SetText(("Offered once you finish %s."):format(st.needs.title))
            else
                r.line1:SetText(("Step %d of %d: %s%s"):format(st.nextIndex, #m.steps, QuestName(st.next),
                    st.inLog and " (in your quest log)" or ""))
            end
            if st.doneCount == 0 and first.giver then
                r.line2:SetText("Starts with " .. (ClassQuests.Where(first) or first.giver))
            elseif where then
                r.line2:SetText("From " .. where)
            elseif st.next.item then
                r.line2:SetText("Starts from an item: " .. st.next.item)
            else
                r.line2:SetText("Handed out when you finish the step before.")
            end
        end
        r:SetAlpha(st.state == "done" and 0.6 or 1)
        r:Show()
    end
    for i = #list + 1, #rows do
        rows[i]:Hide()
    end
    if #list == 0 then
        if root.IsPaladin() then
            local diag = ClassQuests.Diagnose()
            emptyNote:SetText("No class quest chains matched this character. Please report this with what it read:\n\n" .. diag)
            if not Window.reported then
                Window.reported = true
                root.Print("class quests found nothing for this character: " .. diag)
            end
        else
            emptyNote:SetText("Only paladins have class quests.")
        end
    end
    emptyNote:SetShown(#list == 0)
    summary:SetText(#list > 0 and ("%d of %d chains done. Hover a chain for its steps, click it for a map pin."):format(done, #list) or "")
    content:SetHeight(math.max(120, #list * ROW_H))
end

local function SavePosition()
    local point, _, relPoint, x, y = win:GetPoint()
    if point then
        root.db.windowPos = { point, relPoint, x, y }
    end
end

local function Create()
    win = CreateFrame("Frame", "ZyrumisLibramWindow", UIParent, "BackdropTemplate")
    win:Hide()
    win:SetSize(600, 520)
    win:SetFrameStrata("HIGH")
    win:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SavePosition()
    end)
    local p = root.db.windowPos
    if type(p) == "table" and p[1] then
        win:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    else
        win:SetPoint("CENTER", 0, 40)
    end
    if UISpecialFrames then
        table.insert(UISpecialFrames, "ZyrumisLibramWindow") -- Esc closes it
    end

    local icon = win:CreateTexture(nil, "ARTWORK")
    icon:SetSize(36, 36)
    icon:SetPoint("TOPLEFT", 22, -20)
    icon:SetTexture(root.ICON)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local title = win:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -1)
    title:SetText(root.TITLE .. ": class quests")
    summary = win:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    summary:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)

    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -6, -6)

    local inset = CreateFrame("Frame", nil, win)
    inset:SetPoint("TOPLEFT", 18, -66)
    inset:SetPoint("BOTTOMRIGHT", -18, 48)
    content = root.UI.ScrollArea(inset)
    emptyNote = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    emptyNote:SetPoint("TOPLEFT", 8, -8)
    emptyNote:SetWidth(520)
    emptyNote:SetJustifyH("LEFT")

    local settings = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    settings:SetSize(120, 24)
    settings:SetPoint("BOTTOMRIGHT", -22, 18)
    settings:SetText("Settings")
    settings:SetScript("OnClick", function()
        win:Hide()
        root.OpenOptions()
    end)
    local hint = win:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hint:SetPoint("BOTTOMLEFT", 24, 24)
    hint:SetText("Steps tick themselves off as you finish them. Hover a reward to see it.")

    win:SetScript("OnShow", function()
        local ok, err = pcall(Window.Fill)
        if not ok then
            root.Print("class quests: " .. tostring(err))
        end
    end)
    -- Keep it current while it is open. Each event is asked for on its own:
    -- an event this client doesn't have must not stop the rest.
    for _, e in ipairs({ "QUEST_TURNED_IN", "QUEST_ACCEPTED", "QUEST_REMOVED", "PLAYER_LEVEL_UP",
        "LEARNED_SPELL_IN_SKILL_LINE", "LEARNED_SPELL_IN_TAB", "SPELLS_CHANGED" }) do
        pcall(win.RegisterEvent, win, e)
    end
    win:SetScript("OnEvent", function(self)
        if self:IsShown() then
            C_Timer.After(0.5, function() pcall(Window.Fill) end)
        end
    end)
end

function Window.Show()
    if not win then
        local ok, err = pcall(Create)
        if not ok then
            root.Print("class quests window: " .. tostring(err))
            if not win then
                return
            end
        end
    end
    if win:IsShown() then
        pcall(Window.Fill)
    else
        win:Show() -- fills in OnShow
    end
end

function Window.Toggle()
    if win and win:IsShown() then
        win:Hide()
    else
        Window.Show()
    end
end

-- Options > Keybindings > AddOns
function ZyrumisLibram_ToggleWindow()
    Window.Toggle()
end

-------------------------------------------------------------------------------
-- Settings page: only the setting, and a way to the list
-------------------------------------------------------------------------------

function ClassQuests.BuildPage()
    local UI = root.UI
    local panel = CreateFrame("Frame", "ZyrumisLibramQuestsOptions", UIParent)
    panel:Hide()
    local page = UI.ScrollArea(panel)
    UI.PageTitle(page, "Class quests", "The checklist itself opens from the minimap button, /libram quests or a key binding.", 16, -16)
    UI.Check(page, "Tell me in chat when a class quest becomes available", "When you reach the level for the next class quest, a line in chat says what it is and who gives it.",
        16, -60,
        function() return root.db.questNotes ~= false end,
        function(v) root.db.questNotes = v end,
        function() return root.FeatureOn("quests") end)
    UI.Button(page, "Open the class quests", "Every paladin class quest chain for this character, with the next step and who gives it.",
        16, -96, 200, function() Window.Show() end)
    UI.Note(page, "Key binding: Options > Keybindings > AddOns > \"Open the class quests\".", 16, -128)
    page:SetHeight(180)
    panel:SetScript("OnShow", function() UI.RefreshAll() end)
    root.RegisterSubPage(panel, "Class quests")
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LEVEL_UP")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, level)
    if event == "PLAYER_LOGIN" then
        Faction() -- read faction and race while they can be read
        return
    end
    if not root.db or not root.IsPaladin() then
        return
    end
    -- The new level's quests can need a moment to show as available.
    C_Timer.After(2, function()
        local ok, err = pcall(ClassQuests.AnnounceFor, tonumber(level))
        if not ok then
            root.Print("class quests: " .. tostring(err))
        end
    end)
end)
