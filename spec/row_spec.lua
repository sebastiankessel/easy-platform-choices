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
		assert.are.same({ "1", "160m", "2", "160m", "3", "160m", "4", "160m", "+2 alt" }, out.texts)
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
		setup({ epc_all = 1, epc_goods = 2, epc_hide = 2, epc_size = 3, epc_symbols = 2 })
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
