--- A station group's platforms (station/terminal pairs), as the buttons need them. Engine reads only, no GUI
-- calls, so it is safe inside a step timer (build 40444).
--
-- PlatformInfo = Platform (actions.lua: group, station, terminal, flat, entity) + {
--   carriers  {[carrier] = true} of this terminal
--   arrow     "one_way" (road/tram with a stopping direction) or "none" (rail, water, air, no direction)
--   tangent   {x, y} the stopping direction on the map, pos {x, y, z} the stopping point; nil without arrow.
--             The screen angle is the caller's: it follows the camera and can only be read on the main thread.
--   length    the platform length (rail only), as line_util.getTerminalLength computes it
--   usable    false when the line can't use it; reason "cargo" (neither loads nor unloads what the line
--             carries) or "too_short" (the game's checkLineStopForVehicleOverlength)
-- }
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

-- {"s0:t0" = true}: this group's terminals too short for the line's vehicles, checked at the line's first stop
-- in the group. Only for a saved line: the check reads the game's line, not the one being edited.
local function too_short_of(ed, group)
	if ed.line == nil then return {} end
	local stop0 = 0
	for _, s in ipairs(ed.stops or {}) do
		if s then
			if s.group == group then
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

local function road_like(carriers)
	return (carriers[carrier("ROAD")] or carriers[carrier("TRAM")]) and not (carriers[carrier("RAIL")]
		or carriers[carrier("WATER")] or carriers[carrier("AIR")]) or false
end

--- The platforms of station group `group` that the line in `ed` can run to, sorted by flat index.
function platforms.list(group, ed)
	local list = {}
	local sg = component(group, "STATION_GROUP")
	if sg == nil or sg.stations == nil then return list end
	local goods = goods_of(ed)
	local short = too_short_of(ed, group)
	local flat = 0
	for si, station in ipairs(sg.stations) do
		local st = component(station, "STATION")
		for ti, t in ipairs(st and st.terminals or {}) do
			flat = flat + 1
			local carriers = carriers_of(group, si, ti)
			if matches(carriers, ed.carriers) then
				local p = { group = group, station = si, terminal = ti, flat = flat, entity = station, carriers = carriers,
					arrow = "none", usable = true }
				if road_like(carriers) then
					local hok, tangent, pos = pcall(heading_of, t)
					if hok and tangent then
						p.arrow, p.tangent, p.pos = "one_way", tangent, pos
					end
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
	return list
end

return platforms
