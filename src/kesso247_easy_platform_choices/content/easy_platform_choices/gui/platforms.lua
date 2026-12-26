--- A station group's platforms (station/terminal pairs), as the buttons need them. Engine reads only, no GUI
-- calls, so it is safe inside a step timer (build 40444).
--
-- PlatformInfo = Platform (actions.lua: group, station, terminal, flat, entity) + {
--   carriers  {[carrier] = true} of this terminal
--   arrow     "one_way" (road/tram with a stopping direction) or "none" (rail, water, air, no direction)
--   tangent   {x, y} the stopping direction on the map, pos {x, y, z} the stopping point; nil without arrow.
--             The screen angle is the caller's: it follows the camera and can only be read on the main thread.
--   street    true for a road stop's stopping point (the buttons lay those out by it, not by the icon)
--   assumed   true when the direction is the player's "Two-way tracks" setting, not the track's (v1.1)
--   goods     {passengers, cargo}: what the terminal loads or unloads (booleans)
--   either_way true for harbours and airports, where the stopping direction means nothing
--   length    the platform length (rail only), as line_util.getTerminalLength computes it
--   lines     the other lines on this platform (traffic.lua's Use), {} when there are none
--   usable    false when the line can't use it; reason "cargo" (neither loads nor unloads what the line
--             carries) or "too_short" (the game's checkLineStopForVehicleOverlength)
-- }
local traffic = require("kesso247_easy_platform_choices::/easy_platform_choices/gui/traffic.lua")
local settings = require("kesso247_easy_platform_choices::/easy_platform_choices/gui/settings.lua")

local platforms = {}

local function component(entity, name)
	local ok, c = pcall(api.engine.getComponent, entity, api.type.ComponentType[name])
	if ok then return c end
	return nil
end

local function carrier(name)
	return api.type.enum.Carrier[name]
end

local function terminal_of(group, station1, terminal1)
	local sg = component(group, "STATION_GROUP")
	local station = sg and sg.stations and sg.stations[station1]
	local st = station and component(station, "STATION")
	return st and st.terminals and st.terminals[terminal1]
end

local function carries_passengers(t) return t.passengersLoad or t.passengersUnload or false end
local function carries_cargo(t) return t.cargoLoad or t.cargoUnload or false end

-- what the line's stops handle: {passengers, cargo}, or nil when no stop says
local function goods_of(ed)
	local goods, known = { passengers = false, cargo = false }, false
	for _, s in ipairs(ed.stops or {}) do
		if s and s.station and s.terminal then
			local t = terminal_of(s.group, s.station, s.terminal)
			if t then
				goods.passengers = goods.passengers or carries_passengers(t)
				goods.cargo = goods.cargo or carries_cargo(t)
				known = true
			end
		end
	end
	if not known then return nil end
	return goods
end

-- whether 0-based `index` is in `list`
local function in_range(index, list)
	return list ~= nil and index ~= nil and index >= 0 and index < #list
end

--- Whether the game's functions that take a line and a stop index (0-based) can be asked about this stop: the line has
-- it, and its platform and every alternative still exist. After a station is demolished its stop stays on the line at
-- station -1, terminal -1, and checkLineStopForVehicleOverlength then crashes the whole game, which no pcall catches
-- (build 40464). Reads the game's own line, as those functions do. Ask right before each call; never keep the answer.
function platforms.stop_is_safe(line, stop0)
	local ok, safe = pcall(function()
		local c = component(line, "LINE")
		if c == nil or not in_range(stop0, c.stops) then return false end
		local stop = c.stops[stop0 + 1]
		local sg = component(stop.stationGroup, "STATION_GROUP")
		if sg == nil then return false end
		local function exists(station0, terminal0)
			if not in_range(station0, sg.stations) then return false end
			local st = component(sg.stations[station0 + 1], "STATION")
			return st ~= nil and in_range(terminal0, st.terminals)
		end
		if not exists(stop.station, stop.terminal) then return false end
		for _, a in ipairs(stop.alternativeTerminals or {}) do
			if not exists(a.station, a.terminal) then return false end
		end
		return true
	end)
	return ok and safe
end

-- {"s0:t0" = true}: this group's terminals too short for the line's vehicles, checked at the line's first stop
-- in the group. Only for a saved line: the check reads the game's line, not the one being edited. {} (no warning) when
-- that line's stop isn't safe to ask about, or is at another station because the edit isn't in the game yet.
local function too_short_of(ed, group)
	if ed.line == nil then return {} end
	local stop0 = 0
	for _, s in ipairs(ed.stops or {}) do
		if s then
			if s.group == group then
				if not platforms.stop_is_safe(ed.line, stop0)
					or component(ed.line, "LINE").stops[stop0 + 1].stationGroup ~= group then return {} end
				local ok, res = pcall(api.engine.system.transportVehicleSystem.checkLineStopForVehicleOverlength, ed.line,
					stop0)
				local out = {}
				if ok and res then
					for st, on in pairs(res) do
						if on then out[st.station .. ":" .. st.terminal] = true end
					end
				end
				return out
			end
			stop0 = stop0 + 1 -- the game's stop index skips waypoints
		end
	end
	return {}
end

local function carriers_of(group, station1, terminal1)
	local ok, c = pcall(api.engine.system.stationGroupSystem.getCarriers, group, station1 - 1, terminal1 - 1)
	local out = {}
	if ok and c and c[1] then
		for _, k in ipairs(c[1]) do out[k] = true end
	end
	return out
end

local function matches(carriers, filter)
	if filter == nil then return true end
	for k in pairs(filter) do
		if carriers[k] then return true end
	end
	return false
end

local function length_of(t)
	local len = 0
	for _, speed in ipairs(t.cargoTransferSpeeds or {}) do
		if speed.length and speed.length > len then len = speed.length end
	end
	return len
end

-- the direction vehicles stop in at a terminal (probe, build 40444): the one-way edge of the node's
-- TRANSPORT_NETWORK that ends at the vehicle node (tangent at its end), else one that starts there
local function heading_of(t)
	local node = t.vehicleNodeId
	if node == nil then return nil end
	local tn = component(node.entity, "TRANSPORT_NETWORK")
	if tn == nil then return nil end
	local out_tangent, out_pos = nil, nil
	for _, e in ipairs(tn.edges or {}) do
		-- only a one-way lane or track says which way vehicles stop: a two-way one (metro, light rail, most tram
		-- stops) gets no arrow rather than a guess (user, v1.1 run 1)
		local c1, c2 = nil, nil
		if e.forwardOnly == true then c1, c2 = e.conns[1], e.conns[2] end
		local g = e.geometry
		if c2 and c2.entity == node.entity and c2.index == node.index then
			return { x = g.params.tangent[2].x, y = g.params.tangent[2].y },
				{ x = g.params.pos[2].x, y = g.params.pos[2].y, z = g.height.y }
		elseif out_tangent == nil and c1 and c1.entity == node.entity and c1.index == node.index then
			out_tangent = { x = g.params.tangent[1].x, y = g.params.tangent[1].y }
			out_pos = { x = g.params.pos[1].x, y = g.params.pos[1].y, z = g.height.x }
		end
	end
	return out_tangent, out_pos
end

-- A track's axis and position at a terminal, whichever way it may be used: the edge at the vehicle node in the
-- station's own network (trams), else the network edges at that node (rail: the probe found none of the
-- station's own; the transport network system has them). Returns pos {x, y, z}, axis {x, y}, or nil.
local function track_at(t)
	local node = t.vehicleNodeId
	if node == nil then return nil end
	local tn = component(node.entity, "TRANSPORT_NETWORK")
	for _, e in ipairs(tn and tn.edges or {}) do
		local c1, c2 = e.conns[1], e.conns[2]
		local g = e.geometry
		for end1 = 1, 2 do
			local c = end1 == 1 and c1 or c2
			if c and c.entity == node.entity and c.index == node.index then
				return { x = g.params.pos[end1].x, y = g.params.pos[end1].y, z = end1 == 1 and g.height.x or g.height.y },
					{ x = g.params.tangent[end1].x, y = g.params.tangent[end1].y }
			end
		end
	end
	local net = api.engine.system.transportNetworkSystem.getTpNetData()
	local data = net and net:getNodeData(node)
	for _, port in ipairs(data and data.ports or {}) do
		local id = port.edgeId
		local other = id and component(id.entity, "TRANSPORT_NETWORK")
		local e = other and other.edges and other.edges[id.index + 1]
		if e then
			local c1 = e.conns and e.conns[1]
			local at_start = c1 and c1.entity == node.entity and c1.index == node.index
			local v = api.engine.util.transport.calcPositionAndDirection(e.geometry, at_start and 0 or 1)
			if v and v[1] and v[2] then
				return { x = v[1].x, y = v[1].y, z = v[1].z }, { x = v[2].x, y = v[2].y }
			end
		end
	end
	return nil
end

--- Two-way tracks of one station group (pos, axis per platform) and the side trains keep to ("right" or "left"):
-- the direction for each, as if trains on a pair of tracks keep to that side. The tracks right of the middle of
-- them all (looking along their common axis) go one way, those left of it the other. Returns {[i] = {x, y}},
-- nil where a track lies in the middle or there are fewer than two.
function platforms.assume(tracks, side)
	local out = {}
	if #tracks < 2 then return out end
	local ax, ay, cx, cy = 0, 0, 0, 0
	local first = tracks[1].axis
	for _, tr in ipairs(tracks) do
		local a = tr.axis
		local len = math.sqrt(a.x * a.x + a.y * a.y)
		if len > 0 then
			local f = (a.x * first.x + a.y * first.y) < 0 and -1 or 1 -- tracks may be laid either way round
			ax, ay = ax + f * a.x / len, ay + f * a.y / len
		end
		cx, cy = cx + tr.pos.x, cy + tr.pos.y
	end
	local len = math.sqrt(ax * ax + ay * ay)
	if len == 0 then return out end
	ax, ay, cx, cy = ax / len, ay / len, cx / #tracks, cy / #tracks
	for i, tr in ipairs(tracks) do
		-- how far left of the middle (left of the axis is (-ay, ax)); keeping right, the track right of the middle
		-- runs along the axis
		local s = (tr.pos.x - cx) * -ay + (tr.pos.y - cy) * ax
		if math.abs(s) >= 1 then
			local along = s < 0
			if side == "left" then along = not along end
			out[i] = along and { x = ax, y = ay } or { x = -ax, y = -ay }
		end
	end
	return out
end

local function road_like(carriers)
	return (carriers[carrier("ROAD")] or carriers[carrier("TRAM")]) and not (carriers[carrier("RAIL")]
		or carriers[carrier("WATER")] or carriers[carrier("AIR")]) or false
end

--- Where a stop of the line (editor.lua's Stop) is on the map: {x, y, z}, or nil.
function platforms.position(stop)
	local t = stop.station and stop.terminal and terminal_of(stop.group, stop.station, stop.terminal)
	if not t then return nil end
	local ok, pos = pcall(track_at, t)
	return ok and pos or nil
end

--- The platforms of station group `group` that the line in `ed` can run to, sorted by flat index. stamp: see
-- traffic.at; nil reads the lines afresh.
function platforms.list(group, ed, stamp)
	local list = {}
	local sg = component(group, "STATION_GROUP")
	if sg == nil or sg.stations == nil then return list end
	local goods = goods_of(ed)
	local short = too_short_of(ed, group)
	local side = settings.track_side()
	local lines = traffic.at(group, ed.line, stamp)
	local two_way = {} -- { p, pos, axis }: platforms on a two-way track, for the player's "Two-way tracks" setting
	local flat = 0
	for si, station in ipairs(sg.stations) do
		local st = component(station, "STATION")
		for ti, t in ipairs(st and st.terminals or {}) do
			flat = flat + 1
			local carriers = carriers_of(group, si, ti)
			if matches(carriers, ed.carriers) then
				local p = { group = group, station = si, terminal = ti, flat = flat, entity = station, carriers = carriers,
					arrow = "none", usable = true, lines = lines[(si - 1) .. ":" .. (ti - 1)] or {},
					goods = { passengers = carries_passengers(t), cargo = carries_cargo(t) },
					either_way = (carriers[carrier("WATER")] or carriers[carrier("AIR")]) and true or nil }
				if road_like(carriers) then
					local hok, tangent, pos = pcall(heading_of, t)
					if hok and tangent then
						p.arrow, p.tangent, p.pos, p.street = "one_way", tangent, pos, true
					end
				end
				if side and p.arrow == "none" and (carriers[carrier("RAIL")] or carriers[carrier("TRAM")])
					and not (carriers[carrier("WATER")] or carriers[carrier("AIR")]) then
					local tok, pos, axis = pcall(track_at, t)
					if tok and pos and axis then two_way[#two_way + 1] = { p = p, pos = pos, axis = axis } end
				end
				if carriers[carrier("RAIL")] then p.length = length_of(t) end
				if goods and not ((goods.passengers and carries_passengers(t)) or (goods.cargo and carries_cargo(t))) then
					p.usable, p.reason = false, "cargo"
				elseif short[(si - 1) .. ":" .. (ti - 1)] then
					p.usable, p.reason = false, "too_short"
				end
				list[#list + 1] = p
			end
		end
	end
	for i, dir in pairs(platforms.assume(two_way, side)) do
		local tr = two_way[i]
		tr.p.arrow, tr.p.tangent, tr.p.pos, tr.p.assumed = "one_way", dir, tr.pos, true
	end
	return list
end

return platforms
