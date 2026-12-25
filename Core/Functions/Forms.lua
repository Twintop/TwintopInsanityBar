local _, TRB = ...
TRB.Functions = TRB.Functions or {}
TRB.Functions.Forms = {}

-- The player's shapeshift form: one frame reads it, keeps it on TRB.Data.character, and runs the subscribers.
local Forms = TRB.Functions.Forms

---@type table<integer, string>?
local formNames = nil
---@type string?
local defaultName = nil
---@type fun(name: string?, previousName: string?)[]
local changeCallbacks = {}
---@type fun()[]
local eventCallbacks = {}
local eventFrame = nil

---Listens for form changes once something subscribes, so a class without a subscriber costs nothing.
local function Listen()
	if eventFrame ~= nil then
		return
	end
	eventFrame = CreateFrame("Frame")
	eventFrame:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
	eventFrame:SetScript("OnEvent", function()
		-- After an error while the settings loaded, there is nothing to update.
		if not TRB.Details.addonData.loaded then
			return
		end
		Forms:Refresh()
		for _, callback in ipairs(eventCallbacks) do
			callback()
		end
	end)
end

---Names the flavor's form ids. No form, or an id the table leaves out, takes the default name.
---@param names table<integer, string>
---@param default string
function Forms:SetNames(names, default)
	formNames = names
	defaultName = default
end

---Runs the callback, in registration order, each time the form changes.
---@param callback fun(name: string?, previousName: string?)
function Forms:OnChange(callback)
	changeCallbacks[#changeCallbacks + 1] = callback
	Listen()
end

---Runs the callback on every form event, changed or not, for a subscriber that compares its own state.
---@param callback fun()
function Forms:OnEvent(callback)
	eventCallbacks[#eventCallbacks + 1] = callback
	Listen()
end

---Takes the default form until the next read, which counts as a change whatever it finds.
function Forms:Reset()
	-- The client never reports form 0; no form is nil.
	TRB.Data.character.currentShapeshiftFormId = 0
	TRB.Data.character.currentShapeshiftForm = defaultName
end

---Reads the form outside its event. A character table that has no name yet counts as a change, since a new spec's cache starts without one.
function Forms:Refresh()
	local character = TRB.Data.character
	local formId = GetShapeshiftFormID()
	local previousName = character.currentShapeshiftForm
	if formId == character.currentShapeshiftFormId and (previousName ~= nil or formNames == nil) then
		return
	end
	character.currentShapeshiftFormId = formId
	if formNames ~= nil then
		character.currentShapeshiftForm = formId ~= nil and formNames[formId] or defaultName
	end
	for _, callback in ipairs(changeCallbacks) do
		callback(character.currentShapeshiftForm, previousName)
	end
end
