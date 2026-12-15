local _, addon = ...

local slots = {
    "Tête", "Cou", "Épaules", "Dos", "Torse", "Poignets", "Mains", "Taille", "Jambes", "Pieds",
    "Anneau 1", "Anneau 2", "Bijou 1", "Bijou 2", "Arme à 1 main", "Main gauche", "Arme à 2 mains", "Distance / Relique",
}
local equipmentSlots = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 16, 18 }
local melee = {
    [1] = { [1]=true, [2]=true, [3]=true, [4]=true, [6]=true, [7]=true, [8]=true, [9]=true },
    [2] = { [1]=true, [4]=true, [6]=true, [7]=true, [9]=true },
    [3] = { [1]=true, [2]=true, [3]=true, [6]=true, [8]=true, [9]=true },
    [4] = { [2]=true, [3]=true, [4]=true, [9]=true },
    [5] = { [2]=true, [4]=true, [5]=true, [8]=true },
    [7] = { [1]=true, [2]=true, [3]=true, [4]=true, [7]=true, [8]=true },
    [8] = { [2]=true, [5]=true, [8]=true, [9]=true },
    [9] = { [2]=true, [5]=true, [8]=true, [9]=true },
    [11] = { [2]=true, [3]=true, [4]=true, [5]=true, [8]=true },
}
local armorLimit = { [1]=4, [2]=4, [3]=3, [4]=2, [5]=1, [7]=3, [8]=1, [9]=1, [11]=2 }
local rangedClasses = { [1]=true, [3]=true, [4]=true }
local rangedClass = { [5]=5, [6]=11, [7]=2, [8]=7 }
local function hasRanged(class, kind)
    if kind >= 1 and kind <= 4 then return rangedClasses[class] end
    if kind == 5 then return class == 5 or class == 8 or class == 9 end
    return class == rangedClass[kind]
end

local function slotFor(row, class, level)
    local kind, armor, weapon, hand, ranged = row[2], row[4], row[5], row[6], row[7]
    if kind <= 12 then
        local limit = armorLimit[class] or 1
        if limit >= 3 and level < 40 then limit = limit - 1 end
        if kind ~= 4 and armor > limit then return end
        if kind == 11 then return 11 end
        if kind == 12 then return 13 end
        return kind
    end
    if kind == 14 and hasRanged(class, ranged) then return 18, ranged < 6 and "ranged" or "relic" end
    if kind ~= 13 or not melee[class] or not melee[class][weapon] then return end
    if weapon == 5 or weapon == 7 or hand == 3 then return 16, "offhand" end
    if hand == 4 then
        if class == 4 or ((class == 5 or class == 8 or class == 9) and weapon ~= 8) then return end
        return 17, "twohand"
    end
    return 15, "mainhand"
end

local function unlockedSource(sources, level)
    for _, source in ipairs(sources or {}) do
        if source[1] <= level then return source[2] end
    end
end

local function matchingSource(row, faction, mode, level)
    local vendor = row[16][faction] or row[16][0]
    if mode == "vendor" then return vendor end
    if level < 60 and addon.unknownQuestLevels[row[1]] then return end
    local other = unlockedSource(row[13][faction], level) or unlockedSource(row[13][0], level)
    if mode == "other" then return other end
    return other or vendor
end

local bindings = {
    [0] = "Non lié", [1] = "Lié quand ramassé", [2] = "Lié quand équipé", [3] = "Lié quand utilisé",
}
local bindingTags = { [1] = "LQR", [2] = "LQE", [3] = "LQU" }
local bindingFilters = { "Toutes", "Échangeables", "LQR uniquement" }

local function matchesBinding(binding, mode)
    if mode == 2 then return binding == 0 or binding == 2 or binding == 3 end
    if mode == 3 then return binding == 1 end
    return true
end

local function rank(spec, class, level, faction, mode, bindingMode, activity)
    local lists = {}
    local classBit = 2 ^ (class - 1)
    for _, row in ipairs(addon.catalog) do
        local mask = row[8]
        if row[3] <= level and (row[9] == 0 or row[9] == faction)
            and matchesBinding(row[19], bindingMode)
            and (mask == 0 or math.floor(mask / classBit) % 2 == 1) then
            local source = matchingSource(row, faction, mode, level)
            local slot, scoreSlot = slotFor(row, class, level)
            if source and slot then
                local points = addon.score({ stats = row[15], dps = row[11], slot = scoreSlot }, spec, activity)
                if points > 0 then
                    lists[slot] = lists[slot] or {}
                    table.insert(lists[slot], { row = row, points = points, source = source })
                end
            end
        end
    end
    local result = {}
    for slot, items in pairs(lists) do
        table.sort(items, function(a, b)
            if a.points == b.points then return a.row[1] < b.row[1] end
            return a.points > b.points
        end)
        result[slot] = items[1]
        if slot == 11 or slot == 13 then
            local category = items[1].row[10]
            for i = 2, #items do
                if category == 0 or items[i].row[10] ~= category then
                    result[slot + 1] = items[i]
                    break
                end
            end
        end
    end
    return result, lists
end
addon.rankCatalog = rank

local WIDTH, HEIGHT = 1000, 568
local PAGE_SIZE = 8
local window, specs, selectedSpec, settings, selectedSlot, rankings, overallRankings, viewFaction
local overallPositions = {}
local page, pageCount, equippedIndex = 1, 1, nil
local SET_PAGE_SIZE = 12
local activeTab, setPage, selectedSet = "gear", 1, nil
local availableSets, setsByID, setButtons = {}, {}, {}
local renderSetList, renderSetPieces, renderFavorites
local collapsedSets = {}
local setGroups = { "T0.5", "T0", "Autres ensembles" }
local previewLevel
local factionNames = { [0] = "Neutre", [1] = "Alliance", [2] = "Horde" }
local factionModes = { 0, 2, 1 }
local rows, cards, specTabs, filterButtons = {}, {}, {}, {}
local styleButtons, styleSurfaces = {}, {}
local media = "Interface\\AddOns\\YCMGear\\Media\\"
local filters = {
    { key = "all", text = "Toutes", icon = "INV_Misc_Bag_08" },
    { key = "vendor", text = "Marchands", icon = "INV_Misc_Coin_01" },
    { key = "other", text = "Sans marchands", icon = "INV_Misc_Map_01" },
}
local shortSpec = { betes = "Bêtes" }
local specIcons = {
    armes = "Ability_Warrior_SavageBlow", fureur = "Ability_Warrior_InnerRage",
    protection = "Ability_Warrior_DefensiveStance", sacre = "Spell_Holy_HolyBolt",
    vindicte = "Spell_Holy_AuraOfLight", betes = "Ability_Hunter_BeastTaming",
    precision = "Ability_Hunter_FocusedAim", survie = "Ability_Hunter_SwiftStrike",
    assassinat = "Ability_Rogue_Eviscerate", combat = "Ability_BackStab",
    finesse = "Ability_Stealth", discipline = "Spell_Holy_WordFortitude",
    ombre = "Spell_Shadow_ShadowWordPain", elementaire = "Spell_Nature_Lightning",
    amelioration = "Spell_Nature_LightningShield", restauration = "Spell_Nature_HealingTouch",
    arcanes = "Spell_Holy_MagicalSentry", feu = "Spell_Fire_FireBolt02",
    givre = "Spell_Frost_FrostBolt02", affliction = "Spell_Shadow_DeathCoil",
    demonologie = "Spell_Shadow_Metamorphosis", destruction = "Spell_Shadow_RainOfFire",
    equilibre = "Spell_Nature_StarFall", feral = "Ability_Druid_CatForm", ours = "Ability_Racial_BearForm",
}

local function label(parent, template, anchor, relative, point, x, y, width)
    local text = parent:CreateFontString(nil, "OVERLAY", template)
    text:SetPoint(anchor, relative, point, x, y)
    if width then
        text:SetWidth(width)
        text:SetJustifyH("LEFT")
        text:SetWordWrap(false)
    end
    return text
end

local function fill(parent, layer, r, g, b, a)
    local texture = parent:CreateTexture(nil, layer)
    texture:SetColorTexture(r, g, b, a or 1)
    return texture
end

local function glossy()
    return settings.catalogStyle ~= "classic"
end

local function paint(texture, asset, r, g, b)
    texture:SetColorTexture(r, g, b, 1)
    if glossy() then texture:SetTexture(media .. asset) end
end

local function skinSurface(texture, asset, r, g, b)
    styleSurfaces[#styleSurfaces + 1] = {texture, asset, r, g, b}
    paint(texture, asset, r, g, b)
end

local function surface(parent, x, y, width, height, r, g, b)
    local texture = fill(parent, "BACKGROUND", r, g, b)
    texture:SetSize(width, height)
    texture:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    if height > 20 then skinSurface(texture, height > 150 and "RoundPane" or "RoundCard", r, g, b) end
end

local function control(parent, text, width, x, y, icon)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, 25)
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    button.background = fill(button, "BACKGROUND", 0.19, 0.115, 0.090)
    button.background:SetAllPoints()
    styleButtons[#styleButtons + 1] = button
    paint(button.background, "RoundButton", 0.19, 0.115, 0.090)
    local highlight = fill(button, "HIGHLIGHT", 0.88, 0.55, 0.25, 0.17)
    highlight:SetAllPoints()
    button:SetHighlightTexture(highlight)
    if icon then
        local grain = button:CreateTexture(nil, "BORDER")
        grain:SetAllPoints()
        grain:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Background-Dark")
        grain:SetAlpha(0.35)
        button.accent = fill(button, "ARTWORK", 0.66, 0.31, 0.11)
        button.accent:SetPoint("BOTTOMLEFT")
        button.accent:SetPoint("BOTTOMRIGHT")
        button.accent:SetHeight(2)
        local emblem = button:CreateTexture(nil, "ARTWORK")
        emblem:SetTexture("Interface\\Icons\\" .. icon)
        emblem:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        emblem:SetPoint("LEFT", button, "LEFT", 5, 0)
        emblem:SetSize(17, 17)
        button.caption = label(button, "GameFontHighlightSmall", "LEFT", button, "LEFT", 27, 0, width - 29)
    else
        button.accent = false
        button.caption = label(button, "GameFontHighlightSmall", "CENTER", button, "CENTER", 0, 0)
    end
    button:SetFontString(button.caption)
    button:SetText(text)
    return button
end

local function setSelected(button, active)
    button.isSelected = active
    if button.accent then button.accent:SetShown(active and not glossy()) end
    if active then
        paint(button.background, "RoundActive", 0.43, 0.13, 0.09)
        button.caption:SetTextColor(1, 0.89, 0.68)
    else
        paint(button.background, "RoundButton", 0.19, 0.115, 0.090)
        button.caption:SetTextColor(0.88, 0.77, 0.63)
    end
end

local function tooltipEnter(self)
    if not self.entry then return end
    GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
    if self.entry.link then
        GameTooltip:SetHyperlink(self.entry.link)
    else
        GameTooltip:SetItemByID(self.entry.row[1])
    end
    GameTooltip:AddLine(self.entry.source, 1, 0.78, 0.48, true)
    GameTooltip:AddLine("Maj + clic pour partager · Ctrl + clic droit pour essayer", 0.82, 0.73, 0.61, true)
    if self.hasAcquisition then GameTooltip:AddLine("Cliquer pour voir comment l’obtenir", 0.82, 0.73, 0.61) end
    GameTooltip:Show()
end

local function tooltipLeave(self)
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

local function itemName(button)
    local entry = button.entry
    local item = entry.row
    local name = entry.link and entry.link:match("|h%[(.-)%]|h") or C_Item.GetItemNameByID(item[1])
    local variant = entry.variant and (" · variante %d"):format(entry.variant) or ""
    button.name:SetText((name or item[12]) .. variant .. (item[14] and " *" or ""))
    local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[item[17]]
    if color then
        button.name:SetTextColor(color.r, color.g, color.b)
    else
        button.name:SetTextColor(0.88, 0.91, 0.94)
    end
    return name
end

local function favoriteIndex(id)
    for i, saved in ipairs(settings.catalogFavorites) do
        if id == saved then return i end
    end
end

local function showFavorite(button, entry)
    if not button.favorite then return end
    local saved = entry and favoriteIndex(entry.row[1])
    button.favorite:SetShown(entry ~= nil)
    button.favorite.icon:SetDesaturated(not saved)
    button.favorite.icon:SetAlpha(saved and 1 or 0.43)
end

local function showEntry(button, entry)
    button.entry = entry
    showFavorite(button, entry)
    if entry then
        local id = entry.row[1]
        local name = itemName(button)
        button.icon:SetTexture(C_Item.GetItemIconByID(id) or 134400)
        local tag = bindingTags[entry.row[19]]
        button.source:SetText(tag and (tag .. " · " .. entry.source) or entry.source)
        if not name and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    else
        button.name:SetText("—")
        button.name:SetTextColor(0.5, 0.56, 0.62)
        button.icon:SetTexture(nil)
        button.source:SetText("")
    end
end

local function rankedSlot(slot)
    if slot == 12 or slot == 14 then return slot - 1 end
    return slot
end

local function equippedItemID(slot)
    local id = GetInventoryItemID and GetInventoryItemID("player", equipmentSlots[slot])
    if (issecretvalue and issecretvalue(id)) or not id then return end
    if slot == 15 or slot == 17 then
        local _, _, _, loc = C_Item.GetItemInfoInstant(id)
        if (slot == 17) ~= (loc == "INVTYPE_2HWEAPON") then return end
    end
    return id
end

local function updateOverviewEquipped()
    for i, row in ipairs(rows) do
        local id = equippedItemID(i)
        local positions = overallPositions[rankedSlot(i)]
        local position = id and positions and positions[id]
        local ranked = position and overallRankings[rankedSlot(i)][position]
        local entry
        if id then
            local link = GetInventoryItemLink("player", equipmentSlots[i])
            if issecretvalue and issecretvalue(link) then link = nil end
            entry = {
                row = ranked and ranked.row or { [1] = id, [12] = "Objet #" .. id },
                source = ranked and ranked.source or "Équipé",
                points = ranked and ranked.points,
                link = link,
            }
        end
        showEntry(row, entry)
        row.source:SetText(entry and entry.source or "")
        row.points:SetText(entry and entry.points and ("%.1f"):format(entry.points) or "—")
        row.equippedRank:SetText(position and ("#%d"):format(position) or "—")
    end
end

local function renderRanks()
    if activeTab == "sets" then
        renderSetPieces()
        return
    elseif activeTab == "favorites" then
        renderFavorites()
        return
    end
    window.acquisition:Hide()
    window.rankPane:Show()
    local group = rankedSlot(selectedSlot)
    local list = rankings[group] or {}
    local overall = overallRankings[group] or {}
    local positionByID = overallPositions[group] or {}
    pageCount = math.max(1, math.ceil(#list / PAGE_SIZE))
    page = math.min(page, pageCount)
    local title = group == 11 and "Anneaux" or group == 13 and "Bijoux" or slots[group]
    window.rankTitle:SetText(title)
    local countText = #list == 1 and "1 pièce classée" or ("%d pièces classées"):format(#list)
    window.rankStatus:SetText(#list > 0 and countText or "Aucune pièce avec ce filtre")
    local equippedID = equippedItemID(selectedSlot)
    equippedIndex = nil
    local equippedRank = equippedID and positionByID[equippedID]
    if equippedRank then
        for index, entry in ipairs(list) do
            if entry.row[1] == equippedID then
                equippedIndex = index
                break
            end
        end
        local hidden = equippedIndex and "" or " · hors filtre"
        window.equippedStatus:SetText(("Ta pièce équipée · #%d%s"):format(equippedRank, hidden))
    elseif equippedID then
        window.equippedStatus:SetText("Ta pièce équipée est hors de cette liste")
    else
        window.equippedStatus:SetText("Emplacement vide")
    end
    window.jump:SetShown(equippedIndex ~= nil)
    window.pageText:SetText(("%d / %d"):format(page, pageCount))
    window.previous:SetEnabled(page > 1)
    window.nextPage:SetEnabled(page < pageCount)
    for i, card in ipairs(cards) do
        local index = (page - 1) * PAGE_SIZE + i
        local entry = list[index]
        showEntry(card, entry)
        card:SetShown(entry ~= nil)
        card.equippedMarker:SetShown(index == equippedIndex)
        card.equippedLabel:SetShown(index == equippedIndex)
        if entry then
            local position = positionByID[entry.row[1]]
            card.rank:SetText(("#%d"):format(position))
            card.points:SetText(("%.1f pts"):format(entry.points))
            card.delta:SetText(position == 1 and "" or ("%+.1f vs #1"):format(entry.points - overall[1].points))
        end
    end
end

local function changePage(delta)
    local nextPage = math.max(1, math.min(page + delta, pageCount))
    if nextPage == page then return end
    page = nextPage
    renderRanks()
end

local function selectSlot(slot)
    selectedSlot, page = slot, 1
    for i, row in ipairs(rows) do row.selected:SetShown(i == slot) end
    renderRanks()
end

local function render()
    local _, _, class = UnitClass("player")
    local unitFaction = UnitFactionGroup("player")
    local playerFaction = unitFaction == "Alliance" and 1 or unitFaction == "Horde" and 2 or 0
    local factionMode = settings.catalogFaction or 0
    viewFaction = factionMode == 0 and playerFaction or factionMode
    window.factionButtons[0]:SetText("Auto · " .. factionNames[playerFaction])
    for _, mode in ipairs(factionModes) do
        setSelected(window.factionButtons[mode], mode == factionMode)
    end
    local actualLevel = UnitLevel("player")
    local level = previewLevel or actualLevel
    local mode = settings.catalogSource or "all"
    local bindingMode = settings.catalogBinding or 1
    local activity = settings.catalogActivity == "pvp" and "pvp" or "pve"
    local spec = specs[selectedSpec]
    local inSets = activeTab == "sets"
    local inFavorites = activeTab == "favorites"
    window.overview:SetShown(not inSets)
    window.setPane:SetShown(inSets)
    setSelected(window.gearTab, activeTab == "gear")
    setSelected(window.setsTab, inSets)
    setSelected(window.favoritesTab, inFavorites)
    setSelected(window.pve, activity == "pve")
    setSelected(window.pvp, activity == "pvp")
    window.bindingFilter:SetText("Liaison · " .. bindingFilters[bindingMode])

    window.level:SetText(previewLevel and ("Aperçu (actuel : %d)"):format(actualLevel) or "Niveau")
    window.levelInput:SetText(tostring(level))
    window.resetLevel:SetEnabled(previewLevel ~= nil)
    for i, button in ipairs(specTabs) do setSelected(button, i == selectedSpec) end
    for i, button in ipairs(filterButtons) do setSelected(button, filters[i].key == mode) end
    if inSets then
        availableSets, setsByID = addon.availableSets(class, viewFaction, spec, activity)
        if not setsByID[selectedSet] then selectedSet = availableSets[1] and availableSets[1].id end
        renderSetList()
        page = 1
        renderRanks()
        return
    end
    local ignored
    ignored, rankings = rank(spec, class, level, viewFaction, mode, bindingMode, activity)
    overallRankings = rankings
    if mode ~= "all" or bindingMode ~= 1 then
        local _, unfiltered = rank(spec, class, level, viewFaction, "all", 1, activity)
        overallRankings = unfiltered
    end
    overallPositions = {}
    for group, items in pairs(overallRankings) do
        local positions = {}
        for position, item in ipairs(items) do positions[item.row[1]] = position end
        overallPositions[group] = positions
    end
    updateOverviewEquipped()
    selectSlot(selectedSlot or 1)
end

local function withItemLink(entry, callback)
    local id = entry.row[1]
    local cachedLink = entry.link or select(2, C_Item.GetItemInfo(id))
    if cachedLink then
        callback(cachedLink)
    elseif Item and Item.CreateFromItemID then
        Item:CreateFromItemID(id):ContinueOnItemLoad(function()
            local _, link = C_Item.GetItemInfo(id)
            if link then callback(link) end
        end)
    end
end

local function tryOn(self)
    if not self.entry or not IsControlKeyDown() or not DressUpItemLink then return end
    local function preview(link)
        if DressUpItemLink(link) ~= false then
            tooltipLeave(self)
            if DressUpFrame and DressUpFrame:IsShown() then DressUpFrame:Raise() end
        end
    end
    withItemLink(self.entry, preview)
end

local function insertItemLink(entry)
    if not entry then return end
    withItemLink(entry, function(link)
        if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then return end
        local insert = (ChatFrameUtil and ChatFrameUtil.InsertLink) or ChatEdit_InsertLink
        if insert and insert(link) then return end
        local open = (ChatFrameUtil and ChatFrameUtil.OpenChat) or ChatFrame_OpenChat
        if open then open(link) end
    end)
end

local function itemClick(button, action)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", function(self, mouseButton)
        if mouseButton == "RightButton" then
            tryOn(self)
        elseif mouseButton == "LeftButton" and IsShiftKeyDown() then
            insertItemLink(self.entry)
        else
            action(self)
        end
    end)
end

local function itemButton(parent, width, height, x, y)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, height)
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    local highlight = fill(button, "HIGHLIGHT", 0.88, 0.55, 0.24, 0.11)
    highlight:SetAllPoints()
    button:SetHighlightTexture(highlight)

    button.favorite = false
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    button:SetScript("OnEnter", tooltipEnter)
    button:SetScript("OnLeave", tooltipLeave)
    return button
end

local function createOverview()
    local overview = CreateFrame("Frame", nil, window)
    overview:SetAllPoints()
    window.overview = overview
    surface(overview, 16, -113, 562, 424, 0.10, 0.071, 0.058)
    surface(overview, 16, -113, 562, 26, 0.24, 0.13, 0.087)
    label(overview, "GameFontNormalSmall", "TOPLEFT", window, "TOPLEFT", 25, -121):SetText("Emplacement")
    label(overview, "GameFontNormalSmall", "TOPLEFT", window, "TOPLEFT", 150, -121):SetText("Pièce équipée")
    label(overview, "GameFontNormalSmall", "TOPLEFT", window, "TOPLEFT", 329, -121):SetText("Origine de ta pièce")
    label(overview, "GameFontNormalSmall", "TOPLEFT", window, "TOPLEFT", 467, -121):SetText("Mon rang")
    label(overview, "GameFontNormalSmall", "TOPLEFT", window, "TOPLEFT", 535, -121):SetText("Score base")

    for i, slot in ipairs(slots) do
        local row = itemButton(overview, 562, 22, 16, -139 - (i - 1) * 22)
        if i % 2 == 0 then
            local stripe = fill(row, "BACKGROUND", 0.20, 0.12, 0.085, 0.55)
            stripe:SetAllPoints()
        end
        row.selected = fill(row, "ARTWORK", 0.68, 0.22, 0.13, 0.24)
        row.selected:SetAllPoints()
        label(row, "GameFontHighlightSmall", "LEFT", row, "LEFT", 9, 0):SetText(slot)
        row.icon:SetSize(16, 16)
        row.icon:SetPoint("LEFT", row, "LEFT", 112, 0)
        row.name = label(row, "GameFontHighlightSmall", "LEFT", row, "LEFT", 134, 0, 169)
        row.source = label(row, "GameFontHighlightSmall", "LEFT", row, "LEFT", 313, 0, 128)
        row.source:SetTextColor(0.75, 0.65, 0.54)
        row.equippedRank = label(row, "GameFontHighlightSmall", "CENTER", row, "LEFT", 478, 0)
        row.equippedRank:SetTextColor(0.96, 0.78, 0.52)
        row.points = label(row, "GameFontHighlightSmall", "RIGHT", row, "RIGHT", -10, 0)
        itemClick(row, function()
            if activeTab == "favorites" then
                activeTab, selectedSlot = "gear", i
                render()
            else
                selectSlot(i)
            end
        end)
        rows[i] = row
    end
end

local sourceGroups = {
    { key = "Loot", title = "Butin", name = "Sur", missing = "Ennemi non renseigné" },
    { key = "Vendor", title = "Marchand", name = "Acheter à", missing = "Marchand non renseigné" },
    { key = "Quest reward", title = "Récompense de quête", name = "Terminer", missing = "Quête non renseignée" },
    { key = "Crafting", title = "Fabrication", name = "Métier", missing = "Métier non renseigné" },
    { key = "Reputation", title = "Réputation", name = "Faction", missing = "Faction non renseignée" },
    { key = "PvP", title = "JcJ", name = "", missing = "" },
}

local function detailLine(labelText, value)
    return "|cffdfc9aa" .. labelText .. "|r  " .. value
end

local function questGivers(lines, quest, markLocation)
    if #quest[3] == 0 then
        lines[#lines + 1] = "Donneur non renseigné"
        return
    end
    for _, giver in ipairs(quest[3]) do
        local name, zone, coords, kind, mapID, x, y = unpack(giver)
        if mapID and mapID > 0 then markLocation(name, {zone, coords, mapID, x, y}) end
        local location = zone ~= "" and (" · " .. zone) or ""
        if coords ~= "" then location = location .. " (" .. coords .. ")" end
        local labelText = kind == "Npc" and "À prendre auprès de" or kind == "Object" and "À prendre sur" or "Démarre avec"
        lines[#lines + 1] = detailLine(labelText, name .. location)
    end
end

local function questStep(lines, id, indent, path, alternative, markLocation)
    if path[id] then return end
    local quest = addon.acquisition.quests[id]
    if not quest then
        lines[#lines + 1] = indent .. ("Quête n°%d · détails non renseignés"):format(id)
        return
    end
    path[id] = true
    for _, prerequisite in ipairs(quest[4]) do questStep(lines, prerequisite, indent .. "  ", path, false, markLocation) end
    for _, prerequisite in ipairs(quest[5]) do
        questStep(lines, prerequisite, indent .. "  ", path, #quest[5] > 1, markLocation)
    end
    path[id] = nil
    local completed = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted
        and C_QuestLog.IsQuestFlaggedCompleted(id)
    local mark = not (issecretvalue and issecretvalue(completed)) and completed and "✓ " or ""
    lines[#lines + 1] = indent .. (alternative and "Une option · " or "• ") .. mark .. quest[1]
    local details = {}
    questGivers(details, quest, markLocation)
    for _, line in ipairs(details) do lines[#lines + 1] = indent .. "  " .. line end
end

local function moneyText(copper)
    local parts = {}
    local gold = math.floor(copper / 10000)
    local silver = math.floor(copper / 100) % 100
    local coins = copper % 100
    if gold > 0 then parts[#parts + 1] = gold .. " po" end
    if silver > 0 then parts[#parts + 1] = silver .. " pa" end
    if coins > 0 then parts[#parts + 1] = coins .. " pc" end
    return table.concat(parts, " ")
end

local function vendorPrice(itemID, npcID)
    local prices = settings.merchantOffers and settings.merchantOffers[npcID]
    local offer = prices and prices[itemID]
    if offer then
        local parts = {}
        if offer.copper > 0 then parts[1] = moneyText(offer.copper) end
        for _, currency in ipairs(offer.costs) do parts[#parts + 1] = currency end
        if not offer.complete then parts[#parts + 1] = "coût supplémentaire non renseigné" end
        if #parts == 0 then parts[1] = "Gratuit" end
        local quantity = offer.quantity > 1 and (" pour %d"):format(offer.quantity) or ""
        return table.concat(parts, " + ") .. quantity .. " · relevé en jeu"
    end
    local baseline = addon.acquisition.prices[itemID]
    if baseline then return moneyText(baseline) .. " · prix de référence" end
    return "Non renseigné · relevé lors d’une visite"
end

local function vendorRequirements(item, faction)
    local requirements = {}
    for _, source in ipairs(item[18]) do
        if source[2] == "Reputation" and (source[1] == 0 or source[1] == faction) then
            requirements[#requirements + 1] = source[5] .. " · " .. source[3]
        end
    end
    return requirements
end

local function vendorPlace(source)
    local place = addon.acquisition.vendors[source[7]]
    if place and place[2] ~= "" and (source[4] == "" or source[4] == place[1]) then return place end
end

local function acquisitionText(item, faction, showChain, markLocation)
    local sections = {}
    local byType = {}
    for _, source in ipairs(item[18] or {}) do
        if source[1] == 0 or source[1] == faction then
            local kind = source[2]
            byType[kind] = byType[kind] or {}
            table.insert(byType[kind], source)
        end
    end
    for _, group in ipairs(sourceGroups) do
        local entries = byType[group.key]
        if entries then
            local lines = { "|cffffcb83" .. group.title .. "|r" }
            for i, source in ipairs(entries) do
                local name, zone, requirement, minimum = source[3], source[4], source[5], source[6]
                if i > 1 then lines[#lines + 1] = "" end
                if zone ~= "" then lines[#lines + 1] = "|cffdfc9aaLieu|r  " .. zone end
                if name ~= "" then
                    lines[#lines + 1] = "|cffdfc9aa" .. group.name .. "|r  " .. name
                elseif group.missing ~= "" then
                    lines[#lines + 1] = "|cffb39f89" .. group.missing .. "|r"
                end
                if minimum and minimum > 0 then
                    lines[#lines + 1] = ("|cffdfc9aaNiveau de départ|r  %d"):format(minimum)
                end
                if requirement ~= "" then lines[#lines + 1] = "|cffb39f89" .. requirement .. "|r" end
                local reference = source[7]
                if group.key == "Loot" and reference and reference > 0 then
                    local rates = addon.acquisition.rates[item[1]]
                    local rate = rates and rates[reference]
                    local chance = rate and ("%g %% · %s"):format(rate[1], rate[2]) or "Non renseigné"
                    lines[#lines + 1] = detailLine("Taux de butin", chance)
                elseif group.key == "Vendor" then
                    local place = vendorPlace(source)
                    if place then
                        if place[3] and place[3] > 0 then
                            markLocation(name, place)
                        else
                            lines[#lines + 1] = detailLine("Coordonnées", place[1] .. " (" .. place[2] .. ")")
                        end
                    end
                    lines[#lines + 1] = detailLine("Prix d’achat", vendorPrice(item[1], reference))
                    local requirements = vendorRequirements(item, faction)
                    if #requirements > 0 then
                        lines[#lines + 1] = detailLine("Réputation associée à la pièce", table.concat(requirements, " / "))
                    end
                    lines[#lines + 1] = detailLine("Prérequis du vendeur", "À confirmer")
                elseif group.key == "Quest reward" then
                    local quest = addon.acquisition.quests[reference]
                    if quest then
                        questGivers(lines, quest, markLocation)
                        if showChain then
                            local path = {[reference] = true}
                            if #quest[4] + #quest[5] > 0 then
                                lines[#lines + 1] = detailLine("Étapes à faire avant", "")
                                for _, id in ipairs(quest[4]) do questStep(lines, id, "", path, false, markLocation) end
                                for _, id in ipairs(quest[5]) do questStep(lines, id, "", path, #quest[5] > 1, markLocation) end
                            else
                                lines[#lines + 1] = "Aucun prérequis de quête renseigné."
                            end
                        end
                    else
                        lines[#lines + 1] = "Donneur non renseigné"
                    end
                end
            end
            sections[#sections + 1] = table.concat(lines, "\n")
        end
    end
    if #sections == 0 then return "Aucune source renseignée pour ta faction." end
    return table.concat(sections, "\n\n")
end

local function markOnMap(button)
    local place = button.place
    local mapID, x, y = place[3], place[4] / 100, place[5] / 100
    if not C_Map or not C_Map.SetUserWaypoint or not UiMapPoint or not UiMapPoint.CreateFromCoordinates
        or (C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(mapID)) then
        print("|cffffcb83YCMGear|r Aucun repère possible sur cette carte.")
        return
    end
    local placed = C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(mapID, x, y))
    if placed == false then
        print("|cffffcb83YCMGear|r La carte a refusé le repère.")
        return
    end
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
        C_SuperTrack.SetSuperTrackedUserWaypoint(true)
    end
    window:Hide()
    if C_Map.OpenWorldMap then C_Map.OpenWorldMap(mapID) end
end

local function refreshAcquisition(pane)
    local count, seen = 0, {}
    local function markLocation(name, place)
        local key = ("%d:%g:%g:%s"):format(place[3], place[4], place[5], name)
        if seen[key] then return end
        seen[key] = true
        count = count + 1
        local button = pane.vendorButtons[count]
        if not button then
            button = control(pane.content, "", 344, 0, -(count - 1) * 29, "INV_Misc_Map_01")
            button:SetScript("OnClick", markOnMap)
            pane.vendorButtons[count] = button
        end
        button.place = place
        button:SetText(place[2] .. " · " .. name .. " · " .. place[1])
        button:Show()
    end
    local text = acquisitionText(pane.item, viewFaction, pane.showChain, markLocation)
    for i = count + 1, #pane.vendorButtons do pane.vendorButtons[i]:Hide() end
    local offset = count * 29 + (count > 0 and 5 or 0)
    pane.body:ClearAllPoints()
    pane.body:SetPoint("TOPLEFT", pane.content, "TOPLEFT", 0, -offset)
    pane.body:SetText(text)
    pane.content:SetHeight(math.max(1, pane.body:GetStringHeight() + offset + 8))
    pane.scroll:UpdateScrollChildRect()
    pane.scroll:SetVerticalScroll(0)
end

local function showAcquisition(button)
    local entry = button.entry
    if not entry then return end
    local item = entry.row
    tooltipLeave(button)
    local pane = window.acquisition
    pane.itemTitle:SetText(C_Item.GetItemNameByID(item[1]) or item[12])
    local binding = bindings[item[19]] or "Type de liaison non confirmé"
    local level = item[3] > 0 and ("Niveau requis %d · "):format(item[3]) or ""
    pane.metadata:SetText(level .. binding .. (addon.uniqueItems[item[1]] and " · Unique" or ""))
    pane.item, pane.showChain = item, false
    local hasQuest = false
    for _, source in ipairs(item[18] or {}) do
        if source[2] == "Quest reward" and (source[1] == 0 or source[1] == viewFaction) then
            hasQuest = true
            break
        end
    end
    pane.chain:SetText("Suite de quêtes")
    pane.chain:SetShown(hasQuest)
    refreshAcquisition(pane)
    window.rankPane:Hide()
    pane:Show()
end

local function createAcquisition()
    local pane = CreateFrame("Frame", nil, window)
    window.acquisition = pane
    pane:SetSize(394, 424)
    pane:SetPoint("TOPLEFT", window, "TOPLEFT", 590, -113)
    surface(pane, 0, 0, 394, 424, 0.13, 0.082, 0.063)
    surface(pane, 0, 0, 394, 3, 0.67, 0.36, 0.17)
    label(pane, "GameFontNormalLarge", "TOPLEFT", pane, "TOPLEFT", 13, -12):SetText("Comment l’obtenir")
    local back = control(pane, "Retour aux rangs", 120, 262, -10)
    back:SetScript("OnClick", renderRanks)
    pane.itemTitle = label(pane, "GameFontHighlight", "TOPLEFT", pane, "TOPLEFT", 13, -48, 368)

    pane.metadata = label(pane, "GameFontHighlightSmall", "TOPLEFT", pane, "TOPLEFT", 13, -68, 368)
    pane.metadata:SetTextColor(0.82, 0.70, 0.57)
    pane.chain = control(pane, "Suite de quêtes", 110, 272, -65)
    pane.chain:SetScript("OnClick", function()
        pane.showChain = not pane.showChain
        pane.chain:SetText(pane.showChain and "Masquer la suite" or "Suite de quêtes")
        refreshAcquisition(pane)
    end)
    surface(pane, 13, -94, 368, 1, 0.35, 0.20, 0.12)

    local scroll = CreateFrame("ScrollFrame", nil, pane, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", pane, "TOPLEFT", 13, -101)
    scroll:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -30, 15)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(351, 1)
    scroll:SetScrollChild(content)
    pane.scroll, pane.content = scroll, content
    pane.vendorButtons = {}

    pane.body = label(content, "GameFontHighlight", "TOPLEFT", content, "TOPLEFT", 0, 0)
    pane.body:SetWidth(347)
    pane.body:SetJustifyH("LEFT")
    pane.body:SetWordWrap(true)
    pane.body:SetSpacing(4)
    pane:Hide()
end

local function createRanks()
    local pane = CreateFrame("Frame", nil, window)
    pane:SetSize(394, 424)
    pane:SetPoint("TOPLEFT", window, "TOPLEFT", 590, -113)
    window.rankPane = pane
    pane:EnableMouseWheel(true)
    pane:SetScript("OnMouseWheel", function(_, delta) changePage(delta > 0 and -1 or 1) end)
    surface(pane, 0, 0, 394, 424, 0.13, 0.082, 0.063)
    surface(pane, 0, 0, 394, 3, 0.67, 0.36, 0.17)
    window.rankTitle = label(pane, "GameFontNormalLarge", "TOPLEFT", pane, "TOPLEFT", 13, -12, 229)
    window.rankStatus = label(pane, "GameFontHighlightSmall", "TOPRIGHT", pane, "TOPRIGHT", -13, -16)
    window.equippedStatus = label(pane, "GameFontHighlightSmall", "TOPLEFT", pane, "TOPLEFT", 13, -39)
    window.equippedStatus:SetTextColor(0.96, 0.78, 0.52)
    window.jump = control(pane, "Aller au rang", 106, 276, -32)
    window.jump:SetScript("OnClick", function()
        if equippedIndex then
            page = math.ceil(equippedIndex / PAGE_SIZE)
            renderRanks()
        end
    end)

    for i = 1, PAGE_SIZE do
        local card = itemButton(pane, 370, 36, 12, -62 - (i - 1) * 40)
        card.hasAcquisition = true
        itemClick(card, showAcquisition)
        local backdrop = fill(card, "BACKGROUND", 0.19, 0.108, 0.083)
        backdrop:SetAllPoints()
        skinSurface(backdrop, "RoundCard", 0.19, 0.108, 0.083)
        card.equippedMarker = fill(card, "ARTWORK", 0.79, 0.50, 0.18)
        card.equippedMarker:SetPoint("TOPLEFT")
        card.equippedMarker:SetPoint("BOTTOMLEFT")
        card.equippedMarker:SetWidth(2)
        card.rank = label(card, "GameFontNormalSmall", "TOPLEFT", card, "TOPLEFT", 7, -7, 36)
        card.equippedLabel = label(card, "GameFontNormalSmall", "BOTTOMLEFT", card, "BOTTOMLEFT", 7, 3)
        card.equippedLabel:SetText("Équipé")
        card.icon:SetSize(24, 24)
        card.icon:SetPoint("LEFT", card, "LEFT", 45, 0)
        card.name = label(card, "GameFontHighlightSmall", "TOPLEFT", card, "TOPLEFT", 77, -6, 181)
        card.source = label(card, "GameFontHighlightSmall", "BOTTOMLEFT", card, "BOTTOMLEFT", 77, 6, 181)
        card.source:SetTextColor(0.81, 0.68, 0.54)
        card.points = label(card, "GameFontHighlightSmall", "TOPRIGHT", card, "TOPRIGHT", -33, -6)
        card.delta = label(card, "GameFontDisableSmall", "BOTTOMRIGHT", card, "BOTTOMRIGHT", -33, 6)
        local favorite = CreateFrame("Button", nil, card)
        card.favorite = favorite
        favorite:SetSize(23, 30)
        favorite:SetPoint("RIGHT", card, "RIGHT", -4, 0)
        favorite.icon = favorite:CreateTexture(nil, "ARTWORK")
        favorite.icon:SetSize(16, 16)
        favorite.icon:SetPoint("CENTER")
        favorite.icon:SetTexture("Interface\\Common\\ReputationStar")
        favorite.icon:SetTexCoord(0, 0.5, 0, 0.5)
        favorite:SetScript("OnEnter", function(self)
            if not card.entry then return end
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
            GameTooltip:SetText(favoriteIndex(card.entry.row[1]) and "Retirer des favoris" or "Ajouter aux favoris")
            GameTooltip:Show()
        end)
        favorite:SetScript("OnLeave", tooltipLeave)
        favorite:SetScript("OnClick", function(self)
            if not card.entry then return end
            local id = card.entry.row[1]
            local index = favoriteIndex(id)
            if index then table.remove(settings.catalogFavorites, index)
            else settings.catalogFavorites[#settings.catalogFavorites + 1] = id end
            tooltipLeave(self)
            if activeTab == "favorites" then renderFavorites()
            else showFavorite(card, card.entry) end
        end)
        cards[i] = card
    end

    window.previous = control(pane, "Précédent", 91, 12, -388)
    window.previous:SetScript("OnClick", function() changePage(-1) end)
    window.nextPage = control(pane, "Suivant", 91, 291, -388)
    window.nextPage:SetScript("OnClick", function() changePage(1) end)
    window.pageText = label(pane, "GameFontHighlightSmall", "TOP", pane, "TOP", 0, -395)
end

local tierOrder = { ["T0.5"] = 1, T0 = 2 }

function addon.availableSets(class, faction, spec, activity)
    local result, byID = {}, {}
    local classBit = 2 ^ (class - 1)
    for _, row in ipairs(addon.catalog) do
        local id, mask = row[20], row[8]
        if id and id > 0 and (row[9] == 0 or row[9] == faction)
            and (mask == 0 or math.floor(mask / classBit) % 2 == 1) then
            local slot, scoreSlot = slotFor(row, class, 60)
            local source = matchingSource(row, faction, "all", 60)
            if slot and source then
                local set = byID[id]
                if not set then
                    set = { id = id, name = row[21], tier = row[22], pieces = {} }
                    byID[id] = set
                    result[#result + 1] = set
                end
                local points = addon.score({ stats = row[15], dps = row[11], slot = scoreSlot }, spec, activity)
                set.pieces[#set.pieces + 1] = { row = row, slot = slot, source = source, points = points }
            end
        end
    end
    table.sort(result, function(a, b)
        local aOrder, bOrder = tierOrder[a.tier] or 3, tierOrder[b.tier] or 3
        if aOrder ~= bOrder then return aOrder < bOrder end
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)
    for _, set in ipairs(result) do
        local counts, variants = {}, {}
        for _, piece in ipairs(set.pieces) do
            local name = piece.row[12]
            counts[name] = (counts[name] or 0) + 1
        end
        table.sort(set.pieces, function(a, b)
            if a.slot ~= b.slot then return a.slot < b.slot end
            return a.row[1] < b.row[1]
        end)
        for _, piece in ipairs(set.pieces) do
            local name = piece.row[12]
            if counts[name] > 1 then
                variants[name] = (variants[name] or 0) + 1
                piece.variant = variants[name]
            end
        end
    end
    return result, byID
end

renderSetList = function()
    local grouped = {}
    for _, set in ipairs(availableSets) do
        local group = set.tier ~= "" and set.tier or "Autres ensembles"
        grouped[group] = grouped[group] or {}
        table.insert(grouped[group], set)
    end
    local visible = {}
    for _, group in ipairs(setGroups) do
        if grouped[group] then
            visible[#visible + 1] = { group = group, count = #grouped[group] }
            if not collapsedSets[group] then
                for _, set in ipairs(grouped[group]) do visible[#visible + 1] = { set = set } end
            end
        end
    end
    local pages = math.max(1, math.ceil(#visible / SET_PAGE_SIZE))
    setPage = math.min(setPage, pages)
    window.setPageText:SetText(("%d / %d"):format(setPage, pages))
    window.setPrevious:SetEnabled(setPage > 1)
    window.setNext:SetEnabled(setPage < pages)
    for i, button in ipairs(setButtons) do
        local entry = visible[(setPage - 1) * SET_PAGE_SIZE + i]
        button.treeEntry = entry
        button:SetShown(entry ~= nil)
        if entry then
            if entry.group then
                local symbol = collapsedSets[entry.group] and "+" or "−"
                button:SetText(("%s  %s (%d)"):format(symbol, entry.group, entry.count))
            else
                button:SetText("      " .. entry.set.name)
            end
            setSelected(button, entry.set ~= nil and entry.set.id == selectedSet)
        end
    end
end

local function renderItemList(title, pieces, status)
    window.acquisition:Hide()
    window.rankPane:Show()
    pageCount = math.max(1, math.ceil(#pieces / PAGE_SIZE))
    page = math.min(pageCount, page)
    window.rankTitle:SetText(title)
    window.rankStatus:SetText(status)
    window.equippedStatus:SetText(#pieces > 0 and "Clique sur une pièce pour sa provenance" or
        "Clique sur l’étoile d’une pièce pour la retrouver ici")
    window.jump:Hide()
    window.pageText:SetText(("%d / %d"):format(page, pageCount))
    window.previous:SetEnabled(page > 1)
    window.nextPage:SetEnabled(page < pageCount)
    for i, card in ipairs(cards) do
        local entry = pieces[(page - 1) * PAGE_SIZE + i]
        showEntry(card, entry)
        card:SetShown(entry ~= nil)
        card.equippedMarker:Hide()
        card.equippedLabel:Hide()
        if entry then
            card.rank:SetText("")
            card.points:SetText(entry.points and ("%.1f pts"):format(entry.points) or "")
            card.delta:SetText(entry.row[3] > 0 and ("Niv. %d"):format(entry.row[3]) or "")
        end
    end
end

renderSetPieces = function()
    local set = setsByID[selectedSet]
    local pieces = set and set.pieces or {}
    renderItemList(set and set.name or "Ensembles", pieces, ("%d pièces / variantes"):format(#pieces))
end

renderFavorites = function()
    local catalogByID = {}
    for _, row in ipairs(addon.catalog) do catalogByID[row[1]] = row end
    local pieces = {}
    for _, id in ipairs(settings.catalogFavorites) do
        local row = catalogByID[id] or { [1] = id, [3] = 0, [12] = "Objet #" .. id, [18] = {} }
        local source = row[13] and matchingSource(row, viewFaction, "all", 60)
        pieces[#pieces + 1] = { row = row, source = source or "Source non renseignée pour cette faction" }
    end
    local status = #pieces == 1 and "1 pièce suivie" or ("%d pièces suivies"):format(#pieces)
    renderItemList("Favoris", pieces, status)
end

local function createSetPane()
    local pane = CreateFrame("Frame", nil, window)
    pane:SetSize(562, 424)
    pane:SetPoint("TOPLEFT", window, "TOPLEFT", 16, -113)
    window.setPane = pane
    surface(pane, 0, 0, 562, 424, 0.10, 0.071, 0.058)
    label(pane, "GameFontNormal", "TOPLEFT", pane, "TOPLEFT", 12, -9)
        :SetText("Ensembles de ta classe et de la faction sélectionnée")
    for i = 1, SET_PAGE_SIZE do
        local button = control(pane, "", 538, 12, -33 - (i - 1) * 29)
        button.caption:ClearAllPoints()
        button.caption:SetPoint("LEFT", button, "LEFT", 12, 0)
        button:SetScript("OnClick", function(self)
            local entry = self.treeEntry
            if not entry then return end
            if entry.group then
                collapsedSets[entry.group] = not collapsedSets[entry.group]
                renderSetList()
            else
                selectedSet, page = entry.set.id, 1
                renderSetList()
                renderRanks()
            end
        end)
        setButtons[i] = button
    end
    window.setPrevious = control(pane, "Précédent", 91, 12, -388)
    window.setNext = control(pane, "Suivant", 91, 459, -388)
    window.setPageText = label(pane, "GameFontHighlightSmall", "TOP", pane, "TOP", 0, -395)
    window.setPrevious:SetScript("OnClick", function() setPage = setPage - 1
        renderSetList() end)
    window.setNext:SetScript("OnClick", function() setPage = setPage + 1
        renderSetList() end)
end

local function refreshNames(_, _, id, loaded)
    if not loaded then return end
    for _, buttons in ipairs({rows, cards}) do
        for _, button in ipairs(buttons) do
            if button.entry and button.entry.row[1] == id then itemName(button) end
        end
    end
end

local function applySkin()
    local useGloss = glossy()
    local alpha = useGloss and 0 or 1
    window:SetBackdropColor(0.55, 0.36, 0.29, 0.98 * alpha)
    window:SetBackdropBorderColor(1, 1, 1, alpha)
    window.glossShell:SetShown(useGloss)
    for _, trim in ipairs(window.trim) do trim:SetShown(not useGloss) end
    window.title:ClearAllPoints()
    if useGloss then
        window.title:SetPoint("TOP", window, "TOP", 0, -13)
    else
        window.title:SetPoint("TOP", window.trim[1], "TOP", 0, -14)
    end
    for _, surfaceData in ipairs(styleSurfaces) do paint(unpack(surfaceData)) end
    for _, button in ipairs(styleButtons) do setSelected(button, button.isSelected == true) end
    window.style:SetText(useGloss and "Style · Brillant" or "Style · Classique")
end

local function createWindow()
    window = CreateFrame("Frame", "YCMGearCatalogWindow", UIParent, "BackdropTemplate")
    window:SetSize(WIDTH, HEIGHT)
    window:SetPoint("CENTER")
    window:SetFrameStrata("DIALOG")
    window:SetMovable(true)
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    window:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 24,
        tile = true, tileSize = 32,
        insets = { left = 8, right = 8, top = 8, bottom = 8 },
    })
    window.glossShell = window:CreateTexture(nil, "BACKGROUND", nil, -7)
    window.glossShell:SetAllPoints()
    window.glossShell:SetTexture(media .. "RoundShell")
    local trim = window:CreateTexture(nil, "ARTWORK")
    trim:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
    trim:SetTexCoord(0.31, 0.67, 0, 0.63)
    trim:SetSize(322, 40)
    trim:SetPoint("TOP", window, "TOP", 0, 12)
    window.trim = {trim}
    for _, edge in ipairs({
        { point = "RIGHT", target = "LEFT", first = 0.21, last = 0.31 },
        { point = "LEFT", target = "RIGHT", first = 0.67, last = 0.77 },
    }) do
        local endcap = window:CreateTexture(nil, "ARTWORK")
        endcap:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
        endcap:SetTexCoord(edge.first, edge.last, 0, 0.63)
        endcap:SetSize(30, 40)
        endcap:SetPoint(edge.point, trim, edge.target)
        window.trim[#window.trim + 1] = endcap
    end
    window.title = label(window, "GameFontNormalLarge", "TOP", trim, "TOP", 0, -14)
    window.title:SetText("YCMGear · Catalogue d’équipement")
    window.factionButtons = {}
    local factionX = 16
    for _, mode in ipairs(factionModes) do
        local width = mode == 0 and 104 or 77
        local button = control(window, factionNames[mode], width, factionX, -12)
        button:SetScript("OnClick", function()
            settings.catalogFaction = mode
            render()
        end)
        window.factionButtons[mode] = button
        factionX = factionX + width + 5
    end
    window.level = label(window, "GameFontHighlightSmall", "TOPRIGHT", window, "TOPRIGHT", -151, -20)
    window.level:SetTextColor(1, 0.78, 0.48)
    window.levelInput = CreateFrame("EditBox", nil, window, "InputBoxTemplate")
    window.levelInput:SetSize(35, 22)
    window.levelInput:SetPoint("TOPRIGHT", window, "TOPRIGHT", -105, -13)
    window.levelInput:SetNumeric(true)
    window.levelInput:SetMaxLetters(2)
    window.levelInput:SetAutoFocus(false)
    window.levelInput:SetScript("OnEnterPressed", function(self)
        local requested = tonumber(self:GetText())
        if requested and requested >= 1 and requested <= 60 and requested % 1 == 0 then previewLevel = requested end
        self:ClearFocus()
        render()
    end)
    window.levelInput:SetScript("OnEscapePressed", function(self)
        self:SetText(tostring(previewLevel or UnitLevel("player")))
        self:ClearFocus()
    end)
    window.resetLevel = control(window, "Mon niv.", 60, 900, -12)
    window.resetLevel:SetScript("OnClick", function()
        previewLevel = nil
        window.levelInput:ClearFocus()
        render()
    end)

    local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", window, "TOPRIGHT", -4, -4)
    tinsert(UISpecialFrames, "YCMGearCatalogWindow")

    for i, spec in ipairs(specs) do
        local icon = specIcons[spec[1]] or "INV_Chest_Chain"
        local tab = control(window, shortSpec[spec[1]] or spec[2], 129, 16 + (i - 1) * 134, -47, icon)
        tab:SetScript("OnClick", function()
            selectedSpec = i
            settings.catalogSpec = spec[1]
            render()
        end)
        specTabs[i] = tab
    end
    label(window, "GameFontNormalSmall", "TOPLEFT", window, "TOPLEFT", 644, -29):SetText("Sources")
    for i, filter in ipairs(filters) do
        local button = control(window, filter.text, 114, 624 + (i - 1) * 119, -47, filter.icon)
        button:SetScript("OnClick", function()
            settings.catalogSource = filter.key
            render()
        end)
        filterButtons[i] = button
    end
    window.gearTab = control(window, "Classement", 111, 16, -77)
    window.setsTab = control(window, "Ensembles", 111, 132, -77)
    window.favoritesTab = control(window, "Favoris", 90, 248, -77)
    window.favoritesTab:SetScript("OnClick", function()
        activeTab, page = "favorites", 1
        render()
    end)
    window.gearTab:SetScript("OnClick", function()
        activeTab = "gear"
        render()
    end)
    window.setsTab:SetScript("OnClick", function()
        activeTab = "sets"
        render()
    end)
    label(window, "GameFontHighlightSmall", "TOPLEFT", window, "TOPLEFT", 350, -85)
        :SetText("Score par pièce · Maj + clic pour partager")
    window.pve = control(window, "PvE", 69, 624, -77, "INV_Shield_05")
    window.pve:SetScript("OnClick", function()
        settings.catalogActivity = "pve"
        render()
    end)
    window.pvp = control(window, "PvP", 69, 699, -77, "Ability_DualWield")
    window.pvp:SetScript("OnClick", function()
        settings.catalogActivity = "pvp"
        render()
    end)
    window.bindingFilter = control(window, "", 206, 778, -77, "INV_Misc_Key_03")
    window.bindingFilter:SetScript("OnClick", function()
        settings.catalogBinding = (settings.catalogBinding or 1) % #bindingFilters + 1
        render()
    end)
    createOverview()
    createSetPane()
    createRanks()
    createAcquisition()
    label(window, "GameFontDisableSmall", "BOTTOMLEFT", window, "BOTTOMLEFT", 17, 13)
        :SetText("Phase 1 · Classement par score indicatif · * Effets, ensembles et suffixes hors score")

    window.style = control(window, "", 150, 831, -539)
    window.style:SetScript("OnClick", function()
        settings.catalogStyle = glossy() and "classic" or "gloss"
        applySkin()
    end)
    applySkin()

    window:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    window:RegisterEvent("PLAYER_LEVEL_UP")
    window:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    window:SetScript("OnEvent", function(self, event, ...)
        if not self:IsShown() then return end
        if event == "PLAYER_LEVEL_UP" then
            C_Timer.After(0, function() if self:IsShown() then render() end end)
        elseif event == "PLAYER_EQUIPMENT_CHANGED" then
            if activeTab == "gear" then updateOverviewEquipped() end
            if self.rankPane:IsShown() then renderRanks() end
        else
            refreshNames(self, event, ...)
        end
    end)
end

function addon.toggleCatalog(playerSpecs, characterSettings)
    if window and window:IsShown() then window:Hide(); return end
    if not window then
        specs, selectedSpec, settings = playerSpecs, 1, characterSettings
        settings.catalogFavorites = settings.catalogFavorites or {}
        for i, spec in ipairs(specs) do
            if spec[1] == settings.catalogSpec then
                selectedSpec = i
                break
            end
        end
        createWindow()
    end
    if UIParent then
        window:SetScale(math.min(1, (UIParent:GetWidth() - 24) / WIDTH, (UIParent:GetHeight() - 24) / HEIGHT))
    end
    render()
    window:Show()
end

function addon.createCatalogButton(playerSpecs, characterSettings)
    if not Minimap or YCMGearMinimapButton then return end
    local button = CreateFrame("Button", "YCMGearMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    button:SetClampedToScreen(true)
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER")
    local texture = "Interface\\Icons\\INV_Chest_Chain"
    if SetPortraitToTexture then SetPortraitToTexture(icon, texture) else icon:SetTexture(texture) end
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")

    local function place()
        local angle = characterSettings.catalogMinimapAngle or math.rad(145)
        local x = math.cos(angle) * (Minimap:GetWidth() / 2 + 5)
        local y = math.sin(angle) * (Minimap:GetHeight() / 2 + 5)
        button:ClearAllPoints()
        button:SetPoint("CENTER", Minimap, "CENTER", x, y)
    end

    local function followCursor()
        local centerX, centerY = Minimap:GetCenter()
        if not centerX then return end
        local cursorX, cursorY = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale()
        characterSettings.catalogMinimapAngle = math.atan2(cursorY / scale - centerY, cursorX / scale - centerX)
        place()
    end

    button:SetScript("OnClick", function() addon.toggleCatalog(playerSpecs, characterSettings) end)
    button:SetScript("OnDragStart", function(self)
        tooltipLeave(self)
        self:SetScript("OnUpdate", followCursor)
        followCursor()
    end)
    button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    button:SetScript("OnShow", place)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("YCMGear", 1, 0.79, 0.49)
        GameTooltip:AddLine("Cliquer pour ouvrir le catalogue", 1, 1, 1)
        GameTooltip:AddLine("Glisser pour déplacer le bouton", 0.75, 0.68, 0.60)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", tooltipLeave)
    place()
end

local catalogItemIDs

local function merchantCosts(index, hasExtendedCost)
    local costs = {}
    if not hasExtendedCost then return costs, true end
    if not GetMerchantItemCostInfo or not GetMerchantItemCostItem then return costs, false end
    local ok, count = pcall(GetMerchantItemCostInfo, index)
    if not ok or type(count) ~= "number" or count < 1 then return costs, false end
    local complete = true
    for costIndex = 1, count do
        local read, _, amount, link, name = pcall(GetMerchantItemCostItem, index, costIndex)
        if read and type(amount) == "number" and amount > 0 then
            local costName = name or (link and link:match("|h%[(.-)%]|h"))
            costs[#costs + 1] = ("%d × %s"):format(amount, costName or "monnaie ou objet non identifié")
        else
            complete = false
        end
    end
    return costs, complete
end

function addon.recordMerchant(characterSettings)
    if not GetMerchantNumItems or not GetMerchantItemID or not C_MerchantFrame or not C_MerchantFrame.GetItemInfo then return end
    local guid = UnitGUID("npc")
    if (issecretvalue and issecretvalue(guid)) or not guid then return end
    local npcID = tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
    if not npcID then return end
    if not catalogItemIDs then
        catalogItemIDs = {}
        for _, row in ipairs(addon.catalog) do catalogItemIDs[row[1]] = true end
    end
    for index = 1, GetMerchantNumItems() do
        local itemID = GetMerchantItemID(index)
        if catalogItemIDs[itemID] then
            local info = C_MerchantFrame.GetItemInfo(index)
            if info and type(info.price) == "number" then
                local costs, complete = merchantCosts(index, info.hasExtendedCost)
                characterSettings.merchantOffers = characterSettings.merchantOffers or {}
                local offers = characterSettings.merchantOffers[npcID] or {}
                characterSettings.merchantOffers[npcID] = offers
                local previous = offers[itemID]
                if complete or not previous or not previous.complete then
                    offers[itemID] = {
                        copper = info.price, quantity = math.max(1, info.stackCount or 1),
                        costs = costs, complete = complete,
                    }
                end
            end
        end
    end
end
