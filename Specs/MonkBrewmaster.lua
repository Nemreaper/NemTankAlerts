-- Patch 12.1.0.69299 data-only alert definition: Brewmaster Monk.
local _, ns = ...
local NTA = ns.NTA
if not NTA then return end

NTA:RegisterSpec("MonkBrewmaster", {
    class = "MONK",
    className = "Monk",
    specID = 268,
    specName = "Brewmaster",
    -- Purifying teal, brew gold, shadow violet, flame orange, healing green and explosive magenta.
    alerts = {
        {
            key = "purifying_brew_cap", kind = "ability", spellID = 119582,
            usesCharges = true, chargeMode = "cap", baseCooldown = 20,
            label = "%s", spellFallback = "Purifying Brew",
            text = "%s CAPPED", textSpellFallback = "PURIFYING BREW",
            sound = "Monk: Purifying Brew", soundFile = "monk_brewmaster_purifying_brew.ogg",
            priority = NTA.VOICE_PRIO_CRITICAL, rank = 1, yOffset = 75,
            defaultColor = { r = 0.208, g = 0.835, b = 0.816 },
            previousDefaultColor = { r = 0.20, g = 0.86, b = 0.74 },
            legacyKey = "purifyingCap",
        },
        {
            key = "keg_smash_ready", kind = "ability", spellID = 121253,
            usesCharges = true, chargeMode = "ready", baseCooldown = 8,
            label = "%s", spellFallback = "Keg Smash",
            text = "%s READY", textSpellFallback = "KEG SMASH",
            sound = "Monk: Keg Smash", soundFile = "monk_brewmaster_keg_smash.ogg",
            priority = NTA.VOICE_PRIO_HIGH, rank = 2, yOffset = 50,
            defaultColor = { r = 1.000, g = 0.827, b = 0.302 },
            previousDefaultColor = { r = 0.25, g = 0.92, b = 0.52 },
            legacyKey = "kegSmash",
        },
        {
            key = "blackout_kick_ready", kind = "ability", spellID = 205523,
            usesCharges = true, chargeMode = "ready", baseCooldown = 4,
            label = "%s", spellFallback = "Blackout Kick",
            text = "%s READY", textSpellFallback = "BLACKOUT KICK",
            sound = "Monk: Blackout Kick", soundFile = "monk_brewmaster_blackout_kick.ogg",
            priority = NTA.VOICE_PRIO_NORMAL, rank = 3, yOffset = 25,
            defaultColor = { r = 0.706, g = 0.467, b = 1.000 },
            previousDefaultColor = { r = 0.00, g = 0.85, b = 0.62 },
        },
        {
            key = "breath_of_fire_ready", kind = "ability", spellID = 115181,
            usesCharges = false, baseCooldown = 15,
            label = "%s", spellFallback = "Breath of Fire",
            text = "%s READY", textSpellFallback = "BREATH OF FIRE",
            sound = "Monk: Breath of Fire", soundFile = "monk_brewmaster_breath_of_fire.ogg",
            priority = NTA.VOICE_PRIO_NORMAL, rank = 4, yOffset = 0,
            defaultColor = { r = 1.000, g = 0.459, b = 0.220 },
            previousDefaultColor = { r = 1.00, g = 0.42, b = 0.10 },
            legacyKey = "breathFire",
        },
        {
            key = "expel_harm_ready", kind = "ability", spellID = 322101,
            usesCharges = false, baseCooldown = 15,
            label = "%s", spellFallback = "Expel Harm",
            text = "%s READY", textSpellFallback = "EXPEL HARM",
            sound = "Monk: Expel Harm", soundFile = "monk_brewmaster_expel_harm.ogg",
            priority = NTA.VOICE_PRIO_HIGH, rank = 5, yOffset = -25,
            defaultColor = { r = 0.384, g = 0.890, b = 0.435 },
            previousDefaultColor = { r = 0.20, g = 0.95, b = 0.55 },
        },
        {
            key = "exploding_keg_ready", kind = "ability", spellID = 325153,
            usesCharges = false, baseCooldown = 60,
            label = "%s", spellFallback = "Exploding Keg",
            text = "%s READY", textSpellFallback = "EXPLODING KEG",
            sound = "Monk: Exploding Keg", soundFile = "monk_brewmaster_exploding_keg.ogg",
            priority = NTA.VOICE_PRIO_HIGH, rank = 6, yOffset = -50,
            defaultColor = { r = 1.000, g = 0.349, b = 0.663 },
            previousDefaultColor = { r = 0.95, g = 0.62, b = 0.10 },
        },
    },
})
