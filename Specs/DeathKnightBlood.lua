-- Patch 12.1.0.69299 data-only alert definition: Blood Death Knight.
local _, ns = ...
local NTA = ns.NTA
if not NTA then return end

NTA:RegisterSpec("DeathKnightBlood", {
    class = "DEATHKNIGHT",
    className = "Death Knight",
    specID = 250,
    specName = "Blood",
    -- Blood orange, decay violet, healing green and bone ivory leave red for capped runes.
    alerts = {
        {
            key = "blood_boil_cap", kind = "ability", spellID = 50842,
            usesCharges = true, chargeMode = "cap", baseCooldown = 7.5,
            label = "%s", spellFallback = "Blood Boil",
            text = "%s CAPPED", textSpellFallback = "BLOOD BOIL",
            sound = "Death Knight: Blood Boil", soundFile = "dk_blood_boil.ogg",
            priority = NTA.VOICE_PRIO_NORMAL, rank = 2, yOffset = 50,
            defaultColor = { r = 1.000, g = 0.541, b = 0.149 },
            previousDefaultColor = { r = 0.80, g = 0.12, b = 0.18 },
            legacyKey = "bloodBoilCap",
        },
        {
            key = "death_and_decay_cap", kind = "ability", spellID = 43265,
            usesCharges = true, chargeMode = "cap", baseCooldown = 30,
            label = "%s", spellFallback = "Death and Decay",
            text = "%s CAPPED", textSpellFallback = "DEATH AND DECAY",
            sound = "Death Knight: Death and Decay", soundFile = "dk_blood_death_and_decay.ogg",
            priority = NTA.VOICE_PRIO_HIGH, rank = 5, yOffset = 25,
            defaultColor = { r = 0.639, g = 0.420, b = 0.918 },
            previousDefaultColor = { r = 0.55, g = 0.12, b = 0.18 },
        },
        {
            key = "consumption_ready", kind = "ability", spellID = 1263824,
            usesCharges = false, baseCooldown = 45,
            label = "%s", spellFallback = "Consumption",
            text = "%s READY", textSpellFallback = "CONSUMPTION",
            sound = "Death Knight: Consumption", soundFile = "dk_blood_consumption.ogg",
            priority = NTA.VOICE_PRIO_HIGH, rank = 4, yOffset = 0,
            defaultColor = { r = 0.271, g = 0.851, b = 0.573 },
            previousDefaultColor = { r = 0.88, g = 0.30, b = 0.30 },
        },
        {
            key = "reapers_mark_ready", kind = "ability", spellID = 439843,
            usesCharges = false, baseCooldown = 45,
            label = "%s", spellFallback = "Reaper's Mark",
            text = "%s READY", textSpellFallback = "REAPER'S MARK",
            sound = "Death Knight: Reaper's Mark", soundFile = "dk_blood_reapers_mark.ogg",
            priority = NTA.VOICE_PRIO_HIGH, rank = 3, yOffset = -25,
            defaultColor = { r = 0.902, g = 0.902, b = 0.851 },
            previousDefaultColor = { r = 0.64, g = 0.15, b = 0.24 },
            legacyKey = "reapersMark",
        },
        {
            key = "rune_cap", kind = "power", powerType = 5, spellID = 206930,
            overrideSpellIDs = { 433895 },
            belowMax = 1,
            label = "Runes", spellFallback = "Runes",
            text = "SPEND RUNES", textSpellFallback = "RUNES",
            sound = "Death Knight: Spend Runes", soundFile = "dk_blood_spend_runes.ogg",
            priority = NTA.VOICE_PRIO_CRITICAL, rank = 1, yOffset = -50,
            defaultColor = { r = 1.000, g = 0.302, b = 0.302 },
            previousDefaultColor = { r = 1.000, g = 0.200, b = 0.200 },
        },
        {
            key = "anti_magic_shell_ready", kind = "ability", spellID = 48707,
            usesCharges = false, baseCooldown = 60,
            defaultEnabled = false,
            label = "%s", spellFallback = "Anti-Magic Shell",
            text = "%s READY", textSpellFallback = "ANTI-MAGIC SHELL",
            sound = "Death Knight: Anti-Magic Shell", soundFile = "dk_blood_anti_magic_shell.ogg",
            priority = NTA.VOICE_PRIO_HIGH, rank = 6, yOffset = -75,
            defaultColor = { r = 0.271, g = 0.949, b = 0.451 },
        },
    },
})
