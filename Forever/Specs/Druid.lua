local NTA = rawget(_G, "NemTankAlerts")
local projectID, camelotID = rawget(_G, "WOW_PROJECT_ID"), rawget(_G, "WOW_PROJECT_CAMELOT")
if type(NTA) ~= "table" or type(NTA.Forever) ~= "table" or projectID == nil or projectID ~= camelotID then return end

-- Both alerts are bear-only: Primal Bite is the Bear Form spell of the Feral Combat capstone.
NTA.Forever.RegisterClass({ class = "DRUID", className = "Druid", modules = {
    { key = "FOREVER_DRUID", specID = 1600211, name = "Feral Combat", mainTabs = { 11347 }, alerts = {
        { key = "primal_bite_ready", kind = "ability", ranks = { 407995, 1238069, 1238070 },
            usesCharges = false, baseCooldown = 6,
            label = "%s", spellFallback = "Primal Bite",
            text = "%s READY", textSpellFallback = "PRIMAL BITE",
            sound = "Druid: Primal Bite", soundFile = "druid_primal_bite.ogg", foreverMedia = true,
            defaultSoundEnabled = false,
            priority = NTA.VOICE_PRIO_LOW, rank = 2, yOffset = 25,
            defaultColor = { r = 0.953, g = 0.365, b = 0.510 },
            requires = { node = 104956, entry = 129616, spells = { 407995, 1238069, 1238070 } },
            form = "bear" },
        { key = "enrage_ready", kind = "ability", ranks = { 5229 },
            usesCharges = false, baseCooldown = 60,
            label = "%s", spellFallback = "Enrage",
            text = "%s READY", textSpellFallback = "ENRAGE",
            sound = "Druid: Enrage", soundFile = "druid_enrage.ogg", foreverMedia = true,
            defaultSoundEnabled = false,
            priority = NTA.VOICE_PRIO_HIGH, rank = 3, yOffset = 0,
            defaultColor = { r = 1.000, g = 0.588, b = 0.239 },
            baseline = true, form = "bear" },
        { key = "barkskin_ready", kind = "ability", ranks = { 22812 },
            usesCharges = false, baseCooldown = 60,
            label = "%s", spellFallback = "Barkskin",
            text = "%s READY", textSpellFallback = "BARKSKIN",
            sound = "Druid: Barkskin", soundFile = "druid_guardian_barkskin.ogg",
            defaultEnabled = false,
            priority = NTA.VOICE_PRIO_HIGH, rank = 4, yOffset = -25,
            defaultColor = { r = 0.725, g = 0.859, b = 0.271 },
            baseline = true, form = "bear" },
    } },
} })
