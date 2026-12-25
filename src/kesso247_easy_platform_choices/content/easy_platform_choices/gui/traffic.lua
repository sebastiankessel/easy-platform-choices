--- Which lines use a platform (v2.0). Engine reads only, no GUI calls: safe while drawing and in a step timer.
--
-- A Use = { line, name, alt }: the line entity, its name, and alt = true when the platform is only an alternative of
-- its stops there. Read from the LINE components of the lines that stop at the station group
-- (lineSystem.getLinesForStationGroup, as the game's station statistics do), since those say which platform is a
-- stop's own and which is an alternative.
local traffic = {}

traffic.CROWDED = 3 -- other lines on a platform from which it counts as crowded

local function component(entity, name)
	local ok, c = pcall(api.engine.getComponent, entity, api.type.ComponentType[name])
	return ok and c or nil
end

-- the stops of a line as plain data, kept while `stamp` stays the same: a line stops at many stations, and every
-- station on the map asks
local kept, kept_stamp = {}, nil
local function stops_of(line, stamp)
	if stamp == nil or stamp ~= kept_stamp then kept, kept_stamp = {}, stamp end
	if kept[line] then return kept[line] end
	local c = component(line, "LINE")
	local stops = {}
	for i, s in ipairs(c and c.stops or {}) do
		local alts = {}
		for j, a in ipairs(s.alternativeTerminals or {}) do alts[j] = a.station .. ":" .. a.terminal end
		stops[i] = { group = s.stationGroup, main = tostring(s.station) .. ":" .. tostring(s.terminal), alts = alts }
	end
	local name = component(line, "NAME")
	kept[line] = { name = name and name.name or ("#" .. tostring(line)), stops = stops }
	return kept[line]
end

--- The other lines on each platform of station group `group`: { ["s0:t0"] = { Use } } (0-based indices): those
-- that stop there first, then those that have it as an alternative, by name. own: the line being edited, left out. stamp: any text that changes when the lines may have.
function traffic.at(group, own, stamp)
	local out = {}
	local ok, lines = pcall(function() return api.engine.system.lineSystem.getLinesForStationGroup(group) end)
	if not ok or lines == nil then return out end
	for _, line in ipairs(lines) do
		if line ~= own then
			local info = stops_of(line, stamp)
			local here = {} -- "s0:t0" -> true when only an alternative
			for _, s in ipairs(info.stops) do
				if s.group == group then
					here[s.main] = false
					for _, a in ipairs(s.alts) do
						if here[a] == nil then here[a] = true end
					end
				end
			end
			for key, alt in pairs(here) do
				out[key] = out[key] or {}
				table.insert(out[key], { line = line, name = info.name, alt = alt })
			end
		end
	end
	for _, uses in pairs(out) do
		table.sort(uses, function(a, b)
			if a.alt ~= b.alt then return b.alt end
			if a.name ~= b.name then return a.name < b.name end
			return a.line < b.line
		end)
	end
	return out
end

--- The name of a line that already runs this one's loop the other way round, or nil. groups: the station groups this
-- line stops at, in its order; own: this line.
function traffic.opposite(groups, own)
	local ok, lines = pcall(function() return api.engine.system.lineSystem.getLinesForStationGroup(groups[1]) end)
	if not ok or lines == nil then return nil end
	local n = #groups
	for _, line in ipairs(lines) do
		local c = line ~= own and component(line, "LINE")
		if c and c.stops and #c.stops == n then
			local start = nil
			for i = 1, n do if c.stops[i].stationGroup == groups[1] then start = i end end
			local same = start ~= nil
			for k = 1, n - 1 do
				if same and c.stops[(start - 1 + k) % n + 1].stationGroup ~= groups[n + 1 - k] then same = false end
			end
			if same then
				local name = component(line, "NAME")
				return name and name.name or ("#" .. tostring(line))
			end
		end
	end
	return nil
end

--- "free" (no other line), "shared" or "crowded".
function traffic.level(uses)
	local n = #(uses or {})
	if n == 0 then return "free" end
	return n >= traffic.CROWDED and "crowded" or "shared"
end

--- How busy a platform is, for comparing: a line that has it only as an alternative counts half.
function traffic.weight(uses)
	local sum = 0
	for _, u in ipairs(uses or {}) do sum = sum + (u.alt and 0.5 or 1) end
	return sum
end

local MAX_NAMES = 8

--- The lines' names for a tooltip, each on its own row (names can be long, and the game doesn't wrap tooltips): at
-- most 8, and "+n" for the rest.
function traffic.names(uses)
	local names = {}
	for i, u in ipairs(uses) do
		if i > MAX_NAMES then
			names[i] = "\n+" .. (#uses - MAX_NAMES)
			break
		end
		names[i] = "\n- " .. u.name .. (u.alt and " (alt)" or "")
	end
	return table.concat(names)
end

return traffic
