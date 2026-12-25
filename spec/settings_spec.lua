-- settings with Mod Settings (tuatara_mod_settings): the page in its hub, switching while the game runs, and the
-- switches kept in the save (settings.lua's header).
local fake_react = require("fake_react")

local OWN = "kesso247_easy_platform_choices"

local settings, react, saved, writes

local function setup()
	mock.reset()
	unload_mod()
	react = fake_react.new().react
	GAME_MODULES = {}
	GAME_MODULES["::/gui/main/react.lua"] = react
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

-- the page's setting with this key
local function setting(page, key)
	for _i, s in ipairs(page.settings) do
		if s.key == key then return s end
	end
	error("no setting " .. key)
end

describe("settings.register", function()
	before_each(setup)

	it("puts the page in Mod Settings' hub when that mod is in the game", function()
		mock.mod_params({ tuatara_mod_settings = { settingsButton = 2 }, [OWN] = {} })
		assert.is_true(settings.register())
		local hub = react.tuataraModSettings
		assert.are.equal(1, hub.apiVersion)
		assert.are.equal(1, hub.revision)
		local page = hub.pages[OWN]
		assert.are.equal(OWN, page.modId)
		assert.are.equal("Easy Platform Choices", page.name())
		local keys = {}
		for _i, s in ipairs(page.settings) do keys[#keys + 1] = s.key .. ":" .. s.kind end
		assert.are.same({ "epc_ctrl:toggle", "epc_shift:toggle", "epc_before:toggle", "epc_all:choice", "epc_undo:toggle",
			"epc_track_side:choice", "epc_goods:toggle", "epc_hide:toggle", "epc_size:choice", "epc_symbols:toggle",
			"epc_debug:toggle" }, keys)
	end)

	it("joins a hub another mod made, once however often it is called", function()
		mock.mod_params({ tuatara_mod_settings = {} })
		local other = {}
		react.tuataraModSettings = { apiVersion = 1, pages = { other_mod = other }, revision = 4 }
		settings.register()
		settings.register()
		local hub = react.tuataraModSettings
		assert.are.equal(other, hub.pages.other_mod)
		assert.is_truthy(hub.pages[OWN])
		assert.are.equal(5, hub.revision)
	end)

	it("writes nothing onto the game's react module without Mod Settings", function()
		mock.mod_params({ [OWN] = {} })
		assert.is_false(settings.register())
		assert.is_nil(rawget(react, "tuataraModSettings"))
	end)
end)

describe("settings switched in Mod Settings' window", function()
	before_each(setup)

	it("shows the values from the mod settings, the clicks On at value 1", function()
		mock.mod_params({ [OWN] = { epc_ctrl = 2, epc_shift = 1, epc_track_side = 3, epc_debug = 2 } })
		local page = settings.page()
		assert.is_false(setting(page, "epc_ctrl").get())
		assert.is_true(setting(page, "epc_shift").get())
		assert.are.equal(3, setting(page, "epc_track_side").get())
		assert.is_true(setting(page, "epc_debug").get())
	end)

	it("switches each setting at once and bumps the revision", function()
		mock.mod_params({ [OWN] = {} })
		local page = settings.page()
		local before = settings.revision()
		setting(page, "epc_ctrl").set(false)
		setting(page, "epc_shift").set(false)
		assert.are.same({ ctrl = false, shift = false, before = true }, settings.modifiers())
		setting(page, "epc_track_side").set(3)
		assert.are.equal("left", settings.track_side())
		setting(page, "epc_track_side").set(1)
		assert.is_nil(settings.track_side())
		setting(page, "epc_debug").set(true)
		assert.is_true(settings.debug())
		assert.is_truthy(settings.revision() > before)
		setting(page, "epc_ctrl").set(true)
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

describe("settings.register with another react module loaded", function()
	before_each(setup)
	after_each(function() _ug_loadedModules = nil end) -- luacheck: ignore 111

	it("joins the hub where Mod Settings made it", function()
		mock.mod_params({ tuatara_mod_settings = {} })
		local other, game = {}, { tuataraModSettings = { apiVersion = 1, pages = {}, revision = 0 } }
		_ug_loadedModules = { ["othermod::/gui/main/react.lua"] = other, ["::/gui/main/react.lua"] = game } -- luacheck: ignore 111
		assert.is_true(settings.register())
		assert.is_truthy(game.tuataraModSettings.pages[OWN])
		assert.is_nil(other.tuataraModSettings)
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

	it("have the same keys, values and defaults in mod.json and in Mod Settings' window", function()
		mock.mod_params(false)
		local params = require("json").read("src/" .. OWN .. "/mod.json").params
		local page = settings.page().settings
		assert.are.equal(#params, #page)
		for i, param in ipairs(params) do
			local s = page[i]
			assert.are.equal(param.key, s.key)
			local value = param.defaultIndex + 1
			if s.kind == "toggle" then
				assert.are.equal(2, #param.values)
				assert.are.equal(param.values[value] == "On", s.get())
			else
				assert.are.equal(#param.values, #s.choices)
				assert.are.equal(value, s.get())
			end
		end
	end)
end)
