--- The line editor's state as plain data, read from the game's CommonActionParams (build 40444).
-- Engine reads only, no GUI calls: safe in a click handler and in a step timer.
--
-- Editor = { mode, selected, moving, creating, line, color, carriers, stops }
--   mode      the editor mode, getModeState()[1] ("MAIN", "SEGMENT", "MOVE_STOP", ...)
--   selected  stop n of {"SEGMENT", n}; nil when none, past the end of the path, or a waypoint
--   moving    stop n of {"MOVE_STOP", {stopNumber = n}}, the game's own stop-move mode; nil like selected
--   creating  a new line is being created (creatingNewLineState)
--   line      the line entity, nil for a line not saved yet
--   color     {r, g, b} from the line's COLOR component, nil for a line not saved yet
--   carriers  {[carrier] = true} the line runs on; nil = every carrier (no stop yet)
--   stops     [n] = Stop or false (a waypoint), so stop numbers equal path indices
-- Stop = { group, station, terminal, alts = { {station, terminal} } }, all 1-based. station and terminal are
-- nil for a stop still being placed.
local editor = {}

local function old(ref)
	if ref == nil then return nil end
	return ref:old()
end

local function line_entity(line)
	local e = line and line.entityAndRevision and line.entityAndRevision.entity
	if type(e) == "number" and e >= 0 then return e end
	return nil
end

local function color_of(entity)
	if entity == nil then return nil end
	local ok, c = pcall(api.engine.getComponent, entity, api.type.ComponentType.COLOR)
	if not ok or c == nil or c.color == nil then return nil end
	return { r = c.color.x, g = c.color.y, b = c.color.z }
end

local function stops_of(line)
	local stops = {}
	for i, via in ipairs(line and line.path or {}) do
		local s = via.stop
		if s then
			local alts = {}
			for _, a in ipairs(s.alternativeTerminals or {}) do
				alts[#alts + 1] = { station = a.station + 1, terminal = a.terminal + 1 } -- the game's are 0-based
			end
			stops[i] = { group = s.stationGroup, station = s.station1, terminal = s.terminal1, alts = alts }
		else
			stops[i] = false
		end
	end
	return stops
end

local function carriers_of(line)
	local filter = line and line.carrierFilter
	if filter == nil then return nil end
	local out, any = {}, false
	for carrier, on in pairs(filter) do
		if on then
			out[carrier] = true
			any = true
		end
	end
	if not any then return nil end
	return out
end

--- The editor's state now. Every click takes a fresh one: the line may have changed since the last render.
function editor.snapshot(cp)
	local mode = cp.getModeState() or {}
	local line = old(cp.lineState)
	local stops = stops_of(line)
	local selected = nil
	if mode[1] == "SEGMENT" and type(mode[2]) == "number" and stops[mode[2]] then
		selected = mode[2]
	end
	local moving = nil
	if mode[1] == "MOVE_STOP" and type(mode[2]) == "table" and stops[mode[2].stopNumber or 0] then
		moving = mode[2].stopNumber
	end
	local entity = line_entity(line)
	return {
		mode = mode[1],
		selected = selected,
		moving = moving,
		creating = old(cp.creatingNewLineState) == true,
		line = entity,
		color = color_of(entity),
		carriers = carriers_of(line),
		stops = stops,
	}
end

--- Stop n as LineUtil.StopSelectionDetails, the first argument of cp.moveStop (probe-verified, build 40444:
-- the game's moveStop reads stopNumber and station.stationGroup).
function editor.stop_details(cp, n)
	local line = old(cp.lineState)
	local s = line.path[n].stop
	return {
		line = line_entity(line),
		stopNumber = n,
		station = { stationGroup = s.stationGroup, stationIndex1 = s.station1, terminalIndex1 = s.terminal1 },
	}
end

return editor
