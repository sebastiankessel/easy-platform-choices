--- The settings window (the toolbar button opens it): a row for each setting with its values as buttons. A click
-- applies at once; settings.step keeps it in the save. What a setting does is in its tooltip.
--
-- What the game does with sizes and alignment (learned in Line Name Studio): a layout ignores a size, a Component
-- keeps it; an inline style has no gravity, so layouts carry classes (settings_window.css.lua).
local P = "kesso247_easy_platform_choices::/easy_platform_choices/gui/"
local req = ug_require or require -- luacheck: ignore 113

local react = req("::/gui/main/react.lua")
local builtin = req("::/gui/main/builtin.lua")
local styleutil = req("::/gui/main/styleutil.tl")
local globals = req("::/gui/main/game_react_globals.tl")
local log = require(P .. "log.lua")
local settings = require(P .. "settings.lua")

local window = {}

window.ID = "kesso247-epc-window" -- also in settings_window.css.lua

local WHITE, MUTED = { 1, 1, 1, 1 }, { 0.655, 0.69, 0.722, 1 }
local LABEL_WIDTH = 340

local is_open, nonce = false, 0
local Window

local function text(value, color, tooltip, width)
	local style = { color = color }
	if width then style.size, style.maxSize = { width, -1 }, { width, -1 } end
	return builtin.TextView{
		text = value,
		meta = { class = "font-scale-body", styleSheet = styleutil.makeStyle(style), tooltip = tooltip },
	}
end

local function gap(w, h)
	return builtin.TextView{ text = "", meta = { styleSheet = styleutil.makeStyle{ size = { w, h }, maxSize = { w, h } } } }
end

local function row(setting, changed)
	local tooltip = _(setting.description)
	local children = { text(_(setting.name), WHITE, tooltip, LABEL_WIDTH), gap(16, 1) }
	local now = settings.current(setting.key)
	for _i, option in ipairs(setting.options) do
		children[#children + 1] = builtin.Button{
			meta = { class = option.value == now and "epc-set-on" or "epc-set", tooltip = tooltip },
			content = text(_(option.label), WHITE),
			onClick = function()
				local ok, err = pcall(settings.switch, setting.key, option.value)
				if not ok then log.once("could not switch " .. setting.key .. ": " .. tostring(err)) end
				changed()
			end,
		}
		children[#children + 1] = gap(6, 1)
	end
	return builtin.BoxLayout{ orientation = builtin.type.Orientation.Horizontal, children = children,
		meta = { class = "epc-set-row" } }
end

local Content = react.RegisterRecipe("Kesso247EasyPlatformChoicesSettings", function()
	local version = react.useState(0) -- the only hook: set on a click, so the rows show the new value
	local ok, node = pcall(function()
		local rows = { text(_("epc_ms_hint"), MUTED), gap(1, 12) }
		for _i, setting in ipairs(settings.list()) do
			rows[#rows + 1] = row(setting, function() version:set(version:old() + 1) end)
			rows[#rows + 1] = gap(1, 6)
		end
		return builtin.BoxLayout{ orientation = builtin.type.Orientation.Vertical, children = rows,
			meta = { class = "epc-set-col" } }
	end)
	if ok then return node end
	log.once("settings window failed: " .. tostring(node))
	return builtin.BoxLayout{ orientation = builtin.type.Orientation.Vertical,
		children = { builtin.TextView{ text = tostring(node) } } }
end)
window.Content = Content

local function close()
	if not is_open then return end -- removing the window calls onClose again
	is_open = false
	local windows = globals.getDefaultWindowApi()
	if windows then pcall(windows.removeAllWindows, Window) end
end

Window = react.RegisterWrapperRecipe("Kesso247EasyPlatformChoicesWindow", builtin.Window, function()
	return builtin.Window{
		id = window.ID,
		title = "Easy Platform Choices",
		closable = true,
		movable = true,
		pinnable = true,
		initialX = 0.5,
		initialY = 0.5,
		onClose = close,
		content = builtin.BoxLayout{
			orientation = builtin.type.Orientation.Vertical,
			meta = { localKey = "kesso247-epc-" .. tostring(nonce) },
			children = { Content({}) },
		},
	}
end)
window.Window = Window

--- Opens the window; closes it when it is open (the toolbar button).
function window.open()
	if is_open then return close() end
	local windows = globals.getDefaultWindowApi()
	if not windows then
		log.once("no window api: can't open the settings")
		return
	end
	nonce = nonce + 1
	windows.addSingletonWindow(Window, {})
	is_open = true
end

return window
