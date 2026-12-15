local _, addon = ...

-- Point de départ réglable. Les coefficients sont des préférences de score.
addon.templates = {
    melee = { str = 2, agi = 1.5, ap = 1, hit = 2, crit = 1.5, haste = 1, sta = 0.15 },
    enhance = { str = 2.5, agi = 1, ap = 1, hit = 2, crit = 1.5, haste = 1, sta = 0.15 },
    agile = { str = 1, agi = 2.5, ap = 1, hit = 2, crit = 1.5, haste = 1, sta = 0.15 },
    ranged = { agi = 2.5, rap = 1, ap = 1, hit = 2, crit = 1.5, haste = 1, sta = 0.15 },
    caster = { int = 0.5, spell = 1.5, hit = 2, crit = 1, haste = 1, spi = 0.25, sta = 0.15 },
    heal = { int = 1, spell = 1.2, heal = 1.5, mp5 = 2, spi = 0.8, crit = 0.6, haste = 1, sta = 0.15 },
    tank = { sta = 2, armor = 0.1, defense = 2, dodge = 1.8, parry = 1.5, block = 1, str = 0.7, agi = 0.8, hit = 0.8 },
    bear = { sta = 2, armor = 0.15, defense = 1, dodge = 1.8, agi = 2, str = 0.7, hit = 0.8 },
    spellTank = { sta = 2, armor = 0.1, defense = 2, dodge = 1.8, parry = 1.5, block = 1, spell = 1, int = 0.7 },
}

-- Ajustements du score pour le JcJ, par rôle. Les autres poids reprennent le profil de base.
addon.pvpWeights = {
    melee = { sta = 2.2, armor = 0.02, crit = 2, hit = 0.9 },
    enhance = { sta = 3, armor = 0.02, crit = 2, hit = 0.9, int = 1, spell = 0.6 },
    agile = { sta = 2.2, armor = 0.02, crit = 2, hit = 0.9 },
    ranged = { sta = 2.2, armor = 0.02, crit = 2, hit = 0.9 },
    caster = { sta = 2.3, int = 0.9, crit = 1.6, hit = 0.8 },
    heal = { sta = 2.6, armor = 0.02, int = 1.2, heal = 1.7 },
    tank = { sta = 3, defense = 0.5, parry = 0.9, dodge = 1.1 },
    bear = { sta = 3, defense = 0.4, dodge = 1.2 },
    spellTank = { sta = 3, defense = 0.5, parry = 0.9, dodge = 1.1 },
}

addon.specs = {
    WARRIOR = { { "armes", "Armes", "melee" }, { "fureur", "Fureur", "melee" }, { "protection", "Protection", "tank" } },
    PALADIN = { { "sacre", "Sacré", "heal" }, { "protection", "Protection", "spellTank" }, { "vindicte", "Vindicte", "melee" } },
    HUNTER = { { "betes", "Maîtrise des bêtes", "ranged" }, { "precision", "Précision", "ranged" }, { "survie", "Survie", "ranged" } },
    ROGUE = { { "assassinat", "Assassinat", "agile" }, { "combat", "Combat", "agile" }, { "finesse", "Finesse", "agile" } },
    PRIEST = { { "discipline", "Discipline", "heal" }, { "sacre", "Sacré", "heal" }, { "ombre", "Ombre", "caster" } },
    SHAMAN = { { "elementaire", "Élémentaire", "caster" }, { "amelioration", "Amélioration", "enhance" }, { "restauration", "Restauration", "heal" } },
    MAGE = { { "arcanes", "Arcanes", "caster" }, { "feu", "Feu", "caster" }, { "givre", "Givre", "caster" } },
    WARLOCK = { { "affliction", "Affliction", "caster" }, { "demonologie", "Démonologie", "caster" }, { "destruction", "Destruction", "caster" } },
    DRUID = { { "equilibre", "Équilibre", "caster" }, { "feral", "Féral (chat)", "agile" }, { "ours", "Féral (ours)", "bear" }, { "restauration", "Restauration", "heal" } },
}

addon.stats = {
    { "dps", "DPS de l’arme", "ITEM_MOD_DAMAGE_PER_SECOND_SHORT" },
    { "str", "Force", "ITEM_MOD_STRENGTH_SHORT" },
    { "agi", "Agilité", "ITEM_MOD_AGILITY_SHORT" },
    { "sta", "Endurance", "ITEM_MOD_STAMINA_SHORT" },
    { "int", "Intelligence", "ITEM_MOD_INTELLECT_SHORT" },
    { "spi", "Esprit", "ITEM_MOD_SPIRIT_SHORT" },
    { "armor", "Armure", "RESISTANCE0_NAME" },
    { "ap", "Puissance d’attaque", "ITEM_MOD_ATTACK_POWER_SHORT" },
    { "rap", "Puissance d’attaque à distance", "ITEM_MOD_RANGED_ATTACK_POWER_SHORT" },
    { "spell", "Puissance des sorts", "ITEM_MOD_SPELL_POWER_SHORT", "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT" },
    { "heal", "Soins", "ITEM_MOD_SPELL_HEALING_DONE_SHORT" },
    { "mp5", "Mana / 5 s", "ITEM_MOD_MANA_REGENERATION_SHORT" },
    { "hit", "Toucher", "ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_HIT_SPELL_RATING_SHORT", "ITEM_MOD_HIT_MELEE_RATING_SHORT", "ITEM_MOD_HIT_RANGED_RATING_SHORT" },
    { "crit", "Critique", "ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_CRIT_SPELL_RATING_SHORT", "ITEM_MOD_CRIT_MELEE_RATING_SHORT", "ITEM_MOD_CRIT_RANGED_RATING_SHORT" },
    { "haste", "Hâte", "ITEM_MOD_HASTE_RATING_SHORT", "ITEM_MOD_HASTE_SPELL_RATING_SHORT" },
    { "expertise", "Expertise", "ITEM_MOD_EXPERTISE_RATING_SHORT" },
    { "defense", "Défense", "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT" },
    { "dodge", "Esquive", "ITEM_MOD_DODGE_RATING_SHORT" },
    { "parry", "Parade", "ITEM_MOD_PARRY_RATING_SHORT" },
    { "block", "Blocage", "ITEM_MOD_BLOCK_RATING_SHORT", "ITEM_MOD_BLOCK_VALUE_SHORT" },
}
