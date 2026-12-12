-- Patch 12.1.0.69299 data-only alert definition: Protection Paladin.
local _, ns = ...
local NTA = ns.NTA
if not NTA then return end

NTA:RegisterSpec("PaladinProtection", {
    class = "PALADIN",
    className = "Paladin",
    specID = 66,
    specName = "Protection",
    -- Separate shield blue, holy yellow, weapon violet, ground orange, relic mint and silver armaments.
    alerts = {
        {
            key = "avengers_shield_ready", kind = "ability", spellID = 31935,
            usesCharges = false, baseCooldown = 15,
            label = "%s", spellFallback = "Avenger's Shield",
            text = "%s READY", textSpellFallback = "AVENGER'S SHIELD",
            sound = "Paladin: Avenger's Shield", soundFile = "paladin_protection_avengers_shield.ogg",
            priority = NTA.VOICE_PRIO_HIGH, rank = 2, yOffset = 75,
            defaultColor = { r = 0.302, g = 0.733, b = 1.000 },
            previousDefaultColor = { r = 0.94, g = 0.78, b = 0.28 },
            legacyKey = "avengersShield",
        },
        {
            key = "judgment_ready", kind = "ability", spellID = 275779,
            usesCharges = true, chargeMode = "ready", baseCooldown = 11,
            label = "%s", spellFallback = "Judgment",
            text = "%s READY", textSpellFallback = "JUDGMENT",
            sound = "Paladin: Judgment", soundFile = "paladin_protection_judgment.ogg",
            priority = NTA.VOICE_PRIO_NORMAL, rank = 4, yOffset = 50,
            defaultColor = { r = 1.000, g = 0.937, b = 0.549 },
            previousDefaultColor = { r = 1.00, g = 0.82, b = 0.30 },
            legacyKey = "judgment",
        },
        {
            key = "crusader_generator_cap", kind = "ability", spellID = 35395,
            usesCharges = true, chargeMode = "cap", baseCooldown = 6,
            overrideBaseSpellID = 35395,
            label = "%s", spellFallback = "Crusader Strike",
            text = "%s CAPPED", textSpellFallback = "CRUSADER STRIKE",
            sound = "Paladin: Crusader Strike", soundFile = "paladin_protection_crusader_strike.ogg",
            spellVariants = {
                { spellID = 35395, baseCooldown = 6, sound = "Paladin: Crusader Strike",
                    soundFile = "paladin_protection_crusader_strike.ogg" },
                { spellID = 53595, baseCooldown = 5, sound = "Paladin: Hammer of the Righteous",
                    soundFile = "paladin_protection_hammer_of_the_righteous.ogg",
                    spellFallback = "Hammer of the Righteous", textSpellFallback = "HAMMER OF THE RIGHTEOUS" },
                { spellID = 204019, baseCooldown = 5, sound = "Paladin: Blessed Hammer",
                    soundFile = "paladin_protection_blessed_hammer.ogg",
                    spellFallback = "Blessed Hammer", textSpellFallback = "BLESSED HAMMER" },
            },
            priority = NTA.VOICE_PRIO_NORMAL, rank = 5, yOffset = 25,
            defaultColor = { r = 0.678, g = 0.400, b = 0.949 },
            previousDefaultColor = { r = 1.00, g = 0.72, b = 0.25 },
        },
        {
            -- Own-cast refresh clock, NOT a ground-aura/movement detector.
            -- Fresh activation and post-combat reconciliation remain UNKNOWN
            -- until an accepted own cast; ready cooldown alone cannot seed it.
            key = "consecration_refresh", kind = "ledger", spellID = 26573,
            usesCharges = false, baseCooldown = 9, predictionDuration = 12,
            label = "%s", spellFallback = "Consecration",
            text = "REFRESH %s", textSpellFallback = "CONSECRATION",
            sound = "Paladin: Consecration", soundFile = "paladin_protection_consecration.ogg",
            priority = NTA.VOICE_PRIO_HIGH, rank = 3, yOffset = 0,
            defaultColor = { r = 1.000, g = 0.541, b = 0.149 },
            previousDefaultColor = { r = 0.96, g = 0.78, b = 0.24 },
            legacyKey = "consecration",
        },
        {
            key = "eye_of_tyr_ready", kind = "ability", spellID = 387174,
            usesCharges = true, chargeMode = "ready", baseCooldown = 60,
            label = "%s", spellFallback = "Eye of Tyr",
            text = "%s READY", textSpellFallback = "EYE OF TYR",
            sound = "Paladin: Eye of Tyr", soundFile = "paladin_protection_eye_of_tyr.ogg",
            priority = NTA.VOICE_PRIO_HIGH, rank = 6, yOffset = -25,
            defaultColor = { r = 0.271, g = 0.902, b = 0.573 },
            previousDefaultColor = { r = 0.75, g = 0.85, b = 1.00 },
        },
        {
            key = "holy_armament_cap", kind = "ability", spellID = 432459,
            usesCharges = true, chargeMode = "cap", baseCooldown = 60,
            overrideBaseSpellID = 432459,
            label = "%s", spellFallback = "Holy Bulwark",
            text = "%s CAPPED", textSpellFallback = "HOLY BULWARK",
            sound = "Paladin: Holy Bulwark", soundFile = "paladin_protection_holy_bulwark.ogg",
            spellVariants = {
                { spellID = 432459, baseCooldown = 60, sound = "Paladin: Holy Bulwark",
                    soundFile = "paladin_protection_holy_bulwark.ogg" },
                { spellID = 432472, baseCooldown = 60, sound = "Paladin: Sacred Weapon",
                    soundFile = "paladin_protection_sacred_weapon.ogg",
                    spellFallback = "Sacred Weapon", textSpellFallback = "SACRED WEAPON" },
            },
            priority = NTA.VOICE_PRIO_HIGH, rank = 7, yOffset = -50,
            defaultColor = { r = 0.800, g = 0.839, b = 0.902 },
            previousDefaultColor = { r = 0.84, g = 0.88, b = 1.00 },
        },
        {
            key = "holy_power_cap", kind = "power", powerType = 9, spellID = 53600,
            label = "Holy Power", spellFallback = "Holy Power",
            text = "SPEND HOLY POWER", textSpellFallback = "HOLY POWER",
            sound = "Paladin: Spend Holy Power", soundFile = "paladin_protection_spend_holy_power.ogg",
            priority = NTA.VOICE_PRIO_CRITICAL, rank = 1, yOffset = -75,
            defaultColor = { r = 1.000, g = 0.200, b = 0.200 },
            legacyKey = "holyPowerCap",
        },
    },
})
