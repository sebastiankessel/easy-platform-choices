--- What a platform button click does (spec "What each button does"), and doing it through the editor's own
-- CommonActionParams functions. resolve is pure; apply calls the game.
--
-- Platform = { group, station, terminal, flat, entity } (station and terminal 1-based indices, entity = the
-- station entity). Action = { kind, stop, insert_after, add, drop_alt, reason }:
--   new_line    cp.newLine
--   add         cp.addStop after insert_after (nil = append)
--               before = n: a new stop ahead of stop n (insert_after = n - 1; 0 = the line's new first stop)
--   change_main cp.changeMainTerminal of stop
--   move        cp.moveStop of stop, then select it again
--   toggle_alt  cp.selectAlternativeTerminal of stop (add or remove)
--   remove      cp.removeStop of stop (a plain click on the selected stop's own platform)
--   none        nothing; reason says why ("no_line", "no_stop", "other_station", "is_main", "already",
--               "last_stop"); for a
--               Ctrl click on the wrong platform also stop and group, the stop it was about
-- drop_alt marks a change_main/move onto one of the stop's own alternatives: the game keeps that platform in
-- the alternatives, so the caller removes it afterwards (a second edit in the same click would be lost: each
-- game function commits a copy of lineState:old(), which updates a frame later).
local editor = require("kesso247_easy_platform_choices::/easy_platform_choices/gui/editor.lua")

local actions = {}

local function is_main(stop, p)
	return stop.group == p.group and stop.station == p.station and stop.terminal == p.terminal
end

local function is_alt(stop, p)
	if stop.group ~= p.group then return false end
	for _, a in ipairs(stop.alts or {}) do
		if a.station == p.station and a.terminal == p.terminal then return true end
	end
	return false
end

local function first_stop(ed)
	for i, s in ipairs(ed.stops) do
		if s then return i end
	end
	return nil
end

local function last_stop(ed)
	local last = nil
	for i, s in ipairs(ed.stops) do
		if s then last = i end
	end
	return last
end

local function stop_count(ed)
	local count = 0
	for _, s in ipairs(ed.stops) do
		if s then count = count + 1 end
	end
	return count
end

local function any_stop(ed)
	return #ed.stops > 0
end

-- with drop_alt when p is one of stop's alternatives
local function onto(kind, n, stop, p)
	if is_alt(stop, p) then return { kind = kind, stop = n, drop_alt = true } end
	return { kind = kind, stop = n }
end

--- The action for a click on platform p. mods = {ctrl, shift} held at the click; enabled = {ctrl, shift, before}
-- from the mod's settings (nil or a nil field = on; before = Ctrl + Shift + click). A switched-off modifier counts
-- as not held.
function actions.resolve(ed, p, mods, enabled)
	enabled = enabled or {}
	local ctrl = mods.ctrl and enabled.ctrl ~= false
	local shift = mods.shift and enabled.shift ~= false

	if not any_stop(ed) then
		if ed.creating then return { kind = "new_line" } end
		return { kind = "none", reason = "no_line" }
	end

	-- the game's own stop-move mode: every click is where that stop goes, with or without a modifier
	if ed.moving then
		local stop = ed.stops[ed.moving]
		if is_main(stop, p) then return { kind = "none", reason = "already" } end
		return onto("move", ed.moving, stop, p)
	end

	local n = ed.selected
	if n ~= nil and not ed.stops[n] then n = nil end -- stale: past the end, or a waypoint

	-- a stop ahead of the selected one, or of the first when none is selected
	if mods.ctrl and mods.shift and enabled.before ~= false then
		local t = n or first_stop(ed)
		if t == nil then return { kind = "none", reason = "no_stop" } end
		if is_main(ed.stops[t], p) then return { kind = "none", reason = "already" } end -- twice in a row on one platform
		return { kind = "add", insert_after = t - 1, before = t }
	end

	if ctrl then
		local t = n or last_stop(ed)
		if t == nil then return { kind = "none", reason = "no_stop" } end
		local stop = ed.stops[t]
		-- stop and group say which stop the click was about, for the message (R2)
		if stop.group ~= p.group then return { kind = "none", reason = "other_station", stop = t, group = stop.group } end
		if is_main(stop, p) then return { kind = "none", reason = "is_main", stop = t, group = stop.group } end
		return { kind = "toggle_alt", stop = t, add = not is_alt(stop, p) }
	end

	if shift and n then
		local stop = ed.stops[n]
		if is_main(stop, p) then return { kind = "none", reason = "already" } end
		return onto("move", n, stop, p)
	end

	if n then
		local stop = ed.stops[n]
		if stop.group == p.group then
			if is_main(stop, p) then
				-- a second click on the selected stop's own platform removes it (user, 2026-12-01); never the only
				-- stop: the game's removeStop then deletes the whole line
				if stop_count(ed) <= 1 then return { kind = "none", reason = "last_stop", stop = n } end
				return { kind = "remove", stop = n }
			end
			return onto("change_main", n, stop, p)
		end
		return { kind = "add", insert_after = n }
	end

	return { kind = "add" }
end

--- Whether the line turns around at stop n: the stops before and after it (the line is a loop) are at the same
-- station, as at both ends of an out-and-back line. Vehicles may then leave either way.
function actions.turns_at(ed, n)
	local groups, at = {}, nil
	for i, s in ipairs(ed.stops) do
		if s then
			groups[#groups + 1] = s.group
			if i == n then at = #groups end
		end
	end
	if at == nil then return false end
	return groups[(at - 2) % #groups + 1] == groups[at % #groups + 1]
end

local SAME_WAY = 0.5 -- cosine: directions less than 60 degrees apart are the same direction

local function same_way(a, b)
	local la, lb = math.sqrt(a.x * a.x + a.y * a.y), math.sqrt(b.x * b.x + b.y * b.y)
	return la > 0 and lb > 0 and (a.x * b.x + a.y * b.y) / (la * lb) > SAME_WAY
end

--- Whether two platforms' goods ({passengers, cargo}) have one in common; true when either isn't known.
function actions.same_goods(a, b)
	if a == nil or b == nil then return true end
	return (a.passengers and b.passengers) or (a.cargo and b.cargo) or false
end

--- The platforms of `list` (one station, platforms.list) that one click adds as alternatives to the selected stop:
-- every platform the line can use that carries what the stop's own platform does. which = "all", or "same": only
-- those where vehicles stop in the same direction as at the stop's own platform, except where the line turns around
-- (Seb, 2026-12-25: most players keep vehicles in their direction of travel, except at end points). A platform
-- whose direction isn't known is left out.
-- Returns { stop, main, add = {Platform}, reason }, or nil when there is nothing to offer. reason "no_direction":
-- the own platform's direction isn't known, so "same" can't choose and add is empty.
function actions.alternatives(ed, list, which)
	local n = ed.selected
	local stop = n and ed.stops[n]
	if not stop or ed.moving or which == nil then return nil end
	local main, open = nil, {}
	for _, p in ipairs(list) do
		if is_main(stop, p) then main = p end
	end
	if main == nil then return nil end
	for _, p in ipairs(list) do
		if p ~= main and p.usable ~= false and not is_alt(stop, p) and actions.same_goods(main.goods, p.goods) then
			open[#open + 1] = p
		end
	end
	if #open == 0 then return nil end
	if which == "all" or main.either_way or actions.turns_at(ed, n) then return { stop = n, main = main, add = open } end
	if main.tangent == nil then return { stop = n, main = main, add = {}, reason = "no_direction" } end
	local add = {}
	for _, p in ipairs(open) do
		if p.tangent and same_way(main.tangent, p.tangent) then add[#add + 1] = p end
	end
	if #add == 0 then return nil end
	return { stop = n, main = main, add = add }
end

--- The game's LineUtil.StationSelectionDetails of platform p.
function actions.details(p)
	return {
		stationGroup = p.group,
		stationIndex1 = p.station,
		station = p.entity,
		terminalIndex1 = p.terminal,
		flatStationTerminalIndex1 = p.flat,
	}
end

--- Does action a for platform p through the editor's own functions.
function actions.apply(cp, ed, p, a)
	local kind = a.kind
	if kind == "new_line" then
		cp.newLine(actions.details(p), {})
	elseif kind == "add" then
		cp.addStop(actions.details(p), a.insert_after) -- inserts at insert_after + 1; nil appends
	elseif kind == "change_main" then
		cp.changeMainTerminal(a.stop, p.station, p.terminal)
	elseif kind == "move" then
		cp.moveStop(editor.stop_details(cp, a.stop), actions.details(p))
		cp.switchMode({ "SEGMENT", a.stop }) -- the game's moveStop clears the selection (probe, build 40444)
	elseif kind == "remove" then
		cp.removeStop(editor.stop_details(cp, a.stop)) -- the game checks protected stops and says so itself
	elseif kind == "toggle_alt" then
		cp.selectAlternativeTerminal(a.stop, p.station, p.terminal, a.add)
	end
end

--- Selects stop n, as the game's line list does: the editor then inserts after it.
function actions.select(cp, n)
	cp.switchMode({ "SEGMENT", n })
end

return actions
