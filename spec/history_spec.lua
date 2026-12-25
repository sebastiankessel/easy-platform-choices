-- history and line: the undo button, and adding many alternatives with one update of the line.

local LINE = 77

-- a game line as api.engine.getComponent gives it: stops {group, station0, terminal0, alts}
local function component(...)
	local stops = {}
	for i, s in ipairs({ ... }) do
		stops[i] = { stationGroup = s[1], station = s[2], terminal = s[3], alternativeTerminals = s[4] or {},
			minWaitingTime = 0, maxWaitingTime = 60, maxAdditionalWaitingTime = 60, loadMode = 0, waypoints = {},
			stopConfig = { load = { true, false }, maxLoad = { 1, 1 }, forceUnload = false } }
	end
	return { stops = stops, customFilters = false }
end

local history, line, sent

local function set(c) mock.entity(LINE, { LINE = c }) end
local function ticks(n, busy) for _ = 1, n do history.tick(busy) end end

local function setup()
	mock.reset()
	unload_mod()
	sent = {}
	api.type.StationTerminal = { new = function(s, t) return { station = s, terminal = t } end }
	api.cmd = {
		makeLineUpdateCmd = function(entity, c) return { entity = entity, component = c } end,
		sendCommand = function(cmd) sent[#sent + 1] = cmd end,
	}
	GAME_MODULES = {}
	-- the game's conversions, for lines without waypoints
	GAME_MODULES["::/gui/line_vehicle_mgmt/line_util.tl"] = {
		getReactLineFromGameState = function(entity)
			local path = {}
			for i, s in ipairs(mock.state.components[entity].LINE.stops) do
				path[i] = { stop = { stationGroup = s.stationGroup, station1 = s.station + 1, terminal1 = s.terminal + 1,
					alternativeTerminals = s.alternativeTerminals } }
			end
			return { path = path }
		end,
		createLineComponentFromReactLine = function(_entity, react_line)
			local stops = {}
			for i, v in ipairs(react_line.path) do
				local s = v.stop
				stops[i] = { s.stationGroup, s.station1 - 1, s.terminal1 - 1, s.alternativeTerminals }
			end
			return component(table.unpack(stops))
		end,
	}
	line = load_mod("line")
	history = load_mod("history")
	set(component({ 10, 0, 0 }, { 20, 0, 1, { { station = 0, terminal = 2 } } }))
end

describe("line.add_alternatives", function()
	before_each(setup)

	it("adds all platforms in one command and keeps the alternatives there are", function()
		line.add_alternatives(LINE, 2, { { station = 1, terminal = 1 }, { station = 2, terminal = 4 } })
		assert.are.equal(1, #sent)
		assert.are.equal(LINE, sent[1].entity)
		assert.are.same({ { station = 0, terminal = 2 }, { station = 0, terminal = 0 }, { station = 1, terminal = 3 } },
			sent[1].component.stops[2].alternativeTerminals)
		assert.are.equal(0, #mock.state.components[LINE].LINE.stops[1].alternativeTerminals)
	end)
end)

describe("history", function()
	before_each(setup)

	it("offers an undo once the click is applied and puts the line back as it was", function()
		local before = line.fingerprint(LINE)
		history.push(LINE, { group = 20, flat = 2, selected = 2 })
		assert.is_nil(history.top(LINE))
		set(component({ 10, 0, 0 }))
		ticks(40)
		assert.are.equal(20, history.top(LINE).at.group)
		assert.is_nil(history.top(LINE + 1))
		local e = history.undo(LINE)
		assert.are.equal(2, e.at.selected)
		assert.are.equal(1, #sent)
		set(sent[1].component)
		assert.are.equal(before, line.fingerprint(LINE))
		assert.is_nil(history.top(LINE))
	end)

	it("waits while a click still has edits to make", function()
		history.push(LINE, {})
		set(component({ 10, 0, 1 }))
		ticks(60, true)
		assert.is_nil(history.top(LINE))
		set(component({ 10, 0, 1, { { station = 0, terminal = 0 } } }))
		ticks(40)
		assert.is_truthy(history.top(LINE))
	end)

	it("offers nothing, and changes nothing, once the line was changed elsewhere", function()
		history.push(LINE, {})
		set(component({ 10, 0, 0 }))
		ticks(40)
		local c = component({ 10, 0, 0 })
		c.stops[1].stopConfig.load[2] = true -- the cargo filter, in the game's window
		set(c)
		assert.is_nil(history.top(LINE))
		local e, reason = history.undo(LINE)
		assert.is_nil(e)
		assert.are.equal("changed", reason)
		assert.are.equal(0, #sent)
	end)

	it("takes back several clicks, the last one first", function()
		local texts = {}
		for i = 1, 3 do
			texts[i] = line.fingerprint(LINE)
			history.push(LINE, { flat = i })
			set(component({ 10, 0, i }))
			if i ~= 2 then ticks(40) end -- the third click comes before the second one settled
		end
		for i = 3, 1, -1 do
			assert.are.equal(i, history.top(LINE).at.flat)
			assert.is_truthy(history.undo(LINE))
			local _e, reason = history.undo(LINE) -- a double click, before the game applied the first
			assert.are.equal("wait", reason)
			set(sent[#sent].component)
			assert.are.equal(texts[i], line.fingerprint(LINE))
			ticks(40)
		end
		assert.is_nil(history.top(LINE))
	end)

	it("forgets a click the game refused, a line that is gone, and other lines' clicks", function()
		history.push(LINE, {})
		ticks(history.GIVE_UP + 10)
		local _e, reason = history.undo(LINE)
		assert.are.equal("none", reason)
		history.push(LINE, {})
		mock.remove(LINE)
		ticks(10)
		assert.is_nil(history.top(LINE))
		set(component({ 10, 0, 0 }))
		history.push(LINE, {})
		mock.entity(78, { LINE = component({ 10, 0, 0 }) })
		history.push(78, {})
		set(component({ 10, 0, 1 }))
		ticks(40)
		assert.is_nil(history.top(LINE))
	end)

	it("keeps the last 10 clicks and bumps the version when the button may change", function()
		local v = history.version()
		for i = 1, 13 do
			history.push(LINE, { flat = i })
			set(component({ 10, 0, i }))
			ticks(40)
		end
		assert.is_true(history.version() > v)
		local n = 0
		while history.undo(LINE) do
			set(sent[#sent].component)
			ticks(40)
			n = n + 1
		end
		assert.are.equal(10, n)
	end)
end)
