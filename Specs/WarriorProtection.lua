-- Patch 12.1.0.69299 data-only alert definition: Protection Warrior.
local _, ns = ...
local NTA = ns.NTA
if not NTA then return end

NTA:RegisterSpec("WarriorProtection", {
    class = "WARRIOR",
    className = "Warrior",
    specID = 73,
    specName = "Protection",
    -- Pale shield gold, steel cyan, lightning blue, Demolish green, charge orange and shout violet.
    alerts = {
        {
            key = "shield_block_ready", kind = "ability", spellID = 2565,
            usesCharges = true, chargeMode = "ready", baseCooldown = 16,
            label = "%s", spellFallback = "Shield Block",
            text = "%s READY", textSpellFallback = "SHIELD BLOCK",
            sound = "Warrior: Shield Block", soundFile = "warrior_protection_shield_block.ogg",
            priority = NTA.VOICE_PRIO_CRITICAL, rank = 1, yOffset = 75,
            defaultColor = { r = 0.949, g = 0.898, b = 0.741 },
            previousDefaultColor = { r = 0.90, g = 0.68, b = 0.24 },
            legacyKey = "blockCap",
        },
        {
            key = "shield_slam_ready", kind = "ability", spellID = 23922,
            usesCharges = false, baseCooldown = 9,
            label = "%s", spellFallback = "Shield Slam",
            text = "%s READY", textSpellFallback = "SHIELD SLAM",
            sound = "Warrior: Shield Slam", soundFile = "warrior_protection_shield_slam.ogg",
            priority = NTA.VOICE_PRIO_HIGH, rank = 2, yOffset = 50,
            defaultColor = { r = 0.208, g = 0.855, b = 0.980 },
            previousDefaultColor = { r = 0.35, g = 0.70, b = 1.00 },
            legacyKey = "shieldSlam",
        },
        {
            key = "thunder_clap_ready", kind = "ability", spellID = 6343,
            usesCharges = false, baseCooldown = 6,
            label = "%s", spellFallback = "Thunder Clap",
            text = "%s READY", textSpellFallback = "THUNDER CLAP",
            sound = "Warrior: Thunder Clap", soundFile = "warrior_protection_thunder_clap.ogg",
            priority = NTA.VOICE_PRIO_HIGH, rank = 3, yOffset = 25,
            defaultColor = { r = 0.353, g = 0.612, b = 1.000 },
            previousDefaultColor = { r = 0.42, g = 0.68, b = 1.00 },
        },
        {
            key = "demolish_ready", kind = "ability", spellID = 436358,
            usesCharges = false, baseCooldown = 30,
            label = "%s", spellFallback = "Demolish",
            text = "%s READY", textSpellFallback = "DEMOLISH",
            sound = "Warrior: Demolish", soundFile = "warrior_protection_demolish.ogg",
            priority = NTA.VOICE_PRIO_HIGH, rank = 4, yOffset = 0,
            defaultColor = { r = 0.271, g = 0.851, b = 0.510 },
            previousDefaultColor = { r = 0.82, g = 0.20, b = 0.18 },
            legacyKey = "demolish",
        },
        {
            key = "shield_charge_ready", kind = "ability", spellID = 385952,
            usesCharges = false, baseCooldown = 45,
            label = "%s", spellFallback = "Shield Charge",
            text = "%s READY", textSpellFallback = "SHIELD CHARGE",
            sound = "Warrior: Shield Charge", soundFile = "warrior_protection_shield_charge.ogg",
            priority = NTA.VOICE_PRIO_HIGH, rank = 5, yOffset = -25,
            defaultColor = { r = 1.000, g = 0.639, b = 0.169 },
            previousDefaultColor = { r = 0.88, g = 0.56, b = 0.20 },
        },
        {
            key = "demoralizing_shout_ready", kind = "ability", spellID = 1160,
            usesCharges = false, baseCooldown = 45,
            label = "%s", spellFallback = "Demoralizing Shout",
            text = "%s READY", textSpellFallback = "DEMORALIZING SHOUT",
            sound = "Warrior: Demoralizing Shout", soundFile = "warrior_protection_demoralizing_shout.ogg",
            priority = NTA.VOICE_PRIO_HIGH, rank = 6, yOffset = -50,
            defaultColor = { r = 0.722, g = 0.459, b = 0.949 },
            previousDefaultColor = { r = 0.92, g = 0.18, b = 0.12 },
            legacyKey = "demoShout",
        },
    },
})
