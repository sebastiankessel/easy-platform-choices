-- install.late: replaces the map-icon master and wraps the editor window, chaining onto earlier replacements;
-- an error while drawing the buttons leaves the game's icon (Review Focus 5).
local fake_react = require("fake_react")

local fake, replaced, hud, window

local function layout(kind)
	return function(t)
		t = t or {}
		t.kind = kind
		return t
	end
end

local function setup()
	mock.reset()
	unload_mod()
	fake = fake_react.new()
	replaced = {}
	GAME_MODULES = {}
	GAME_MODULES["::/gui/main/react.lua"] = fake.react
	GAME_MODULES["::/gui/main/builtin.lua"] = { BoxLayout = layout("BoxLayout"), HudIconChildConfig = layout("HudIconChildConfig"),
		Component = function(ref, t)
			t.kind, t.ref = "Component", ref
			return t
		end,
		type = { Orientation = {} } }
	GAME_MODULES["::/gui/main/engine_react_util.tl"] = {
		useStepStateTimer = function() fake.hook("useStepStateTimer") end,
	}
	GAME_MODULES["::/gui/line_vehicle_mgmt/line_util.tl"] = {
		convertDetails = function() error("boom") end,
	}
	hud = { LineVehicleManagerHudIconMaster = fake.react.RegisterRecipe("LineVehicleManagerHudIconMaster", function() end) }
	window = { ManagerWindowContent = fake.react.RegisterRecipe("ManagerWindowContent", function() end) }
	GAME_MODULES["::/gui/line_vehicle_mgmt/manager_hud_util.tl"] = hud
	GAME_MODULES["::/gui/line_vehicle_mgmt/manager_window.tl"] = window
	_react = { recipeReplace = {} } -- luacheck: ignore 111
end

local function rapi()
	return { ReplaceRecipe = function(original, replacement) replaced[original] = replacement end }
end

local function cp()
	return {
		getModeState = function() return { "SEGMENT", 1 } end,
		lineState = { old = function() return { path = {} } end },
		creatingNewLineState = { old = function() return false end },
	}
end

local function logged(text)
	local n = 0
	for _, line in ipairs(LOG) do
		if line:find(text, 1, true) then n = n + 1 end
	end
	return n
end

describe("install.late", function()
	before_each(setup)

	it("replaces the map-icon master and wraps the editor window", function()
		load_mod("install").late(rapi())
		assert.is_truthy(replaced[hud.LineVehicleManagerHudIconMaster])
		assert.is_truthy(replaced[window.ManagerWindowContent])
		assert.are.equal(1, logged("installed"))
	end)

	it("draws the game's icon alone when the buttons fail, logging once, with the same hooks each render", function()
		load_mod("install").late(rapi())
		local instance = fake.mount(replaced[hud.LineVehicleManagerHudIconMaster])
		local hip = { entity = 5, index = -1, details = {} }
		local node = instance.render(hip, cp())
		local hooks = table.concat(instance.hooks, ",")
		instance.render(hip, cp())
		assert.are.equal(hooks, table.concat(instance.hooks, ","))
		assert.are.equal("BoxLayout", node.kind)
		assert.are.equal(1, #node.children)
		-- the game's icon, inside the component whose ref gives its screen position
		local icon = node.children[1].layout.children[1]
		assert.are.equal("Component", node.children[1].kind)
		assert.are.equal("original", icon.name)
		assert.are.equal(hud.LineVehicleManagerHudIconMaster, icon.original)
		assert.are.equal(1, logged("buttons failed"))
	end)

	it("chains onto another mod's replacement and says so once", function()
		local theirs = fake.react.RegisterRecipe("ScramjetMaster", function() end)
		_react.recipeReplace["LineVehicleManagerHudIconMaster"] = theirs
		local install = load_mod("install")
		install.late(rapi())
		install.late(rapi())
		assert.are.equal(1, logged("another mod replaced LineVehicleManagerHudIconMaster"))
		local instance = fake.mount(replaced[hud.LineVehicleManagerHudIconMaster])
		local node = instance.render({ entity = 5, index = -1 }, cp())
		assert.are.equal("ScramjetMaster", node.children[1].layout.children[1].name)
	end)

	it("logs a failure instead of breaking the game's UI", function()
		GAME_MODULES["::/gui/line_vehicle_mgmt/manager_hud_util.tl"] = nil
		GAME_MODULES["::/gui/main/react.lua"] = { GetRecipeId = function() error("no react") end }
		load_mod("install").late(rapi())
		assert.are.equal(1, logged("install failed"))
	end)
	-- Station Builder: Rail & Road ships an old copy of react.CallOriginalRecipe; with SJ Vehicle UI the game's
	-- action buttons vanish and station windows crash. Our way back to the game's recipes must not take the line
	-- editor down with it.
	describe("when another mod breaks CallOriginalRecipe", function()
		it("leaves both recipes alone when there is no way to draw the game's icon", function()
			fake.react.CallOriginalRecipe = nil
			load_mod("install").late(rapi())
			assert.is_nil(replaced[hud.LineVehicleManagerHudIconMaster])
			assert.is_nil(replaced[window.ManagerWindowContent])
			assert.are.equal(1, logged("can't draw the game's LineVehicleManagerHudIconMaster"))
			assert.are.equal(1, logged("not installed"))
		end)

		it("still draws the icon's buttons and the window when the original can't be drawn, logging once", function()
			fake.react.CallOriginalRecipe = function() error("attempt to call field '?'") end
			load_mod("install").late(rapi())
			local icon = fake.mount(replaced[hud.LineVehicleManagerHudIconMaster])
			local hip = { entity = 5, index = -1, details = {} }
			local node = icon.render(hip, cp())
			local hooks = table.concat(icon.hooks, ",")
			icon.render(hip, cp())
			assert.are.equal(hooks, table.concat(icon.hooks, ","))
			assert.are.equal("Component", node.children[1].kind)
			assert.are.equal(0, #node.children[1].layout.children)
			local win = fake.mount(replaced[window.ManagerWindowContent])
			local wnode = win.render({})
			win.render({})
			assert.are.equal("BoxLayout", wnode.kind)
			assert.are.equal(0, #wnode.children)
			assert.are.equal(1, logged("can't draw the game's LineVehicleManagerHudIconMaster"))
			assert.are.equal(1, logged("can't draw the game's ManagerWindowContent"))
		end)

		it("draws the other mod's replacement without CallOriginalRecipe", function()
			fake.react.CallOriginalRecipe = nil
			_react.recipeReplace["LineVehicleManagerHudIconMaster"] = fake.react.RegisterRecipe("ScramjetMaster", function() end)
			load_mod("install").late(rapi())
			assert.is_truthy(replaced[hud.LineVehicleManagerHudIconMaster])
			assert.is_nil(replaced[window.ManagerWindowContent])
			local node = fake.mount(replaced[hud.LineVehicleManagerHudIconMaster]).render({ entity = 5, index = -1 }, cp())
			assert.are.equal("ScramjetMaster", node.children[1].layout.children[1].name)
		end)

		it("falls back to the game's icon when the other mod's replacement fails", function()
			_react.recipeReplace["LineVehicleManagerHudIconMaster"] = function() error("their bug") end
			load_mod("install").late(rapi())
			local node = fake.mount(replaced[hud.LineVehicleManagerHudIconMaster]).render({ entity = 5, index = -1 }, cp())
			assert.are.equal("original", node.children[1].layout.children[1].name)
			assert.are.equal(1, logged("the other mod's LineVehicleManagerHudIconMaster failed"))
		end)
	end)
end)
