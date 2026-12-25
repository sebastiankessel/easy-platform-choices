-- A station icon's row drawn end to end with the fake react: the platform buttons, "+n alt" and undo, and the settings
-- that change them. Nothing here checks pixels; that is docs/testing.md.
local fake_react = require("fake_react")

local OWN = "kesso247_easy_platform_choices"
local LINE, HERE = 77, 100

local fake, cp, sent, history, css

local function terminal(pax)
	return { passengersLoad = pax, passengersUnload = pax, cargoLoad = not pax, cargoUnload = not pax,
		cargoTransferSpeeds = { { length = 160 } } }
end

local function setup(params)
	mock.reset()
	unload_mod()
	mock.mod_params({ [OWN] = params or {} })
	fake, sent = fake_react.new(), {}
	local function part(kind) return function(t) t = t or {} t.kind = kind return t end end
	local by = { type = { Orientation = {}, ImageViewScaling = {} } }
	for _, kind in ipairs({ "BoxLayout", "TextView", "ImageView", "Button", "HudIconChildConfig" }) do by[kind] = part(kind) end
	by.Component = function(...) return part("Component")(select(select("#", ...), ...)) end
	local react_line = { entityAndRevision = { entity = LINE }, path = {
		{ stop = { stationGroup = 5, station1 = 1, terminal1 = 1, alternativeTerminals = {} } },
		{ stop = { stationGroup = HERE, station1 = 1, terminal1 = 1, alternativeTerminals = {} } } } }
	api.gui = { inputAction = { modifierOnlyActionIsActive = function() return false end } }
	api.type.StationTerminal = { new = function(s, t) return { station = s, terminal = t } end }
	api.cmd = { makeLineUpdateCmd = function(_e, c) return c end, sendCommand = function(c) sent[#sent + 1] = c end }
	GAME_MODULES = {}
	GAME_MODULES["::/gui/main/react.lua"] = fake.react
	GAME_MODULES["::/gui/main/builtin.lua"] = by
	GAME_MODULES["::/gui/main/styleutil.tl"] = { makeStyle = function(t) return t end }
	GAME_MODULES["::/gui/main/engine_react_util.tl"] = { useStepStateTimer = function() fake.hook("useStepStateTimer") end }
	GAME_MODULES["::/gui/line_vehicle_mgmt/line_util.tl"] = {
		convertDetails = function() return { station = { stationGroup = HERE } } end,
		getReactLineFromGameState = function() return react_line end,
		createLineComponentFromReactLine = function(_e, l) return l end,
	}
	css = {}
	GAME_MODULES["::/gui/main/stylesheetutil.lua"] = { makeAdder = function()
		return function(selector, t) css[selector:match("!([%w%-]+)$") or selector] = t end
	end }
	-- platforms 1, 2, 4 passengers; 3 cargo, which this line can't use
	mock.station_group(5, { 51 })
	mock.station(51, 5, 1, { terminal(true) }, { { 1 } })
	mock.station_group(HERE, { 101 })
	mock.station(101, HERE, 1, { terminal(true), terminal(true), terminal(false), terminal(true) },
		{ { 1 }, { 1 }, { 1 }, { 1 } })
	mock.entity(LINE, { LINE = { stops = { { stationGroup = HERE, station = 0, terminal = 0 } } } })
	cp = { modes = {}, lineState = { old = function() return react_line end },
		creatingNewLineState = { old = function() return false end }, getModeState = function() return { "SEGMENT", 2 } end,
		addStopHoveredStationRef = { set = function() end } }
	cp.switchMode = function(m) cp.modes[#cp.modes + 1] = m end
	cp.changeMainTerminal = function() end
	history = load_mod("history")
end

-- every part under `node`, own recipes rendered: {texts, images, classes, clicks = {tooltip -> onClick}}
local function collect(node, out)
	out = out or { texts = {}, images = {}, classes = {}, clicks = {} }
	if type(node) ~= "table" then return out end
	if node.recipe then
		local _i, made = fake.render_node(node)
		return collect(made, out)
	end
	if node.meta and node.meta.class then
		for c in node.meta.class:gmatch("[^, ]+") do out.classes[c] = true end
	end
	if node.kind == "TextView" then out.texts[#out.texts + 1] = node.text end
	if node.kind == "ImageView" then
		local name = node.path:match("epc_([%w_]+)%.tga")
		out.images[name] = (out.images[name] or 0) + 1
	end
	if node.kind == "Button" then out.clicks[#out.clicks + 1] = { tooltip = node.meta.tooltip, run = node.onClick } end
	collect(node.item, out)
	collect(node.content, out)
	collect(node.layout, out)
	for _, child in ipairs(node.children or {}) do collect(child, out) end
	return out
end

local function draw()
	local master = load_mod("buttons").master(function() return { kind = "original" } end)
	local out = collect(fake.mount(master).render({ entity = HERE, index = -1 }, cp))
	assert.are.same({}, LOG)
	-- every class of ours has a style
	load_mod("buttons.css")
	data()
	for c in pairs(out.classes) do
		if c:match("^epc%-") then assert.is_truthy(css[c], "no style for " .. c) end
	end
	return out
end

local function find(out, text)
	for _, c in ipairs(out.clicks) do
		if c.tooltip:find(text, 1, true) then return c end
	end
	return nil
end

describe("a station's row", function()
	it("has the platforms, their goods and lengths, and one button for the others as alternatives", function()
		setup()
		local out = draw()
		assert.are.same({ "1", "160m", "0", "2", "160m", "0", "3", "160m", "0", "4", "160m", "0", "+2 alt" }, out.texts)
		assert.are.equal(3, out.images.passenger)
		assert.are.equal(1, out.images.cargo)
		assert.are.equal(1, out.images.no_entry)
		assert.is_nil(out.images.check)
		assert.is_nil(out.images.undo)
		find(out, "epc_tip_all").run()
		assert.are.equal(1, #sent)
		assert.are.same({ { station = 0, terminal = 1 }, { station = 0, terminal = 3 } },
			sent[1].path[2].stop.alternativeTerminals)
		assert.are.same({}, LOG)
	end)

	it("follows the settings", function()
		setup({ epc_traffic = 1, epc_all = 1, epc_goods = 2, epc_hide = 2, epc_size = 3, epc_symbols = 2 })
		local out = draw()
		assert.are.same({ "1", "160m", "2", "160m", "4", "160m" }, out.texts)
		assert.is_nil(out.images.passenger)
		assert.are.equal(1, out.images.check)
		assert.is_truthy(out.classes["epc-btn-large"])
		assert.is_nil(out.classes["epc-btn-normal"])
		setup({ epc_size = 1 })
		assert.is_truthy(draw().classes["epc-btn-small"])
	end)

	it("shows undo after a click is applied, and takes the click back", function()
		setup()
		find(draw(), "epc_tip_move").run()
		mock.entity(LINE, { LINE = { stops = { { stationGroup = HERE, station = 0, terminal = 1 } } } })
		for _ = 1, 40 do history.tick() end
		local out = draw()
		assert.are.equal(1, out.images.undo)
		find(out, "epc_tip_undo").run()
		assert.are.equal(1, #sent)
		assert.are.same({ "SEGMENT", 2 }, cp.modes[#cp.modes])
		assert.are.same({}, LOG)
	end)

	it("shows no undo when switched off", function()
		setup({ epc_undo = 2 })
		find(draw(), "epc_tip_move").run()
		mock.entity(LINE, { LINE = { stops = {} } })
		for _ = 1, 40 do history.tick() end
		assert.is_nil(draw().images.undo)
	end)
end)

describe("the row's traffic and smart choice (v2.0)", function()
	-- line 78 stops at platform 1, 79 at 2 with 4 as an alternative, 80 and 81 at 2
	local function busy()
		local function other(id, name, terminal0, alts)
			mock.entity(id, { NAME = { name = name }, LINE = { stops = {
				{ stationGroup = HERE, station = 0, terminal = terminal0, alternativeTerminals = alts } } } })
		end
		other(78, "Red", 0)
		other(79, "Blue", 1, { { station = 0, terminal = 3 } })
		other(80, "Green", 1)
		other(81, "Amber", 1)
	end

	local function tooltip(out, text)
		local c = find(out, text)
		return c and c.tooltip
	end

	it("shows how many other lines use each platform, and names them", function()
		setup({ epc_all = 1 })
		busy()
		local out = draw()
		assert.are.same({ "1", "160m", "1", "2", "160m", "3", "3", "160m", "0", "4", "160m", "1" }, out.texts)
		assert.are.equal(4, out.images.line)
		_ = function(k) return k == "epc_tip_lines" and "lines: {list}" or k end
		assert.is_truthy(tooltip(draw(), " \nlines: \n- Amber\n- Blue\n- Green"))
		assert.is_truthy(tooltip(draw(), "lines: \n- Blue (alt)"))
		_ = function(k) return k end
	end)

	it("puts one star, on the platform with the fewest other lines that the line can use", function()
		setup()
		busy()
		local out = draw()
		assert.are.equal(1, out.images.star)
		assert.is_truthy(tooltip(out, "epc_tip_star"))
	end)

	it("draws none of it when switched off", function()
		setup({ epc_traffic = 1, epc_suggest = 2, epc_facing = 2, epc_return = 2 })
		busy()
		local out = draw()
		for _i, image in ipairs({ "line", "star", "warning", "return" }) do assert.is_nil(out.images[image]) end
	end)

	it("adds the way back in one update from the button at the last stop", function()
		setup()
		mock.station_group(6, { 61 })
		mock.station(61, 6, 1, { terminal(true) }, { { 1 } })
		local path = cp.lineState.old().path
		table.insert(path, 2, { stop = { stationGroup = 6, station1 = 1, terminal1 = 1, alternativeTerminals = {} } })
		local lu = GAME_MODULES["::/gui/line_vehicle_mgmt/line_util.tl"]
		local loaded = 0
		lu.makeNewStop = function(d) return { stop = { stationGroup = d.stationGroup, station1 = d.stationIndex1, terminal1 = d.terminalIndex1 } } end
		lu.autoLoadConfig = function() loaded = loaded + 1 end
		local said = {}
		cp.addFeedback = function(text) said[#said + 1] = text end
		local out = draw()
		assert.are.equal(1, out.images["return"])
		find(out, "epc_tip_return").run()
		assert.are.same({}, LOG)
		assert.are.equal(1, #sent)
		assert.are.equal(1, loaded)
		assert.are.equal(4, #sent[1].path)
		assert.are.equal(6, sent[1].path[4].stop.stationGroup)
		assert.are.same({ "epc_msg_return_same" }, said) -- a station with one platform
	end)

	describe("on a loop", function()
		local created, asked, said, done
		local function round()
			created, asked, said = {}, {}, {}
			local path = cp.lineState.old().path
			for g, p in pairs({ [5] = { 0, 0 }, [6] = { 0, 300 }, [HERE] = { 300, 300 } }) do
				local entity = g == HERE and 101 or g * 10 + 1
				if g == 6 then
					mock.station_group(6, { 61 })
					mock.station(61, 6, 1, { terminal(true) }, { { 1 } })
				end
				mock.state.components[entity].STATION.catchmentAreas = { { position = { x = p[1], y = p[2] } } }
			end
			table.insert(path, 2, { stop = { stationGroup = 6, station1 = 1, terminal1 = 1, alternativeTerminals = {},
				passThroughStopData = "as in stop 2" } })
			mock.entity(LINE, { NAME = { name = "Ring CW" }, COLOR = { color = { x = 1, y = 0, z = 0 } }, LINE = { stops = {
				{ stationGroup = 5, station = 0, terminal = 0 }, { stationGroup = 6, station = 0, terminal = 0 },
				{ stationGroup = HERE, station = 0, terminal = 0 } } } })
			local lu = GAME_MODULES["::/gui/line_vehicle_mgmt/line_util.tl"]
			lu.makeNewStop = function(d) return { stop = { stationGroup = d.stationGroup, station1 = d.stationIndex1, terminal1 = d.terminalIndex1 } } end
			lu.autoLoadConfig = function() end
			api.engine.util.getPlayer = function() return 9 end
			api.cmd.makeLineCreateCmd = function(name, color, player, c) return { name = name, color = color, player = player, line = c } end
			api.cmd.sendCommand = function(c, f) created[#created + 1], done = c, f end
			cp.addFeedback = function(text, mode, dialog)
				if mode == "Question" then asked[#asked + 1] = { text = text, dialog = dialog } else said[#said + 1] = text end
			end
		end

		it("offers the opposite loop instead of the way back, and creates it only after a yes", function()
			setup()
			round()
			local out = draw()
			assert.is_nil(out.images["return"])
			assert.are.equal(1, out.images.loop_ccw)
			assert.are.equal("+ epc_loop_ccw", out.texts[#out.texts])
			find(out, "epc_tip_opposite").run()
			assert.are.same({}, LOG)
			assert.are.equal(1, #asked)
			assert.are.equal(0, #created)
			asked[1].dialog.onAccept()
			asked[1].dialog.onAccept() -- a second click on yes
			assert.are.same({}, LOG)
			assert.are.equal(1, #created)
			assert.are.equal(0, #sent) -- the line itself isn't touched
			assert.are.equal("Ring epc_loop_ccw", created[1].name)
			assert.are.equal(9, created[1].player)
			local groups = {}
			for i, via in ipairs(created[1].line.path) do groups[i] = via.stop.stationGroup end
			assert.are.same({ 5, HERE, 6 }, groups)
			assert.are.equal("as in stop 2", created[1].line.path[3].stop.passThroughStopData)
			done(nil, true)
			assert.are.same({ "epc_msg_opposite" }, said)
		end)

		it("creates nothing when a station was rebuilt before the yes", function()
			setup()
			round()
			find(draw(), "epc_tip_opposite").run()
			mock.station_group(6, {})
			asked[1].dialog.onAccept()
			assert.are.equal(0, #created)
			assert.are.same({ "epc_err_opposite" }, said)
		end)

		it("offers neither when the opposite line exists or the setting is off", function()
			setup()
			round()
			mock.entity(78, { NAME = { name = "Ring CCW" }, LINE = { stops = { { stationGroup = 6, station = 0, terminal = 0 },
				{ stationGroup = 5, station = 0, terminal = 0 }, { stationGroup = HERE, station = 0, terminal = 0 } } } })
			local out = draw()
			assert.is_nil(out.images.loop_ccw)
			assert.is_nil(out.images["return"])
			setup({ epc_return = 2 })
			round()
			assert.is_nil(draw().images.loop_ccw)
		end)
	end)

	it("offers no way back for a line of two stops", function()
		setup()
		assert.is_nil(draw().images["return"])
	end)
end)

describe("buttons.plan with another button size", function()
	it("keeps large rows apart that normal ones would fit beside", function()
		setup()
		local buttons = load_mod("buttons")
		local entries = {}
		for i, x in ipairs({ 100, 280 }) do
			entries[i] = { ikey = "i" .. i, key = "k" .. i, flat = i, group = 1, x = x, y = 100, kind = "icon" }
		end
		local function rows(scale)
			local n = 0
			for _ in pairs(buttons.plan(entries, nil, scale).rows) do n = n + 1 end
			return n
		end
		assert.are.equal(2, rows(1))
		assert.are.equal(1, rows(buttons.SCALE.large))
	end)
end)
