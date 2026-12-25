--- Whether a line is a loop, and which way round it goes. SHARED: Platform Picker and Line Names each ship an exact copy
-- of this file, so both always say the same about a line. Change it in both, never in one.
--
-- A loop has three stops or more, each at another station (A - B - C - B goes back the way it came), and it ends near
-- where it began: straight from the last stop to the first is at most HOME of the way out, measured in straight lines
-- from stop to stop. On a straight road that share is 1, round a square block a third.
--
-- loop.of_points(points) -> "cw", "ccw" or nil. points = { { group, x, y } } in the line's order (x east, y north)
-- loop.of_line(entity)   -> the same for a line of the game. Engine reads only.
local loop = {}

loop.HOME = 0.75

local function distance(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

function loop.of_points(points)
	if #points < 3 then return nil end
	local seen, out, area = {}, 0, 0
	for i, p in ipairs(points) do
		if p.x == nil or p.y == nil then return nil end
		if p.group ~= nil then
			if seen[p.group] then return nil end
			seen[p.group] = true
		end
		local q = points[i % #points + 1]
		if q.x == nil or q.y == nil then return nil end
		if i < #points then out = out + distance(p, q) end
		area = area + p.x * q.y - q.x * p.y
	end
	if math.abs(area) < 1 or distance(points[#points], points[1]) > loop.HOME * out then return nil end
	return area > 0 and "ccw" or "cw"
end

local function component(entity, name)
	local ok, c = pcall(function() return api.engine.getComponent(entity, api.type.ComponentType[name]) end)
	return ok and c or nil
end

-- where a stop's station is: x, y
local function position(stop)
	local group = component(stop.stationGroup, "STATION_GROUP")
	local stations = group and group.stations
	local entity = stations and (stations[(stop.station or 0) + 1] or stations[1])
	local station = entity and component(entity, "STATION")
	local area = station and station.catchmentAreas and station.catchmentAreas[1]
	local p = area and area.position
	if p == nil then return nil end
	return tonumber(p.x or p[1]), tonumber(p.y or p[2])
end

function loop.of_line(entity)
	local line = entity ~= nil and component(entity, "LINE")
	if not line or line.stops == nil then return nil end
	local points = {}
	for i = 1, #line.stops do
		local ok, x, y = pcall(position, line.stops[i])
		if not ok or x == nil or y == nil then return nil end
		points[i] = { group = line.stops[i].stationGroup, x = x, y = y }
	end
	return loop.of_points(points)
end

return loop
