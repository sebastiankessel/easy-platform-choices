-- actions.resolve / actions.apply / actions.select: what a platform button click does.

local actions

-- stops: 1 at group 10 (station 1, terminal 1, alternative 1/3), 2 a waypoint, 3 at group 20 (1/1)
local function editor(selected, extra)
	local ed = {
		mode = "SEGMENT",
		selected = selected,
		creating = false,
		line = 77,
		stops = {
			{ group = 10, station = 1, terminal = 1, alts = { { station = 1, terminal = 3 } } },
			false,
			{ group = 20, station = 1, terminal = 1, alts = {} },
		},
	}
	for k, v in pairs(extra or {}) do ed[k] = v end
	return ed
end

local function platform(group, station, terminal, flat)
	return { group = group, station = station, terminal = terminal, flat = flat, entity = 500 + flat }
end

local NONE = {}
local CTRL = { ctrl = true }
local SHIFT = { shift = true }

describe("actions", function()
before_each(function()
	mock.reset()
	unload_mod()
	actions = load_mod("actions")
end)

describe("actions.resolve", function()
	it("starts a new line while creating one with no stops", function()
		local ed = editor(nil, { mode = "MAIN", creating = true, line = nil, stops = {} })
		assert.are.same({ kind = "new_line" }, actions.resolve(ed, platform(10, 1, 1, 1), NONE))
	end)

	it("does nothing with no stops when not creating a line", function()
		local ed = editor(nil, { creating = false, stops = {} })
		assert.are.same({ kind = "none", reason = "no_line" }, actions.resolve(ed, platform(10, 1, 1, 1), NONE))
	end)

	it("ctrl adds an alternative to the selected stop", function()
		assert.are.same({ kind = "toggle_alt", stop = 1, add = true },
			actions.resolve(editor(1), platform(10, 1, 2, 2), CTRL))
	end)

	it("ctrl removes an existing alternative", function()
		assert.are.same({ kind = "toggle_alt", stop = 1, add = false },
			actions.resolve(editor(1), platform(10, 1, 3, 3), CTRL))
	end)

	it("ctrl with no selection targets the last stop, skipping waypoints", function()
		local ed = editor(nil)
		ed.stops[4] = false
		assert.are.same({ kind = "toggle_alt", stop = 3, add = true },
			actions.resolve(ed, platform(20, 1, 2, 2), CTRL))
	end)

	it("ctrl on another station does nothing, and names the stop it was about (R2)", function()
		assert.are.same({ kind = "none", reason = "other_station", stop = 1, group = 10 },
			actions.resolve(editor(1), platform(20, 1, 2, 2), CTRL))
	end)

	it("ctrl with no stops does nothing", function()
		local ed = editor(nil, { stops = { false } })
		assert.are.same({ kind = "none", reason = "no_stop" }, actions.resolve(ed, platform(10, 1, 2, 2), CTRL))
	end)

	it("ctrl on the stop's main platform does nothing", function()
		assert.are.same({ kind = "none", reason = "is_main", stop = 1, group = 10 },
			actions.resolve(editor(1), platform(10, 1, 1, 1), CTRL))
	end)

	it("shift moves the selected stop, to another station too", function()
		assert.are.same({ kind = "move", stop = 1 }, actions.resolve(editor(1), platform(30, 2, 1, 4), SHIFT))
	end)

	it("shift onto the selected stop's own platform does nothing", function()
		assert.are.same({ kind = "none", reason = "already" }, actions.resolve(editor(1), platform(10, 1, 1, 1), SHIFT))
	end)

	it("shift onto one of the stop's alternatives moves it and asks to drop that alternative", function()
		assert.are.same({ kind = "move", stop = 1, drop_alt = true },
			actions.resolve(editor(1), platform(10, 1, 3, 3), SHIFT))
	end)

	it("shift with no selection acts as a plain click", function()
		assert.are.same({ kind = "add" }, actions.resolve(editor(nil), platform(30, 1, 1, 1), SHIFT))
	end)

	it("a plain click at the selected stop's station changes its main platform", function()
		assert.are.same({ kind = "change_main", stop = 1 }, actions.resolve(editor(1), platform(10, 1, 2, 2), NONE))
	end)

	it("a plain click onto one of the stop's alternatives asks to drop that alternative", function()
		assert.are.same({ kind = "change_main", stop = 1, drop_alt = true },
			actions.resolve(editor(1), platform(10, 1, 3, 3), NONE))
	end)

	it("while the game moves a stop, any click moves that stop, whatever the modifiers (user, 2026-12-25)", function()
		local ed = editor(nil, { mode = "MOVE_STOP", moving = 1 })
		for _, mods in ipairs({ NONE, SHIFT, CTRL }) do
			assert.are.same({ kind = "move", stop = 1 }, actions.resolve(ed, platform(30, 2, 1, 4), mods))
			assert.are.same({ kind = "move", stop = 1 }, actions.resolve(ed, platform(10, 1, 2, 2), mods))
			assert.are.same({ kind = "none", reason = "already" }, actions.resolve(ed, platform(10, 1, 1, 1), mods))
		end
		assert.are.same({ kind = "move", stop = 1, drop_alt = true }, actions.resolve(ed, platform(10, 1, 3, 3), NONE))
	end)

	it("a plain click on the selected stop's own platform removes the stop (user, 2026-12-01)", function()
		assert.are.same({ kind = "remove", stop = 1 }, actions.resolve(editor(1), platform(10, 1, 1, 1), NONE))
	end)

	it("won't remove the line's only stop: the game would delete the whole line", function()
		local ed = editor(1, { stops = { { group = 10, station = 1, terminal = 1, alts = {} }, false } })
		assert.are.same({ kind = "none", reason = "last_stop", stop = 1 }, actions.resolve(ed, platform(10, 1, 1, 1), NONE))
	end)

	it("a plain click on the last stop's platform with nothing selected still appends", function()
		assert.are.same({ kind = "add" }, actions.resolve(editor(nil), platform(20, 1, 1, 1), NONE))
	end)

	it("a plain click at another station inserts after the selected stop", function()
		assert.are.same({ kind = "add", insert_after = 1 }, actions.resolve(editor(1), platform(20, 1, 2, 2), NONE))
	end)

	it("a plain click with no selection appends", function()
		assert.are.same({ kind = "add" }, actions.resolve(editor(nil), platform(20, 1, 2, 2), NONE))
	end)

	it("a stale selection past the end of the path counts as none (Review Focus 3)", function()
		local ed = editor(9)
		assert.are.same({ kind = "add" }, actions.resolve(ed, platform(20, 1, 2, 2), NONE))
		assert.are.same({ kind = "add" }, actions.resolve(ed, platform(20, 1, 2, 2), SHIFT))
	end)

	it("ctrl switched off in the settings acts as a plain click", function()
		assert.are.same({ kind = "add", insert_after = 1 },
			actions.resolve(editor(1), platform(20, 1, 2, 2), CTRL, { ctrl = false, shift = true }))
	end)

	it("shift switched off in the settings acts as a plain click", function()
		assert.are.same({ kind = "add", insert_after = 1 },
			actions.resolve(editor(1), platform(30, 1, 1, 1), SHIFT, { ctrl = true, shift = false }))
	end)

	it("ctrl wins over shift when both are held and Ctrl+Shift+click is switched off", function()
		assert.are.same({ kind = "toggle_alt", stop = 1, add = true },
			actions.resolve(editor(1), platform(10, 1, 2, 2), { ctrl = true, shift = true }, { before = false }))
	end)

	it("Ctrl+Shift+click adds a stop before the selected one, or a new first stop (Seb, 2026-12-25)", function()
		local both = { ctrl = true, shift = true }
		local ed = editor(nil, { stops = { { group = 1, station = 1, terminal = 1, alts = {} }, false,
			{ group = 2, station = 1, terminal = 1, alts = {} } } })
		assert.are.same({ kind = "add", insert_after = 0, before = 1 }, actions.resolve(ed, platform(30, 1, 1, 1), both))
		ed.selected = 3
		assert.are.same({ kind = "add", insert_after = 2, before = 3 }, actions.resolve(ed, platform(30, 1, 1, 1), both))
		assert.are.same({ kind = "none", reason = "already" }, actions.resolve(ed, platform(2, 1, 1, 1), both))
		ed.stops, ed.creating = {}, true
		assert.are.same({ kind = "new_line" }, actions.resolve(ed, platform(30, 1, 1, 1), both))
	end)
end)

-- one click adds a station's platforms as alternatives; Seb, 2026-12-25: most players keep vehicles in their direction
-- of travel, except at end points
describe("actions.alternatives", function()
	local actions
	before_each(function()
		mock.reset()
		unload_mod()
		actions = load_mod("actions")
	end)

	local EAST, WEST = { x = 1, y = 0 }, { x = -3, y = 0.2 }
	local PAX, CARGO = { passengers = true, cargo = false }, { passengers = false, cargo = true }
	local function p(flat, tangent, extra)
		local t = { group = 10, station = 1, terminal = flat, flat = flat, usable = true, tangent = tangent, goods = PAX }
		for k, v in pairs(extra or {}) do t[k] = v end
		return t
	end
	local function stop(group, terminal, alts) return { group = group, station = 1, terminal = terminal, alts = alts or {} } end
	-- group 10 platform 1 is stop 2, between stations 5 and 6: the line passes through
	local function through(extra)
		local ed = { selected = 2, line = 7, stops = { stop(5, 1), stop(10, 1), stop(6, 1) } }
		for k, v in pairs(extra or {}) do ed[k] = v end
		return ed
	end
	local function flats(r)
		local out = {}
		for i, q in ipairs(r.add) do out[i] = q.flat end
		return out
	end
	local list = { p(1, EAST), p(2, WEST), p(3, { x = 2, y = 0.5 }), p(4, WEST), p(5, nil) }

	it("same: only platforms in the stop's direction, not those of unknown direction", function()
		local r = actions.alternatives(through(), list, "same")
		assert.are.equal(2, r.stop)
		assert.are.equal(1, r.main.flat)
		assert.are.same({ 3 }, flats(r))
	end)

	it("all: both directions", function()
		assert.are.same({ 2, 3, 4, 5 }, flats(actions.alternatives(through(), list, "all")))
	end)

	it("same: both directions where the line turns around, not where an out-and-back line passes through", function()
		local two = { selected = 2, stops = { stop(5, 1), stop(10, 1) } }
		assert.are.same({ 2, 3, 4, 5 }, flats(actions.alternatives(two, list, "same")))
		local back = { selected = 3, stops = { stop(5, 1), stop(6, 1), stop(10, 1), false, stop(6, 2) } }
		assert.are.same({ 2, 3, 4, 5 }, flats(actions.alternatives(back, list, "same")))
		local middle = { selected = 2, stops = { stop(5, 1), stop(10, 1), stop(6, 1), stop(10, 2) } }
		assert.are.same({ 3 }, flats(actions.alternatives(middle, list, "same")))
	end)

	it("skips what the line can't use, other goods than the stop's, and alternatives it has", function()
		local l = { p(1, EAST), p(2, EAST, { usable = false, reason = "too_short" }), p(3, EAST, { goods = CARGO }),
			p(4, EAST), p(5, EAST, { goods = { passengers = true, cargo = true } }) }
		local ed = through({ stops = { stop(5, 1), stop(10, 1, { { station = 1, terminal = 4 } }), stop(6, 1) } })
		assert.are.same({ 5 }, flats(actions.alternatives(ed, l, "all")))
	end)

	it("says so when the stop's own direction isn't known; harbours and airports have none to respect", function()
		local l = { p(1, nil), p(2, EAST) }
		local r = actions.alternatives(through(), l, "same")
		assert.are.equal("no_direction", r.reason)
		assert.are.equal(0, #r.add)
		l[1].either_way = true
		assert.are.same({ 2 }, flats(actions.alternatives(through(), l, "same")))
	end)

	it("offers nothing when switched off, without a selected stop here, while moving, or with nothing to add", function()
		assert.is_nil(actions.alternatives(through(), list, nil))
		local none = through()
		none.selected = nil
		assert.is_nil(actions.alternatives(none, list, "all"))
		assert.is_nil(actions.alternatives(through({ selected = 1 }), list, "all"))
		assert.is_nil(actions.alternatives(through({ moving = 2 }), list, "all"))
		assert.is_nil(actions.alternatives(through(), { p(1, EAST) }, "all"))
		assert.is_nil(actions.alternatives(through(), { p(1, EAST), p(2, WEST) }, "same"))
	end)
end)

--- A fake CommonActionParams that records every call: { name, args... }.
local function recorder(line)
	local calls = {}
	local cp = { calls = calls, lineState = { old = function() return line end } }
	for _, name in ipairs({ "addStop", "changeMainTerminal", "moveStop", "selectAlternativeTerminal", "newLine",
		"switchMode", "removeStop" }) do
		cp[name] = function(...) calls[#calls + 1] = { name, ... } end
	end
	return cp
end

describe("actions.apply", function()
	local p = platform(20, 2, 3, 5)
	local d = { stationGroup = 20, stationIndex1 = 2, station = 505, terminalIndex1 = 3, flatStationTerminalIndex1 = 5 }

	it("inserts after stop 2 with addStop(d, 2)", function()
		local cp = recorder()
		actions.apply(cp, editor(2), p, { kind = "add", insert_after = 2 })
		assert.are.same({ { "addStop", d, 2 } }, cp.calls)
	end)

	it("appends with addStop(d, nil)", function()
		local cp = recorder()
		actions.apply(cp, editor(nil), p, { kind = "add" })
		assert.are.same(1, #cp.calls)
		assert.are.equal("addStop", cp.calls[1][1])
		assert.are.same(d, cp.calls[1][2])
		assert.is_nil(cp.calls[1][3])
	end)

	it("changes the main platform", function()
		local cp = recorder()
		actions.apply(cp, editor(1), p, { kind = "change_main", stop = 1 })
		assert.are.same({ { "changeMainTerminal", 1, 2, 3 } }, cp.calls)
	end)

	it("moves a stop and selects it again", function()
		local line = { entityAndRevision = { entity = 77 },
			path = { { stop = { stationGroup = 10, station1 = 1, terminal1 = 1, alternativeTerminals = {} } } } }
		local cp = recorder(line)
		actions.apply(cp, editor(1), p, { kind = "move", stop = 1 })
		assert.are.same({
			{ "moveStop", { line = 77, stopNumber = 1,
				station = { stationGroup = 10, stationIndex1 = 1, terminalIndex1 = 1 } }, d },
			{ "switchMode", { "SEGMENT", 1 } },
		}, cp.calls)
	end)

	it("adds and removes an alternative", function()
		local cp = recorder()
		actions.apply(cp, editor(1), p, { kind = "toggle_alt", stop = 1, add = true })
		actions.apply(cp, editor(1), p, { kind = "toggle_alt", stop = 1, add = false })
		assert.are.same({ { "selectAlternativeTerminal", 1, 2, 3, true }, { "selectAlternativeTerminal", 1, 2, 3, false } },
			cp.calls)
	end)

	it("starts a new line", function()
		local cp = recorder()
		actions.apply(cp, editor(nil), p, { kind = "new_line" })
		assert.are.same({ { "newLine", d, {} } }, cp.calls)
	end)

	it("removes a stop through the game's removeStop", function()
		local line = { entityAndRevision = { entity = 77 },
			path = { { stop = { stationGroup = 10, station1 = 1, terminal1 = 1, alternativeTerminals = {} } } } }
		local cp = recorder(line)
		actions.apply(cp, editor(1), p, { kind = "remove", stop = 1 })
		assert.are.same({ { "removeStop", { line = 77, stopNumber = 1,
			station = { stationGroup = 10, stationIndex1 = 1, terminalIndex1 = 1 } } } }, cp.calls)
	end)

	it("does nothing for none", function()
		local cp = recorder()
		actions.apply(cp, editor(1), p, { kind = "none", reason = "already" })
		assert.are.same({}, cp.calls)
	end)
end)

describe("actions.select", function()
	it("selects stop n with switchMode SEGMENT n", function()
		local cp = recorder()
		actions.select(cp, 3)
		assert.are.same({ { "switchMode", { "SEGMENT", 3 } } }, cp.calls)
	end)
end)

describe("actions.details", function()
	it("is the game's StationSelectionDetails of a platform", function()
		assert.are.same({ stationGroup = 20, stationIndex1 = 2, station = 505, terminalIndex1 = 3,
			flatStationTerminalIndex1 = 5 }, actions.details(platform(20, 2, 3, 5)))
	end)
end)
end)
