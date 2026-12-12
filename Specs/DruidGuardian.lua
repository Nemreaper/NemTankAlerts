-- Patch 12.1.0.69299 data-only alert definition: Guardian Druid.
local _, ns = ...
local NTA = ns.NTA
if not NTA then return end

NTA:RegisterSpec("DruidGuardian", {
    class = "DRUID",
    className = "Druid",
    specID = 104,
    specName = "Guardian",
    -- Regenerative jade, bloody rose, claw orange, bark lime and moonlight blue.
    alerts = {
        {
            key = "frenzied_regeneration_cap", kind = "ability", spellID = 22842,
            usesCharges = true, chargeMode = "cap", baseCooldown = 36,
            label = "%s", spellFallback = "Frenzied Regeneration",
            text = "%s CAPPED", textSpellFallback = "FRENZIED REGENERATION",
            sound = "Druid: Frenzied Regeneration", soundFile = "druid_guardian_frenzied_regeneration.ogg",
            priority = NTA.VOICE_PRIO_CRITICAL, rank = 1, yOffset = 50,
            defaultColor = { r = 0.149, g = 0.871, b = 0.682 },
            previousDefaultColor = { r = 0.24, g = 0.90, b = 0.28 },
            legacyKey = "frenziedRegen",
        },
        {
            key = "mangle_ready", kind = "ability", spellID = 33917,
            usesCharges = true, chargeMode = "ready", baseCooldown = 6,
            label = "%s", spellFallback = "Mangle",
            text = "%s READY", textSpellFallback = "MANGLE",
            sound = "Druid: Mangle", soundFile = "druid_guardian_mangle.ogg",
            priority = NTA.VOICE_PRIO_HIGH, rank = 2, yOffset = 25,
            defaultColor = { r = 0.953, g = 0.365, b = 0.510 },
            previousDefaultColor = { r = 0.96, g = 0.36, b = 0.05 },
            legacyKey = "mangle",
        },
        {
            key = "thrash_ready", kind = "ability", spellID = 77758,
            usesCharges = false, baseCooldown = 6,
            label = "%s", spellFallback = "Thrash",
            text = "%s READY", textSpellFallback = "THRASH",
            sound = "Druid: Thrash", soundFile = "druid_guardian_thrash.ogg",
            priority = NTA.VOICE_PRIO_NORMAL, rank = 3, yOffset = 0,
            defaultColor = { r = 1.000, g = 0.588, b = 0.239 },
            previousDefaultColor = { r = 0.72, g = 0.32, b = 0.08 },
            legacyKey = "thrash",
        },
        {
            key = "barkskin_ready", kind = "ability", spellID = 22812,
            usesCharges = false, baseCooldown = 60,
            label = "%s", spellFallback = "Barkskin",
            text = "%s READY", textSpellFallback = "BARKSKIN",
            sound = "Druid: Barkskin", soundFile = "druid_guardian_barkskin.ogg",
            priority = NTA.VOICE_PRIO_HIGH, rank = 4, yOffset = -25,
            defaultColor = { r = 0.725, g = 0.859, b = 0.271 },
            previousDefaultColor = { r = 0.42, g = 0.72, b = 0.20 },
            legacyKey = "barkskin",
        },
        {
            key = "lunar_beam_ready", kind = "ability", spellID = 204066,
            usesCharges = false, baseCooldown = 60,
            label = "%s", spellFallback = "Lunar Beam",
            text = "%s READY", textSpellFallback = "LUNAR BEAM",
            sound = "Druid: Lunar Beam", soundFile = "druid_guardian_lunar_beam.ogg",
            priority = NTA.VOICE_PRIO_HIGH, rank = 5, yOffset = -50,
            defaultColor = { r = 0.600, g = 0.690, b = 1.000 },
            previousDefaultColor = { r = 0.45, g = 0.72, b = 1.00 },
            legacyKey = "lunarBeam",
        },
    },
})
