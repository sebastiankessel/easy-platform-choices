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
	api.type = { Vec4f = { new = function(...) return { ... } end } }
	GAME_MODULES = {}
	GAME_MODULES["::/gui/main/react.lua"] = fake.react
	GAME_MODULES["::/gui/main/builtin.lua"] = { BoxLayout = made("BoxLayout"), Button = made("Button"),
		TextView = made("TextView"), Component = made("Component"), ImageView = made("ImageView"), Window = made("Window"),
		type = { Orientation = { Horizontal = "h", Vertical = "v" }, ImageViewScaling = {} } }
	GAME_MODULES["::/gui/main/styleutil.tl"] = { makeStyle = function(t) return t end }
	GAME_MODULES["::/gui/main/main_mod_button_area.tl"] = { MainModButtonAreaExtension = "area" }
	GAME_MODULES["::/gui/main/game_react_globals.tl"] = { getDefaultWindowApi = function() return windows.api end }
end

-- the open page: a line of text, then headings and strips
local function page(node) return node.children[1].layout.children[3].children end

local function tab(node, i) return node.children[1].layout.children[1].children[2 * i - 1] end

-- the setting rows of the window's content by the setting's name: { buttons, width }
local function rows(node)
	local out = { count = 0 }
	for _i, strip in ipairs(page(node)) do
		if strip.kind == "Component" then
			local cells = strip.layout.children
			local name, help = cells[1].children[1], cells[1].children[2]
			local r = { buttons = {}, width = name.meta.styleSheet.size[1], help = help }
			for j = 2, #cells do
				local c = cells[j]
				r.width = r.width + c.meta.styleSheet.size[1]
				if c.kind == "Button" then
					r.buttons[#r.buttons + 1] = c
					r.width = r.width + 16 -- what the game adds to a button
				end
			end
			out[name.text] = r
			out.count = out.count + 1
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
		assert.are.equal(15, list.count)
		assert.are.equal("epc_ms_on", chosen(list.epc_ms_ctrl))
		assert.are.equal("epc_ms_all_same", chosen(list.epc_ms_all))
		assert.are.equal("epc_ms_off", chosen(list.epc_ms_hide))
		assert.are.equal("epc_ms_ctrl_help", list.epc_ms_ctrl.help.text)
		assert.are.equal("font-scale-small", list.epc_ms_ctrl.help.meta.class)
		assert.are.equal("epc_ms_ctrl_desc", list.epc_ms_ctrl.help.meta.tooltip)
		list.epc_ms_ctrl.buttons[1].onClick() -- Off
		assert.is_true(instance.dirty)
		assert.is_false(settings.modifiers().ctrl)
		assert.are.equal("epc_ms_off", chosen(rows(instance.render()).epc_ms_ctrl))
		list.epc_ms_hide.buttons[2].onClick() -- On
		assert.is_true(settings.hide_unusable())
	end)

	it("has a Help tab that names every click and icon, and marks what is switched off", function()
		local settings = load_mod("settings")
		local instance = fake.mount(load_mod("settings_window").Content)
		tab(instance.render(), 2).onClick()
		local function texts()
			local out, count = {}, 0
			for _i, strip in ipairs(page(instance.render())) do
				if strip.kind == "Component" then
					local cells = strip.layout.children
					out[cells[3].text], count = cells[1], count + 1
				end
			end
			return out, count
		end
		local help, count = texts()
		assert.are.equal(17, count)
		assert.are.equal("epc_tip_shift", help.epc_help_shift.text)
		local image = help.epc_help_arrow.children[1].path
		read_file("src/" .. OWN .. "/content" .. image:match("::(.*)%.tga$") .. "@2x.tga")
		settings.switch("epc_shift", 2)
		assert.is_truthy(texts()["epc_help_shift (epc_ms_off)"])
		tab(instance.render(), 1).onClick()
		assert.are.equal(15, rows(instance.render()).count)
	end)

	it("has rows of one width in every language, with room for each text", function()
		local strings = require("json").read("src/" .. OWN .. "/strings.json")
		local window = load_mod("settings_window")
		local keep = _
		for lang, texts in pairs(strings) do
			_ = function(key) return texts[key] or key end -- luacheck: ignore 121
			local ok, err = pcall(function()
				local width
				for name, r in pairs(rows(fake.mount(window.Content).render())) do
					if name ~= "count" then
						width = width or r.width
						assert.are.equal(width, r.width)
						-- every line of the explanation fits under the name (small text: 0.9 of body text)
						local room, lines = r.help.meta.styleSheet.size[1], 0
						for line in r.help.text:gmatch("[^\n]+") do
							lines = lines + 1
							assert.is_true(window.width_of(line) * 0.9 <= room + 1, lang .. " " .. line)
						end
						assert.is_true(lines <= 4, lang .. " " .. name .. ": " .. lines .. " lines")
						for _i, b in ipairs(r.buttons) do
							assert.is_true(b.meta.styleSheet.size[1] >= window.width_of(b.content.text), lang .. " " .. b.content.text)
						end
					end
				end
				-- the help's rows: as wide, the text fits, no colon left at the end of a click's name
				local instance = fake.mount(window.Content)
				tab(instance.render(), 2).onClick()
				for _i, strip in ipairs(page(instance.render())) do
					if strip.kind == "Component" then
						local first, space, value = table.unpack(strip.layout.children)
						local first_width = first.text and first.meta.styleSheet.size[1]
							or first.children[1].meta.styleSheet.size[1] + first.children[2].meta.styleSheet.size[1]
						local value_width = value.meta.styleSheet.size[1]
						assert.are.equal(width, first_width + space.meta.styleSheet.size[1] + value_width)
						assert.is_true(value_width >= window.width_of(value.text), lang .. " " .. value.text)
						assert.is_falsy(first.text and (first.text:find(":", 1, true) or first.text:find("：", 1, true)), first.text)
					end
				end
			end)
			_ = keep -- luacheck: ignore 121
			assert.is_true(ok, lang .. ": " .. tostring(err))
		end
	end)

	it("breaks lines at spaces, and between Chinese or Japanese characters", function()
		local wrap = load_mod("settings_window").wrap
		assert.are.equal("one two\nthree", wrap("one two three", 60))
		assert.are.equal("Größe\nändern", wrap("Größe ändern", 60)) -- never inside a word with accents
		assert.are.equal("설정을\n바꾸면", wrap("설정을 바꾸면", 60)) -- Korean has spaces
		assert.are.equal("单击站台\n按钮后", wrap("单击站台按钮后", 60))
		assert.are.equal("单击站\n台。按钮", wrap("单击站台。按钮", 57)) -- no line starts with a full stop
		assert.are.equal("记录在\n（stdout.txt）中", wrap("记录在（stdout.txt）中", 130)) -- a file name stays whole
	end)

	it("explains each value of a setting with three, by the names on its buttons", function()
		local settings = load_mod("settings")
		for lang, texts in pairs(require("json").read("src/" .. OWN .. "/strings.json")) do
			for _i, group in ipairs(settings.groups()) do
				for _j, setting in ipairs(group.settings) do
					assert.is_true(texts[setting.help] ~= texts[setting.name])
					if #setting.options == 3 then
						for _k, option in ipairs(setting.options) do
							assert.is_truthy(texts[setting.help]:find(texts[option.label], 1, true),
								lang .. " " .. setting.help .. " lacks " .. texts[option.label])
						end
					end
				end
			end
		end
	end)
end)

describe("with K247 Control Panel", function()
	local PANEL = "kesso247_control_panel"
	local function hub() return fake.react.k247ControlPanel end
	local function button()
		local instance = fake.mount(require(P .. "toolbar.script.lua").ModButton)
		return instance, instance.render()
	end
	before_each(setup)

	it("hands over every setting, and a change there is the mod's own", function()
		local settings = load_mod("settings")
		button()
		local page = hub().pages[OWN]
		local seen = {}
		for _i, group in ipairs(page.groups()) do
			assert.are.equal("string", type(group.name))
			for _j, setting in ipairs(group.settings) do
				seen[#seen + 1] = setting.key
				local now = setting.get()
				for _k, option in ipairs(setting.options) do
					setting.set(option.value)
					assert.are.equal(option.value, settings.current(setting.key))
				end
				setting.set(now)
			end
		end
		assert.are.equal(15, #seen)
	end)
	it("hands over the Help tab, with what is switched off", function()
		local settings = load_mod("settings")
		button()
		settings.switch("epc_shift", 2)
		local count, off = 0, 0
		for _i, group in ipairs(hub().pages[OWN].help().groups) do
			for _j, item in ipairs(group.rows) do
				count = count + 1
				if item.off then off = off + 1 end
				assert.is_truthy(item.image or item.label ~= "")
			end
		end
		assert.are.equal(17, count)
		assert.are.equal(1, off)
	end)
	it("hides its button while the panel runs, and still keeps the settings", function()
		mock.mod_params({ [OWN] = {}, [PANEL] = {} })
		local settings = load_mod("settings")
		local instance, node = button()
		assert.are.equal(0, #node.children) -- the panel is installed: no flash
		hub().panel = { api = 1, ready = true, hide_icons = function() return true end }
		instance.step()
		assert.are.equal("large", settings.size())
		settings.switch("epc_undo", 2)
		instance.step()
		assert.are.equal("epc_undo=2;epc_size=3", saved.switches)
		assert.are.equal(0, #instance.render().children)
		hub().panel.failed = true
		instance.step()
		assert.are.equal(1, #instance.render().children)
	end)
	it("opens the panel's page when the panel shows the icons, else its own window", function()
		mock.mod_params({ [OWN] = {}, [PANEL] = {} })
		local instance = button()
		local asked, opens = nil, true
		hub().panel = { api = 1, ready = true, hide_icons = function() return false end,
			open = function(id) asked = id return opens end }
		instance.step()
		local node = instance.render()
		node.children[1].onClick()
		assert.are.equal(OWN, asked)
		assert.are.equal(0, windows.added)
		opens = false
		node.children[1].onClick()
		assert.are.equal(1, windows.added)
	end)
	it("keeps its button without the panel", function()
		local _i, node = button()
		assert.are.equal(1, #node.children)
	end)
end)
