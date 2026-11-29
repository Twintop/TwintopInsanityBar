local _, TRB = ...
TRB.Functions = TRB.Functions or {}
TRB.Functions.Forms = {}

-- The one shapeshift form watcher: it reads the form and tells its subscribers of a change.
local Forms = TRB.Functions.Forms

---@alias TRB.Functions.Forms.Callback fun(formId: integer?, formName: string?, oldFormId: integer?, oldFormName: string?)

-- The form names by form id, which a class whose display follows its form supplies; nil for every other class.
---@type table<integer, string>?
local names = nil
---@type string?
local defaultName = nil
---@type TRB.Functions.Forms.Callback[]
local callbacks = {}
-- The last form read. Without names the character's form fields aren't the watcher's to write, so the change check uses this.
---@type integer?
local lastFormId = nil

---Names the forms, so the watcher keeps `currentShapeshiftFormId` and `currentShapeshiftForm` on TRB.Data.character.
---@param map table<integer, string> # Form id -> form name
---@param default string # The name of no form, and of any form the map leaves out
function TRB.Functions.Forms:SetNames(map, default)
	names = map
	defaultName = default
end

---Subscribes to form changes. Subscribers run in the order they registered.
---@param callback TRB.Functions.Forms.Callback
function TRB.Functions.Forms:OnChange(callback)
	callbacks[#callbacks + 1] = callback
end

---Reads the form now, running the subscribers when it changed. Call it after TRB.Data.character is replaced.
function TRB.Functions.Forms:Refresh()
	local formId = GetShapeshiftFormID()
	local oldFormId = lastFormId
	local oldFormName = nil
	local formName = nil
	if names ~= nil then
		local character = TRB.Data.character
		oldFormId = character.currentShapeshiftFormId
		oldFormName = character.currentShapeshiftForm
		-- A form still unnamed means the character table was replaced, so the same id counts as a change.
		if formId == oldFormId and oldFormName ~= nil then
			return
		end
		formName = (formId ~= nil and names[formId]) or defaultName
		character.currentShapeshiftFormId = formId
		character.currentShapeshiftForm = formName
	elseif formId == oldFormId then
		return
	end
	lastFormId = formId

	for i = 1, #callbacks do
		callbacks[i](formId, formName, oldFormId, oldFormName)
	end
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
eventFrame:SetScript("OnEvent", function()
	Forms:Refresh()
end)
