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

	it("shows in SEGMENT, while creating a line and while moving a stop, not elsewhere", function()
		assert.is_true(buttons.shows({ "SEGMENT", 2 }, false))
		assert.is_true(buttons.shows({ "SEGMENT", nil }, false))
		assert.is_false(buttons.shows({ "SEGMENT", -1 }, false))
		assert.is_true(buttons.shows({ "MAIN" }, true))
		assert.is_false(buttons.shows({ "MAIN" }, false))
		assert.is_false(buttons.shows({ "SEND_TO_LINE" }, true))
		assert.is_true(buttons.shows({ "MOVE_STOP", { stopNumber = 1 } }, false, 1))
		assert.is_false(buttons.shows({ "MOVE_STOP", { stopNumber = 2 } }, false, nil)) -- a waypoint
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
		assert.are.same({ ctrl = true, shift = true, before = true }, settings.modifiers())
		assert.is_false(settings.debug())
	end)

	it("reads the player's choices (1-based option index)", function()
		mock.mod_params({ kesso247_easy_platform_choices = { epc_ctrl = 2, epc_shift = 1, epc_debug = 2 } })
		assert.are.same({ ctrl = false, shift = true, before = true }, settings.modifiers())
		assert.is_true(settings.debug())
	end)

	it("reads the side trains keep to on two-way tracks, right-hand by default", function()
		mock.mod_params(false)
		assert.are.equal("right", settings.track_side())
		settings.reset()
		mock.mod_params({ kesso247_easy_platform_choices = { epc_track_side = 1 } })
		assert.is_nil(settings.track_side())
		settings.reset()
		mock.mod_params({ kesso247_easy_platform_choices = { epc_track_side = 2 } })
		assert.are.equal("right", settings.track_side())
		settings.reset()
		mock.mod_params({ kesso247_easy_platform_choices = { epc_track_side = 3 } })
		assert.are.equal("left", settings.track_side())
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

-- v1.1: zoomed in, buttons overlapped each other and the game's markers, and kept moving
describe("buttons.plan", function()
	local buttons
	before_each(function()
		mock.reset()
		unload_mod()
		buttons = load_mod("buttons")
	end)

	local function icon(ikey, flat, x, y, extra)
		local e = { ikey = ikey, key = "100:" .. flat, flat = flat, group = 100, x = x, y = y, kind = "icon" }
		for k, v in pairs(extra or {}) do e[k] = v end
		return e
	end

	local function hosts(plan)
		local n = 0
		for _ in pairs(plan.rows) do n = n + 1 end
		return n
	end

	-- the screen boxes of the rows, as buttons.plan places them
	local function boxes(plan, entries)
		local at, out = {}, {}
		for _, e in ipairs(entries) do at[e.ikey] = e end
		for host, row in pairs(plan.rows) do
			local e, l = at[host], buttons.row_layout(#row)
			local half, bottom = l.per_row * buttons.BUTTON_W / 2, (e.iy or e.y) - buttons.ICON_H
			out[#out + 1] = { (e.ix or e.x) - half, bottom - l.rows * buttons.ROW_H, (e.ix or e.x) + half, bottom }
		end
		return out
	end

	it("draws one row for icons close on screen, one button per platform, by platform number, on the top icon", function()
		local plan = buttons.plan({ icon("a", 2, 160, 100), icon("b", 1, 100, 110), icon("c", 3, 220, 90) })
		assert.are.equal(1, hosts(plan))
		assert.are.equal("a", plan.host_of.b) -- near the top, in the middle
		assert.are.same({ "100:1", "100:2", "100:3" }, plan.rows.a)
		plan = buttons.plan({ icon("a", 2, 160, 200), icon("b", 1, 100, 110), icon("c", 3, 220, 90) })
		assert.are.equal("c", plan.host_of.b) -- clearly the top one
	end)

	it("gives a platform with several icons in one cluster a single button", function()
		local plan = buttons.plan({ icon("a", 1, 100, 100), icon("b", 1, 120, 100), icon("c", 2, 170, 100) })
		assert.are.same({ "100:1", "100:2" }, plan.rows[plan.host_of.a])
	end)

	it("keeps far apart icons, other stations and harbours on rows of their own", function()
		local plan = buttons.plan({
			icon("a", 1, 100, 100), icon("b", 2, 900, 100), -- far apart
			icon("c", 1, 100, 110, { group = 200, key = "200:1" }), -- another station
			icon("d", 3, 120, 400, { solo = true }), -- a harbour
		})
		assert.are.equal(4, hosts(plan))
	end)

	it("joins rows of one station that would overlap (run 1: a busy rail station drew rows over each other)", function()
		-- the station of the screenshot: platforms 1-4 with icons at two places, 150 apart
		local entries = {
			icon("a1", 1, 100, 300), icon("a2", 2, 170, 300), icon("a3", 3, 240, 300), icon("a4", 4, 310, 300),
			icon("b1", 1, 460, 310), icon("b2", 2, 530, 310), icon("b3", 3, 600, 310), icon("b4", 4, 670, 310),
		}
		local plan = buttons.plan(entries)
		local list = boxes(plan, entries)
		for i = 1, #list do
			for j = i + 1, #list do
				local A, B = list[i], list[j]
				assert.is_false(A[1] < B[3] and B[1] < A[3] and A[2] < B[4] and B[2] < A[4], "rows overlap")
			end
		end
		assert.are.equal(1, hosts(plan))
		assert.are.same({ "100:1", "100:2", "100:3", "100:4" }, plan.rows[plan.host_of.a1])
	end)

	it("doesn't change while the icons move a little", function()
		local plan = buttons.plan({ icon("a", 1, 100, 100), icon("b", 2, 180, 100), icon("c", 3, 260, 100) })
		local text = buttons.plan_text(plan)
		for step = 1, 20 do
			local d = (step % 2 == 0) and 6 or -6
			plan = buttons.plan({ icon("a", 1, 100 + d, 100 - d), icon("b", 2, 180 - d, 100 + d), icon("c", 3, 260 + d, 100) }, plan)
			assert.are.equal(text, buttons.plan_text(plan))
		end
	end)

	it("keeps a shared row until the rows are clearly apart (no flicker at the edge)", function()
		local function at(x, plan) return buttons.plan({ icon("a", 1, 100, 100), icon("b", 2, x, 100) }, plan) end
		local plan = at(180)
		assert.are.equal(1, hosts(plan))
		plan = at(290, plan) -- rows 110 apart: below ROW_STAY, still one
		assert.are.equal(1, hosts(plan))
		plan = at(340, plan)
		assert.are.equal(2, hosts(plan))
		plan = at(290, plan) -- above ROW_GAP: stays two
		assert.are.equal(2, hosts(plan))
		plan = at(200, plan) -- rows 20 apart: one again
		assert.are.equal(1, hosts(plan))
	end)

	it("keeps the icon that draws the row while it stays in the cluster", function()
		local plan = buttons.plan({ icon("a", 1, 100, 100), icon("b", 2, 160, 140), icon("c", 3, 220, 120) })
		assert.are.equal("a", plan.host_of.b)
		plan = buttons.plan({ icon("a", 1, 100, 140), icon("b", 2, 160, 110), icon("c", 3, 220, 100) }, plan)
		assert.are.equal("a", plan.host_of.b)
	end)

	it("uses the street thresholds for stopping points", function()
		local plan = buttons.plan({ icon("a", 1, 100, 100, { kind = "street", ix = 0, iy = 0 }),
			icon("b", 2, 230, 100, { kind = "street", ix = 0, iy = 500 }) })
		assert.are.equal(1, hosts(plan))
	end)

	it("plans nothing when no icon is on screen", function()
		assert.are.same({ host_of = {}, rows = {} }, buttons.plan({}))
	end)
end)

describe("buttons.plan, mixed stations", function()
	local buttons
	before_each(function()
		mock.reset()
		unload_mod()
		buttons = load_mod("buttons")
	end)

	it("puts a bus stop beside a train platform in the same row, compared by their icon boxes", function()
		local plan = buttons.plan({
			{ ikey = "a", key = "100:1", flat = 1, group = 100, x = 100, y = 100, kind = "icon" },
			{ ikey = "b", key = "100:2", flat = 2, group = 100, x = 900, y = 700, ix = 150, iy = 100, kind = "street" },
		})
		assert.are.equal(plan.host_of.a, plan.host_of.b)
		assert.are.same({ "100:1", "100:2" }, plan.rows[plan.host_of.a])
	end)
end)
