-- editor.snapshot / editor.stop_details: the line editor's state as plain data.

--- A fake CommonActionParams: mode, line state and the new-line flag, as the game's editor holds them.
local function fake_cp(mode, line, creating)
	local function ref(v) return { old = function() return v end } end
	return {
		getModeState = function() return mode end,
		lineState = ref(line),
		creatingNewLineState = ref(creating or false),
	}
end

local function stop(group, station1, terminal1, alts)
	return { stop = { stationGroup = group, station1 = station1, terminal1 = terminal1, alternativeTerminals = alts or {} } }
end

describe("editor.snapshot", function()
	local editor
	before_each(function()
		mock.reset()
		unload_mod()
		editor = load_mod("editor")
	end)

	it("reads the selected stop from SEGMENT n", function()
		local line = { path = { stop(10, 1, 1), stop(11, 1, 2) } }
		local ed = editor.snapshot(fake_cp({ "SEGMENT", 2 }, line))
		assert.are.equal("SEGMENT", ed.mode)
		assert.are.equal(2, ed.selected)
	end)

	it("has no selection in SEGMENT nil", function()
		local ed = editor.snapshot(fake_cp({ "SEGMENT", nil }, { path = { stop(10, 1, 1) } }))
		assert.is_nil(ed.selected)
	end)

	it("has no selection in MOVE_STOP", function()
		local ed = editor.snapshot(fake_cp({ "MOVE_STOP", { stopNumber = 1 } }, { path = { stop(10, 1, 1) } }))
		assert.are.equal("MOVE_STOP", ed.mode)
		assert.is_nil(ed.selected)
	end)

	it("reads the stop being moved in MOVE_STOP; none for a waypoint, a stale number or another mode", function()
		local line = { path = { stop(10, 1, 1), { waypoint = {} } } }
		assert.are.equal(1, editor.snapshot(fake_cp({ "MOVE_STOP", { stopNumber = 1 } }, line)).moving)
		assert.is_nil(editor.snapshot(fake_cp({ "MOVE_STOP", { stopNumber = 2 } }, line)).moving)
		assert.is_nil(editor.snapshot(fake_cp({ "MOVE_STOP", { stopNumber = 5 } }, line)).moving)
		assert.is_nil(editor.snapshot(fake_cp({ "MOVE_STOP" }, line)).moving)
		assert.is_nil(editor.snapshot(fake_cp({ "SEGMENT", 1 }, line)).moving)
	end)

	it("turns the path into 1-based stops, waypoints as false", function()
		local line = { path = {
			stop(10, 1, 2, { { station = 0, terminal = 3 } }),
			{ waypoint = {} },
		} }
		local ed = editor.snapshot(fake_cp({ "SEGMENT", nil }, line))
		assert.are.same({ group = 10, station = 1, terminal = 2, alts = { { station = 1, terminal = 4 } } }, ed.stops[1])
		assert.are.equal(false, ed.stops[2])
		assert.are.equal(2, #ed.stops)
	end)

	it("treats a selected stop past the end of the path as no selection", function()
		local ed = editor.snapshot(fake_cp({ "SEGMENT", 5 }, { path = { stop(10, 1, 1), stop(11, 1, 1) } }))
		assert.is_nil(ed.selected)
	end)

	it("treats a selected waypoint as no selection, so the next click appends at the end (user, 2026-12-01)", function()
		local ed = editor.snapshot(fake_cp({ "SEGMENT", 2 }, { path = { stop(10, 1, 1), { waypoint = {} } } }))
		assert.is_nil(ed.selected)
	end)

	it("has no stops and no line without a line state", function()
		local ed = editor.snapshot(fake_cp({ "MAIN", nil }, nil, true))
		assert.are.same({}, ed.stops)
		assert.is_nil(ed.line)
		assert.is_nil(ed.color)
		assert.is_nil(ed.carriers)
		assert.is_true(ed.creating)
		assert.are.equal("MAIN", ed.mode)
	end)

	it("reads the line entity and its colour from the COLOR component", function()
		mock.entity(77, { COLOR = { color = { x = 0.5, y = 0.25, z = 1 } } })
		local line = { entityAndRevision = { entity = 77 }, path = { stop(10, 1, 1) } }
		local ed = editor.snapshot(fake_cp({ "SEGMENT", nil }, line))
		assert.are.equal(77, ed.line)
		assert.are.same({ r = 0.5, g = 0.25, b = 1 }, ed.color)
	end)

	it("has no colour for a line not saved yet", function()
		local line = { entityAndRevision = { entity = -1 }, path = { stop(10, 1, 1) } }
		local ed = editor.snapshot(fake_cp({ "SEGMENT", nil }, line))
		assert.is_nil(ed.line)
		assert.is_nil(ed.color)
	end)

	it("copies the carrier filter; an empty filter means every carrier", function()
		local ed = editor.snapshot(fake_cp({ "SEGMENT", nil }, { path = {}, carrierFilter = { [0] = true } }))
		assert.are.same({ [0] = true }, ed.carriers)
		ed = editor.snapshot(fake_cp({ "SEGMENT", nil }, { path = {}, carrierFilter = {} }))
		assert.is_nil(ed.carriers)
	end)

	it("keeps a stop still being placed, without station or terminal", function()
		local ed = editor.snapshot(fake_cp({ "SEGMENT", nil }, { path = { stop(10, nil, nil) } }))
		assert.are.same({ group = 10, alts = {} }, ed.stops[1])
	end)
end)

describe("editor.stop_details", function()
	it("describes stop n as the game's MOVE_STOP details", function()
		mock.reset()
		unload_mod()
		local editor = load_mod("editor")
		local line = { entityAndRevision = { entity = 77 }, path = { stop(10, 1, 1), stop(11, 2, 3) } }
		local d = editor.stop_details(fake_cp({ "SEGMENT", 2 }, line), 2)
		assert.are.same({ line = 77, stopNumber = 2,
			station = { stationGroup = 11, stationIndex1 = 2, terminalIndex1 = 3 } }, d)
	end)
end)
