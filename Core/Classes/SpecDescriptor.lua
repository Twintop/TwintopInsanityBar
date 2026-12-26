local _, TRB = ...
TRB.Classes = TRB.Classes or {}

-- Spec descriptors: the capabilities a specialization declares to Core.
--
-- Core never names a class or a spec. Where shared code has to behave differently for one spec
-- (a stepped secondary bar, a talent-gated bar, settings borrowed from a sibling spec for Druid
-- forms, an extra field to export), the spec's class module declares that trait here and Core
-- reads the trait. Descriptors are declared in the flavor's Classes stage (they load before Core's
-- Functions, so declaring code must not call into TRB.Functions at load time) and attached to the
-- spec's registry entry as `descriptor`.

---@class TRB.Classes.SpecDescriptor.Secondary
---@field minMaxMode "discrete"|"stepped"|"resource"|nil # Node ranges: discrete = each node 0..1 (default); stepped = node i spans i-1..i and all nodes get the same raw (possibly secret) value; resource = node 1 spans 0..maxResource2Value (a true bar), other nodes 0..1
---@field sharedFrom string? # compositeKey of the spec whose comboPoints dimensions, textures and colors this spec's secondary bar borrows (Druid non-Feral specs borrow Feral's)
---@field IsSharedActive (fun(activeSpecSettings: table?): boolean)? # With sharedFrom: whether the borrowing applies right now (reads the ACTIVE spec's saved settings)
---@field thresholdDecimals integer? # Decimal places custom thresholds may target on the secondary bar (fragment-scaled resources)
---@field thresholdValueAttribute string? # snapshotData.attributes key holding the plain count custom thresholds compare, for nodes that fill fractionally
---@field compressedStacksAttribute string? # snapshotData.attributes key holding the full stack count when the Compressed View setting folds stacks onto the nodes
---@field colorsBarKey string? # Custom bar type whose colors (colors.bars[key]) the secondary bar draws with, for a spec without comboPoints colors

---A bar visibility condition met while the character is in one of its shapeshift forms.
---@class TRB.Classes.SpecDescriptor.FormCondition
---@field key string # Key the show and hide conditions store it under
---@field label string # Localized condition name
---@field forms table<string, boolean> # currentShapeshiftForm values that meet it

---@class TRB.Classes.SpecDescriptor.Forms
---@field IsBarEligibleForLayout? fun(barKey: string, activeSpecSettings: table?): boolean? # Whether a form-dependent bar (secondary, mana, ...) is eligible to show given the current shapeshift form; nil = no opinion
---@field exportDisplayBarKeys string[]? # Spec displayBar flags that travel with bar display exports (e.g. enableFormSwitching)
---@field defaultForm string? # The form the character counts as in before the class module reports one
---@field freesSpace table<string, boolean>? # Keys of the bars that give up their room in the stack while one of their own form conditions hides them
---@field visibilityConditions TRB.Classes.SpecDescriptor.FormCondition[]? # The form conditions bar visibility offers, in option order
---@field visibilityGroupTitle string? # Localized title of those conditions' options group
---@field conditionsStayWithBar boolean? # Each of the class's bars keeps the forms it always hides in for itself, whatever else it takes from Global Options or a preset

---@class TRB.Classes.SpecDescriptor.AnchorFrame
---@field label string # Localized name shown in the bar text "relative to" dropdown
---@field frame string # Frame key the entry resolves to (e.g. "ComboPoint_3", "EnrageBar")

---@class TRB.Classes.SpecDescriptor.Totems
---@field placement "spec"|"otherBars" # Where the Totems bar's options live: a tab in the spec's General section, or a Timer Bars tab
---@field builtIn boolean? # The bar comes with the spec: Always Show above the main bar from the start, with no enable prompt
---@field anchorBarKey string? # With builtIn, the bar it sits on top of by default instead of the main bar

---@class TRB.Classes.SpecDescriptor.Pet
---@field power "FOCUS"|"ENERGY"|"MANA" # Power token of the spec's pet; picks the Pet Resource bar's default colors

---@class TRB.Classes.SpecDescriptor
---@field manaBar boolean? # The spec shows a mana bar / mana bar text, so mana precision options apply
---@field secondary TRB.Classes.SpecDescriptor.Secondary?
---@field forms TRB.Classes.SpecDescriptor.Forms? # Declared by every spec of a class whose display follows shapeshift forms
---@field inPlaceBars table<string, string>? # form -> the bar that is drawn in the resource bar's place in it, while that bar's `inPlace` setting is on
---@field talentGatedBars table<string, string>? # barKey -> key in spellsData.spells whose talent must be active (or, for a spell that is no talent, learned) for the bar to show
---@field barTextAnchorFrames table<string, TRB.Classes.SpecDescriptor.AnchorFrame[]>? # Extra "relative to" anchor frames offered by the bar text editor, keyed by the bar group they sort with (e.g. secondary, boneShield); a key that is no bar group sorts with the spec bars
---@field exportExtras string[]? # Extra top-level spec settings keys exported with the Font & Text section
---@field cooldownSpells string[]? # Keys in spellsData.spells whose cooldown snapshots stay tracked for bar text even when no threshold line tracks them
---@field customBars string[]? # Custom bar keys always included in exports, in addition to the bar group config's
---@field empowerCastbar boolean? # The spec casts empowered spells, so the castbar options show empower level colors
---@field secondaryTransitionOnFullAuraUpdate string? # snapshotData.attributes key stamped with GetTime() on a full UNIT_AURA update (a spec whose secondary resource resets on such updates)
---@field slashCommands table<string, fun(subcommand: string?)>? # Extra /trb sub-commands the spec module handles
---@field useGlobalDefaults table<string, boolean>? # "Use global settings" toggles seeded differently from the shipped defaults (key -> value), for a spec whose layout the global options cannot describe
---@field formIndependentBars string[]? # Custom bar keys that keep this spec's own layout and visibility while a shapeshift form lays out with another spec's settings
---@field pet TRB.Classes.SpecDescriptor.Pet? # The spec can hold a permanent pet, so it gets the Pet bars
---@field totems TRB.Classes.SpecDescriptor.Totems? # Where the spec's Totems bar lives; unless the flavor sets specOwnedTotems, a spec without one keeps it under Other Bars, never shown by default
---@field otherBars string[]? # Class-scoped Other Bar keys the spec's class claims (Feign Death, Five Second Rule)
---@field rangedAttack boolean? # The class auto-shoots a ranged weapon or wand, so the Ranged Swing bar offers its movement shading
---@field thresholdCategories table<string, string>? # Threshold list categories beyond Core's own: category -> localized label

TRB.Classes.SpecDescriptor = {}

---Declares (or extends) the descriptor of one spec. Later declarations merge over earlier ones so a
---class-wide trait (e.g. forms) can be declared once for every spec and refined per spec.
---@param compositeKey string # e.g. "priest_shadow"
---@param descriptor TRB.Classes.SpecDescriptor
---@return TRB.Classes.SpecDescriptor
function TRB.Classes.SpecDescriptor:Declare(compositeKey, descriptor)
	local entry = TRB.Data.specRegistry[compositeKey]
	assert(entry ~= nil, "TwintopInsanityBar: SpecDescriptor:Declare for unknown spec '" .. tostring(compositeKey) .. "'")
	entry.descriptor = entry.descriptor or {}
	for key, value in pairs(descriptor) do
		entry.descriptor[key] = value
	end
	return entry.descriptor
end

---Declares a trait for every spec of a class.
---@param className string # all-lowercase class key, e.g. "druid"
---@param descriptor TRB.Classes.SpecDescriptor
function TRB.Classes.SpecDescriptor:DeclareForClass(className, descriptor)
	local classEntry = TRB.Data.classRegistry[className]
	assert(classEntry ~= nil, "TwintopInsanityBar: SpecDescriptor:DeclareForClass for unknown class '" .. tostring(className) .. "'")
	for _, specEntry in ipairs(classEntry.specs) do
		self:Declare(specEntry.compositeKey, descriptor)
	end
end

---Descriptor of a spec by ids, or nil when the spec declared none.
---@param classId integer?
---@param specId integer?
---@return TRB.Classes.SpecDescriptor?
function TRB.Classes.SpecDescriptor:Get(classId, specId)
	if classId == nil or specId == nil then
		return nil
	end
	local byClass = TRB.Data.specRegistryByIds[classId]
	local entry = byClass and byClass[specId]
	return entry and entry.descriptor or nil
end

---Descriptor of a spec by composite key, or nil.
---@param compositeKey string?
---@return TRB.Classes.SpecDescriptor?
function TRB.Classes.SpecDescriptor:GetByKey(compositeKey)
	local entry = compositeKey and TRB.Data.specRegistry[compositeKey]
	return entry and entry.descriptor or nil
end

---Descriptor of the character's active spec, or nil.
---@return TRB.Classes.SpecDescriptor?
function TRB.Classes.SpecDescriptor:GetActive()
	local character = TRB.Data.character
	if character == nil then
		return nil
	end
	return self:Get(character.classId, character.specId)
end

---@class TRB.Classes.SpecDescriptor.FormConditionGroup
---@field classId integer
---@field title string
---@field keys string[]
---@field conditions TRB.Classes.SpecDescriptor.FormCondition[]
---@field staysWithBar boolean # From `conditionsStayWithBar`
---@field oldFlags string[]? # From `exportDisplayBarKeys`; with `staysWithBar`, only settings from before that have them

-- Built on first use, after the Classes stage has declared every descriptor.
---@type TRB.Classes.SpecDescriptor.FormConditionGroup[]?
local formConditionGroups = nil
---@type TRB.Classes.SpecDescriptor.FormCondition[]?
local formConditions = nil

---Each class's form visibility conditions, in class order.
---@return TRB.Classes.SpecDescriptor.FormConditionGroup[]
function TRB.Classes.SpecDescriptor:GetFormConditionGroups()
	if formConditionGroups == nil then
		formConditionGroups = {}
		formConditions = {}
		local seen = {}
		for _, classEntry in ipairs(TRB.Data.classRegistryOrder) do
			for _, specEntry in ipairs(classEntry.specs) do
				local forms = specEntry.descriptor and specEntry.descriptor.forms
				if forms ~= nil and forms.visibilityConditions ~= nil then
					local group = { classId = classEntry.classId, title = forms.visibilityGroupTitle, keys = {}, conditions = forms.visibilityConditions, staysWithBar = forms.conditionsStayWithBar == true, oldFlags = forms.exportDisplayBarKeys }
					for _, condition in ipairs(forms.visibilityConditions) do
						table.insert(group.keys, condition.key)
						if not seen[condition.key] then
							seen[condition.key] = true
							table.insert(formConditions, condition)
						end
					end
					table.insert(formConditionGroups, group)
					break
				end
			end
		end
	end
	return formConditionGroups
end

---Every class's form visibility conditions, each key once.
---@return TRB.Classes.SpecDescriptor.FormCondition[]
function TRB.Classes.SpecDescriptor:GetFormConditions()
	self:GetFormConditionGroups()
	return formConditions --[[@as TRB.Classes.SpecDescriptor.FormCondition[] ]]
end
