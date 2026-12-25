--- Smart choice (v2.0): which platform of a station suits the line best, whether a stop faces the wrong way, and the
-- way back of a line or the opposite of a loop. Pure: positions and platform lists come from the caller.
--
-- The line's direction at a stop is a guess from straight lines between the stops: from the stop before, and to the
-- stop after. The roads and tracks between them may bend, so only clear cases count (WITH, AGAINST, WRONG).
local P = "kesso247_easy_platform_choices::/easy_platform_choices/gui/"
local actions = require(P .. "actions.lua")
local traffic = require(P .. "traffic.lua")

local advice = {}

-- cosines between a platform's stopping direction and the line's direction
local WITH, AGAINST = 0.2, -0.2 -- for the suggestion: right way, wrong way; between them neither
local WRONG = -0.5              -- for the warning and the other side: more than 120 degrees apart

local function unit(from, to)
	if from == nil or to == nil then return nil end
	local x, y = to.x - from.x, to.y - from.y
	local len = math.sqrt(x * x + y * y)
	if len < 1 then return nil end
	return { x = x / len, y = y / len }
end

local function cosine(a, b)
	local la, lb = math.sqrt(a.x * a.x + a.y * a.y), math.sqrt(b.x * b.x + b.y * b.y)
	if la == 0 or lb == 0 then return 0 end
	return (a.x * b.x + a.y * b.y) / (la * lb)
end

local function is_main(stop, p)
	return stop.group == p.group and stop.station == p.station and stop.terminal == p.terminal
end

-- the stop before and after index i, without waypoints; round: past the end of the line it goes on at the other end
local function before(ed, i, round)
	for j = i - 1, 1, -1 do if ed.stops[j] then return ed.stops[j] end end
	for j = #ed.stops, i + 1, -1 do if round and ed.stops[j] then return ed.stops[j] end end
	return nil
end
local function after(ed, i, round)
	for j = i + 1, #ed.stops do if ed.stops[j] then return ed.stops[j] end end
	for j = 1, i - 1 do if round and ed.stops[j] then return ed.stops[j] end end
	return nil
end

-- which way the line goes at `here`, coming from stop `prev` and going on to stop `next_stop` (either may be nil).
-- nil where it isn't known or the line turns sharply. sure: only where both are known and the turn is at most 90 degrees.
local function direction(prev, here, next_stop, pos_of, sure)
	local a, b = unit(prev and pos_of(prev), here), unit(here, next_stop and pos_of(next_stop))
	if a and b then
		local x, y = a.x + b.x, a.y + b.y
		if x * x + y * y < (sure and 2 or 1) then return nil end -- 1: a turn of 120 degrees, 2: of 90
		return { x = x, y = y }
	end
	if sure then return nil end
	return a or b
end

-- the line's direction at its own stop n, where it is clear enough for a warning
local function direction_at(ed, n, here, pos_of)
	if actions.turns_at(ed, n) then return nil end
	local round = advice.goes_round(ed)
	return direction(before(ed, n, round), here, after(ed, n, round), pos_of, true)
end

--- Whether the line goes on from its last stop to its first as it is meant to: a loop (ed.loop, "cw" or "ccw" from
-- k247_loop.lua), or a line with a way back; not one that has only its way out so far.
function advice.goes_round(ed)
	return ed.loop ~= nil or advice.one_way(ed) == nil
end

--- The best platform of `list` (one station, platforms.list) for what a plain click there does (actions.resolve):
-- the selected or moving stop's platform, a stop after the selected one, or one at the end of the line. The line must
-- be able to use it. First those where vehicles stop in the line's direction, then the fewest other lines, then the
-- platform the stop has now, then the lowest number.
-- pos_of(stop) -> {x, y} or nil. Returns { flat, direction = true when it goes the line's way and that is known }, or
-- nil when there is nothing to choose.
function advice.suggest(ed, list, pos_of)
	if #list < 2 then return nil end
	local group = list[1].group
	local n = ed.moving or ed.selected
	if n ~= nil and not ed.stops[n] then n = nil end
	local own, prev, next_stop = nil, nil, nil
	if n and (ed.moving or ed.stops[n].group == group) then
		own = n
		local round = advice.goes_round(ed)
		prev, next_stop = before(ed, n, round), after(ed, n, round)
	elseif n then
		prev, next_stop = ed.stops[n], after(ed, n)
	else
		prev = before(ed, #ed.stops + 1)
	end
	local turns = own ~= nil and not ed.moving and actions.turns_at(ed, own)
		or prev ~= nil and next_stop ~= nil and prev.group == next_stop.group
	local best = nil
	for _, p in ipairs(list) do
		if p.usable ~= false then
			local way = 0
			if p.tangent and p.pos and not p.either_way and not turns then
				local d = direction(prev, p.pos, next_stop, pos_of)
				local c = d and cosine(p.tangent, d) or 0
				way = c > WITH and 1 or c < AGAINST and -1 or 0
			end
			local busy = traffic.weight(p.lines)
			local mine = false
			for i, s in ipairs(ed.stops) do
				if s and is_main(s, p) then
					if i == own then mine = true else busy = busy + 1 end -- this line also stops here on another leg
				end
			end
			local c = { flat = p.flat, way = way, busy = busy, mine = mine }
			local better = best == nil
			if best and c.way ~= best.way then better = c.way > best.way
			elseif best and c.busy ~= best.busy then better = c.busy < best.busy
			elseif best and c.mine ~= best.mine then better = c.mine
			elseif best then better = c.flat < best.flat end
			if better then best = c end
		end
	end
	return best and { flat = best.flat, direction = best.way == 1 } or nil
end

--- The platforms of `list` where one of the line's own stops faces against the way the line goes:
-- { [flat] = number of a platform here that faces the right way, or false when there is none }. Only road and tram
-- stops with a direction the game gives: not trains, whose direction is the player's setting.
function advice.wrong_side(ed, list, pos_of)
	local out = {}
	for n, s in ipairs(ed.stops) do
		if s then
			for _, p in ipairs(list) do
				if is_main(s, p) and p.tangent and p.pos and not p.assumed and not p.either_way then
					local d = direction_at(ed, n, p.pos, pos_of)
					if d and cosine(p.tangent, d) < WRONG then
						out[p.flat] = false
						for _, q in ipairs(list) do
							if not out[p.flat] and q.usable ~= false and q.tangent and cosine(q.tangent, d) > -WRONG then
								out[p.flat] = q.flat
							end
						end
					end
				end
			end
		end
	end
	return out
end

--- Whether the line can get a way back: three stops or more, each at another station. (With two, the line already goes
-- back and forth.) Returns the index of its last stop, or nil.
function advice.one_way(ed)
	local seen, count, last = {}, 0, nil
	for i, s in ipairs(ed.stops) do
		if s then
			if s.group == nil or s.station == nil or s.terminal == nil or seen[s.group] then return nil end
			seen[s.group] = true
			count, last = count + 1, i
		end
	end
	return count >= 3 and last or nil
end

-- the platform across from `main`: vehicles stop there the other way; the one with the fewest other lines
local function other_side(list, main)
	if main.tangent == nil or main.either_way then return nil end
	local best, best_busy = nil, nil
	for _, p in ipairs(list) do
		if p ~= main and p.usable ~= false and p.tangent and cosine(p.tangent, main.tangent) < WRONG
			and actions.same_goods(main.goods, p.goods) then
			local busy = traffic.weight(p.lines)
			if best == nil or busy < best_busy then best, best_busy = p, busy end
		end
	end
	return best
end

-- the stops of the line at the path indices from..to (step 1 or -1), each on the other side where there is one: out =
-- { stops = { Platform }, from = { path index of each }, same = how many use the same platform as now, because none on
-- the other side is known }. nil when a station was rebuilt.
local function other_way(ed, list_of, out, from, to, step)
	for i = from, to, step do
		local s = ed.stops[i]
		if s then
			local list, main = list_of(s.group), nil
			for _, p in ipairs(list) do if is_main(s, p) then main = p end end
			if main == nil then return nil end
			local p = other_side(list, main)
			if p == nil and not main.either_way then out.same = out.same + 1 end
			out.stops[#out.stops + 1] = p or main
			out.from[#out.from + 1] = i
		end
	end
	return out
end

local function first_stop(ed)
	for i, s in ipairs(ed.stops) do
		if s then return i end
	end
	return nil
end

--- The stops of the way back, A - B - C becomes A - B - C - B: { stops, from, same } (other_way), or nil when the line
-- can't get one (advice.one_way). list_of(group) -> platforms.list of that station.
function advice.return_trip(ed, list_of)
	local last = advice.one_way(ed)
	if last == nil then return nil end
	return other_way(ed, list_of, { stops = {}, from = {}, same = 0 }, last - 1, first_stop(ed) + 1, -1)
end

--- The stops of a line that goes round a loop the other way, A - B - C becomes A - C - B: like advice.return_trip.
-- Waypoints are left out: they say how to drive this way round.
function advice.opposite(ed, list_of)
	local last = advice.one_way(ed)
	if last == nil then return nil end
	local first = first_stop(ed)
	local out = other_way(ed, list_of, { stops = {}, from = {}, same = 0 }, first, first, 1)
	return out and other_way(ed, list_of, out, last, first + 1, -1)
end

local OTHER = { cw = "ccw", ccw = "cw" }
advice.OTHER = OTHER

--- The name for the opposite line: "Ring CW" becomes "Ring CCW"; a name without a direction gets one at its end.
-- codes = { cw, ccw }: how the game's language writes them; CW and CCW are always known.
function advice.opposite_name(name, direction, codes)
	local to = codes[OTHER[direction]]
	for _, code in ipairs({ codes[direction], direction:upper() }) do
		local a, b = name:find("%f[%w]" .. code .. "%f[%W]")
		if a then return name:sub(1, a - 1) .. to .. name:sub(b + 1) end
	end
	return name .. " " .. to
end

return advice
