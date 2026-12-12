-- Patch 12.1.0.69299 data-only alert definition: Vengeance Demon Hunter.
local _, ns = ...
local NTA = ns.NTA
if not NTA then return end

NTA:RegisterSpec("DemonHunterVengeance", {
    class = "DEMONHUNTER",
    className = "Demon Hunter",
    specID = 581,
    specName = "Vengeance",
    -- Separate demonic defenses, blade attacks, fel fire and flame sigils by hue.
    alerts = {
        {
            key = "demon_spikes_cap", kind = "ability", spellID = 203720,
            usesCharges = true, chargeMode = "cap", baseCooldown = 20,
            label = "%s", spellFallback = "Demon Spikes",
            text = "%s CAPPED", textSpellFallback = "DEMON SPIKES",
            sound = "Demon Hunter: Demon Spikes", soundFile = "dh_vengeance_demon_spikes.ogg",
            priority = NTA.VOICE_PRIO_CRITICAL, rank = 1, yOffset = 75,
            defaultColor = { r = 0.702, g = 0.420, b = 1.000 },
            previousDefaultColor = { r = 0.80, g = 0.28, b = 1.00 },
            legacyKey = "demonSpikesCap",
        },
        {
            key = "fel_devastation_ready", kind = "ability", spellID = 212084,
            usesCharges = false, baseCooldown = 40,
            label = "%s", spellFallback = "Fel Devastation",
            text = "%s READY", textSpellFallback = "FEL DEVASTATION",
            sound = "Demon Hunter: Fel Devastation", soundFile = "dh_vengeance_fel_devastation.ogg",
            priority = NTA.VOICE_PRIO_HIGH, rank = 2, yOffset = 50,
            defaultColor = { r = 0.400, g = 0.941, b = 0.302 },
            previousDefaultColor = { r = 0.40, g = 0.95, b = 0.20 },
        },
        {
            key = "felblade_ready", kind = "ability", spellID = 232893,
            usesCharges = false, baseCooldown = 12,
            label = "%s", spellFallback = "Felblade",
            text = "%s READY", textSpellFallback = "FELBLADE",
            sound = "Demon Hunter: Felblade", soundFile = "dh_vengeance_felblade.ogg",
            priority = NTA.VOICE_PRIO_NORMAL, rank = 3, yOffset = 25,
            defaultColor = { r = 0.353, g = 0.549, b = 0.980 },
            previousDefaultColor = { r = 0.55, g = 0.90, b = 0.35 },
        },
        {
            key = "immolation_aura_ready", kind = "ability", spellID = 258920,
            usesCharges = true, chargeMode = "ready", baseCooldown = 30,
            label = "%s", spellFallback = "Immolation Aura",
            text = "%s READY", textSpellFallback = "IMMOLATION AURA",
            sound = "Demon Hunter: Immolation Aura", soundFile = "dh_vengeance_immolation_aura.ogg",
            priority = NTA.VOICE_PRIO_NORMAL, rank = 4, yOffset = 0,
            defaultColor = { r = 1.000, g = 0.463, b = 0.114 },
            previousDefaultColor = { r = 0.98, g = 0.42, b = 0.12 },
            legacyKey = "immolationAura",
        },
        {
            key = "sigil_of_flame_ready", kind = "ability", spellID = 204596,
            usesCharges = true, chargeMode = "ready", baseCooldown = 30,
            label = "%s", spellFallback = "Sigil of Flame",
            text = "%s READY", textSpellFallback = "SIGIL OF FLAME",
            sound = "Demon Hunter: Sigil of Flame", soundFile = "dh_vengeance_sigil_of_flame.ogg",
            priority = NTA.VOICE_PRIO_NORMAL, rank = 5, yOffset = -25,
            defaultColor = { r = 1.000, g = 0.878, b = 0.302 },
            previousDefaultColor = { r = 1.00, g = 0.34, b = 0.10 },
            legacyKey = "sigilFlame",
        },
    },
})
