-- buttons: row layout and when the buttons show (spec "When the buttons show"); settings.
describe("buttons.row_layout", function()
	local buttons
	before_each(function()
		mock.reset()
		unload_mod()
		buttons = load_mod("buttons")
	end)

	it("puts at most 6 buttons in a row, rows evenly filled (Review Focus 2)", function()
		assert.are.same({ rows = 1, per_row = 4 }, buttons.row_layout(4))
		assert.are.same({ rows = 1, per_row = 6 }, buttons.row_layout(6))
		assert.are.same({ rows = 2, per_row = 4 }, buttons.row_layout(7))
		assert.are.same({ rows = 2, per_row = 6 }, buttons.row_layout(12))
		assert.are.same({ rows = 0, per_row = 0 }, buttons.row_layout(0))
	end)

	it("shows in SEGMENT and while creating a line, not elsewhere", function()
		assert.is_true(buttons.shows({ "SEGMENT", 2 }, false))
		assert.is_true(buttons.shows({ "SEGMENT", nil }, false))
		assert.is_false(buttons.shows({ "SEGMENT", -1 }, false))
		assert.is_true(buttons.shows({ "MAIN" }, true))
		assert.is_false(buttons.shows({ "MAIN" }, false))
		assert.is_false(buttons.shows({ "SEND_TO_LINE" }, true))
		assert.is_false(buttons.shows({ "MOVE_STOP", 1 }, false))
		assert.is_false(buttons.shows(nil, false))
	end)

	it("writes the line as text for the debug log", function()
		local ed = { stops = { { group = 10, station = 1, terminal = 2, alts = { { station = 1, terminal = 3 } } }, false } }
		assert.are.equal("1:10/1/2+alt[1/3] 2:waypoint", buttons.path_text(ed))
	end)
end)

describe("settings", function()
	local settings
	before_each(function()
		mock.reset()
		unload_mod()
		settings = load_mod("settings")
	end)

	it("has Ctrl and Shift on and the debug log off by default, also when the params can't be read", function()
		mock.mod_params(false)
		assert.are.same({ ctrl = true, shift = true }, settings.modifiers())
		assert.is_false(settings.debug())
	end)

	it("reads the player's choices (1-based option index)", function()
		mock.mod_params({ kesso247_easy_platform_choices = { epc_ctrl = 2, epc_shift = 1, epc_debug = 2 } })
		assert.are.same({ ctrl = false, shift = true }, settings.modifiers())
		assert.is_true(settings.debug())
	end)
end)

describe("buttons.collapsed", function()
	local buttons
	before_each(function()
		mock.reset()
		unload_mod()
		buttons = load_mod("buttons")
	end)

	it("collapses far out and opens close in, with a band between so it doesn't flicker (Task 8)", function()
		local far, near = buttons.COLLAPSE_AT, buttons.EXPAND_AT
		assert.is_true(near < far)
		assert.is_true(buttons.collapsed(far + 1, false))
		assert.is_false(buttons.collapsed(far - 1, false))
		assert.is_true(buttons.collapsed(near + 1, true)) -- stays collapsed inside the band
		assert.is_false(buttons.collapsed(near - 1, true))
		assert.is_false(buttons.collapsed(nil, true)) -- no distance read yet: full buttons
	end)
end)

-- Final review, Important 1: a child recipe that throws leaves the game's UI standing (spec: anti-goal; Review
-- Focus 5)
describe("buttons child recipes", function()
	local fake_react = require("fake_react")
	local fake
	before_each(function()
		mock.reset()
		unload_mod()
		fake = fake_react.new()
		GAME_MODULES = {}
		GAME_MODULES["::/gui/main/react.lua"] = fake.react
		GAME_MODULES["::/gui/main/builtin.lua"] = {
			BoxLayout = function(t) t = t or {}; t.kind = "BoxLayout"; return t end,
			TextView = function() error("TextView changed") end,
			type = { Orientation = {} },
		}
		GAME_MODULES["::/gui/main/engine_react_util.tl"] = { useStepStateTimer = function() fake.hook("useStepStateTimer") end }
		load_mod("buttons").master(function() return { kind = "original" } end)
	end)

	local function count(text)
		local n = 0
		for _, line in ipairs(LOG) do if line:find(text, 1, true) then n = n + 1 end end
		return n
	end

	it("a platform button that throws renders an empty layout and logs once", function()
		local instance = fake.mount(fake.recipe("EpcPlatformButton"))
		local params = { p = { group = 1, flat = 1, station = 1, terminal = 1 }, cp = {}, b = { text = { 1, 1, 1, 1 } } }
		local node = instance.render(params)
		instance.render(params)
		assert.are.equal("BoxLayout", node.kind)
		assert.are.equal(0, #(node.children or {}))
		assert.are.equal(1, count("platform button failed"))
	end)

	it("a pill that throws renders an empty layout and logs once", function()
		local instance = fake.mount(fake.recipe("EpcPlatformPill"))
		local node = instance.render({ group = 1, pill = { tiles = { { number = 1 } }, count = 2 } })
		assert.are.equal("BoxLayout", node.kind)
		assert.are.equal(1, count("pill failed"))
	end)

	it("a gap that throws renders an empty layout", function()
		local node = fake.mount(fake.recipe("EpcGap")).render()
		assert.are.equal("BoxLayout", node.kind)
	end)
end)

-- Final review, Important 2: a station rebuilt while the editor is open
describe("buttons platform list", function()
	local buttons
	before_each(function()
		mock.reset()
		unload_mod()
		buttons = load_mod("buttons")
	end)

	it("keys the cached list on the station group's stations and their terminal counts", function()
		mock.station_group(100, { 101 })
		mock.station(101, 100, 1, { {}, {} }, { { 0 }, { 0 } })
		local before = buttons.structure_key(100)
		mock.station_group(100, { 102 })
		mock.station(102, 100, 1, { {}, {}, {} }, { { 0 }, { 0 }, { 0 } })
		assert.is_true(before ~= buttons.structure_key(100))
	end)

	it("re-reads a clicked platform, so a rebuilt station's new entity is used", function()
		mock.station_group(100, { 102 })
		mock.station(102, 100, 1, { {}, {} }, { { 0 }, { 0 } })
		local old = { group = 100, station = 1, terminal = 2, flat = 2, entity = 101 }
		local fresh = buttons.refresh(old, { stops = {} })
		assert.are.equal(102, fresh.entity)
		assert.is_nil(buttons.refresh({ group = 100, station = 1, terminal = 5, flat = 5, entity = 101 }, { stops = {} }))
	end)
end)
