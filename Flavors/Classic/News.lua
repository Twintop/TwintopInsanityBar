local _, TRB = ...

-- World of Warcraft Classic changelog shown by the News window (Core\Functions\News.lua renders it).
-- Markdown; newest release first.
TRB.Flavor.newsContent = [====[

*Twintop's Resource Bar for World of Warcraft Classic is in early development. Please report any issues via Discord or GitHub. Thanks!*

---

# 1.15.9.10-release (2026-12-28)
## Druid

- [#1119](#1119) Fix the Combo Points bar showing the last target's combo points after changing targets.

## Rogue

- [#1119](#1119) Fix the Combo Points bar showing the last target's combo points after changing targets.

---

# 1.15.9.9-release (2026-12-27)
## General
### Core Changes

- See [Core Changes](tab:core).

---

# 1.15.9.8-release (2026-12-02)
## General

- [#1054](#1054) Keep settings when a realm moves to the next Classic era.

---

# 1.15.9.7-release (2026-11-30)
## General
### Color Indicators

- [#1034](#1034) A built-in Color Indicator for a spell you haven't learned stays off, including with Not Active.

## Priest

- [#1037](#1037) Add Shadowform tracking, with an In Shadowform Color Indicator. By default, with Shadowform talented, the Mana bar's fill, border, and text turn purple in Shadowform, and its fill turns red out of it.

---

# 1.15.9.6-release (2026-11-19)
## General
### Timer Bars

- [#1008](#1008) Fix the Use Global checkbox tooltip in the Position and Size section of Main Hand Swing, Off Hand Swing, Ranged Swing, and Five Second Rule showing a placeholder.
- [#1008](#1008) Fix Main Hand Swing and Off Hand Swing not running when Blizzard's deprecated API fallbacks are turned off.

### Totems

- [#1008](#1008) Remove the Totems bar color, which each element's own color always replaced.

---

# 1.15.9.5-release (2026-11-17)
## General
### Core Changes

- See [Core Changes](tab:core).

---

# 1.15.9.4-release (2026-11-13)
## General
### Bar Visibility

- [#986](#986) Fix a mana spec's Primary Resource Value bar visibility condition being met at far less mana than the value set.
- [#986](#986) A mana spec's Primary Resource Value condition now goes up to 15,000.

### Color Indicators

- [#991](#991) A custom Color Indicator or Buff Alert by spell ID can follow your debuff on your target, such as a damage over time effect.

### Custom Bars

- [#991](#991) A custom bar can track the duration or stacks of a buff on you, or of your debuff on your target, by its spell ID, counting any rank of the spell.

---

# 1.15.9.3-release (2026-11-10)
## Druid

- [#970](#970) Improve bar and bar text update performance.

## Priest

- [#968](#968) Add Inner Fire tracking, with a Color Indicator and the `$innerFireStacks`, `$innerFireStacksMax`, `$innerFireTime`, and `#innerFire` bar text variables. The indicator has no targets by default.

## Rogue

- [#969](#969) Add Slice and Dice tracking, with active and ending Color Indicators and the `$sliceAndDiceTime` bar text variable. By default, the Energy bar fill turns red while Slice and Dice is down in combat and orange while it is ending.
- [#970](#970) Improve bar and bar text update performance.

---

# 1.15.9.2-release (2026-11-05)
## General
### Other Bars

- [#932](#932) Add a new Five Second Rule bar for every class that uses mana, tracking the pause in mana regeneration after you spend mana, with `$fiveSecondRuleDuration` and `$fiveSecondRuleDurationRemaining` bar text, set to Never Show by default.
- [#932](#932) The Five Second Rule bar sits along the inside bottom of the Mana bar, drains over the full five seconds, and can wait to appear until a set number of GCDs or seconds remain.

---

# 1.15.9.1-release (2026-11-03)
## General
### Other Bars

- [#924](#924) Fix Hide Blizzard's bar not hiding Blizzard's Breath, Fatigue, and Feign Death bars.

---

# 1.15.9.0-release (2026-10-29)
## General

- First build for World of Warcraft Classic, with every class's primary resource bar plus the health, cast, Global Cooldown, mirror timer, and pet bars.
- Hunters, Mages, Paladins, Priests, Shamans, and Warlocks use a Mana bar.
- Bar text stat variables follow this game's stats.

### Audio Cues

- Buff Alerts follow one of your buffs, at any rank, by its spell ID.

### Color Indicators

- Custom Color Indicators can follow one of your buffs, at any rank, by its spell ID.

### Other Bars

- Add new Main Hand Swing, Off Hand Swing, and Ranged Swing bars, tracking your auto attack swing timers, with `$mainHandSwingDuration`, `$mainHandSwingDurationRemaining`, `$offHandSwingDuration`, `$offHandSwingDurationRemaining`, `$rangedSwingDuration`, `$rangedSwingDurationRemaining`, `$rangedSwingReadyRemaining`, `$mainHandLocale`, `$offHandLocale`, and `$rangedLocale` bar text, set to Never Show by default.
- Each bar fills by your next swing: Heroic Strike, Cleave, Maul, Raptor Strike, and Slam restart Main Hand Swing, casting pauses both melee bars, a parry shortens your next main hand swing, and Ranged Swing follows Auto Shot, wands, and thrown, bow, gun, and crossbow shots.

## Druid

- Mana, Rage, Energy, and Combo Points are four separate bars, and the shapeshift form decides which show by default.
- Threshold lines for Maul, Demoralizing Roar, Bash, Challenging Roar, Swipe, and Feral Charge on the Rage bar, and for Claw, Shred, Rake, Ravage, Pounce, Rip, Ferocious Bite, Cower, and Tiger's Fury on the Energy bar.

## Rogue

- Energy and Combo Points bars, with threshold lines for every Energy ability.

## Warrior

- Rage bar with threshold lines for every Rage ability, each shown only in the stances that can use it.

---
]====]
