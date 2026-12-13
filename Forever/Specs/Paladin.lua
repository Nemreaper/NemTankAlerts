local NTA = rawget(_G, "NemTankAlerts")
local projectID, camelotID = rawget(_G, "WOW_PROJECT_ID"), rawget(_G, "WOW_PROJECT_CAMELOT")
if type(NTA) ~= "table" or type(NTA.Forever) ~= "table" or projectID == nil or projectID ~= camelotID then return end

NTA.Forever.RegisterClass({ class = "PALADIN", className = "Paladin", modules = {
    { key = "FOREVER_PALADIN", specID = 1600241, name = "Protection", mainTabs = { 11541 }, alerts = {
        { key = "holy_shield_ready", kind = "ability", ranks = { 20925, 20927, 20928, 1239570 },
            usesCharges = false, baseCooldown = 10,
            label = "%s", spellFallback = "Holy Shield",
            text = "%s READY", textSpellFallback = "HOLY SHIELD",
            sound = "Paladin: Holy Shield", soundFile = "paladin_holy_shield.ogg", foreverMedia = true,
            priority = NTA.VOICE_PRIO_HIGH, rank = 2, yOffset = 75,
            defaultColor = { r = 0.302, g = 0.733, b = 1.000 },
            requires = { node = 105628, entry = 130352, spells = { 20925, 20927, 20928, 1239570 } },
            usable = "ignorePower" },
        -- Retail tracks Consecration as a refresh ledger; Forever has no readable ground effect, so it is a cooldown.
        { key = "consecration_ready", kind = "ability", ranks = { 26573, 20116, 20922, 20923, 20924 },
            usesCharges = false, baseCooldown = 8,
            label = "%s", spellFallback = "Consecration",
            text = "%s READY", textSpellFallback = "CONSECRATION",
            sound = "Paladin: Consecration", soundFile = "paladin_protection_consecration.ogg",
            priority = NTA.VOICE_PRIO_HIGH, rank = 3, yOffset = 0,
            defaultColor = { r = 1.000, g = 0.541, b = 0.149 },
            baseline = true },
        -- Forever spells it Judgement; the stable sound name stays "Paladin: Judgment".
        { key = "judgment_ready", kind = "ability", ranks = { 20271 },
            usesCharges = false, baseCooldown = 10,
            label = "%s", spellFallback = "Judgement",
            text = "%s READY", textSpellFallback = "JUDGEMENT",
            sound = "Paladin: Judgment", soundFile = "paladin_protection_judgment.ogg",
            priority = NTA.VOICE_PRIO_NORMAL, rank = 4, yOffset = 50,
            defaultColor = { r = 1.000, g = 0.937, b = 0.549 },
            baseline = true },
        -- Iron Creed and Shieldsworn modify the trainer spell, so only the node read proves them.
        { key = "holy_strike_ready", kind = "ability", ranks = { 679, 678, 1866, 680, 2495, 5569, 10332, 10333 },
            usesCharges = false, baseCooldown = 10,
            label = "%s", spellFallback = "Holy Strike",
            text = "%s READY", textSpellFallback = "HOLY STRIKE",
            sound = "Paladin: Holy Strike", soundFile = "paladin_holy_strike.ogg", foreverMedia = true,
            priority = NTA.VOICE_PRIO_NORMAL, rank = 5, yOffset = 25,
            defaultColor = { r = 0.678, g = 0.400, b = 0.949 },
            requires = { anyOf = {
                { node = 110879, entry = 137877 },
                { node = 110875, entry = 137873 },
            } } },
        -- Trainer spell at level 40; shares cooldown category 2404 with Holy Strike.
        { key = "hammer_of_the_righteous_ready", kind = "ability", ranks = { 407632 },
            usesCharges = false, baseCooldown = 6,
            label = "%s", spellFallback = "Hammer of the Righteous",
            text = "%s READY", textSpellFallback = "HAMMER OF THE RIGHTEOUS",
            sound = "Paladin: Hammer of the Righteous", soundFile = "paladin_protection_hammer_of_the_righteous.ogg",
            priority = NTA.VOICE_PRIO_NORMAL, rank = 6, yOffset = -25,
            defaultColor = { r = 0.271, g = 0.902, b = 0.573 },
            baseline = true, usable = "ignorePower" },
    } },
} })
