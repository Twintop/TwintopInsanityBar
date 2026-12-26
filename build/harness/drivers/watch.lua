-- Records what every widget was last told, so a driver can tell what a pass wrote and what a full one would change.
local M = { state = {}, writes = 0, last = nil }

---@return string
local function Describe(...)
	local parts = {}
	for i = 1, select("#", ...) do
		local value = select(i, ...)
		if type(value) == "number" then
			parts[i] = ("%.6f"):format(value)
		elseif type(value) == "table" and rawget(value, "r") ~= nil then
			parts[i] = ("%.4f/%.4f/%.4f/%.4f"):format(value.r, value.g, value.b, value.a or 1)
		else
			parts[i] = tostring(value)
		end
	end
	return table.concat(parts, ",")
end

---@param widget table
---@param setter string
local function Record(widget, setter, ...)
	M.writes, M.last = M.writes + 1, setter
	local state = M.state[widget]
	if state == nil then
		state = { points = "" }
		M.state[widget] = state
	end
	if setter == "Show" or setter == "Hide" then
		state.shown = setter
	elseif setter == "ClearAllPoints" then
		state.points = ""
	elseif setter == "SetPoint" then
		state.points = state.points .. "(" .. Describe(...) .. ")"
	else
		state[setter] = Describe(...)
	end
end

---Records every setter call from here on. Call it from a driver's afterInstall hook, after parity.Install.
function M.Install()
	local meta = getmetatable(_G.CreateFrame("Frame"))
	local index = meta.__index
	local setters = {}
	meta.__index = function(self, key)
		if type(key) == "string" and (key:find("^Set") ~= nil or key == "Show" or key == "Hide" or key == "ClearAllPoints") then
			if setters[key] == nil then
				setters[key] = function(widget, ...)
					Record(widget, key, ...)
					local method = index(widget, key)
					if type(method) == "function" then
						return method(widget, ...)
					end
				end
			end
			return setters[key]
		end
		return index(self, key)
	end
end

---@return table<table, table<string, string>>
function M.Copy()
	local copy = {}
	for widget, state in pairs(M.state) do
		copy[widget] = {}
		for setter, value in pairs(state) do
			copy[widget][setter] = value
		end
	end
	return copy
end

---What a widget was told since a copy that isn't what it was told before.
---@param before table<table, table<string, string>>
---@param isUnseen (fun(widget: table): boolean)? # Whether only showing or hiding the widget counts
---@return string?
function M.FindChange(before, isUnseen)
	for widget, state in pairs(M.state) do
		for setter, value in pairs(state) do
			local old = before[widget] ~= nil and before[widget][setter] or nil
			if old ~= value and not (setter == "points" and old == nil and value == "") and (setter == "shown" or isUnseen == nil or not isUnseen(widget)) then
				return tostring(rawget(widget, "__name")) .. " " .. setter .. ": " .. tostring(old) .. " to " .. value
			end
		end
	end
	return nil
end

return M
