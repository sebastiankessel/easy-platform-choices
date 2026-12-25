--- Whole-line edits the editor's own functions don't offer: a copy of a line, putting it back (undo), and many
-- alternatives at once. Each change is one update command, made as the game's line editor makes its own
-- (manager_window.tl's reactLineCommit and line_util.tl, build 40444), so the editor picks it up by itself.
-- Main thread only, except line.fingerprint (engine reads).
local line = {}

local function line_util()
	return require("::/gui/line_vehicle_mgmt/line_util.tl")
end

local function component(entity)
	local ok, c = pcall(api.engine.getComponent, entity, api.type.ComponentType.LINE)
	return ok and c or nil
end

--- A copy of the line as it is now, for line.restore.
function line.copy(entity)
	local lu = line_util()
	return lu.createLineComponentFromReactLine(entity, lu.getReactLineFromGameState(entity))
end

--- Makes the line what `copy` (line.copy) holds.
function line.restore(entity, copy)
	api.cmd.sendCommand(api.cmd.makeLineUpdateCmd(entity, copy), function() end)
end

--- Adds platforms (actions.lua's Platform) to the alternatives of the stop at path index n.
function line.add_alternatives(entity, n, add)
	local lu = line_util()
	local react_line = lu.getReactLineFromGameState(entity)
	local stop = react_line.path[n].stop
	local alts = {}
	for _, a in ipairs(stop.alternativeTerminals or {}) do
		alts[#alts + 1] = api.type.StationTerminal.new(a.station, a.terminal)
	end
	for _, p in ipairs(add) do
		alts[#alts + 1] = api.type.StationTerminal.new(p.station - 1, p.terminal - 1) -- the game's are 0-based
	end
	stop.alternativeTerminals = alts
	line.restore(entity, lu.createLineComponentFromReactLine(entity, react_line))
end

--- Adds stops at the end of the line in one update, as the game's own addStop adds one (manager_window.tl): details =
-- a list of actions.details.
function line.append_stops(entity, details)
	local lu = line_util()
	local react_line = lu.getReactLineFromGameState(entity)
	for _, d in ipairs(details) do react_line.path[#react_line.path + 1] = lu.makeNewStop(d) end
	lu.autoLoadConfig(react_line)
	line.restore(entity, lu.createLineComponentFromReactLine(entity, react_line))
end

--- Makes a new line of the player's: details = a list of actions.details, from = the path index in `entity` of the stop
-- each one takes its waiting times and loading from. It gets `entity`'s color and no vehicles. done(true or false).
function line.create(entity, name, details, from, done)
	local lu = line_util()
	local old = lu.getReactLineFromGameState(entity)
	local color = api.engine.getComponent(entity, api.type.ComponentType.COLOR).color
	local new = { path = {}, customFilters = old.customFilters, reservationPriority = old.reservationPriority }
	for i, d in ipairs(details) do
		local via, was = lu.makeNewStop(d), old.path[from[i]]
		if was and was.stop and was.stop.passThroughStopData then
			via.stop.passThroughStopData = was.stop.passThroughStopData
		end
		new.path[i] = via
	end
	lu.autoLoadConfig(new) -- leaves loading the player set by hand as it is
	local cmd = api.cmd.makeLineCreateCmd(name, color, api.engine.util.getPlayer(),
		lu.createLineComponentFromReactLine(nil, new))
	api.cmd.sendCommand(cmd, function(_result, success) done(success == true) end)
end

local function add_list(parts, values)
	for _, v in ipairs(values or {}) do parts[#parts + 1] = tostring(v) end
end

--- The line as text: its stops, platforms, alternatives, waypoints, waiting times and loading. Equal texts mean
-- nothing an undo would overwrite has changed. nil when the line is gone.
function line.fingerprint(entity)
	local c = component(entity)
	if c == nil then return nil end
	local parts = { tostring(c.customFilters) }
	for _, s in ipairs(c.stops or {}) do
		parts[#parts + 1] = "|" .. tostring(s.stationGroup) .. "/" .. tostring(s.station) .. "/" .. tostring(s.terminal)
		for _, a in ipairs(s.alternativeTerminals or {}) do parts[#parts + 1] = "+" .. a.station .. "/" .. a.terminal end
		parts[#parts + 1] = tostring(s.minWaitingTime) .. "," .. tostring(s.maxWaitingTime) .. ","
			.. tostring(s.maxAdditionalWaitingTime) .. "," .. tostring(s.loadMode)
		for _, w in ipairs(s.waypoints or {}) do
			parts[#parts + 1] = "w" .. tostring(w.tag)
			pcall(function() parts[#parts + 1] = string.format("%.1f,%.1f,%.1f", w.pos.x, w.pos.y, w.pos.z) end)
		end
		pcall(function()
			add_list(parts, s.stopConfig.load)
			add_list(parts, s.stopConfig.maxLoad)
			parts[#parts + 1] = tostring(s.stopConfig.forceUnload)
		end)
	end
	return table.concat(parts, " ")
end

return line
