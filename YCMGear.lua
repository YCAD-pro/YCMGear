local _, addon = ...
local db, specs
local carried = {}
local bankOpen, scanQueued = false, false
local slotNames = {
    INVTYPE_HEAD = "head", INVTYPE_NECK = "neck", INVTYPE_SHOULDER = "shoulder",
    INVTYPE_CLOAK = "back", INVTYPE_CHEST = "chest", INVTYPE_ROBE = "chest",
    INVTYPE_WRIST = "wrist", INVTYPE_HAND = "hands", INVTYPE_WAIST = "waist",
    INVTYPE_LEGS = "legs", INVTYPE_FEET = "feet", INVTYPE_FINGER = "ring",
    INVTYPE_TRINKET = "trinket", INVTYPE_WEAPON = "onehand",
    INVTYPE_WEAPONMAINHAND = "mainhand", INVTYPE_WEAPONOFFHAND = "offhand",
    INVTYPE_2HWEAPON = "twohand", INVTYPE_SHIELD = "shield", INVTYPE_HOLDABLE = "held",
    INVTYPE_RANGED = "ranged", INVTYPE_RANGEDRIGHT = "ranged",
    INVTYPE_THROWN = "ranged", INVTYPE_RELIC = "relic",
}
local paired = { ring = true, trinket = true }
local weaponSlots = {
    onehand = true, mainhand = true, offhand = true, twohand = true, ranged = true,
}

local knownStats = {}
for _, stat in ipairs(addon.stats) do
    for i = 3, #stat do knownStats[stat[i]] = true end
end

local function itemKey(link)
    return link:match("|H(item:[^|]+)|h") or link
end

local function escapePattern(text)
    return (text:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1"))
end

local function weaponDpsPattern()
    if type(DPS_TEMPLATE) ~= "string" then return nil end
    local prefix, suffix = DPS_TEMPLATE:match("^(.-)%%[%d%.$]*[fgs](.*)$")
    if prefix then
        return "^%s*" .. escapePattern(prefix) .. "(%d+[.,]?%d*)" .. escapePattern(suffix) .. "%s*$"
    end
end

local function readWeapon(item, tooltipData)
    local pattern = weaponDpsPattern()
    local statsDps = item.stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT
    if type(statsDps) == "number" and statsDps > 0 then item.dps = statsDps end
    local data = tooltipData or (C_TooltipInfo and C_TooltipInfo.GetHyperlink(item.link))
    if not data or not data.lines then return end
    local requirement = Enum.TooltipDataLineType and Enum.TooltipDataLineType.UsageRequirement
    for _, line in ipairs(data.lines) do
        if not item.dps and pattern and type(line.leftText) == "string" then
            local raw = line.leftText:match(pattern)
            if raw then item.dps = tonumber((raw:gsub(",", "."))) end
        end
        if requirement and line.type == requirement and line.usable == false then
            item.blocked = line.leftText or "Prérequis non rempli"
        elseif item.subtype and line.rightText == item.subtype then
            local color = line.rightColor
            if color and color.r and color.g and color.b
                and color.r > 0.8 and color.g < 0.35 and color.b < 0.35 then
                item.blocked = "Maîtrise requise : " .. item.subtype
            end
        end
    end
end

local function readItem(link)
    local id, _, subtype, equipLoc, icon, classID, subclass = C_Item.GetItemInfoInstant(link)
    local slot = slotNames[equipLoc]
    if not id or not slot then return nil end
    local name, _, quality, _, requiredLevel, _, _, _, _, _, price, _, _, _, _, setID =
        C_Item.GetItemInfo(link)
    local stats = name and C_Item.GetItemStats(link)
    if not stats then return nil, true end
    local special = (setID and setID > 0) or C_Item.GetItemSpell(link)
    if quality and quality >= 3 then special = true end
    for key in pairs(stats) do
        if not knownStats[key] then special = true end
    end
    return {
        link = link, id = id, key = itemKey(link), slot = slot, stats = stats, icon = icon,
        level = requiredLevel or 0, price = price or 0, special = special,
        classID = classID, subclass = subclass, subtype = subtype,
    }
end

local function scanBag(destination, bag, source)
    local size = C_Container.GetContainerNumSlots(bag) or 0
    for slot = 1, size do
        local link = C_Container.GetContainerItemLink(bag, slot)
        if link then
            destination[#destination + 1] = { link = link, source = source }
        elseif C_Container.GetContainerItemInfo(bag, slot) then
            destination[#destination + 1] = { source = source }
        end
    end
    return size
end

local function scanCarried()
    local items = {}
    for slot = 1, 19 do
        local link = GetInventoryItemLink("player", slot)
        if link then items[#items + 1] = { link = link, source = "Équipé", slot = slot } end
    end
    for bag = 0, NUM_BAG_SLOTS or 4 do scanBag(items, bag, "Sacs") end
    carried = items
end

local function scanBank()
    local items, slots = {}, 0
    local indexes = Enum.BagIndex
    for tab = 1, 9 do
        local bag = indexes["CharacterBankTab_" .. tab]
        if bag then slots = slots + scanBag(items, bag, "Banque") end
    end
    if slots > 0 then db.bank, db.bankAt = items, time() end
end

local function queueScan()
    if scanQueued then return end
    scanQueued = true
    C_Timer.After(0, function()
        scanQueued = false
        scanCarried()
        if bankOpen then scanBank() end
    end)
end

local function statValue(item, stat)
    if stat[1] == "dps" then return item.dps or 0 end
    local value = 0
    for i = 3, #stat do value = value + (item.stats[stat[i]] or 0) end
    return value
end

local meleeWeaponWeights = { melee = 3, enhance = 3, agile = 3, tank = 2, spellTank = 1 }

local function dpsWeight(item, spec, custom)
    if not weaponSlots[item.slot] then return 0 end
    if custom.dps then return custom.dps end
    if item.slot == "ranged" then return spec[3] == "ranged" and 3 or 0 end
    return meleeWeaponWeights[spec[3]] or 0
end

local function score(item, spec, activity)
    local weights = addon.templates[spec[3]]
    local pvp = activity == "pvp"
    local adjusted = pvp and addon.pvpWeights[spec[3]] or nil
    local saved = pvp and db.pvpWeights or db.weights
    local custom = saved[spec[1]] or {}
    local total = 0
    for _, stat in ipairs(addon.stats) do
        local key = stat[1]
        local value = custom[key] or (adjusted and adjusted[key]) or weights[key] or 0
        local weight = key == "dps" and dpsWeight(item, spec, custom) or value
        total = total + statValue(item, stat) * weight
    end
    return total
end

addon.score = score

local function weaponInventorySlot(item)
    if item.slot == "ranged" then return 18 end
    if item.slot == "offhand" then return 17 end
    return 16
end

local function sameSlot(item, other, equippedSlot)
    if not weaponSlots[item.slot] then return item.slot == other.slot end
    if not weaponSlots[other.slot] then return false end
    local slot = weaponInventorySlot(item)
    local otherSlot = equippedSlot or weaponInventorySlot(other)
    if not equippedSlot and other.slot == "onehand" and slot == 17 then otherSlot = 17 end
    return slot == otherSlot and (item.slot == "twohand") == (other.slot == "twohand")
end

local function inventory(item)
    local owned, equipped, complete, worn = {}, {}, true, false
    local function collect(records)
        for _, record in ipairs(records) do
            local other, pending
            if record.link then other, pending = readItem(record.link) end
            if pending or not record.link then complete = false end
            if other and other.key == item.key and record.slot then worn = true end
            if other and sameSlot(item, other, record.slot) then
                if weaponSlots[other.slot] then readWeapon(other) end
                other.source = record.source
                if other.level <= UnitLevel("player") and not other.blocked then
                    owned[#owned + 1] = other
                    if other.source == "Équipé" then equipped[#equipped + 1] = other end
                end
            end
        end
    end
    collect(carried)
    collect(db.bank or {})
    return owned, equipped, complete, worn
end

local function best(items, spec, capacity, excluded)
    local sorted = {}
    for _, other in ipairs(items) do
        if other.key ~= excluded then
            sorted[#sorted + 1] = { item = other, points = score(other, spec) }
        end
    end
    table.sort(sorted, function(a, b) return a.points > b.points end)
    local first = sorted[1]
    if capacity == 1 or not first then return first, nil end
    for i = 2, #sorted do
        if sorted[i].item.id ~= first.item.id then return first, sorted[i] end
    end
    return first, nil
end

local function add(tooltip, line)
    tooltip:AddLine(line, 0.80, 0.87, 1, true)
end

local shortSpecs = {
    betes = "Bêtes", demonologie = "Démono", amelioration = "Amélio", restauration = "Resto",
}
local sourceIcons = {
    ["Équipé"] = "INV_Chest_Chain",
    ["Sacs"] = "INV_Misc_Bag_08",
    ["Banque"] = "INV_Box_01",
}

local function texture(file)
    return file and ("|T%s:13:13:0:0|t "):format(tostring(file)) or ""
end

local function rankText(specID, id, detailed)
    local profile = db.ranks[db.phase] and db.ranks[db.phase][specID]
    local row = profile and profile[id]
    if not row then return "" end
    local labels = {}
    if row.pre then labels[#labels + 1] = row.pre == 1 and "Pré-BiS (manuel)" or ("Pré-BiS manuel n°" .. row.pre) end
    if row.raid then labels[#labels + 1] = row.raid == 1 and "BiS (manuel)" or ("BiS manuel n°" .. row.raid) end
    return " · " .. table.concat(labels, " · ") .. (detailed and (" [" .. db.phase .. "]") or "")
end

local function tooltipItem(tooltip, data)
    if not db or not IsShiftKeyDown() or InCombatLockdown() then return end
    if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
    local _, link = tooltip:GetItem()
    if issecretvalue and issecretvalue(link) then return end
    if not link then return end
    local item = readItem(link)
    if not item then return end

    local weapon = weaponSlots[item.slot]
    if weapon then readWeapon(item, data and data.lines and data or nil) end
    local owned, equipped, complete, worn = inventory(item)
    local equippedWeapon = weapon and equipped[1]
    local rawReference = equippedWeapon
    if weapon and not rawReference then
        local equippedLink = GetInventoryItemLink("player", weaponInventorySlot(item))
        rawReference = equippedLink and readItem(equippedLink)
        if rawReference and weaponSlots[rawReference.slot] then readWeapon(rawReference) end
    end
    local guid = data and data.guid
    local location = guid and C_Item.GetItemLocation and C_Item.GetItemLocation(guid)
    local bag, bagSlot
    if location and location.IsBagAndSlot and location:IsBagAndSlot() then
        bag, bagSlot = location:GetBagAndSlot()
    end
    local inBags = bag and bag >= 0 and bag <= (NUM_BAG_SLOTS or 4)
        and C_Container.GetContainerItemLink(bag, bagSlot) == link
    local capacity = paired[item.slot] and 2 or 1
    local tracked, keep, upgrade, sell = 0, false, false, true
    local manual = item.special or paired[item.slot] or weaponSlots[item.slot]
        or item.slot == "shield" or item.slot == "held" or item.slot == "relic"
    local detailed = IsControlKeyDown()
    tooltip:AddLine(" ")
    add(tooltip, detailed and "YCMGear · Comparaison" or "YCMGear · Écart vs équipé")
    if not db.bankAt then
        add(tooltip, "Banque à consulter")
    elseif detailed then
        add(tooltip, "Banque du " .. date("%d/%m à %H:%M", db.bankAt))
    end
    if weapon then
        if item.dps and rawReference and rawReference.dps then
            add(tooltip, ("DPS arme %.1f (%+.1f vs équipée)"):format(item.dps, item.dps - rawReference.dps))
        elseif item.dps then
            add(tooltip, ("DPS arme %.1f"):format(item.dps))
        else
            add(tooltip, "DPS de l’arme indisponible")
        end
    end
    for _, spec in ipairs(specs) do
        if db.enabled[spec[1]] ~= false then
            tracked = tracked + 1
            local points = score(item, spec)
            local equippedFirst, equippedSecond = best(equipped, spec, capacity)
            local wornComparison = capacity == 1 and equippedFirst or equippedSecond
            local gain = points - (wornComparison and wornComparison.points or 0)
            local first, second = best(owned, spec, capacity, item.key)
            local replacement = capacity == 1 and first or second
            local stillUseful = not replacement or points >= replacement.points
            keep = keep or stillUseful
            upgrade = upgrade or gain > 0 and stillUseful
            sell = sell and not stillUseful and replacement.item.subclass == item.subclass
                and replacement.item.classID == item.classID and not replacement.item.special
            local label = not detailed and shortSpecs[spec[1]] or spec[2]
            local rank = rankText(spec[1], item.id, detailed)
            local comparison
            if weapon and not wornComparison then
                comparison = "pas de comparatif"
            elseif weapon and (not item.dps or not wornComparison.item.dps) then
                comparison = "DPS incomplet"
            else
                comparison = detailed and ("%+.1f vs équipé"):format(gain) or ("%+.1f"):format(gain)
            end
            local row = ("%s · %.1f pts (%s)%s"):format(label, points, comparison, rank)
            local option = replacement and replacement.item
            local sourceIcon = option and sourceIcons[option.source]
            if not detailed and sourceIcon then
                row = texture("Interface\\Icons\\" .. sourceIcon) .. row
            end
            add(tooltip, row)
            if detailed and option then
                add(tooltip, ("  %s%s · %s · %.1f pts"):format(
                    texture(option.icon), option.source, option.link, replacement.points))
            end
            if detailed and wornComparison then
                local changes = {}
                for _, stat in ipairs(addon.stats) do
                    local delta = statValue(item, stat) - statValue(wornComparison.item, stat)
                    if stat[1] ~= "dps" and delta ~= 0 then
                        changes[#changes + 1] = ("%+g %s"):format(delta, stat[2])
                    end
                end
                if #changes > 0 then add(tooltip, "  " .. table.concat(changes, " · ")) end
            end
        end
    end

    local verdict
    if item.level > UnitLevel("player") then verdict = "Non équipable · Niveau requis " .. item.level
    elseif item.blocked then verdict = "Non équipable · " .. item.blocked
    elseif db.keep[item.id] then verdict = "Toujours garder"
    elseif tracked == 0 then verdict = "Aucun profil suivi. Voir /ycm profils."
    elseif worn then verdict = "Déjà équipé"
    elseif manual then verdict = "À vérifier · effets, restrictions ou combinaison d’équipement"
    elseif not complete then verdict = "À vérifier · données d’objets en cours de chargement"
    elseif upgrade then verdict = "À envisager pour équiper · voir les scores par spé"
    elseif keep then verdict = "À garder · utile pour au moins une spé suivie"
    elseif sell and inBags and db.bankAt and item.price > 0 then verdict = "Vente conseillée selon les profils suivis"
    else verdict = "À vérifier · ensemble des remplacements à confirmer" end
    if not detailed then
        if not verdict:match("^Non équipable") then verdict = verdict:match("^(.-) · ") or verdict end
        if verdict == "Vente conseillée selon les profils suivis" then verdict = "Vente conseillée" end
        add(tooltip, verdict .. " · Ctrl pour détailler")
    else
        add(tooltip, verdict)
    end
    tooltip:Show()
end

local function say(message) print("|cff80caffYCMGear|r " .. message) end

local function showHelp()
    say("/ycm liste · meilleures pièces du catalogue pour ton niveau")
    say("Maj au survol pour le résumé, Maj + Ctrl pour les détails. Ouvre ta banque pour la mémoriser.")
    say("/ycm profils · /ycm suivre <spé> · /ycm ignorer <spé>")
    say("/ycm poids <spé> <stat> <nombre> · /ycm poidspvp <spé> <stat> <nombre> · /ycm stats")
    say("/ycm garder <ID ou lien> · /ycm oublier <ID ou lien>")
    say("/ycm phase <nom> · /ycm rang <spé> <pre|raid> <rang> <ID ou lien> (0 pour retirer)")
end

local function slash(message)
    local command, args = message:match("^(%S+)%s*(.*)$")
    if command == "liste" then
        addon.toggleCatalog(specs, db)
        return
    elseif command == "profils" then
        for _, spec in ipairs(specs) do
            say(spec[1] .. " · " .. spec[2] .. (db.enabled[spec[1]] == false and " · ignoré" or " · suivi"))
        end
        return
    elseif command == "stats" then
        for _, stat in ipairs(addon.stats) do say(stat[1] .. " · " .. stat[2]) end
        return
    elseif command == "phase" and args:match("%S") then
        db.phase = args
        say("Phase affichée · " .. db.phase)
        return
    elseif command == "garder" or command == "oublier" then
        local id = tonumber(args:match("|Hitem:(%d+)") or args)
        if id and id > 0 and id % 1 == 0 then
            db.keep[id] = command == "garder" or nil
            say((db.keep[id] and "Toujours garder " or "Protection retirée pour ") .. id)
            return
        end
    end

    local specID, rest = (args or ""):match("^(%S+)%s*(.*)$")
    for _, spec in ipairs(specs) do
        if specID == spec[1] then
            if command == "suivre" or command == "ignorer" then
                db.enabled[specID] = command == "suivre"
                say(spec[2] .. (db.enabled[specID] and " · suivi" or " · ignoré"))
                return
            elseif command == "poids" or command == "poidspvp" then
                local key, raw = rest:match("^(%S+)%s+(%S+)$")
                local value = tonumber(raw)
                for _, stat in ipairs(addon.stats) do
                    if key == stat[1] and value and value >= 0 and value <= 10000 then
                        local saved = command == "poidspvp" and db.pvpWeights or db.weights
                        saved[specID] = saved[specID] or {}
                        saved[specID][key] = value
                        local activity = command == "poidspvp" and "PvP" or "PvE"
                        say(spec[2] .. " · " .. activity .. " · " .. stat[2] .. " = " .. value)
                        return
                    end
                end
            elseif command == "rang" then
                local mode, rank, ref = rest:match("^(%S+)%s+(%d+)%s+(.+)$")
                local id = ref and tonumber(ref:match("|Hitem:(%d+)") or ref)
                if (mode == "raid" or mode == "pre") and id and id > 0 and id % 1 == 0 then
                    db.ranks[db.phase] = db.ranks[db.phase] or {}
                    local phase = db.ranks[db.phase]
                    phase[specID] = phase[specID] or {}
                    local profile = phase[specID]
                    profile[id] = profile[id] or {}
                    profile[id][mode] = tonumber(rank) > 0 and tonumber(rank) or nil
                    if not next(profile[id]) then profile[id] = nil end
                    say("Rang mis à jour · " .. spec[2] .. " · " .. db.phase .. " · " .. id)
                    return
                end
            end
        end
    end
    showHelp()
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED",
    "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "BANK_TABS_CHANGED", "BANK_TAB_SETTINGS_UPDATED",
    "MERCHANT_SHOW", "MERCHANT_UPDATE" }) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        YCMGearDB = YCMGearDB or {}
        db = YCMGearDB
        db.enabled = db.enabled or {}
        db.weights = db.weights or {}
        db.pvpWeights = db.pvpWeights or {}
        db.keep = db.keep or {}
        db.ranks = db.ranks or {}
        db.phase = db.phase or "défaut"
        specs = addon.specs[select(2, UnitClass("player"))]
            or { { "degats", "Dégâts", "melee" }, { "soins", "Soins", "heal" }, { "tank", "Tank", "tank" } }
        SLASH_YCMGEAR1 = "/ycm"
        SlashCmdList.YCMGEAR = slash
        addon.createCatalogButton(specs, db)
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, tooltipItem)
    elseif event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE" then
        if db then addon.recordMerchant(db) end
        return
    elseif event == "BANKFRAME_OPENED" then
        bankOpen = true
    elseif event == "BANKFRAME_CLOSED" then
        bankOpen = false
    end
    if db then queueScan() end
end)
