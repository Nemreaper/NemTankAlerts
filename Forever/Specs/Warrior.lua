local NTA = rawget(_G, "NemTankAlerts")
local projectID, camelotID = rawget(_G, "WOW_PROJECT_ID"), rawget(_G, "WOW_PROJECT_CAMELOT")
if type(NTA) ~= "table" or type(NTA.Forever) ~= "table" or projectID == nil or projectID ~= camelotID then return end

NTA.Forever.RegisterClass({ class = "WARRIOR", className = "Warrior", modules = {
    { key = "FOREVER_WARRIOR", specID = 1600291, name = "Protection", mainTabs = { 11670 }, alerts = {
        -- Usable ignoring Rage: the read still closes without Defensive Stance or a shield.
        { key = "shield_block_ready", kind = "ability", ranks = { 2565 },
            usesCharges = false, baseCooldown = 5,
            label = "%s", spellFallback = "Shield Block",
            text = "%s READY", textSpellFallback = "SHIELD BLOCK",
            sound = "Warrior: Shield Block", soundFile = "warrior_protection_shield_block.ogg",
            priority = NTA.VOICE_PRIO_CRITICAL, rank = 1, yOffset = 75,
            defaultColor = { r = 0.949, g = 0.898, b = 0.741 },
            baseline = true, usable = "ignorePower" },
        { key = "shield_slam_ready", kind = "ability", ranks = { 23922, 23923, 23924, 23925 },
            usesCharges = false, baseCooldown = 6,
            label = "%s", spellFallback = "Shield Slam",
            text = "%s READY", textSpellFallback = "SHIELD SLAM",
            sound = "Warrior: Shield Slam", soundFile = "warrior_protection_shield_slam.ogg",
            priority = NTA.VOICE_PRIO_HIGH, rank = 2, yOffset = 50,
            defaultColor = { r = 0.208, g = 0.855, b = 0.980 },
            requires = { node = 105959, entry = 130689, spells = { 23922, 23923, 23924, 23925 } },
            usable = "ignorePower" },
        { key = "thunder_clap_ready", kind = "ability", ranks = { 6343, 8198, 8204, 8205, 11580, 11581 },
            usesCharges = false, baseCooldown = 6,
            label = "%s", spellFallback = "Thunder Clap",
            text = "%s READY", textSpellFallback = "THUNDER CLAP",
            sound = "Warrior: Thunder Clap", soundFile = "warrior_protection_thunder_clap.ogg",
            priority = NTA.VOICE_PRIO_HIGH, rank = 3, yOffset = 25,
            defaultColor = { r = 0.353, g = 0.612, b = 1.000 },
            baseline = true },
        -- Revenge is usable only after a block, dodge or parry, so it shows only inside that window.
        { key = "revenge_ready", kind = "ability", ranks = { 6572, 6574, 7379, 11600, 11601, 25288 },
            usesCharges = false, baseCooldown = 5,
            label = "%s", spellFallback = "Revenge",
            text = "%s READY", textSpellFallback = "REVENGE",
            sound = "Warrior: Revenge", soundFile = "warrior_revenge.ogg", foreverMedia = true,
            priority = NTA.VOICE_PRIO_HIGH, rank = 4, yOffset = 0,
            defaultColor = { r = 1.000, g = 0.400, b = 0.251 },
            baseline = true, usable = "strict" },
    } },
} })
