local _, TRB = ...

-- Mainline changelog shown by the News window (Core\Functions\News.lua renders it). Markdown; newest
-- release first. Each flavor ships its own changelog because their class rosters and release lines differ.
TRB.Flavor.newsContent = [====[

*Localization of the addon is still underway! If you have any interest in helping translate, please [join the Discord server](https://discord.gg/eThqxM78xm) and let Twintop know. Thank you!*

---

# 12.2.0.0-beta03 (2026-12-24)
## General

- Restore bars that can fill in combat again, along with their options. Each is listed under its specialization.
- Fix Lua errors in combat from bar fills.

### Bar Text

- `$int`, `$agi`, `$str`, and `$stam` now show every digit, with no grouping or abbreviation.

### Custom Bars

- Bars tracking a buff's time in Tracked Bars fill in combat.
- Bars tracking a buff's stacks update in combat.

## Death Knight
### Blood

- Restore the Coagulating Blood bar.

## Mage
### Fire

- Restore the Fire Blast Charges bar.
- Restore Heating Up tracking.

### Frost

- Restore the Shatter bar.

## Warrior
### Protection

- Restore the Ignore Pain (Absorb) node on the Defensive Bars.

---

# 12.2.0.0-beta02 (2026-12-05)
## Demon Hunter
### Devourer

- [#1069](#1069) Collapsing Star needs 5 fewer Soul Fragments with the Midnight Season 3 two-piece.
- [#1069](#1069) Add Star Remnant tracking for the Midnight Season 3 four-piece, with the `$starRemnantStacks` and `$starRemnantMaxStacks` bar text variables and the `#starRemnant` icon.

## Druid
### Balance

- [#1070](#1070) Dreamsurge now adds a Starfall with Dream Torrent.

### Feral

- [#1070](#1070) Fix Clearcasting tracking in combat.
- [#1070](#1070) Swipe's threshold line now uses Void Slash's cost while Void Slash replaces Swipe.

### Restoration

- [#1070](#1070) Fix Clearcasting tracking in combat.

## Evoker

- [#1071](#1071) Fix Essence Burst tracking in combat.

### Preservation

- [#1071](#1071) Fix the Essence Burst Color Indicator being treated as unlearned.

## Mage
### Arcane

- [#1073](#1073) Fix Clearcasting and Overpowered Missiles tracking in combat.
- [#1073](#1073) Arcane Salvo's maximum is 5 higher with the Midnight Season 3 two-piece.

### Fire

- [#1073](#1073) Fix Hot Streak tracking in combat.
- [#1073](#1073) Remove Heating Up tracking.

### Frost

- [#1073](#1073) Fix Brain Freeze and Fingers of Frost tracking in combat.

## Monk
### Windwalker

- [#1074](#1074) Strike of the Windlord and Whirling Dragon Punch now extend Heart of the Jade Serpent instead of restarting it.
- [#1074](#1074) Zenith now starts or extends Heart of the Jade Serpent with Yu'lon's Avatar.

## Paladin

- [#1075](#1075) Fix Divine Purpose tracking in combat.

## Rogue
### Outlaw

- [#1077](#1077) Remove Keep It Rolling.

## Warlock
### Affliction

- [#1079](#1079) Seeds of Their Demise no longer makes the Shard Instability Color Indicator available.

---

# 12.2.0.0-beta01 (2026-12-04)
## General

- [#1067](#1067) Add support for patch 12.2, currently on the PTR.
- [#1067](#1067) Hide bars that can no longer fill in combat, along with their options. Each is listed under its specialization.
- [#1067](#1067) Fix Lua errors in combat from proc tracking, bar fills, and a Target or Focus Cast Bar cast ending.
- [#1067](#1067) Fix Cooldown Manager tracking being lost in combat.

### Custom Bars

- [#1067](#1067) Bars tracking an ability's charges keep counting in combat.

## Death Knight
### Blood

- [#1068](#1068) Hide the Bone Shield bar and the Coagulating Blood bar.

## Demon Hunter
### Vengeance

- [#1069](#1069) Hide the Soul Fragments bar.

## Evoker
### Augmentation

- [#1071](#1071) The Ebon Might bar's default timer text keeps counting down in combat.

## Mage
### Arcane

- [#1073](#1073) Hide the Arcane Salvo bar.

### Fire

- [#1073](#1073) Hide the Fire Blast Charges bar.

### Frost

- [#1073](#1073) Hide the Shatter bar.

## Priest
### Discipline

- [#1076](#1076) Fix Surge of Light tracking in combat, including while Shadow Mend replaces Flash Heal.

### Holy

- [#1076](#1076) Fix Surge of Light tracking in combat, including while Benediction replaces Flash Heal.
- [#1076](#1076) Prayer of Healing now spends a Surge of Light stack with Spiritwell.
- [#1076](#1076) Prayer of Mending's recharge time now follows a haste change as it happens.
- [#1076](#1076) Archon: Halo's effects now start with Apotheosis instead of a Halo cast: the Sustained Potency extension, Voice of Harmony's cooldown reduction, and Power Surge's repeats.
- [#1076](#1076) Remove Halo cast tracking.

### Shadow

- [#1076](#1076) Fix Shadowy Insight tracking in combat.
- [#1076](#1076) Count the Mind Flay: Insanity stacks granted by Empowered Surges, up to 4 stacks.
- [#1076](#1076) Archon: Halo's effects now start with Voidform instead of a Halo cast: Resonant Energy, the Sustained Potency extension, and Power Surge's repeats.
- [#1076](#1076) Archon: Voidform's cast now includes Halo's 5 Insanity.
- [#1076](#1076) Remove Halo cast tracking.
- [#1076](#1076) Remove Maddening Tentacles' extension of Screams of the Void.
- [#1076](#1076) Remove the 2 extra Void Volley charges from Improved Voidform.

## Shaman
### Elemental

- [#1078](#1078) The Elemental Blast Buffs bars' default timer text keeps counting down in combat.

## Warrior
### Fury

- [#1080](#1080) The Enrage bar's default timer text keeps counting down in combat.

### Protection

- [#1080](#1080) Hide the Ignore Pain (Absorb) node on the Defensive Bars.
- [#1080](#1080) Ignore Pain now lasts 15 seconds.

---

# 12.1.7.2-release (2026-12-27)
## General

- [#1114](#1114) Fix a Lua error on login, and every setting being reset on the next one, when updating from a version older than 12.0.5.0.

### Bar Text

- [#1111](#1111) List the Bone Shield, Coagulating Blood, Runic Corruption, and Ebon Might variables, and the charges or stacks of Fire Blast, Power Word: Radiance, Holy Words, and Lightweaver, under Resources instead of Abilities in the bar text variables list.
- [#1117](#1117) Fix some of the default bar text being added twice on Priests, Fury Warriors, and Elemental Shamans.
- [#1117](#1117) Fix importing a Shadow or Elemental profile setting the Mana bar to Never Show.

### Edit Mode

- [#1117](#1117) Fix an error when opening Edit Mode or Preview Mode on a character without a specialization.

### Thresholds

- [#1106](#1106) Fix threshold line icons staying gray or in color for Druid, Priest, and Warrior lines whose color follows the current resource. They now also follow the line's own Desaturate setting.
- [#1112](#1112) Fix an error when changing a color on the Threshold Shared Settings tab after opening the Threshold Lines tab, for all Death Knights, Demon Hunters, Hunters, and Warriors, for Balance, Feral, and Guardian Druids, and for Brewmaster and Windwalker Monks.

## Demon Hunter
### Vengeance

- [#1110](#1110) Fix custom threshold lines on the Soul Fragments bar changing color when combat starts or ends.
- [#1110](#1110) Remove the separate Under and Over colors of custom threshold lines on the Soul Fragments bar.

## Druid

- [#1113](#1113) Fix a bar returning to the center of the screen when dragged in Preview Mode, or moved with `/trb move`, after logging in as Guardian or Restoration.

### Restoration

- [#1118](#1118) Add the time that Reforestation grants to `$incarnationTime` and the Incarnation Color Indicators.
- [#1118](#1118) Fix the Incarnation Color Indicators requiring Cenarius' Guidance.
- [#1118](#1118) Fix the Incarnation and Efflorescence Color Indicators ending late.

## Evoker
### Preservation

- [#1109](#1109) Fix the Essence Burst Color Indicator never turning on.

## Priest
### Holy

- [#1114](#1114) Fix the Holy Words bar never showing after updating from a version older than 12.0.1.3.

## Rogue
### Outlaw

- [#910](#910) Add One of a Kind, Double Trouble, Triple Threat, Jackpot, and Roll the Bones Ending Color Indicators. One of a Kind, Triple Threat, and Jackpot color the Energy bar border by default.
- [#910](#910) Add One of a Kind, Double Trouble, Triple Threat, and Jackpot audio cues, played when Roll the Bones lands that buff. One of a Kind, Double Trouble, and Triple Threat can also play on a higher roll.
- [#910](#910) Remove the unused Roll the Bones border colors.

---

# 12.1.7.1-release (2026-12-02)
## General
### Totems

- [#1055](#1055) Fix a Lua error on the Totems bar when a totem or guardian is summoned or replaced.

---

# 12.1.7.0-release (2026-11-30)
## General
### Bar Text

- [#1053](#1053) `$casting` keeps its own text color in combat. It no longer takes the current resource's color, or the overcap color, while the overcap text color is enabled.

### Color Indicators

- [#1035](#1035) A built-in Color Indicator stays off, including with Not Active, without the talent, set bonus, or Cooldown Manager tracking it needs.
- [#1051](#1051) Gradient Color Indicator rows can now target text colors.

## Druid

- [#1028](#1028) Fix Color Indicators on the health bar, cast bars, and combo points stopping while the resource bar is set to Never Show, and in other forms as Feral or Restoration.
- [#1053](#1053) Overcap now applies in Cat Form and Bear Form outside Feral and Guardian: the Energy or Rage bar takes that form's own specialization's Overcap Color Indicator and overcap threshold, and `$energy` and `$rage` take its overcap text color.

### Feral

- [#1050](#1050) Fix a possible error coloring `$casting` for a cast that spends Energy.

## Evoker
### Preservation

- [#1035](#1035) The Innervate Color Indicator stays off with Not Active.

## Mage
### Frost

- [#1024](#1024) Add a Show Ice Lance charges option to the Shatter bar, showing one node per Ice Lance instead of one per stack: 5 stacks each, or 6 with Polished Focus.
- [#1024](#1024) With Ice Lance charges shown, a full charge takes the Shatter thresholds color, and a Shatter custom indicator recolors the charge holding its stack once reached.
- [#1024](#1024) Ice Lance charges are on by default for new installs, while existing settings keep one node per stack.

## Monk
### Mistweaver

- [#1035](#1035) The Heart of the Jade Serpent and Heart of the Jade Serpent Ready Color Indicators stay off with Not Active.

## Priest
### Holy

- [#1027](#1027) Add Prayer of Mending charge tracking, with the `$pomCharges`, `$pomMaxCharges`, `$pomTime`, and `$pomFullTime` bar text variables and the `#pom` icon.
- [#1027](#1027) Add Epiphany tracking, with a Color Indicator, an audio cue, the `$epiphany` and `$epiphanyTime` bar text variables, and the `#epiphany` icon. The indicator isn't listed by default; add it with Add Built-in Color Indicator.

## Rogue

- [#1050](#1050) Fix a possible error coloring `$casting` for a cast that spends Energy.

## Warrior

- [#1050](#1050) Fix a possible error coloring `$casting` for a cast that spends Rage, as Arms or Fury.

### Fury

- [#1035](#1035) Fix the Whirlwind zero-stack Color Indicator turning on without Improved Whirlwind.

---

# 12.1.5.15-release (2026-11-19)
## General
### Bar Visibility

- [#1011](#1011) Fix the Steady Flight and Steady Flight (Flying Only) bar visibility conditions matching while skyriding.
- [#1011](#1011) Steady Flight now matches on a flying mount wherever you can fly, on the ground or in the air.
- [#1011](#1011) Existing Steady Flight selections, including those in profiles and imports, become Skyriding (Flying Only) and Steady Flight (Flying Only), keeping every bar's behavior unchanged.

### Color Indicators

- [#1018](#1018) Gradient Colors (Secrets) rows can now turn on Border Glows, shown while your resource is at or above the row's threshold.

### Custom Bars

- [#1008](#1008) Fix the bar text of a custom bar on a Cooldown Manager buff ignoring the Cooldown Manager value when unavailable option.

### Totems

- [#1008](#1008) Fix the Use Global checkbox tooltips in Totems Position and Size and Totems Colors showing a placeholder.

## Rogue

- [#1021](#1021) Fix finishing move threshold lines showing as unusable when you have Combo Points but not enough Energy.

---

# 12.1.5.14-release (2026-11-17)
## General
### Custom Bars

- [#1003](#1003) Fix a custom bar's cooldown and recharge times ignoring the Timer Precision threshold in combat.

### Totems

- [#1003](#1003) Fix the time of a totem placed in combat ignoring the Timer Precision threshold.

## Mage
### Fire

- [#1003](#1003) Fix Fire Blast's recharge time ignoring the Timer Precision threshold in combat.

## Monk
### Brewmaster

- [#1003](#1003) Fix brew cooldown times ignoring the Timer Precision threshold in combat.

---

# 12.1.5.13-release (2026-11-13)
## General
### Color Indicators

- [#993](#993) A custom Color Indicator or Buff Alert on a buff or debuff under Not Displayed now works when its ability is in Essential Cooldowns or Utility Cooldowns, such as a damage over time effect on your target.

### Custom Bars

- [#992](#992) A custom bar can track the cooldown, recharge, or charges of an ability in your Cooldown Manager, including the ones under Not Displayed.
- [#993](#993) A custom bar can track the duration or stacks of a buff, enemy debuff, trinket buff, or combat potion buff in your Cooldown Manager.
- [#993](#993) A buff in Tracked Bars keeps End Cap and Smooth on its custom bar. One in Tracked Buffs fills without them, and one that isn't displayed needs Always Show.

## Druid

- [#988](#988) A form that shows another specialization's bars shows that specialization's custom bars and the bar text bound to them.
- [#988](#988) A custom bar tracking something the current specialization doesn't have stays inactive.
- [#988](#988) Edit Mode and Preview Mode show the current specialization's own custom bars in every form.

## Monk
### Brewmaster

- [#721](#721) Add a new Brews bar, tracking the cooldowns of Purifying Brew, Celestial Brew, Celestial Infusion, Fortifying Brew, and Black Ox Brew, with default cooldown bar text on each. Adds the `$purifyingBrewTime`, `$purifyingBrewCharges`, `$celestialBrewTime`, `$celestialBrewCharges`, `$celestialInfusionTime`, `$celestialInfusionCharges`, `$fortifyingBrewTime`, and `$blackOxBrewTime` bar text variables and the `#purifyingBrew`, `#celestialBrew`, `#celestialInfusion`, `#fortifyingBrew`, and `#blackOxBrew` icons. New installs show it; existing installs give it the Stagger bar's visibility and are asked the first time they log in on a Monk.
- [#721](#721) Each charge has its own node, full while ready and filling as it recharges, and brews can be reordered or disabled. Endless Draught adds a second node to Celestial Brew and Celestial Infusion. A brew that isn't talented is hidden.
- [#721](#721) Each brew joins the bar text Relative to Frame and Color Indicator target lists. Does not offer Smooth or custom thresholds, and the time variables can't be compared in bar text conditions.

---

# 12.1.5.12-release (2026-11-10)
## Druid

- Fix a Lua error from happening on initial login.

---

# 12.1.5.11-release (2026-11-10)
## Death Knight

- [#951](#951) Improve rune bar update performance while all runes are ready.
- [#953](#953) Improve Color Indicator performance.
- [#953](#953) Fix the health bar's and cast bar's Color Indicators not updating while the Runic Power, rune, Bone Shield, and Coagulating Blood bars are all set to Never Show.

## Demon Hunter
### Vengeance

- [#955](#955) Improve Soul Fragments bar Color Indicator performance.

### Devourer

- [#955](#955) Improve Soul Fragments bar Color Indicator performance.

## Druid

- [#947](#947) Improve performance when any of your resources change.
- [#963](#963) Fix the Ferocious Bite maximum threshold line showing as usable at Ferocious Bite's minimum cost in Cat Form for Balance, Guardian, and Restoration.
- [#970](#970) Improve bar and bar text update performance.

### Balance

- [#936](#936) Remove unused moon cycle tracking code.
- [#970](#970) Improve mana bar and mana bar text update performance.

### Guardian

- [#961](#961) Fix the Ironfur bar's application lines disappearing after a loading screen, a talent change, or a specialization change.

### Restoration

- [#936](#936) Remove unused mana regeneration code.

## Evoker

- [#936](#936) Remove unused mana regeneration code.
- [#957](#957) Improve Essence bar text update performance.

### Preservation

- [#960](#960) Fix bar text conditions comparing `$essenceMax` with your maximum mana instead of your maximum Essence.

## Mage

- [#936](#936) Remove unused mana regeneration code.

## Monk
### Brewmaster

- [#955](#955) Improve Stagger bar Color Indicator performance.

## Paladin

- [#936](#936) Remove unused mana regeneration code.

## Priest
### Discipline

- [#950](#950) Improve update performance outside Mythic+ keystones.

### Holy

- [#950](#950) Improve update performance outside Mythic+ keystones.

### Shadow

- [#958](#958) Improve bar text update performance in combat.
- [#970](#970) Improve mana bar update performance.

## Rogue

- [#948](#948) Improve combo point bar update performance.
- [#952](#952) Improve Color Indicator performance.
- [#970](#970) Improve bar and bar text update performance.

## Shaman
### Elemental

- [#949](#949) Improve update performance of Earth Shock, Elemental Blast, and Earthquake tracking.
- [#954](#954) Improve mana bar Color Indicator performance.
- [#970](#970) Improve mana bar update performance.

### Enhancement

- [#955](#955) Improve Maelstrom Weapon bar Color Indicator performance.

## Warlock
### Demonology

- [#936](#936) Remove unused mana regeneration code.

### Destruction

- [#936](#936) Remove unused mana regeneration code.

---

# 12.1.5.10-release (2026-11-05)
## General
### Color Indicators

- [#831](#831) Built-in gradient colors can be removed, and added back or copied with a new Add Built-in Gradient Color button.
- [#831](#831) Where two gradient colors target the same bar element, the higher one in the list is used.

## Druid
### Feral

- [#929](#929) Fix the Max Bite gradient color on the Health bar, the cast bars, and End Caps changing at the overcap threshold instead of at Ferocious Bite's maximum cost.

---

# 12.1.5.9-release (2026-11-03)
## Priest
### Discipline

- [#527](#527) Add the Totems bar under Other Bars, tracking Mindbender, Shadowfiend, Entropic Rift, and Voidwraith. It starts set to Never Show.

### Shadow

- [#527](#527) Add the Totems bar under Other Bars, tracking Mindbender, Shadowfiend, Entropic Rift, and Voidwraith. It starts set to Never Show.

---

# 12.1.5.8-release (2026-10-29)
## General
### Skyriding

- [#905](#905) Fix the Skyriding bars turning back on after answering No to the Skyriding bars prompt, in profiles that are reset, made with Use Baseline, or imported from strings exported before 12.1.5.4-release.

## Death Knight
### Blood

- [#279](#279) Fix the Raise Ally threshold line not showing its cooldown.

### Frost

- [#279](#279) The Glacial Advance threshold line is on by default and is never out of range.
- [#279](#279) Remove the Breath of Sindragosa threshold line's separate cooldown timer.

### Unholy

- [#279](#279) Fix the Raise Ally and Zombify threshold lines not showing their cooldowns.
- [#279](#279) The Epidemic threshold line is never out of range.
- [#279](#279) Remove unused Unholy Assault spell data.

## Demon Hunter
### Vengeance

- [#279](#279) Fix the Spirit Bomb threshold line not showing its cooldown.

### Devourer

- [#279](#279) Fix the Collapsing Star threshold line using the wrong spell.

## Druid

- Fix Balance, Guardian, and Restoration threshold lines getting stuck in or out of range in Cat Form when only Feral is set to recolor or hide out of range lines.

### Feral

- [#279](#279) The Primal Wrath threshold line is never out of range.

### Guardian

- [#279](#279) Fix the Frenzied Regeneration threshold line not tracking Innate Resolve's second charge.

### Restoration

- [#279](#279) Fix the Frenzied Regeneration threshold line not tracking Call of the Elder Druid's second charge.

## Hunter
### Beast Mastery

- [#279](#279) Fix the Kill Command threshold line not tracking Alpha Predator's second charge.
- [#279](#279) The Dire Beast: Hawk threshold line is never out of range.

### Marksmanship

- [#279](#279) Fix the Black Arrow and Kill Shot threshold lines not tracking Deadeye's second charge.
- [#279](#279) Remove the Explosive Shot threshold line's separate cooldown timer.

### Survival

- [#279](#279) The Boomstick threshold line follows Boomstick's range.
- [#279](#279) Remove the Flamefang Pitch threshold line.

## Mage
### Arcane

- [#913](#913) Fix the Arcane Salvo bar staying full after switching back to Arcane from another spec.

## Monk
### Brewmaster

- [#279](#279) Fix the Detox threshold line showing a cooldown after a cast that dispels nothing.
- [#279](#279) Fix the Keg Smash threshold line not showing its cooldown.
- [#279](#279) The Tiger Palm threshold line follows Tiger Palm's range.
- [#279](#279) The Tiger Palm threshold line hides with Press the Advantage, which replaces Tiger Palm.
- [#279](#279) Remove the Crackling Jade Lightning, Detox, Expel Harm, and Paralysis threshold lines' separate cooldown timers.
- [#279](#279) Remove unused Ancient Arts and Jade Flash spell data.
- Fix threshold lines getting stuck in or out of range after a loading screen, talent change, or specialization change.

### Windwalker

- Fix threshold lines getting stuck in or out of range after a loading screen, talent change, or specialization change.

## Rogue

- [#279](#279) Fix the Cheap Shot threshold line not showing its cooldown.

### Assassination

- [#279](#279) Remove the Shiv threshold line's charge tracking.

### Outlaw

- [#279](#279) Fix the Restless Blades threshold line color not showing.
- [#279](#279) Fix the Roll the Bones threshold line and `#rollTheBones` icon using an old version of the ability.
- [#895](#895) Remove Broadside, Buried Treasure, Grand Melee, Ruthless Precision, Skull and Crossbones, and True Bearing tracking and the `#broadside`, `#buriedTreasure`, `#grandMelee`, `#ruthlessPrecision`, `#skullAndCrossbones`, and `#trueBearing` icons.
- [#895](#895) Remove the special ability threshold line color from Sinister Strike for Skull and Crossbones and from Between the Eyes for Ruthless Precision.
- [#896](#896) Track Roll the Bones' One of a Kind, Double Trouble, Triple Threat, and Jackpot, with the `$rtbBuffTime`, `$rtbBuffName`, `$rtbBuffLevel`, `$oneOfAKindTime`, `$doubleTroubleTime`, `$tripleThreatTime`, and `$jackpotTime` bar text variables and the `#rtbBuff`, `#oneOfAKind`, `#doubleTrouble`, `#tripleThreat`, and `#jackpot` icons.
- [#896](#896) The Restless Blades threshold line color includes Triple Threat, Jackpot, and Dragon-Bone Dice.
- [#896](#896) Sinister Strike's threshold line uses the special ability color while Double Trouble or a higher Roll the Bones buff is up.

### Subtlety

- [#279](#279) Fix the Cheap Shot threshold line not tracking Shot in the Dark's second charge.
- [#279](#279) Fix the Goremaw's Bite threshold line using the wrong spell.
- [#909](#909) Remove the Shadow Techniques stored combo point color from the combo point bar.

## Warrior

- [#279](#279) Remove Shield Block's separate cooldown refresh.

### Arms

- [#279](#279) Fix the Execute threshold lines not tracking Execute's cooldown without Improved Execute.
- [#279](#279) The Whirlwind threshold line is never out of range.
- [#279](#279) Remove the Ignore Pain threshold line.
- Fix the Execute threshold lines hiding while you're short on Rage or channeling, such as Demolish.

### Fury

- [#279](#279) Fix the Execute threshold lines using Massacre's version of the ability.
- Fix the Execute (Maximum) threshold line never showing with Improved Execute.

### Protection

- [#279](#279) Remove the Rend threshold line and `#rend` icon.
- Fix the Execute threshold lines hiding while you're short on Rage or channeling, such as Demolish.

---

# 12.1.5.7-release (2026-10-25)
## General
### Skyriding

- Fix the Skyriding bars staying hidden until a reload after answering the Skyriding bars prompt as a Balance, Feral, or Guardian Druid.

## Death Knight
### Blood

- [#872](#872) Fix the Bone Shield bar's End Cap keeping its own color, with Only non-default border colors checked, while a gradient Color Indicator recolors the border.

## Druid

- [#871](#871) Fix `$energy`, `$rage`, and `$astralPower` bar text losing the overcap color while the resource holds steady, such as at cap.
- [#871](#871) Fix `$resource` and `$resourceMax` bar text switching to the specialization's own resource while in another form, such as Energy while in Bear Form.
- [#871](#871) Fix Balance's Energy and Rage bar text disappearing after entering or leaving combat in Cat Form or Bear Form.

## Mage
### Arcane

- [#584](#584) Fix the Arcane Salvo bar's stack ranges keeping their own texture when Use the same bar texture for all bars is checked.

### Frost

- Fix Fingers of Frost losing count when Ice Lance is queued behind Glacial Spike, leaving its Color Indicators on with no charges up, or off with one up.
- Fingers of Frost tracking corrects itself when a charge is gained as you spend one.

## Monk
### Brewmaster

- [#867](#867) Improve Stagger bar and stagger bar text update performance.

### Windwalker

- [#885](#885) Add Hit Combo tracking, with a Hit Combo Color Indicator, Hit Combo stack Audio Cues, the `$hitComboStacks` and `$hitComboTime` bar text variables, and the `#hitCombo` icon. The indicator defaults to the Energy bar border, and only turns on at the stack count set on the Indicator Colors tab.

## Priest
### Discipline

- [#584](#584) Fix the Power Word Radiance checkbox redrawing the bars with this specialization's settings while they use the global settings.
- Surge of Light tracking corrects itself when a stack is gained as you spend one.

### Holy

- Surge of Light tracking corrects itself when a stack is gained as you spend one.

### Shadow

- [#888](#888) Fix a Lua error from casting Shadow Word: Madness just as Voidform ends, with Ancient Madness talented.
- [#888](#888) Fix Halo and Power Surge briefly restarting Voidform when they land just as it ends, with Sustained Potency talented.

## Shaman
### Enhancement

- [#584](#584) Fix the Maelstrom Weapon compressed view checkbox redrawing the bar with this specialization's settings while it uses the global settings.

---

# 12.1.5.6-release (2026-10-23)
## General
### Skyriding

- Fix choosing No on the Skyriding bars prompt leaving them enabled for specializations not using the global Visibility settings.
- Existing users are asked again, with an option to leave their settings as they are.

---

# 12.1.5.5-release (2026-10-23)
## General
### Skyriding

- [#854](#854) Add new Skyriding Speed, Skyriding Charges, Whirling Surge, and Second Wind bars on a new Skyriding tab, with `$skyridingSpeed`, `$skyridingCharges`, `$skyridingChargesMax`, `$skyridingChargeTime`, `$whirlingSurgeTime`, `$secondWindCharges`, `$secondWindChargesMax`, `$secondWindTime`, `$thrillOfTheSkies`, `$groundSkimming`, `$staticChargeStacks`, and `$staticChargeTime` bar text and `#surgeForward`, `#whirlingSurge`, `#lightningRush`, `#secondWind`, `#thrillOfTheSkies`, `#groundSkimming`, and `#staticCharge` icons, shown while Skyriding except Second Wind, which is set to Never Show by default.
- [#854](#854) Skyriding Speed fills toward your zone's top speed, Skyriding Charges and Second Wind fill one segment per charge, and Whirling Surge fills as its cooldown, or Lightning Rush's, runs out.
- [#854](#854) They join the bar text Relative to Frame list, with each recharging charge as a target of its own, but not the Color Indicator or custom threshold line lists.
- [#854](#854) Existing users are asked once whether to enable the Skyriding bars.

---

# 12.1.5.5-release (2026-10-23)

Removed.

---

# 12.1.5.3-release (2026-10-21)
## Priest
### Holy

- [#853](#853) Fix Holy Word custom threshold lines sitting at the wrong position while a Holy Word recharges.

---

# 12.1.5.2-release (2026-10-15)
## General
### Audio Cues

- [#849](#849) Add an Audio Cues tab for every Death Knight specialization, every Demon Hunter specialization, Guardian and Restoration Druid, Marksmanship Hunter, Brewmaster and Mistweaver Monk, Restoration Shaman, and Arms and Fury Warrior.

## Demon Hunter
### Devourer

- [#850](#850) The Collapsing Star threshold audio cue plays while the Soul Fragments bar or its threshold line is hidden.

## Druid
### Balance

- [#850](#850) The Starsurge Ready and Starfall Ready audio cues play while the Astral Power bar is hidden, and in every form.

### Feral

- [#850](#850) The Apex Predator's Craving Proc audio cue plays while the Energy bar is hidden, and in every form.

## Evoker

- [#850](#850) The Essence threshold audio cues play while every bar is hidden.

## Paladin

- [#849](#849) Remove the Holy Power threshold alerts' separate in-combat check.

### Holy

- [#850](#850) The Infusion of Light audio cue plays while every bar is hidden.

## Priest
### Holy

- [#849](#849) Remove the Holy Word audio cues' separate in-combat check.

### Shadow

- [#850](#850) The Shadow Word: Madness Ready and Mind Devourer Proc audio cues play while the Insanity bar is hidden.

## Rogue

- [#849](#849) Remove the Combo Point threshold alerts' separate in-combat check.

## Shaman
### Elemental

- [#850](#850) The Earth Shock Ready audio cue plays while the Maelstrom bar is hidden.

## Warlock

- [#849](#849) Remove the Soul Shard threshold alerts' separate in-combat check.

---

# 12.1.5.1-release (2026-10-14)
## Demon Hunter
### Devourer

- [#847](#847) Fix Color Indicators not coloring the Soul Fragments bar's End Cap.

## Priest
### Holy

- [#847](#847) Fix Color Indicators not coloring the Mana, Holy Words, and Lightweaver bars' End Caps.
- [#847](#847) The Holy Words bar shows an End Cap for each Holy Word instead of one for the whole bar.
- [#847](#847) Replace the Holy Words bar's End Cap Color Indicator target with End Cap (Serenity), End Cap (Sanctify), and End Cap (Chastise), and move existing End Cap targets to all three.

## Shaman
### Enhancement

- [#847](#847) Fix Color Indicators not coloring the Maelstrom Weapon bar's End Cap.

## Warrior
### Fury

- [#847](#847) Fix Color Indicators not coloring the Rage bar's End Cap.
- [#847](#847) Fix the Enrage Color Indicator not coloring the Whirlwind bar.
- [#847](#847) The Rage bar follows the Color Indicator priority order between Enrage and Zero Stacks.
- [#847](#847) Remove the Rage and Whirlwind bars' separate Enrage and Zero Stacks color handling.

### Protection

- [#847](#847) Fix Color Indicators not coloring the Rage bar's End Cap.
- [#847](#847) Fix the Violent Outburst Color Indicator not coloring the Ignore Pain and Shield Block bars.
- [#847](#847) Remove the Rage bar's separate Color Indicator handling.

---

# 12.1.5.0-release (2026-10-12)
## Druid
### Balance

- Add a Touch the Cosmos Color Indicator, for when Starsurge or Starfall is free to cast. It targets the Astral Power bar border by default.

## Mage
### Fire

- [#763](#763) Add Combustion tracking, with active and ending Color Indicators, the `$combustionTime` bar text variable, and the `#combustion` icon. The indicators target the Mana bar fill by default.
- [#763](#763) Add a default `$combustionTime` bar text entry for new and reset bar text.
- [#763](#763) Add Hot Streak tracking, with a Color Indicator, an audio cue, the `$hotStreakTime` bar text variable, and the `#hotStreak` icon. The indicator targets the Mana bar border by default.
- [#763](#763) Add Heating Up tracking, with a Color Indicator, an audio cue, the `$heatingUpTime` bar text variable, and the `#heatingUp` icon. The indicator targets the Mana bar border by default.
- [#763](#763) Add Frostfire Empowerment tracking, with a Color Indicator, an audio cue, the `$frostfireEmpowermentTime` bar text variable, and the `#frostfireEmpowerment` icon. The indicator targets the Mana bar border by default.

### Frost

- [#763](#763) Add Frostfire Empowerment tracking, with a Color Indicator, an audio cue, the `$frostfireEmpowermentTime` bar text variable, and the `#frostfireEmpowerment` icon. The indicator targets the Mana bar border by default.

## Paladin
### Retribution

- [#822](#822) Add Execution Sentence tracking, with a Color Indicator, the `$esTime` bar text variable, and the `#es` icon. The indicator targets the Holy Power border by default.
- [#822](#822) Add Judge, Jury and Executioner tracking, with the `$jjeTime` bar text variable and the `#jje` icon.
- [#822](#822) Add a Refunded Holy Power color, marking the 3 Holy Power your next spender refunds while Judge, Jury and Executioner is active at 3 or more Holy Power.
- Add Avenging Wrath tracking, with active and ending Color Indicators, an audio cue, the `$awTime` bar text variable, and the `#aw` icon. The indicators target the Holy Power border by default.
- Add Avenging Wrath Source dropdowns for the Color Indicators and the audio cue, choosing between Avenging Wrath casts, Radiant Glory, or both.

## Shaman
### Elemental

- [#841](#841) Add Tempest tracking, with 1 and 2 charge Color Indicators and audio cues, the `$tempestStacks`, `$tempestStacksMax`, and `$tempestTime` bar text variables, and the `#tempest` icon. The indicators target the Maelstrom bar border by default. The 2 charge indicator and cue, `$tempestStacks`, and `$tempestTime` require CDM to be enabled and Tempest to be actively tracked.
- [#841](#841) Add the `$stormkeeperStacks`, `$stormkeeperStacksMax`, and `$stormkeeperTime` bar text variables.
- [#841](#841) Predict the Maelstrom a Tempest cast generates when Stormwell and Arc Discharge are talented and Stormkeeper is down.
- [#841](#841) Midnight Season One 4-Piece: Account for the extra Stormkeeper charge and the higher charge cap.
- Fix a Lua error when casting Stormkeeper.

### Enhancement

- [#841](#841) Add Tempest tracking, with 1 and 2 charge Color Indicators and audio cues, the `$tempestStacks`, `$tempestStacksMax`, and `$tempestTime` bar text variables, and the `#tempest` icon. The indicators target the Maelstrom Weapon bar border by default. The 2 charge indicator and cue, `$tempestStacks`, and `$tempestTime` require CDM to be enabled and Tempest to be actively tracked.

]====]
