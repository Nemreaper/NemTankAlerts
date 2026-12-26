# Nem: Tank Alerts — Changelog

---

## v12.1.24 — December 26, 2026

### Bug Fixes & Icon Polish

- **New miniature hex-only AddOn List icon.** Added `Media/addon-icon.tga` and wired both Retail and WoW Forever TOC `## IconTexture` entries to it while keeping existing logo assets intact.
- **Guarded missing alert color fallbacks.** Added a `hot.defaultColor` fallback in `RenderResults` and repaired non-table `cfg.color` values in `ProfileStore` so missing or malformed alert color entries do not trigger Lua errors.
- **Fixed `SPELL_DATA_LOAD_RESULT` options panel refresh.** Updated the panel visibility guard to check `panel.root:IsShown()` instead of the nonexistent `panel:IsShown()`, with regression unit tests.

## v12.1.23 — December 25, 2026

### Audio, UI & Combat Performance

- **Retryable failed audio starts.** Fixed failed `PlaySoundFile` starts so they remain retryable while preserving intentional suppression latching.
- **Live HUD Preview header strip polish.** Moved the `NemFramework` Live HUD Preview alert-name pill into the top header strip and trimmed the redundant `Live HUD · ` prefix from the preview summary when focused.
- **Zero-churn combat hot-path GC.** Eliminated combat hot-path GC allocations in `PerfStop`, cast `DiagLog`, ledger entries, and pooled `NemDiagnostics` ring-buffer slots.

## v12.1.22 — December 25, 2026

### Core Architecture & Combat Performance

- **Modularized core subsystems and fail-closed client reads.** Extracted centralized fail-closed `ClientRead` helpers and split core tank tracking, options, profiles, and voice subsystems into focused modules.
- **Cached context suppression and out-of-combat row pre-warming.** Cached suppression context checks and pre-warmed alert HUD rows out of combat to reduce combat-entry frame spikes.
- **Formal WoW Forever flavor adapter.** Replaced Forever runtime monkey-patches with a clean flavor adapter seam.

### Diagnostics & Suite Parity

- **Upgraded shared `/nemdiag` diagnostics to v4 rev 4.** Synced shared `NemDiagnostics.lua` to v4 rev 4 in lockstep across all five Nem addons.

## v12.1.21 — December 24, 2026

### Cooldown Reliability & Combat State Fixes

- **Recovered ended cooldowns and proc resets during active GCDs.** Spells whose observed non-GCD cooldown finishes or resets via a proc while masked by an active global cooldown (`isOnGCD`) now fire ready alerts immediately instead of stalling until the GCD ends.
- **Fixed Hammer of Light repeat override windows.** Clearing the consumed-window marker once the override expires ensures back-to-back Hammer of Light proc windows alert reliably instead of staying suppressed.
- **Fixed Mute Already-Ready Spells on Pull across inter-pull cooldown expiries.** Spells that were on cooldown when leaving combat now track their expiry time out of combat, so spells that finish cooling down before the next pull are properly muted on pull instead of firing a stale voice cue.
- **Refreshed combat state across zoning and loading screens.** `PLAYER_ENTERING_WORLD` now reconciles live combat lockdown state and runs combat-exit cleanup if combat ended across a zone transition.

### Performance & Memory Efficiency

- **Further reduced combat hot-path garbage collection in Retail and WoW Forever.** Eliminated per-event closures and reused cooldown timestamp records in WoW Forever usable-spell tracking, gated `SPELL_UPDATE_COOLDOWN` diagnostic formatting to active verbose traces, isolated scratch tables against re-entrant evaluations, and switched spell name lookups to lightweight `C_Spell.GetSpellName`.
- **Skipped redundant UI work during combat.** Early-skips no-op combat events before full alert evaluation, caches HUD row anchor, font, text, and color state to avoid redundant frame updates, and skips options panel refreshes while the options window is hidden.

## v12.1.20 — December 23, 2026

### Performance, Diagnostics & Polish

- **Eliminated combat hot-path garbage collection allocations.** Reused evaluation, cooldown-read, and render scratch structures and removed per-event closures on cooldown and resource updates, cutting steady-state combat memory churn while preserving secret-value and re-entrancy safety.
- **Hardened `/nemdiag` diagnostics formatting (Rev 3).** Safely coerces non-string and non-number log arguments under Lua 5.1 and guards `canaccessvalue` on format strings and stringified text so restricted combat values cannot trigger diagnostic Lua errors.
- **AddOn list categorization, icon refresh & version formatting.** Added `Category-enUS: Combat` to Retail and WoW Forever TOCs so Nem: Tank Alerts groups under Combat in the AddOn List, updated the addon icon (`Media/logo.tga`) to the recolored V4A version, and normalized version string formatting across the options header and diagnostics.

## v12.1.19 — December 22, 2026

### Hot-Path Performance

- **Reduced per-event string and table allocations in combat.** Cached per-event diagnostic labels on the event dispatcher, guarded `PerfStop` calls when profiling is inactive, and reused a 6-field `CooldownEventScope` scratch table across cooldown events.

## v12.1.18 — December 20, 2026

### Spec Alerts, Overrides & 11-Locale Voice Audio

- **New Retail and WoW Forever tank alerts with 11-locale voice cues.** Added Retail `<=60s` alerts for `Fiery Brand`, `Soul Carver`, `Sigil of Spite`, `Reaver's Glaive`, `Sundering Roar`, `Bristling Fur`, and opt-in `Spell Reflection` and `Anti-Magic Shell`, plus WoW Forever alerts for `Enrage`, `Bloodrage`, and `Swift Judgement` — all with dedicated ElevenLabs voice audio across all 11 supported locales.
- **Spell override and pruned-spell updates.** Improved override tracking for `Vampiric Strike`, `Thunder Blast`, `Hammer of Wrath`, Brewmaster `Empty the Cellar`, and `Divine Toll` (replacing pruned `Eye of Tyr` and `Hammer of Light`).
- **Two-charge defensive and secret-charge latch fixes.** Hardened 2-charge defensive and Mythic+ secret-charge latch behavior for `Shield Block`, `Immolation Aura`, `Sigil of Flame`, and `Judgment` cap mode.
- **Resource cap buffers and WoW Forever Prot Paladin grouping.** Added Blood Death Knight `5/6` Rune pre-cap and Protection Paladin `0/1` Holy Power cap buffers, plus WoW Forever Protection Paladin `exclusiveGroup` coordination.

### Audio Coordination, Controls & UI Polish

- **4-addon voice coordination and pull/world audio controls.** Added cross-suite 4-addon voice coordination, **Mute Already-Ready Spells on Pull**, visual-first sub-10s fillers, **Disable in Town**, and **Mute Voice in Solo World**.
- **HUD and options polish.** Updated to phase-locked `NemFramework` breathing, mover, and preview motion, added drop shadow and loadout pills, and integrated the built-in bounded DEFLATE profile importer.

## v12.1.17 — December 19, 2026

### Reliability, Suppression & Localization Fixes

- **Retained cooldown tracking across chained GCDs.** Proven ability cooldown expiries are preserved across back-to-back global cooldowns so ready alerts stay accurately timed during continuous casts.
- **Independent WoW Forever Warrior Revenge cooldown tracking.** WoW Forever Protection Warrior Revenge now tracks its cooldown independently of usability procs, so a proc triggered during a global cooldown still fires immediately when Revenge is off cooldown.
- **Event-driven special-state and mount suppression.** Alerts now suppress during vehicles, override action bars, pet battles, and out-of-combat mounting or flight paths, without replaying stale voice cues when leaving those states.
- **Hardened character profile identity and diagnostics.** Strengthened regional two-name character identity handling and added secret-value and cross-addon upgrade guards to `NemDiagnostics` (`/nemdiag`).
- **Spell name cache retry, UTF-8 uppercasing, and Audio legend polish.** Retries cold-cache spell name lookups cleanly, applies UTF-8-aware uppercasing to alert text, and updates the Audio voice-priority legend copy across all 11 supported locales.

## v12.1.16 — December 14, 2026

### Performance, Reliability & Localization Fixes

- **Reduced raid and battleground event overhead.** Filtered `PLAYER_SPECIALIZATION_CHANGED`, `UNIT_POWER_UPDATE`, `UNIT_MAXPOWER`, and `UNIT_SPELLCAST_SUCCEEDED` to the `player` unit via `RegisterUnitEvent`, stopping non-player casts and resource ticks in large groups from firing into addon handlers.
- **Fixed non-English uppercase HUD alert text.** Replaced ASCII-only uppercase formatting with UTF-8-aware uppercasing so accented Latin letters (German, Spanish, French, Italian, Portuguese) and Cyrillic spell names (Russian) render properly capitalized on HUD alerts without altering color escape sequences.
- **Cleared combat-lockdown spec state immediately on combat exit.** Leaving combat (`PLAYER_REGEN_ENABLED`) now reconciles spec detection right away when a mid-combat read was restricted.
- **Localized `/nta status` spec output.** `/nta status` now displays the client's localized specialization name via guarded `C_SpecializationInfo` calls, falling back cleanly to the English module name if unavailable.
- **Unified Simplified and Traditional Chinese alert terminology.** Standardized the options labels in `zhCN` and `zhTW` on consistent terminology (`提醒` / `单提醒模式` and `提醒` / `單一提醒模式`).

## v12.1.15 — December 13, 2026

### UI & Visual Polish

- **Updated NemFramework V4 emblem collar and V4A addon icons.** Updated the header emblem collar (`Media/emblem-frame.tga`) to the V4 flat-top 6-bar segmented hex design and refreshed the per-addon emblem mark (`Media/emblem-mark.tga`) and unified Nem Orange V4A addon logo (`Media/logo.tga`).
- **Crisper small-icon rendering.** Enabled trilinear filtering with pixel-snap guards on header emblem, logo, and class/spec gate emblem textures.
- **Preserved full V4A logo colors.** Removed vertex tinting on `Media/logo.tga` fallback slots so full V4A colors remain intact.

## v12.1.14 — December 13, 2026

### WoW Forever — Protection Warrior & Protection Paladin

- **Protection Warrior Revenge is now baseline.** Revenge alerts no longer require the optional Improved Revenge talent and fire whenever Revenge becomes usable for any Protection Warrior.
- **Added Protection Paladin Hammer of the Righteous.** Tracks the level 40 Hammer of the Righteous cooldown in WoW Forever, reusing the bundled voice cue across all supported locales.
- **Shield-gated usability checks.** WoW Forever Shield Slam, Holy Shield, and Hammer of the Righteous now check spell usability ignoring Rage/Mana so alerts suppress when no shield is equipped and still fire when short on resource.

### Bug Fixes

- **Safer `/nta toggle` command.** Guarded against missing profile database state so `/nta toggle` cannot raise a Lua error before initialization completes.

## v12.1.13 — December 5, 2026

### Patch 12.2 PTR Compatibility

- **Updated interface support for Patch 12.2.** Added interface `120200` alongside current Retail interfaces so the addon loads cleanly on the Patch 12.2 PTR and at launch without out-of-date warnings.
- **Verified Brewmaster Blackout Kick resets.** Confirmed early Blackout Kick cooldown resets clear active cooldown timers cleanly ahead of Patch 12.2 Season 3 set bonuses.

## v12.1.12 — November 29, 2026

### Bug Fixes

- **SharedMedia selections are kept on login.** Fonts and sounds you picked from another addon through LibSharedMedia no longer reset to the defaults when that addon loads after Nem: Tank Alerts. Your choice is saved, the default is used only until the font or sound becomes available, and it is applied automatically as soon as it registers.
- **Protection Paladin alert text matches the voice.** In English, the on-screen text for Blessed Hammer, Hammer of the Righteous, and Sacred Weapon now shows the spell you actually have, matching the voice cue that already followed your talent choice.
- **Custom alert text keeps whole characters.** The 120-character limit on custom alert text now counts characters instead of bytes, so Russian, Korean, Chinese, and accented text is no longer cut short or broken into a garbled last character.
- **Non-Latin text on the live HUD.** The live HUD alert text now uses the same per-language font fallback as the options panel, so non-Latin alert text displays correctly, and switching fonts no longer leaves the alert text stuck on a stale font.

### WoW Forever — Two-Name Character Profiles

- **Safer profile migration.** When it is unclear which older profile belongs to a two-name character, the addon no longer guesses, and an older profile is never carried over to more than one character.
- **Profiles load even when names are not ready.** If the character's first name and surname cannot be read yet at login, settings still load for the session and the correct profile is resolved once the character finishes logging in.

## v12.1.11 — November 28, 2026

### Options Panel — Language Dropdown Font Fix

- **Readable non-Latin language names.** Russian, Korean, Simplified Chinese, and Traditional Chinese now display their real names instead of blank boxes in the Language dropdown menu and on the closed dropdown button when selected, while keeping the existing options panel look for Latin text.

## v12.1.10 — November 28, 2026

### Options Panel — Visual Polish & Live Preview

The `/nta` options panel has been updated to **NemFramework v3.7**, refining surface contrast, lighting, and alert preview controls.

- **Click-to-preview alerts.** Clicking any alert row in the Alerts tab now highlights that row with a subtle class-colored border and displays that specific alert in the live HUD preview.
- **Refined lighting and surfaces.** Improved dark-slate contrast, pure class-colored header lighting, a smoother satin backdrop, updated official emblem and watermark artwork, and a cleaner scroll fade with a clearer scrollbar thumb.
- **Layout and alignment polish.** Unified control widths across the Display tab, expanded the voice priority legend to a full-width four-column strip, streamlined the Localization section, tightened Alerts row spacing, and made locked Y-offset fields easier to read in Single Alert Mode.
- **Center-snap alert frame.** Dragging the unlocked alert frame within a few pixels of the horizontal center of the screen now snaps cleanly to center.

### WoW Forever — Two-Name Character Profiles

- **Full two-name profile support.** Characters on WoW Forever realms that use regional two-part character names (first name and surname with no realm name) now save and load their own profiles reliably instead of falling back to a blank realm entry.
- **Automatic profile migration.** Existing WoW Forever characters with saved settings under an older blank-realm or realm-based profile automatically carry those settings over to their two-name profile when logging in.

## v12.1.9 — November 27, 2026

### Options Panel — NemFramework v3.5 Machined Lit Slate

The `/nta` options panel has been upgraded to the **NemFramework v3.5 Machined Lit Slate** visual design, replacing legacy Blizzard chrome with a unified dark-slate control surface.

- **Machined Lit Slate architecture.** Four-tier cool-slate elevation with a 9-slice drop shadow, anodized brushed chrome grain, top-lit chamfered plates, shadowed input wells, and subtle 4% bottom-right hex lattice texture on sparse tabs.
- **Custom emblem and flat control kit.** Recessed hex emblem seat with a full-width milled seam in the title bar, additive class-colored light pipes, and a custom flat glyph kit replacing legacy Blizzard dropdowns and close buttons.
- **Live HUD preview and cleaner navigation.** Live class-colored HUD preview dot and reticle, top and bottom scroll fades with an auto-hiding scrollbar, and fixed active sidebar tab visibility so the selected tab stays legible at a glance.
- **Display, Audio, and localization polish.** Aligned Display tab controls, a cleaner Audio voice-priority legend, and updated locale strings across all 11 supported locales (English and all 10 translated languages).

## v12.1.8 — November 26, 2026

### Options Panel — Redesigned Floating Window

The `/nta` options panel has been upgraded to a floating, resizable 880x600 dark-slate window so you can configure your alerts alongside your HUD without losing sight of the screen.

- **Collapsible live HUD preview.** Toggle a live preview directly inside the options window to see how your alert layout, sizing, and styling look while you adjust settings.
- **Unified Alerts tab.** Every alert now uses a clean two-line layout with instant search filtering, a compact view toggle, per-alert mute controls, and quick reset buttons.
- **Blizzard Settings launcher.** Opening Nem: Tank Alerts from Blizzard's built-in AddOns settings page now provides a clean launcher button straight into the floating options window.
- **All 11 locales updated.** Every new options label, tooltip, and control is translated and synced across all 11 supported game languages.

## v12.1.7 — November 18, 2026

### Compatibility — Checked Against Patch 12.1.7

Every alert was checked against the World of Warcraft 12.1.7 test build ahead of the patch.

- **All 37 tracked tank spells are unchanged.** Each one keeps the same spell, cooldown, charge
  count and recharge time in 12.1.7, so every alert fires at the same moment it does today.
- **Nothing the addon relies on changed.** None of the game functions or events the addon uses were
  removed or altered in 12.1.7.

No alert or sound behaves differently in this version.

### All Specs — Bug Fixes

- **`/nta lock` unlocked the frame.** The first time you typed `/nta lock` after logging in, the
  alert frame unlocked instead and showed the drag box. It now leaves a locked frame locked.
- **Drag box stuck after a spec change.** If you unlocked the alert frame on a tank spec and then
  switched to a non-tank spec, the drag box stayed in the middle of the screen and `/nta lock`
  refused to hide it. `/nta lock` now works on any spec.

## v12.1.6 — November 15, 2026

### Compatibility

Marked as compatible with the upcoming World of Warcraft patch 12.1.7, so the addon will not show
as out of date when the patch arrives.

## v12.1.5 — November 11, 2026

### New: WoW Forever Support

The addon now runs on the WoW Forever client as well as on retail, from the same download.

Tank alerts turn on only when most of your talent points are in a tank tree: Feral Combat Druid,
Protection Paladin or Protection Warrior. A Balance Druid, Holy Paladin or Arms Warrior gets no tank
alerts, even with some points in a tank tree, and a tie between a tank tree and another tree counts
as not a tank. Alerts that come from a talent also need that talent, so if you have not taken Holy
Shield, its alert stays off. Learning or unlearning a talent, or switching your main tree, updates
the alerts straight away with no reload needed.

| Class | Alerts |
|---|---|
| Druid | Primal Bite, Barkskin (both in Bear Form only) |
| Paladin | Holy Shield, Consecration, Judgement, Holy Strike (with Iron Creed or Shieldsworn) |
| Warrior | Shield Block, Shield Slam, Thunder Clap, Revenge (with Improved Revenge) |

- **Every rank works.** Each alert follows the highest rank you have learned.
- **Bear Form only for Druids.** Druid alerts show only while you are in Bear Form or Dire Bear Form.
- **Ready when you can use it.** Shield Block shows only when you have a shield and the right stance,
  and Revenge shows only while it can be used after a block, dodge or parry.
- **Matches retail.** Alert order, colours and voice cues match the retail versions of the same
  spells. Primal Bite, Holy Shield, Holy Strike and Revenge get new voice cues in every supported
  language.
- **Tested by the community.** If an alert misbehaves on WoW Forever, type `/nta debug` and paste
  the output into your bug report. It shows whether the addon sees you as a tank and why, your
  points in each talent tree, and each alert's talent, rank and form state.

Nothing changes on retail: the same files load and every alert behaves as before.

## v12.1.4 — October 13, 2026

### Compatibility

Updated for World of Warcraft patch 12.1.5.

## v12.1.3 — September 17, 2026

### All Specs — Alert Reliability

Alerts now stay conservative when the game temporarily hides or returns invalid
cooldown, charge, life-state, or spell-cast information. Single Alert Mode briefly
holds an alert's place through uncertain data without showing an unproven reminder,
switching to another alert, or repeating a voice cue. Confirmed resolution, death,
disable, and specialization changes still clear alerts immediately.

Cooldown and charge reminders now preserve independently proven readiness while
discarding state that a cast may have consumed. Evaluator errors hide the affected
reminder instead of allowing stale or partially evaluated state to appear.

### Audio — Predictable Voice Cues

Normal gameplay voice cues now use consistent spacing across every display mode and
sound choice. A cue waits for the current clip to finish, successful starts are
spaced by at least two seconds, and the same alert cannot repeat within four seconds.
If playback fails or an alert becomes uncertain, disabled, dead, unsupported, or no
longer actionable, it does not consume or replay a stale announcement.

### Display and Profiles — Safer Recovery

Test previews now end on combat, death, addon disable, or an unsupported
specialization, and cannot start while the addon is disabled or the player is dead.
Malformed saved profile containers are repaired during startup while valid profiles
and settings are retained.

### Protection Paladin — Consecration Refresh

Refresh Consecration now requires a confirmed player cast before starting its
12-second estimate. After login or combat, the reminder stays hidden until another
confirmed cast establishes the timer. The alert still cannot determine whether the
player moved out of the ground effect.

## v12.1.2 — September 13, 2026

### All Specs — Cooldown and Charge Alerts

Fixed alerts returning immediately after using an ability or pressing another
ability. Cooldown and charge reminders now update correctly across all six tank
specializations, and voice cues can play again when their alert next becomes active.

### All Specs — Synchronized Pulsing

Visible alerts now pulse together. Returning alerts immediately join the running
pulse while each alert keeps its own readiness and voice trigger.

### Vengeance Demon Hunter — Alert Changes

Removed the Fiery Brand and Fracture alerts and their voice cues. Moved the default
positions of Fel Devastation, Felblade, Immolation Aura, and Sigil of Flame up to
close both gaps. Custom alert positions are preserved.

## v12.1.1 — September 12, 2026

### All Specs — Persistent Test Previews

Test mode now remains active until you turn it off and refreshes when you change
alert settings or specializations. Single Alert Mode previews one enabled alert
at the shared position. Switching it off immediately restores the individual
alert positions.

### All Specs — Distinct Alert Colors

Default alert colors now vary more clearly within each tank specialization,
making different reminders easier to distinguish at a glance. Existing profiles
using the old defaults receive the new colors. Custom colors are preserved.

### All Specs — Replacement English Voice Cues

Replaced the English recordings for Demon Spikes, Mangle, Blackout Kick,
Expel Harm, and Hammer of the Righteous.

## v12.1.0 — September 8, 2026

### All Specs — Initial Release

Nem: Tank Alerts brings on-screen reminders and spoken cues to all six tank
specializations. The release includes 36 alerts for active-mitigation availability,
short rotational cooldowns, full charges, runes, and Holy Power.

Cooldown and recharge alerts cover selected abilities with configured cooldowns of
60 seconds or less. Ready reminders tell you when a cooldown has finished or a
charge is available. Capped reminders tell you when charges or resources are full.
The addon follows your active specialization and the supported replacement spells
your build uses. Libraries, fonts, and voice packs are included in the addon.

### Tank Specializations — Included Alerts

- **Blood Death Knight — 5 alerts.** Blood Boil and Death and Decay warn when their
  charges are capped. Consumption and Reaper's Mark have ready reminders. Spend
  Runes appears when your runes are full.
- **Vengeance Demon Hunter — 7 alerts.** Demon Spikes, Fracture, and Fiery Brand
  warn at their charge caps. Fel Devastation and Felblade have ready reminders.
  Immolation Aura and Sigil of Flame remind you when a charge is available.
- **Guardian Druid — 5 alerts.** Frenzied Regeneration warns at its charge cap.
  Mangle reminds you when a charge is available, alongside ready reminders for
  Thrash, Barkskin, and Lunar Beam.
- **Brewmaster Monk — 6 alerts.** Purifying Brew warns when charges are capped.
  Keg Smash and Blackout Kick remind you when a charge is available. Breath of
  Fire, Expel Harm, and Exploding Keg have ready reminders.
- **Protection Paladin — 7 alerts.** Avenger's Shield, Judgment, and Eye of Tyr
  have ready reminders. The generator reminder warns at the charge cap and follows
  Crusader Strike, Hammer of the Righteous, or Blessed Hammer. Holy Armament warns
  at its charge cap and follows Holy Bulwark or Sacred Weapon. Refresh Consecration
  and Spend Holy Power complete the set. Spell replacements use their matching
  names and voice cues while sharing the original alert's settings.
- **Protection Warrior — 6 alerts.** Shield Block reminds you when a charge is
  available. Shield Slam, Thunder Clap, Demolish, Shield Charge, and Demoralizing
  Shout have ready reminders.

Consecration's refresh reminder uses a 12-second estimate from your cast. It does
not check whether you are standing in the ground effect. Purifying Brew warns
about capped charges rather than Stagger severity, and Shield Block's ready
reminder does not measure the remaining duration of its mitigation buff.

### All Specs — Readable State and Combat Controls

Cooldown and charge reminders follow the game's current readable values. Charge
caps use the current maximum, and resource reminders tell you when to spend runes
or Holy Power. When the game hides information an alert needs, that reminder stays
hidden until the trigger can be established again. Unknown information does not
become a false ready or capped warning.

Combat Only is enabled by default. Turn it off to allow normal reminders outside
combat. Dying, changing specialization, or disabling the addon clears stale
reminders. Alert text and option labels refresh when supported talent replacements
change.

### Display — Custom Alerts and Shared Positioning

Each alert has its own enable toggle, text, color, and vertical position. Keep the
supplied wording or write your own, and choose Static, Subtle Fade, or Intense Pulse
presentation. Text size and outlines are adjustable, and alert spacing scales with
font size.

Single Alert Mode holds one reminder until it clears, then selects the
highest-ranked waiting alert. Collapsed Tank alerts use Y = 50 relative to the
shared anchor. Individual heights are remembered while this mode is on and return
when you turn it off.

Unlock Frame provides a draggable overlay while gameplay alerts remain
click-through. Your anchor position is saved, and Center Position returns it to
screen center. Test displays all enabled alerts at their individual positions
without playing voices, even in Single Alert Mode. Entering combat stops the
preview, and test mode also ends automatically.

### Audio — Eleven Languages and Managed Voice Cues

Includes 39 voice cues in each of eleven language catalogs: English, German,
Spanish for Spain and Latin America, French, Italian, Korean, Brazilian Portuguese,
Russian, Simplified Chinese, and Traditional Chinese. The extra cues cover the
supported Paladin spell replacements. Interface text and default spell names also
follow the selected language.

The addon follows your game client automatically. A language override is available
in General settings and takes effect after a reload. Deliberately customized alert
text is preserved when the language changes.

Spoken reminders use priority handling, repeat suppression, and overlap protection.
Higher-priority cues can interrupt lower-priority ones. Each alert has its own sound
toggle, choice of spoken or generic sounds, and preview. Enable Voice Alerts
controls spoken gameplay cues separately from generic sounds and previews, so you
can mute voices while keeping ordinary sound reminders.

Choose Master, Music, Effects, Ambience, or Dialog as the output channel. Manual
sound previews stop when combat begins.

### Fonts — Complete Bundled Catalog

Includes 45 bundled fonts, with Gotham Narrow Ultra as the default alert font and
Prototype for addon menus. The font picker previews each face and also includes
fonts registered through LibSharedMedia. Text size ranges from 1 to 100, with no
outline, a normal outline, or a thick outline.

Saved font choices are preserved. Language-appropriate fallbacks supply characters
a selected font cannot display, including Cyrillic and CJK text, without replacing
that saved choice. Original notices remain included with the bundled font files.

### Settings — Profiles and Defaults

Open options with `/nta`. General, Audio, Visual, and Profiles use the same
organization as the other Nem alert addons. Options are also accessible through
Blizzard's Settings and AddOn Compartment. The aliases `/nemtank` and
`/nemtankalerts` accept the same commands.

Create, copy, switch, delete, export, and import named profiles. Each profile keeps
separate alert settings for the supported specializations. Export produces a
copyable string. Import checks that the string belongs to NTA, prompts before
overwriting the active profile, and reloads after applying the settings. Copying
and deleting profiles also ask for confirmation.

Restore Defaults resets general controls and the active specialization's alerts
and offsets while preserving the language choice and other specializations' alert
settings. `/nta resettext` clears custom alert wording across every profile and
specialization. `/nta help` lists the commands for enabling the addon, testing,
moving the frame, checking status, and resetting settings.

### Diagnostics — Copyable Reports

`/nta debug` prints the current addon state and opens the shared Nem diagnostics
window. `/nemdiag` opens the window directly. The copyable log brings NTA's session
records together with those from other installed Nem addons using the same
diagnostics system, so a bug report can include the recorded details.
