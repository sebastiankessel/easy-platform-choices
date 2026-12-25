-- settings: switching while the game runs (the settings window), and the switches kept in the save (settings.lua's
-- header).
local OWN = "kesso247_easy_platform_choices"

local settings, saved, writes

local function setup()
	mock.reset()
	unload_mod()
	saved, writes = nil, 0
	api.gui = { game = {
		getGuiSaveData = function(mod)
			assert.are.equal(OWN, mod)
			return saved
		end,
		setGuiSaveData = function(mod, data)
			assert.are.equal(OWN, mod)
			saved, writes = data, writes + 1
		end,
	} }
	settings = load_mod("settings")
end

describe("settings switched in the window", function()
	before_each(setup)

	it("shows the values from the mod settings, the clicks On at value 1", function()
		mock.mod_params({ [OWN] = { epc_ctrl = 2, epc_shift = 1, epc_track_side = 3, epc_debug = 2 } })
		assert.are.equal(2, settings.current("epc_ctrl"))
		assert.are.equal(1, settings.current("epc_shift"))
		assert.are.equal(3, settings.current("epc_track_side"))
		assert.are.equal(2, settings.current("epc_debug"))
	end)

	it("switches each setting at once and bumps the revision", function()
		mock.mod_params({ [OWN] = {} })
		local before = settings.revision()
		settings.switch("epc_ctrl", 2)
		settings.switch("epc_shift", 2)
		assert.are.same({ ctrl = false, shift = false, before = true }, settings.modifiers())
		settings.switch("epc_track_side", 3)
		assert.are.equal("left", settings.track_side())
		settings.switch("epc_track_side", 1)
		assert.is_nil(settings.track_side())
		settings.switch("epc_debug", 2)
		assert.is_true(settings.debug())
		assert.is_truthy(settings.revision() > before)
		settings.switch("epc_ctrl", 1)
		assert.is_true(settings.modifiers().ctrl)
	end)

	it("ignores values out of range", function()
		mock.mod_params({ [OWN] = {} })
		assert.is_false(settings.switch("epc_track_side", 4))
		assert.is_false(settings.switch("epc_track_side", 0))
		assert.is_false(settings.switch("unknown", 1))
		assert.are.equal("right", settings.track_side())
	end)
end)

describe("settings kept in the save", function()
	before_each(setup)

	it("writes the switches that differ from the mod settings, never the debug log", function()
		mock.mod_params({ [OWN] = { epc_track_side = 2 } })
		saved = { other = "kept" }
		settings.load()
		settings.step()
		assert.are.equal(0, writes)
		settings.switch("epc_shift", 2)
		settings.switch("epc_track_side", 3)
		settings.switch("epc_debug", 2)
		settings.step()
		assert.are.equal(1, writes)
		assert.are.same({ other = "kept", switchesVersion = 1, switches = "epc_shift=2;epc_track_side=3" }, saved)
		settings.step()
		assert.are.equal(1, writes)
		settings.switch("epc_track_side", 2) -- back to the mod settings' value: no longer switched
		settings.step()
		assert.are.equal("epc_shift=2", saved.switches)
	end)

	it("takes the switches from the save at load, not the debug log", function()
		mock.mod_params({ [OWN] = {} })
		saved = { switchesVersion = 1, switches = "epc_ctrl=2;epc_track_side=1;epc_debug=2;bogus=1" }
		settings.load()
		assert.is_false(settings.modifiers().ctrl)
		assert.is_nil(settings.track_side())
		assert.is_false(settings.debug())
		settings.step()
		assert.are.equal(0, writes)
	end)

	it("writes nothing before the load, nor after a failed read", function()
		mock.mod_params({ [OWN] = {} })
		settings.switch("epc_ctrl", 2)
		settings.step()
		assert.are.equal(0, writes)
		api.gui.game.getGuiSaveData = function() error("restricted") end
		settings.load()
		settings.step()
		assert.are.equal(0, writes)
		assert.is_false(settings.modifiers().ctrl) -- still switched for this session
	end)
end)

describe("settings with the load after a switch", function()
	before_each(setup)

	it("keeps and saves a switch made before the load over the save's", function()
		mock.mod_params({ [OWN] = {} })
		saved = { switchesVersion = 1, switches = "epc_ctrl=2;epc_shift=2" }
		settings.switch("epc_ctrl", 1) -- the mod settings' value: nothing switched, nothing to keep
		settings.switch("epc_track_side", 3)
		settings.load()
		assert.are.equal("left", settings.track_side())
		assert.is_false(settings.modifiers().shift)
		settings.step()
		assert.are.equal(1, writes)
		assert.are.equal("epc_ctrl=2;epc_shift=2;epc_track_side=3", saved.switches)
	end)

	it("writes nothing when the save can't be read at the write", function()
		mock.mod_params({ [OWN] = {} })
		saved = { other = "kept" }
		settings.load()
		settings.switch("epc_ctrl", 2)
		api.gui.game.getGuiSaveData = function() error("restricted") end
		settings.step()
		assert.are.equal(0, writes)
	end)
end)

describe("the v1.3 settings", function()
	before_each(setup)

	it("have the defaults Seb asked for", function()
		mock.mod_params(false)
		assert.are.equal("same", settings.alternatives())
		assert.is_true(settings.undo())
		assert.is_true(settings.goods())
		assert.is_false(settings.hide_unusable())
		assert.are.equal("normal", settings.size())
		assert.is_false(settings.symbols())
	end)

	it("read the player's choices", function()
		mock.mod_params({ [OWN] = { epc_before = 2, epc_all = 3, epc_undo = 2, epc_goods = 2, epc_hide = 2, epc_size = 3,
			epc_symbols = 2 } })
		assert.is_false(settings.modifiers().before)
		assert.are.equal("all", settings.alternatives())
		assert.is_false(settings.undo())
		assert.is_false(settings.goods())
		assert.is_true(settings.hide_unusable())
		assert.are.equal("large", settings.size())
		assert.is_true(settings.symbols())
		settings.switch("epc_all", 1)
		assert.is_nil(settings.alternatives())
	end)

	it("have the same keys, values and defaults in mod.json and in the window", function()
		mock.mod_params(false)
		local params = require("json").read("src/" .. OWN .. "/mod.json").params
		local by_key, count = {}, 0
		for _i, group in ipairs(settings.groups()) do
			for _j, s in ipairs(group.settings) do by_key[s.key], count = s, count + 1 end
		end
		assert.are.equal(#params, count)
		for _i, param in ipairs(params) do
			local s = by_key[param.key]
			assert.is_truthy(s, param.key)
			assert.are.equal(param.defaultIndex + 1, settings.current(s.key))
			assert.are.equal(#param.values, #s.options)
			for _i, option in ipairs(s.options) do
				if option.label == "epc_ms_on" then assert.are.equal("On", param.values[option.value]) end
				if option.label == "epc_ms_off" then assert.are.equal("Off", param.values[option.value]) end
			end
		end
	end)
end)
