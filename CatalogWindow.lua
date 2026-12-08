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
local window, specs, selectedSpec, settings, selectedSlot, rankings, viewFaction
local page, pageCount, equippedRank = 1, 1, nil
local previewLevel
local factionNames = { [0] = "Neutre", [1] = "Alliance", [2] = "Horde" }
local factionModes = { 0, 2, 1 }
local rows, cards, specTabs, filterButtons = {}, {}, {}, {}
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

local function surface(parent, x, y, width, height, r, g, b)
    local texture = fill(parent, "BACKGROUND", r, g, b)
    texture:SetSize(width, height)
    texture:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
end

local function control(parent, text, width, x, y, icon)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, 25)
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    button.background = fill(button, "BACKGROUND", 0.19, 0.115, 0.090)
    button.background:SetAllPoints()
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
    if button.accent then button.accent:SetShown(active) end
    if active then
        button.background:SetColorTexture(0.43, 0.13, 0.09, 1)
        button.caption:SetTextColor(1, 0.89, 0.68)
    else
        button.background:SetColorTexture(0.19, 0.115, 0.090, 1)
        button.caption:SetTextColor(0.88, 0.77, 0.63)
    end
end

local function tooltipEnter(self)
    if not self.entry then return end
    GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
    GameTooltip:SetItemByID(self.entry.row[1])
    GameTooltip:AddLine(self.entry.source, 1, 0.78, 0.48, true)
    if self.hasAcquisition then GameTooltip:AddLine("Cliquer pour voir comment l’obtenir", 0.82, 0.73, 0.61) end
    GameTooltip:Show()
end

local function tooltipLeave(self)
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

local function itemName(button)
    local entry = button.entry
    local item = entry.row
    local name = C_Item.GetItemNameByID(item[1])
    button.name:SetText((name or item[12]) .. (item[14] and " *" or ""))
    local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[item[17]]
    if color then
        button.name:SetTextColor(color.r, color.g, color.b)
    else
        button.name:SetTextColor(0.88, 0.91, 0.94)
    end
    return name
end

local function showEntry(button, entry)
    button.entry = entry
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

local function renderRanks()
    window.acquisition:Hide()
    window.rankPane:Show()
    local group = rankedSlot(selectedSlot)
    local list = rankings[group] or {}
    pageCount = math.max(1, math.ceil(#list / PAGE_SIZE))
    page = math.min(page, pageCount)
    local title = group == 11 and "Anneaux" or group == 13 and "Bijoux" or slots[group]
    window.rankTitle:SetText(title)
    local countText = #list == 1 and "1 pièce classée" or ("%d pièces classées"):format(#list)
    window.rankStatus:SetText(#list > 0 and countText or "Aucune pièce avec ce filtre")
    local inventorySlot = equipmentSlots[selectedSlot]
    local equippedID = GetInventoryItemID and GetInventoryItemID("player", inventorySlot)
    equippedRank = nil
    if equippedID then
        for position, entry in ipairs(list) do
            if entry.row[1] == equippedID then
                equippedRank = position
                break
            end
        end
    end
    if equippedRank then
        window.equippedStatus:SetText(("Ta pièce équipée · #%d"):format(equippedRank))
    elseif equippedID then
        window.equippedStatus:SetText("Ta pièce équipée est hors de cette liste")
    else
        window.equippedStatus:SetText("Emplacement vide")
    end
    window.jump:SetShown(equippedRank ~= nil)
    window.pageText:SetText(("%d / %d"):format(page, pageCount))
    window.previous:SetEnabled(page > 1)
    window.nextPage:SetEnabled(page < pageCount)
    for i, card in ipairs(cards) do
        local rankNumber = (page - 1) * PAGE_SIZE + i
        local entry = list[rankNumber]
        showEntry(card, entry)
        card:SetShown(entry ~= nil)
        card.equippedMarker:SetShown(rankNumber == equippedRank)
        card.equippedLabel:SetShown(rankNumber == equippedRank)
        if entry then
            card.rank:SetText(("#%d"):format(rankNumber))
            card.points:SetText(("%.1f pts"):format(entry.points))
            card.delta:SetText(rankNumber == 1 and "" or ("%+.1f vs #1"):format(entry.points - list[1].points))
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
    local result
    result, rankings = rank(specs[selectedSpec], class, level, viewFaction, mode, bindingMode, activity)
    setSelected(window.pve, activity == "pve")
    setSelected(window.pvp, activity == "pvp")
    window.bindingFilter:SetText("Liaison · " .. bindingFilters[bindingMode])

    window.level:SetText(previewLevel and ("Aperçu (actuel : %d)"):format(actualLevel) or "Niveau")
    window.levelInput:SetText(tostring(level))
    window.resetLevel:SetEnabled(previewLevel ~= nil)
    for i, button in ipairs(specTabs) do setSelected(button, i == selectedSpec) end
    for i, button in ipairs(filterButtons) do setSelected(button, filters[i].key == mode) end
    for i, row in ipairs(rows) do
        local best = result[i]
        showEntry(row, best)
        row.points:SetText(best and ("%.1f"):format(best.points) or "")
        if not selectedSlot and best then selectedSlot = i end
    end
    selectSlot(selectedSlot or 1)
end

local function itemButton(parent, width, height, x, y)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, height)
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    local highlight = fill(button, "HIGHLIGHT", 0.88, 0.55, 0.24, 0.11)
    highlight:SetAllPoints()
    button:SetHighlightTexture(highlight)

    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    button:SetScript("OnEnter", tooltipEnter)
    button:SetScript("OnLeave", tooltipLeave)
    return button
end

local function createOverview()
    surface(window, 16, -113, 562, 424, 0.10, 0.071, 0.058)
    surface(window, 16, -113, 562, 26, 0.24, 0.13, 0.087)
    label(window, "GameFontNormalSmall", "TOPLEFT", window, "TOPLEFT", 25, -121):SetText("Emplacement")
    label(window, "GameFontNormalSmall", "TOPLEFT", window, "TOPLEFT", 150, -121):SetText("Meilleure pièce")
    label(window, "GameFontNormalSmall", "TOPLEFT", window, "TOPLEFT", 356, -121):SetText("Où le trouver")
    label(window, "GameFontNormalSmall", "TOPLEFT", window, "TOPLEFT", 535, -121):SetText("Score")

    for i, slot in ipairs(slots) do
        local row = itemButton(window, 562, 22, 16, -139 - (i - 1) * 22)
        if i % 2 == 0 then
            local stripe = fill(row, "BACKGROUND", 0.20, 0.12, 0.085, 0.55)
            stripe:SetAllPoints()
        end
        row.selected = fill(row, "ARTWORK", 0.68, 0.22, 0.13, 0.24)
        row.selected:SetAllPoints()
        label(row, "GameFontHighlightSmall", "LEFT", row, "LEFT", 9, 0):SetText(slot)
        row.icon:SetSize(16, 16)
        row.icon:SetPoint("LEFT", row, "LEFT", 112, 0)
        row.name = label(row, "GameFontHighlightSmall", "LEFT", row, "LEFT", 134, 0, 195)
        row.source = label(row, "GameFontHighlightSmall", "LEFT", row, "LEFT", 340, 0, 161)
        row.source:SetTextColor(0.75, 0.65, 0.54)
        row.points = label(row, "GameFontHighlightSmall", "RIGHT", row, "RIGHT", -10, 0)
        row:SetScript("OnClick", function() selectSlot(i) end)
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

local function acquisitionText(item, faction)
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
            end
            sections[#sections + 1] = table.concat(lines, "\n")
        end
    end
    if #sections == 0 then return "Aucune source renseignée pour ta faction." end
    return table.concat(sections, "\n\n")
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
    pane.metadata:SetText(level .. binding)
    pane.body:SetText(acquisitionText(item, viewFaction))
    pane.content:SetHeight(math.max(1, pane.body:GetStringHeight() + 8))
    pane.scroll:UpdateScrollChildRect()
    pane.scroll:SetVerticalScroll(0)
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
    surface(pane, 13, -89, 368, 1, 0.35, 0.20, 0.12)

    local scroll = CreateFrame("ScrollFrame", nil, pane, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", pane, "TOPLEFT", 13, -101)
    scroll:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -30, 15)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(351, 1)
    scroll:SetScrollChild(content)
    pane.scroll, pane.content = scroll, content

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
    window.rankTitle = label(pane, "GameFontNormalLarge", "TOPLEFT", pane, "TOPLEFT", 13, -12)
    window.rankStatus = label(pane, "GameFontHighlightSmall", "TOPRIGHT", pane, "TOPRIGHT", -13, -16)
    window.equippedStatus = label(pane, "GameFontHighlightSmall", "TOPLEFT", pane, "TOPLEFT", 13, -39)
    window.equippedStatus:SetTextColor(0.96, 0.78, 0.52)
    window.jump = control(pane, "Aller au rang", 106, 276, -32)
    window.jump:SetScript("OnClick", function()
        if equippedRank then
            page = math.ceil(equippedRank / PAGE_SIZE)
            renderRanks()
        end
    end)

    for i = 1, PAGE_SIZE do
        local card = itemButton(pane, 370, 36, 12, -62 - (i - 1) * 40)
        card.hasAcquisition = true
        card:SetScript("OnClick", showAcquisition)
        local backdrop = fill(card, "BACKGROUND", 0.19, 0.108, 0.083)
        backdrop:SetAllPoints()
        card.equippedMarker = fill(card, "ARTWORK", 0.79, 0.50, 0.18)
        card.equippedMarker:SetPoint("TOPLEFT")
        card.equippedMarker:SetPoint("BOTTOMLEFT")
        card.equippedMarker:SetWidth(2)
        card.rank = label(card, "GameFontNormalSmall", "TOPLEFT", card, "TOPLEFT", 7, -7, 36)
        card.equippedLabel = label(card, "GameFontNormalSmall", "BOTTOMLEFT", card, "BOTTOMLEFT", 7, 3)
        card.equippedLabel:SetText("Équipé")
        card.icon:SetSize(24, 24)
        card.icon:SetPoint("LEFT", card, "LEFT", 45, 0)
        card.name = label(card, "GameFontHighlightSmall", "TOPLEFT", card, "TOPLEFT", 77, -6, 215)
        card.source = label(card, "GameFontHighlightSmall", "BOTTOMLEFT", card, "BOTTOMLEFT", 77, 6, 208)
        card.source:SetTextColor(0.81, 0.68, 0.54)
        card.points = label(card, "GameFontHighlightSmall", "TOPRIGHT", card, "TOPRIGHT", -8, -6)
        card.delta = label(card, "GameFontDisableSmall", "BOTTOMRIGHT", card, "BOTTOMRIGHT", -8, 6)
        cards[i] = card
    end

    window.previous = control(pane, "Précédent", 91, 12, -388)
    window.previous:SetScript("OnClick", function() changePage(-1) end)
    window.nextPage = control(pane, "Suivant", 91, 291, -388)
    window.nextPage:SetScript("OnClick", function() changePage(1) end)
    window.pageText = label(pane, "GameFontHighlightSmall", "TOP", pane, "TOP", 0, -395)
end

local function refreshNames(_, _, id, loaded)
    if not loaded then return end
    for _, buttons in ipairs({rows, cards}) do
        for _, button in ipairs(buttons) do
            if button.entry and button.entry.row[1] == id then itemName(button) end
        end
    end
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
    window:SetBackdropColor(0.55, 0.36, 0.29, 0.98)
    local trim = window:CreateTexture(nil, "ARTWORK")
    trim:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
    trim:SetTexCoord(0.31, 0.67, 0, 0.63)
    trim:SetSize(322, 40)
    trim:SetPoint("TOP", window, "TOP", 0, 12)
    for _, edge in ipairs({
        { point = "RIGHT", target = "LEFT", first = 0.21, last = 0.31 },
        { point = "LEFT", target = "RIGHT", first = 0.67, last = 0.77 },
    }) do
        local endcap = window:CreateTexture(nil, "ARTWORK")
        endcap:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
        endcap:SetTexCoord(edge.first, edge.last, 0, 0.63)
        endcap:SetSize(30, 40)
        endcap:SetPoint(edge.point, trim, edge.target)
    end
    label(window, "GameFontNormalLarge", "TOP", trim, "TOP", 0, -14):SetText("YCMGear · Catalogue d’équipement")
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
    label(window, "GameFontHighlightSmall", "TOPLEFT", window, "TOPLEFT", 17, -88)
        :SetText("Clique sur un emplacement pour ses rangs. Pour prévisualiser un niveau, saisis-le puis valide avec Entrée.")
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
    createRanks()
    createAcquisition()
    label(window, "GameFontDisableSmall", "BOTTOMLEFT", window, "BOTTOMLEFT", 17, 13)
        :SetText("Phase 1 · Rangs par pièce · * Effets spéciaux, ensembles et suffixes hors score")

    window:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    window:RegisterEvent("PLAYER_LEVEL_UP")
    window:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    window:SetScript("OnEvent", function(self, event, ...)
        if not self:IsShown() then return end
        if event == "PLAYER_LEVEL_UP" then
            C_Timer.After(0, function() if self:IsShown() then render() end end)
        elseif event == "PLAYER_EQUIPMENT_CHANGED" then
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
