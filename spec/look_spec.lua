-- look.button: how a platform button looks (spec: three looks, user's choice "C", 2026-12-01).

local GREY = { 0.31, 0.35, 0.39, 0.94 }
local PLATE = { 0.14, 0.19, 0.26, 1 }
local WHITE = { 1, 1, 1, 1 }
local DARK = { 0.08, 0.08, 0.08, 1 }
local TEAL = { 0.05, 0.43, 0.36, 1 }

-- stops: 1 and 3 at group 10 platform 1/1 (with alternative 1/2 on stop 1), 2 a waypoint, 4 at group 20 (1/1)
local function editor(extra)
	local ed = {
		mode = "SEGMENT",
		creating = false,
		line = 77,
		color = { r = 0.8, g = 0.1, b = 0.1 },
		stops = {
			{ group = 10, station = 1, terminal = 1, alts = { { station = 1, terminal = 2 } } },
			false,
			{ group = 10, station = 1, terminal = 1, alts = {} },
			{ group = 20, station = 1, terminal = 1, alts = {} },
		},
	}
	for k, v in pairs(extra or {}) do ed[k] = v end
	return ed
end

local function platform(group, station, terminal, flat, extra)
	local p = { group = group, station = station, terminal = terminal, flat = flat, entity = 500 + flat, usable = true,
		arrow = "none" }
	for k, v in pairs(extra or {}) do p[k] = v end
	return p
end

describe("look.button", function()
	local look
	before_each(function()
		mock.reset()
		unload_mod()
		look = load_mod("look")
	end)

	it("an unused platform is neutral grey with white text", function()
		local b = look.button(editor(), platform(10, 1, 3, 3))
		assert.are.equal("free", b.state)
		assert.are.same(GREY, b.fill)
		assert.are.same(WHITE, b.text)
		assert.is_nil(b.ring)
		assert.is_nil(b.mark)
		assert.is_nil(b.badge)
		assert.is_nil(b.select_stop)
	end)

	it("a stop's platform is filled with the line colour", function()
		local b = look.button(editor(), platform(20, 1, 1, 1))
		assert.are.equal("main", b.state)
		assert.are.same({ 0.8, 0.1, 0.1, 1 }, b.fill)
		assert.are.same(WHITE, b.text)
		assert.are.equal("4", b.badge)
		assert.are.equal(4, b.select_stop)
	end)

	it("a platform used by two stops shows both numbers and selects the first (Review Focus 1)", function()
		local b = look.button(editor(), platform(10, 1, 1, 1))
		assert.are.equal("main", b.state)
		assert.are.equal("3·7", look.button(editor({ stops = (function()
			local s = {}
			for i = 1, 7 do s[i] = false end
			s[3] = { group = 10, station = 1, terminal = 1, alts = {} }
			s[7] = { group = 10, station = 1, terminal = 1, alts = {} }
			return s
		end)() }), platform(10, 1, 1, 1)).badge)
		assert.are.equal("1·3", b.badge)
		assert.are.equal(1, b.select_stop)
	end)

	it("an alternative is a dark plate with a ring in the line colour and 'alt'", function()
		local b = look.button(editor(), platform(10, 1, 2, 2))
		assert.are.equal("alt", b.state)
		assert.are.same(PLATE, b.fill)
		assert.are.same({ 0.8, 0.1, 0.1, 1 }, b.ring)
		assert.are.same(WHITE, b.text)
		assert.are.equal("alt", b.mark)
		assert.are.equal("1", b.badge)
		assert.are.equal(1, b.select_stop)
	end)

	it("a platform that is both a main and an alternative counts as main", function()
		local ed = editor()
		ed.stops[4] = { group = 10, station = 1, terminal = 2, alts = {} }
		local b = look.button(ed, platform(10, 1, 2, 2))
		assert.are.equal("main", b.state)
		assert.are.equal("4", b.badge)
	end)

	it("has no mark for the selected stop", function()
		local a = look.button(editor({ selected = 4 }), platform(20, 1, 1, 1))
		local b = look.button(editor({ selected = nil }), platform(20, 1, 1, 1))
		a.tooltip_key, b.tooltip_key, a.tooltip, b.tooltip = nil, nil, nil, nil -- what a click does depends on the selection; the look doesn't
		assert.are.same(a, b)
	end)

	it("uses dark text on a light line colour", function()
		local b = look.button(editor({ color = { r = 0.9, g = 0.9, b = 0.3 } }), platform(20, 1, 1, 1))
		assert.are.same(DARK, b.text)
	end)

	it("on a dark line colour, outlines an alternative in a lighter shade of it (R10)", function()
		local dark = { r = 0.05, g = 0.05, b = 0.05 }
		local light = { 0.05 + 0.95 * 0.8, 0.05 + 0.95 * 0.8, 0.05 + 0.95 * 0.8, 1 }
		local alt = look.button(editor({ color = dark }), platform(10, 1, 2, 2))
		local main = look.button(editor({ color = dark }), platform(20, 1, 1, 1))
		for i = 1, 4 do
			assert.is_true(math.abs(alt.ring[i] - light[i]) < 1e-9)
		end
		assert.are.same({ 0.05, 0.05, 0.05, 1 }, main.fill)
		assert.is_nil(main.ring) -- a dark fill on the dark map is fine (user)
		assert.are.equal("main", main.state)
		assert.is_nil(main.mark)
		assert.is_nil(look.button(editor(), platform(20, 1, 1, 1)).ring) -- a bright line colour needs none
	end)

	it("uses teal for a line not saved yet", function()
		local ed = editor()
		ed.color = nil
		local b = look.button(ed, platform(20, 1, 1, 1))
		assert.are.same(TEAL, b.fill)
	end)

	it("keeps an unusable stop's platform main, with the reason as tooltip", function()
		local b = look.button(editor(), platform(20, 1, 1, 1, { usable = false, reason = "too_short" }))
		assert.are.equal("main", b.state)
		assert.is_false(b.usable)
		assert.are.equal("epc_tip_too_short", b.tooltip_key)
	end)

	it("dims an unusable platform, in every state, and the key changes with it (user, 2026-12-01)", function()
		local ok = look.button(editor(), platform(20, 1, 1, 1))
		local b = look.button(editor(), platform(20, 1, 1, 1, { usable = false, reason = "too_short" }))
		assert.is_true(b.dim)
		assert.is_nil(ok.dim)
		assert.are.same({ 0.8, 0.1, 0.1, 0.6 }, b.fill)
		assert.are.same({ 1, 1, 1, 0.7 }, b.text)
		assert.is_true(ok.key ~= b.key)
		local alt = look.button(editor(), platform(10, 1, 2, 2, { usable = false, reason = "cargo" }))
		assert.are.same({ 0.8, 0.1, 0.1, 0.6 }, alt.ring)
		local free = look.button(editor(), platform(10, 1, 3, 3, { usable = false, reason = "cargo" }))
		assert.is_true(free.dim)
		assert.is_true(math.abs(free.fill[4] - 0.94 * 0.6) < 1e-9)
	end)

	it("an unusable free platform keeps the grey look and says why", function()
		local b = look.button(editor(), platform(10, 1, 3, 3, { usable = false, reason = "cargo" }))
		assert.are.equal("free", b.state)
		assert.is_false(b.usable)
		assert.are.equal("epc_tip_cargo", b.tooltip_key)
	end)

	it("tooltips say what a plain click does", function()
		assert.are.equal("epc_tip_add", look.button(editor(), platform(30, 1, 1, 1)).tooltip_key)
		assert.are.equal("epc_tip_insert", look.button(editor({ selected = 1 }), platform(30, 1, 1, 1)).tooltip_key)
		assert.are.equal("epc_tip_move", look.button(editor({ selected = 1 }), platform(10, 1, 3, 3)).tooltip_key)
		assert.are.equal("epc_tip_remove", look.button(editor({ selected = 1 }), platform(10, 1, 1, 1)).tooltip_key)
		assert.are.equal("epc_tip_new_line", look.button(editor({ stops = {}, creating = true }),
			platform(30, 1, 1, 1)).tooltip_key)
	end)

	it("lists what a click, a Shift+click and a Ctrl+click do, one line each (user, 2026-12-01)", function()
		local b = look.button(editor({ selected = 4 }), platform(10, 1, 3, 3), { ctrl = true, shift = true, before = false })
		assert.are.same({
			{ label = "epc_tip_click", text = "epc_tip_insert" },
			{ label = "epc_tip_shift", text = "epc_tip_shift_move" },
			{ label = "epc_tip_ctrl", text = "epc_tip_other_station", stop = 4, group = 20 }, -- R5
		}, b.tooltip)
		local alt = look.button(editor({ selected = 1 }), platform(10, 1, 2, 2), {})
		assert.are.same({ label = "epc_tip_ctrl", text = "epc_tip_alt_remove", stop = 1 }, alt.tooltip[3])
		local free = look.button(editor({ selected = 1 }), platform(10, 1, 3, 3), {})
		assert.are.same({ label = "epc_tip_ctrl", text = "epc_tip_alt_add", stop = 1 }, free.tooltip[3])
	end)

	it("leaves out switched-off modifiers, and Shift when no stop is selected", function()
		local b = look.button(editor({ selected = 4 }), platform(10, 1, 3, 3),
			{ ctrl = false, shift = false, before = false })
		assert.are.equal(1, #b.tooltip)
		local none = look.button(editor(), platform(10, 1, 3, 3), { before = false })
		assert.are.equal("epc_tip_click", none.tooltip[1].label)
		assert.are.equal("epc_tip_ctrl", none.tooltip[2].label)
		assert.are.equal(2, #none.tooltip)
	end)

	it("only says what a click does while the game moves a stop: the modifiers change nothing", function()
		local b = look.button(editor({ mode = "MOVE_STOP", moving = 1 }), platform(30, 1, 1, 1), {})
		assert.are.same({ { label = "epc_tip_click", text = "epc_tip_shift_move" } }, b.tooltip)
	end)

	it("says before which stop a Ctrl+Shift+click adds one", function()
		local b = look.button(editor({ selected = 4 }), platform(30, 1, 1, 1), {})
		assert.are.same({ label = "epc_tip_ctrl_shift", text = "epc_tip_before", stop = 4 }, b.tooltip[#b.tooltip])
	end)

	it("in colour-blind mode marks a stop's platform with a check and outlines alternatives in white", function()
		local main = look.button(editor(), platform(20, 1, 1, 1), {}, true)
		assert.are.equal("check", main.symbol)
		local alt = look.button(editor(), platform(10, 1, 2, 2), {}, true)
		assert.is_nil(alt.symbol)
		assert.are.same(WHITE, alt.ring)
		local free = look.button(editor(), platform(30, 1, 1, 1), {}, true)
		assert.is_nil(free.symbol)
		local plain = look.button(editor(), platform(20, 1, 1, 1), {})
		assert.is_nil(plain.symbol)
		assert.is_true(main.key ~= plain.key)
		local pill = look.pill(editor(), { platform(20, 1, 1, 1), platform(20, 1, 2, 2) }, true)
		assert.are.same(WHITE, pill.tiles[1].fill)
		assert.are.same(DARK, pill.tiles[1].text)
		assert.are.same(GREY, pill.tiles[2].fill)
	end)

	it("hides unusable platforms only when asked, never one the line uses or the undo button's", function()
		local bad = { usable = false, reason = "cargo" }
		local list = { platform(10, 1, 1, 1, bad), platform(10, 1, 2, 2, bad), platform(10, 1, 3, 3, bad),
			platform(10, 1, 4, 4, bad), platform(10, 1, 5, 5) }
		local function flats(l)
			local out = {}
			for i, p in ipairs(l) do out[i] = p.flat end
			return out
		end
		assert.are.same({ 1, 2, 3, 4, 5 }, flats(look.visible(editor(), list, false)))
		assert.are.same({ 1, 2, 5 }, flats(look.visible(editor(), list, true)))
		assert.are.same({ 1, 2, 4, 5 }, flats(look.visible(editor(), list, true, 4)))
	end)

	it("names the stop a click removes", function()
		local b = look.button(editor({ selected = 1 }), platform(10, 1, 1, 1), {})
		assert.are.same({ label = "epc_tip_click", text = "epc_tip_remove", stop = 1 }, b.tooltip[1])
	end)

	it("puts why a platform can't be used first, without a label", function()
		local b = look.button(editor(), platform(10, 1, 3, 3, { usable = false, reason = "cargo" }), {})
		assert.are.same({ text = "epc_tip_cargo" }, b.tooltip[1])
	end)

	it("gives a key that changes with the look, for meta.localKey", function()
		local a = look.button(editor(), platform(20, 1, 1, 1))
		local b = look.button(editor({ color = { r = 0.1, g = 0.1, b = 0.8 } }), platform(20, 1, 1, 1))
		local c = look.button(editor(), platform(30, 1, 1, 1))
		assert.is_true(a.key ~= b.key)
		assert.is_true(a.key ~= c.key)
		assert.are.equal(a.key, look.button(editor(), platform(20, 1, 1, 1)).key)
	end)
end)

describe("look.pill", function()
	local look
	before_each(function()
		mock.reset()
		unload_mod()
		look = load_mod("look")
	end)

	it("knows the count and whether the line uses any platform (Task 8)", function()
		assert.is_true(look.pill(editor(), { platform(10, 1, 3, 3), platform(10, 1, 2, 2) }).used) -- an alternative
		local free = look.pill(editor(), { platform(30, 1, 1, 1), platform(30, 1, 2, 2) })
		assert.are.equal(2, free.count)
		assert.is_false(free.used)
	end)

	it("is a folded copy of the row: one numbered mini button per platform, in the button's own look (R4)", function()
		local p = look.pill(editor(), { platform(20, 1, 1, 1), platform(10, 1, 2, 2), platform(10, 1, 3, 3),
			platform(10, 1, 4, 4, { usable = false, reason = "cargo" }) })
		assert.are.equal(4, #p.tiles)
		assert.are.same({ 1, 2, 3, 4 }, { p.tiles[1].number, p.tiles[2].number, p.tiles[3].number, p.tiles[4].number })
		assert.are.same({ 0.8, 0.1, 0.1, 1 }, p.tiles[1].fill) -- stop 4's platform
		assert.is_nil(p.tiles[1].ring)
		assert.are.same(PLATE, p.tiles[2].fill) -- an alternative of stop 1
		assert.are.same({ 0.8, 0.1, 0.1, 1 }, p.tiles[2].ring)
		assert.are.same(GREY, p.tiles[3].fill) -- unused
		assert.is_true(p.tiles[4].dim) -- the line can't use it
		assert.is_nil(p.more)
	end)

	it("shows at most 8 tiles and says how many more", function()
		local list = {}
		for i = 1, 11 do list[i] = platform(30, 1, i, i) end
		local p = look.pill(editor(), list)
		assert.are.equal(8, #p.tiles)
		assert.are.equal(3, p.more)
	end)
end)

describe("look.fill", function()
	it("puts the stop number and station name into a text (R2)", function()
		mock.reset()
		unload_mod()
		local look = load_mod("look")
		assert.are.equal("Pick a platform of stop 3, Zhongzhou Road",
			look.fill("Pick a platform of stop {stop}, {name}", { stop = 3, name = "Zhongzhou Road" }))
		assert.are.equal("100% {x}", look.fill("100% {x}", {}))
	end)
end)

describe("look.feedback_key", function()
	it("names the game message for a click that can't do anything", function()
		mock.reset()
		unload_mod()
		local look = load_mod("look")
		assert.are.equal("epc_err_other_station", look.feedback_key("other_station"))
		assert.is_nil(look.feedback_key("already")) -- a click that changes nothing stays quiet (user, 2026-12-01)
	end)
end)
