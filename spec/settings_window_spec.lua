-- The toolbar button (toolbar.script.lua) and the settings window it opens (settings_window.lua).
local fake_react = require("fake_react")

local OWN = "kesso247_easy_platform_choices"
local P = OWN .. "::/easy_platform_choices/gui/"
local fake, plugged, windows, saved

local function made(kind)
	return function(t)
		t.kind = kind
		return t
	end
end

local function setup()
	mock.reset()
	unload_mod()
	mock.mod_params({ [OWN] = {} })
	saved = { switchesVersion = 1, switches = "epc_size=3" } -- as v1.2 kept them with Mod Settings
	api.gui = { game = {
		getGuiSaveData = function() return saved end,
		setGuiSaveData = function(_mod, data) saved = data end,
	} }
	fake = fake_react.new()
	plugged, windows = {}, { added = 0, removed = 0 }
	fake.react.RegisterPluginRecipe = function(point, name, body)
		plugged[point] = name
		return fake.react.RegisterRecipe(name, body)
	end
	fake.react.RegisterWrapperRecipe = function(name, _wrapped, body) return fake.react.RegisterRecipe(name, body) end
	windows.api = {
		addSingletonWindow = function(recipe) windows.added, windows.recipe = windows.added + 1, recipe end,
		removeAllWindows = function(recipe)
			assert.are.equal(windows.recipe, recipe)
			windows.removed = windows.removed + 1
		end,
	}
	GAME_MODULES = {}
	GAME_MODULES["::/gui/main/react.lua"] = fake.react
	GAME_MODULES["::/gui/main/builtin.lua"] = { BoxLayout = made("BoxLayout"), Button = made("Button"),
		TextView = made("TextView"), ImageView = made("ImageView"), Window = made("Window"),
		type = { Orientation = { Horizontal = "h", Vertical = "v" }, ImageViewScaling = {} } }
	GAME_MODULES["::/gui/main/styleutil.tl"] = { makeStyle = function(t) return t end }
	GAME_MODULES["::/gui/main/main_mod_button_area.tl"] = { MainModButtonAreaExtension = "area" }
	GAME_MODULES["::/gui/main/game_react_globals.tl"] = { getDefaultWindowApi = function() return windows.api end }
end

-- the setting rows of the window's content, as { label, buttons }
local function rows(node)
	local out = {}
	for _i, child in ipairs(node.children) do
		if child.kind == "BoxLayout" then
			local r = { label = child.children[1].text, buttons = {} }
			for _j, c in ipairs(child.children) do
				if c.kind == "Button" then r.buttons[#r.buttons + 1] = c end
			end
			out[#out + 1] = r
		end
	end
	return out
end

local function chosen(r)
	local label
	for _i, b in ipairs(r.buttons) do
		if b.meta.class == "epc-set-on" then
			assert.is_nil(label)
			label = b.content.text
		end
	end
	return label
end

describe("the toolbar button", function()
	before_each(setup)

	it("sits in the game's mod button area with the mod's icon, and opens and closes the window", function()
		local button = require(P .. "toolbar.script.lua").ModButton
		assert.are.equal("Kesso247EasyPlatformChoicesButton", plugged.area)
		local node = fake.mount(button).render().children[1]
		assert.are.equal(P .. "epc_toolbar.tga", node.content.path)
		read_file("src/" .. OWN .. "/content/easy_platform_choices/gui/epc_toolbar@2x.tga")
		node.onClick()
		assert.are.equal(1, windows.added)
		node.onClick()
		assert.are.equal(1, windows.removed)
		node.onClick()
		assert.are.equal(2, windows.added)
		-- X: the game calls onClose, and once more while the window goes away
		local win = fake.mount(windows.recipe).render()
		win.onClose()
		win.onClose()
		assert.are.equal(2, windows.removed)
		node.onClick()
		assert.are.equal(3, windows.added)
	end)

	it("takes the settings from the save and writes changes back, without the window", function()
		local settings = load_mod("settings")
		local instance = fake.mount(require(P .. "toolbar.script.lua").ModButton)
		instance.render()
		instance.step()
		assert.are.equal("large", settings.size())
		settings.switch("epc_undo", 2)
		instance.step()
		assert.are.equal("epc_undo=2;epc_size=3", saved.switches)
	end)
end)

describe("the settings window", function()
	before_each(setup)

	it("shows every setting with its value, and a click switches it", function()
		local settings = load_mod("settings")
		local instance = fake.mount(load_mod("settings_window").Content)
		local list = rows(instance.render())
		assert.are.equal(#settings.list(), #list)
		assert.are.equal("epc_ms_on", chosen(list[1]))
		assert.are.equal("epc_ms_all_same", chosen(list[4]))
		assert.are.equal("epc_ms_off", chosen(list[8]))
		list[1].buttons[1].onClick() -- Off
		assert.is_true(instance.dirty)
		assert.is_false(settings.modifiers().ctrl)
		assert.are.equal("epc_ms_off", chosen(rows(instance.render())[1]))
		list[8].buttons[2].onClick() -- On
		assert.is_true(settings.hide_unusable())
	end)
end)
