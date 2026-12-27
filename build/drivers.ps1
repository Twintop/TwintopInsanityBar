<#
.SYNOPSIS
	Runs the harness's check drivers for every flavor and fails on any FAIL or error.

.DESCRIPTION
	options-tabs builds every options tab for every class and runs the Textures tab, Color Indicator target menu, bar
	picker section, and bar text variable category checks; it runs once per flavor.
	media-pickup checks that fonts, textures, and sounds that aren't loaded draw the default and are picked up live;
	it runs once per class.
	colors checks color conversion, color curves, class colors, and VertexColor animations; it runs once per flavor.
	threshold-behavior checks the threshold line cooldown tracker; it runs once per class.
	range-checks checks that range checks stay on after a loading screen, a talent change, and a specialization change;
	it runs once per class. aura-conditions checks custom indicators and Buff Alerts that follow a buff by spell ID; it runs
	once per class. swing-timers checks the swing bars: the combat log tracker on Classic and TBC and PLAYER_SWING on Forever; it
	runs once per class. five-second-rule checks the Five Second Rule bar: which classes and flavors get it, the pause a mana
	cast starts, and Show Below; it runs once per class. combat-conditions checks the In Combat and Out of Combat visibility
	conditions on the shared bar checks; it runs once per flavor. classic-overcap checks Classic's flat Overcap indicators and
	their text color; it runs once per class. totems checks the Totems bar's slot events, node count, binding, expiry, and
	enable prompt defaults; it runs once per class. preview-mode checks Preview Mode: which bars show, Bar Text Area names,
	drag saves, Edit Mode locks, and what ends it; it runs once per class. indicator-copies checks built-in Color Indicator copies and deletions in settings, the options, and every
	specialization's render; it runs once per class. indicator-modifiers checks Not Active, Only In Combat, gradient Border Glows, and the Edit menu's Change Source in
	resolution, the options, and every specialization's render, and that no specialization's render asks another's talents; it runs once per class. bartext-conformance checks that the bar text engine, and a whole
	bar text pass, renders exactly what the legacy resolver does, and skips only when nothing it shows changed; it runs once per class. inner-fire checks the Forever, Classic, and TBC
	Priest's Inner Fire charges, timer, bar text, and Color Indicator, and Forever's diagnostic; it runs once per class. dark-inspiration checks the
	Forever Priest's Dark Inspiration: its talent gate, Mind Blast and full Mind Flay channels, the aura sync, bar text, and its Color Indicator,
	which starts deleted; it runs once per class. shadowform checks the Forever, Classic, and TBC Priest's Shadowform: its buff following
	the shapeshift form, the In Shadowform Color Indicator, and its default border, text, and Not Active copies, all off without the talent;
	it runs once per class. slice-and-dice checks the
	Forever, Classic, and TBC Rogue's Slice and Dice timer, bar text, and Active and Ending Color Indicators; it runs once per class.
	brews checks the Live Brewmaster's Brews bar: its nodes by talent, order, and enable, charges counted from the plain cooldown flags, bar text,
	timer bindings, and Color Indicator targets; it runs once per class. arcane-blast checks the Forever and TBC Mage's Arcane Blast bar: its
	gate, cast-tracked stacks and timer, node fill, bar text, and audio counter; it runs once per class. spell-data checks that every
	filled specialization's spellsById lists each spell once under each of its ids and ranks through loading screens, talent changes, and
	specialization changes; it runs once per class.
	custom-bars checks Custom Bars: an added bar's sources, registry scope, group, fill, visibility entry, bar text anchor, Color
	Indicator targets, and the options tab's add, edit, and delete; it runs once per class.
	eclipse checks the Forever Druid's Eclipse bar: its talent gate, cast-tracked charges and timer, node fill, bar text, and
	audio counter; it runs once per class.
	elemental-shield checks the Forever Shaman's Elemental Shield bar: its gate, casts, orb spends and their lockout, Water
	Shield's talent, the aura sync, node fill, bar text, and audio counter; it runs once per class.
	timer-precision checks Timer Precision's decimals, m:ss, and duration object times matching plain ones; it runs once
	per flavor.
	bartext-display-list checks that a bar text pass draws exactly the enabled entries on showing bars through enable
	toggles, moves, added, reordered, and replaced entries, a reset frame cache, edited colors and width limits, Preview
	Mode, and bars, nodes, icons, and refilling charges hiding, showing, and fading; it runs once per flavor.
	bartext-refresh checks that the shared bar text refreshers, which skip what no enabled entry shows, write a stat, a
	health or pet value, an idle timer bar's zero, and a cast's values the moment an entry shows them or the lookup tables
	are replaced, that speed and combat time follow each change, that the resource's strings are built once after each power
	event, and that an idle pass refreshes only while a cast, timer, fade, totem, or Skyriding bar runs and once more as it
	ends; it runs once per flavor.
	buff-text checks that bar text showing a buff's time or stacks follows it while nothing else marks the text changed,
	and that text showing something else isn't refreshed for it; it runs once per class.
	mounted-conditions checks the Mounted visibility conditions in the Live probe's states and TBC's, and that the Steady Flight
	split evaluates exactly as before, runs once per save, splits old imports, and keeps presets linked; it runs once per flavor.
	spell-usable checks that spells sharing an ID share one usability read, that a threshold line reads usability only
	when a rule asks, that neither loses the one-second floor or the bar text repaint, that a cost is read once, and that
	text colored by what can be used follows it with no line on screen; it runs once per flavor.
	finisher-lines checks that a combo point finisher's threshold line is Under with combo points but too little power,
	and Unusable only with none, on every specialization that has one; it runs once per class.
	shatter-charges checks the Live Frost Mage Shatter bar's Ice Lance charges: nodes by Polished Focus, the full charge and
	custom indicator colors, custom threshold lines, and the options checkbox; it runs once per class.
	prayer-of-mending checks the Live Holy Priest's Prayer of Mending charges and Epiphany: the hand count, its hasted recharge
	and corrections, Epiphany's glow, refresh, and free cast, bar text, the audio cue, the Color Indicator, which starts
	deleted, and /trb mending; it runs once per class.
	roll-the-bones checks the Live Outlaw Rogue's Roll the Bones Color Indicators: a row per outcome, the Ending row, and
	their defaults, and the audio cue each roll plays; it runs once per class.
	indicator-text checks Color Indicator text targets: resolution in list order, Not Active, the bar text repaint, every
	specialization's runtime painting them, and the target menu's Text section; it runs once per class.
	indicator-timer-bars checks the Timer Bars as Color Indicator targets: which bars a class's rows list and under which
	title, a met row's colors resolving per bar, and the GCD bar painting them in place of its own; it runs once per class.
	threshold-line-plans checks that a threshold line, which keeps what it reads from its own settings, follows a redraw,
	an edit with the options window open or opened and closed, a replaced entry, and a line rebuilt on another frame, keeps
	drawing from before an edit with the window closed until then, and reads shared settings again on an edit or a redraw;
	it runs once per flavor.
	threshold-line-skip checks that a spell threshold line redraws on the pass its rule result, cost, bar, range, target,
	or cooldown changes, or an edit or newly learned lines may have changed it, and on no other pass, that a curve-colored
	line keeps its own colors, Hide, and icon choices out of range, and that a node lists the lines it can draw whenever
	that changes; it runs once per flavor.
	threshold-holds checks that a spell threshold line's rules run on the pass after anything they read changes and on no
	other, that a rule a specialization calls steady reads nothing else, and that on every specialization's real update
	running every rule again changes nothing on screen; it runs once per class.
	custom-line-skip checks that a custom threshold line draws on the pass anything its draw reads changes, that a resource
	or health event alone only asks for its color again, that a pass reads its bar again only once something it follows
	changed, and that a line left alone had nothing left to write; it runs once per flavor.
	indicator-pass-skip checks that a Color Indicator pass resolves again whenever what it resolves from changed, and
	that a pass where nothing did still hands the caller its bar colors; it runs once per flavor.
	node-paint checks that a bar node is painted on the pass after anything its paint reads, or anything else that writes to
	it, changes, that a casting overlay is drawn the same way, and that on every specialization's real update a node left
	alone had nothing left to paint; it runs once per class.
	bar-holds checks that a bar of several nodes is drawn on the pass after anything it is drawn from, or anything else that
	writes to it, changes, and that on every specialization's real update drawing the bars it left alone changes nothing;
	it runs once per class.
	hidden-bars checks that a bar that hides for want of a talent keeps its size, that a bar can match the width of any
	other bar of its specialization, hidden or not, and that a second resource bar keeps its own width while the frame that
	Edit Mode matches it to is gone; it runs once per class.
	castbar-frames checks that a cast bar's frames between two ticks do nothing, that its ticks write only what changed, and
	that a hidden or rebuilt bar, a stop that never came, a crafting run that stopped, an empower's next stage, and another
	cast don't wait for one; it runs once per class.
	update-tick checks what the shared update tick runs and when: its interval, the latency refresh, one read of the options
	windows a tick, and that the visibility pass, audio counters, Buff Alerts, and tracked buffs it leaves alone had nothing
	to do; it runs once per flavor.
	visibility-holds checks which visibility passes keep what the bars came to when only a bar that renders itself, such as the
	cast bar, showed or hid, that anything else a pass reads, or a class does to its own bars, gets a full one, that a kept
	pass leaves the screen as a full one would, and that a pass looks at bar text again and starts the scripts of the timer
	and Skyriding bars exactly when it has to; it runs once per class.
	buff-rest checks that a tracked buff that is down is left alone until something writes to it, and that leaving it alone
	never differs from resetting it on every read; it runs once per flavor.
	secret-counts checks that a bar whose count the client keeps secret in combat fills as far in combat as out of it, that a
	custom threshold line on it, and its icon, look the same in both, which bars show such a count, and that Vengeance's
	saved Soul Fragments lines keep the color they had in combat; it runs once per class.
	old-settings checks that settings from old versions go through every migration without an error and keep their values; it
	runs once per flavor.
	failed-load checks that an error while the settings load costs none of them: nothing runs after it, the logout gives the
	client the save back with every setting, and the next login has them again; it runs once per class.
	bar-text-seeds checks that default bar text a specialization gained over time comes to an older list once, and that a
	list that starts with it or already has it keeps it once; it runs once per class.
	forms checks the shapeshift form watcher and the classes that follow it; it runs once per class.
	settings-edges checks bars anchored in a circle, position limits after a change of UI scale, a threshold line's own Out of
	Range and Unusable choices, a class set that opens a Color Indicator, and a specialization turned off and on; it runs
	once per flavor.
	class-edges checks Live's class modules at their edges: procs that run out unseen, pauses, a talent's lower cost, talents in
	steps, and channels that aren't the class's own; it runs once per class.
	bar-place checks a bar that is drawn in the resource bar's place in some shapeshift forms: its look, lines, text, sounds,
	and room there, what is anchored to it, and its options; it runs once per class.
	druid-port checks that 12.1.7's Druid settings show the same bars once each form's bar has settings of its own: values,
	Color Indicators, sounds, added bars, and, with random settings, visibility in every form, and which settings are
	brought over when; it runs once per class.
	druid-specs checks what Mainline's Druid works out itself in each specialization: buffs, procs, Combo Points, Max Bite,
	Ironfur, text, and sounds, by form, talent, and time; it runs once per class.
	own-forms checks the shapeshift forms that a bar's own settings keep on Global Options or a visibility preset; it runs
	once per class.
	reforestation checks the time of the Live Restoration Druid's Incarnation: Tree of Life, cast, granted, or lengthened.
	See build\harness\README.md.

.PARAMETER Lua
	Lua 5.1 interpreter to use. Defaults to "lua5.1" on the PATH.

.PARAMETER Driver
	Restrict to one driver (options-tabs, media-pickup, colors, threshold-behavior, range-checks, aura-conditions, swing-timers, five-second-rule, combat-conditions, classic-overcap, totems, preview-mode, indicator-copies, indicator-modifiers, bartext-conformance, inner-fire, dark-inspiration, shadowform, slice-and-dice, brews, arcane-blast, spell-data, custom-bars, eclipse, elemental-shield, timer-precision, mounted-conditions, bartext-display-list, bartext-refresh, buff-text, spell-usable, finisher-lines, shatter-charges, prayer-of-mending, roll-the-bones, indicator-text, indicator-timer-bars, threshold-line-plans, threshold-line-skip, threshold-holds, custom-line-skip, indicator-pass-skip, node-paint, bar-holds, hidden-bars, castbar-frames, update-tick, visibility-holds, buff-rest, secret-counts, old-settings, settings-edges, class-edges, failed-load, bar-text-seeds, forms, bar-place, druid-specs, druid-port, own-forms, reforestation). Default: all.

.PARAMETER Flavor
	Restrict to one flavor (mainline, forever, classic, tbc). Default: all.

.PARAMETER AddonDir
	The addon checkout to load. Defaults to this repository; point it at another checkout to run these drivers there.
#>
[CmdletBinding()]
param(
	[string]$Lua = "lua5.1",
	[string]$Driver = "",
	[string]$Flavor = "",
	[string]$AddonDir = ""
)

$ErrorActionPreference = "Stop"
$scriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
$root = Split-Path -Parent $scriptDir
$harness = Join-Path $scriptDir "harness\load.lua"
if ($AddonDir -eq "") { $AddonDir = $root }

if ($null -eq (Get-Command $Lua -ErrorAction SilentlyContinue)) {
	throw "Lua interpreter '$Lua' not found. Install Lua 5.1 or pass -Lua <path>."
}

$drivers = @(
	[pscustomobject]@{ Name = "options-tabs"; EveryClass = $false },
	[pscustomobject]@{ Name = "media-pickup"; EveryClass = $true },
	[pscustomobject]@{ Name = "colors"; EveryClass = $false },
	[pscustomobject]@{ Name = "threshold-behavior"; EveryClass = $true },
	[pscustomobject]@{ Name = "range-checks"; EveryClass = $true },
	[pscustomobject]@{ Name = "aura-conditions"; EveryClass = $true },
	[pscustomobject]@{ Name = "swing-timers"; EveryClass = $true },
	[pscustomobject]@{ Name = "five-second-rule"; EveryClass = $true },
	[pscustomobject]@{ Name = "combat-conditions"; EveryClass = $false },
	[pscustomobject]@{ Name = "classic-overcap"; EveryClass = $true },
	[pscustomobject]@{ Name = "totems"; EveryClass = $true },
	[pscustomobject]@{ Name = "preview-mode"; EveryClass = $true },
	[pscustomobject]@{ Name = "indicator-copies"; EveryClass = $true },
	[pscustomobject]@{ Name = "indicator-modifiers"; EveryClass = $true },
	[pscustomobject]@{ Name = "bartext-conformance"; EveryClass = $true },
	[pscustomobject]@{ Name = "inner-fire"; EveryClass = $true },
	[pscustomobject]@{ Name = "dark-inspiration"; EveryClass = $true },
	[pscustomobject]@{ Name = "shadowform"; EveryClass = $true },
	[pscustomobject]@{ Name = "slice-and-dice"; EveryClass = $true },
	[pscustomobject]@{ Name = "brews"; EveryClass = $true },
	[pscustomobject]@{ Name = "arcane-blast"; EveryClass = $true },
	[pscustomobject]@{ Name = "spell-data"; EveryClass = $true },
	[pscustomobject]@{ Name = "custom-bars"; EveryClass = $true },
	[pscustomobject]@{ Name = "eclipse"; EveryClass = $true },
	[pscustomobject]@{ Name = "elemental-shield"; EveryClass = $true },
	[pscustomobject]@{ Name = "timer-precision"; EveryClass = $false },
	[pscustomobject]@{ Name = "mounted-conditions"; EveryClass = $false },
	[pscustomobject]@{ Name = "bartext-display-list"; EveryClass = $false },
	[pscustomobject]@{ Name = "bartext-refresh"; EveryClass = $false },
	[pscustomobject]@{ Name = "buff-text"; EveryClass = $true },
	[pscustomobject]@{ Name = "spell-usable"; EveryClass = $false },
	[pscustomobject]@{ Name = "finisher-lines"; EveryClass = $true },
	[pscustomobject]@{ Name = "shatter-charges"; EveryClass = $true },
	[pscustomobject]@{ Name = "prayer-of-mending"; EveryClass = $true },
	[pscustomobject]@{ Name = "roll-the-bones"; EveryClass = $true },
	[pscustomobject]@{ Name = "indicator-text"; EveryClass = $true },
	[pscustomobject]@{ Name = "indicator-timer-bars"; EveryClass = $true },
	[pscustomobject]@{ Name = "threshold-line-plans"; EveryClass = $false },
	[pscustomobject]@{ Name = "threshold-line-skip"; EveryClass = $false },
	[pscustomobject]@{ Name = "threshold-holds"; EveryClass = $true },
	[pscustomobject]@{ Name = "custom-line-skip"; EveryClass = $false },
	[pscustomobject]@{ Name = "indicator-pass-skip"; EveryClass = $false },
	[pscustomobject]@{ Name = "node-paint"; EveryClass = $true },
	[pscustomobject]@{ Name = "bar-holds"; EveryClass = $true },
	[pscustomobject]@{ Name = "hidden-bars"; EveryClass = $true },
	[pscustomobject]@{ Name = "castbar-frames"; EveryClass = $true },
	[pscustomobject]@{ Name = "update-tick"; EveryClass = $false },
	[pscustomobject]@{ Name = "visibility-holds"; EveryClass = $true },
	[pscustomobject]@{ Name = "buff-rest"; EveryClass = $false },
	[pscustomobject]@{ Name = "secret-counts"; EveryClass = $true },
	[pscustomobject]@{ Name = "old-settings"; EveryClass = $false },
	[pscustomobject]@{ Name = "settings-edges"; EveryClass = $false },
	[pscustomobject]@{ Name = "class-edges"; EveryClass = $true },
	[pscustomobject]@{ Name = "failed-load"; EveryClass = $true },
	[pscustomobject]@{ Name = "bar-text-seeds"; EveryClass = $true },
	[pscustomobject]@{ Name = "forms"; EveryClass = $true },
	[pscustomobject]@{ Name = "bar-place"; EveryClass = $true },
	[pscustomobject]@{ Name = "druid-specs"; EveryClass = $true },
	[pscustomobject]@{ Name = "druid-port"; EveryClass = $true },
	[pscustomobject]@{ Name = "own-forms"; EveryClass = $true },
	[pscustomobject]@{ Name = "reforestation"; EveryClass = $true }
)
$known = $drivers | ForEach-Object { $_.Name }
if ($Driver -ne "" -and $known -notcontains $Driver) {
	throw "Unknown driver '$Driver'. Valid: $($known -join ', ')."
}

# Flavor -> TOC path (relative to the addon) and the class ids its manifest declares.
$flavors = @()
Get-ChildItem (Join-Path $AddonDir "Flavors") -Directory | ForEach-Object {
	$name = $_.Name
	$id = $name.ToLowerInvariant()
	if ($Flavor -ne "" -and $Flavor.ToLowerInvariant() -ne $id) { return }
	$toc = if ($id -eq "mainline") { "TwintopInsanityBar.toc" } else { "Flavors/$name/TwintopInsanityBar.toc" }
	$manifest = Get-Content (Join-Path $_.FullName "Manifest.lua") -Raw
	$classIds = [regex]::Matches($manifest, "classId\s*=\s*(\d+)") | ForEach-Object { [int]$_.Groups[1].Value } | Sort-Object -Unique
	$flavors += [pscustomobject]@{ Name = $name; Toc = $toc; ClassIds = $classIds }
}
if ($flavors.Count -eq 0) {
	throw "Unknown flavor '$Flavor'. Valid: mainline, forever, classic, tbc."
}

$failed = $false
foreach ($d in $drivers) {
	if ($Driver -ne "" -and $Driver -ne $d.Name) { continue }
	$env:TRB_DRIVER = Join-Path $scriptDir "harness\drivers\$($d.Name).lua"
	try {
		foreach ($f in $flavors) {
			# options-tabs builds every class's panels from one login, so any class does.
			$classIds = if ($d.EveryClass) { $f.ClassIds } else { @($f.ClassIds[0]) }
			foreach ($classId in $classIds) {
				$output = & $Lua $harness $AddonDir $f.Toc $classId "ADDON_LOADED,PLAYER_LOGIN,PLAYER_ENTERING_WORLD" 2>&1 | Out-String
				$lines = $output -split "`r?`n"
				$pass = ($lines | Where-Object { $_ -match "^PASS " }).Count
				$fail = ($lines | Where-Object { $_ -match "^FAIL " }).Count
				$errors = $lines | Where-Object { $_ -match "^(ERROR|SYNTAX|EVENT ERROR|DRIVER ERROR|TAB ERROR)" }
				$summary = ($lines | Where-Object { $_ -match "^TABDRIVER " }) -join ""
				if ($fail -gt 0 -or $errors.Count -gt 0 -or $pass -eq 0) {
					$failed = $true
					Write-Host ("FAIL  {0,-12} {1,-9} class {2,2}: {3} passed, {4} failed {5}" -f $d.Name, $f.Name, $classId, $pass, $fail, $summary)
					# Each FAIL, and each real error with its traceback; the stubs' TIMER ERROR tracebacks are informational.
					$shown = 0
					$inError = $false
					foreach ($line in $lines) {
						if ($line -match "^(ERROR|SYNTAX|EVENT ERROR|DRIVER ERROR|TAB ERROR)") {
							$inError = $true
						} elseif ($line -notmatch "^\s") {
							$inError = $false
						}
						if (($inError -or $line -match "^FAIL ") -and $shown -lt 30) {
							Write-Host "    $line"
							$shown++
						}
					}
				} else {
					Write-Host ("ok    {0,-12} {1,-9} class {2,2}: {3} passed {4}" -f $d.Name, $f.Name, $classId, $pass, $summary)
				}
			}
		}
	} finally {
		Remove-Item Env:TRB_DRIVER -ErrorAction SilentlyContinue
	}
}

if ($failed) { exit 1 }
Write-Host "drivers: every check passed."
exit 0
