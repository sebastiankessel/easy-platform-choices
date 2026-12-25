--- The settings window (the toolbar button opens it): the settings in groups, a row for each with its values as
-- buttons. Each row's buttons fill the same width, so they line up at both sides. A click applies at once;
-- settings.step keeps it in the save. What a setting does is in its tooltip.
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

local WHITE, MUTED, AMBER = { 1, 1, 1, 1 }, { 0.655, 0.69, 0.722, 1 }, { 0.941, 0.722, 0.251, 1 }
local STRIP = { 0.157, 0.188, 0.216, 1 } -- a row's background
local BUTTON_EXTRA = 16 -- a button is this much wider than the width it is given (measured in the game)
local BUTTON_GAP = 4
local MIN_BUTTON = 116 -- of a row with three values, all in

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

-- About how wide a text is, on the safe side (the game can't be asked): by letters, wider ones for Cyrillic
-- and accents (2 bytes in UTF-8) and for Chinese, Japanese and Korean (3 bytes).
local function width_of(value)
	local width = 0
	for i = 1, #value do
		local b = value:byte(i)
		if b < 128 then width = width + 6.8 elseif b >= 224 then width = width + 14 elseif b >= 192 then width = width + 7.9 end
	end
	return math.ceil(width)
end
window.width_of = width_of

-- the widths every row uses in the game's language: { label, buttons }
local function measure(groups)
	local label, button = 0, MIN_BUTTON
	for _i, group in ipairs(groups) do
		for _j, setting in ipairs(group.settings) do
			label = math.max(label, width_of(_(setting.name)))
			for _k, option in ipairs(setting.options) do
				if #setting.options == 3 then button = math.max(button, width_of(_(option.label)) + 20) end
			end
		end
	end
	if button % 2 == 1 then button = button + 1 end -- so two buttons split the width evenly
	return { label = label, buttons = 3 * button + 2 * BUTTON_GAP }
end

-- a block with a padding (a layout has none); padding = { top, right, bottom, left }
local function block(padding, layout, color)
	local style = styleutil.makeStyle{ backgroundColor = color }
	style.padding = api.type.Vec4f.new(padding[1], padding[2], padding[3], padding[4])
	return builtin.Component{ meta = { styleSheet = style }, layout = layout }
end

local function vertical(children)
	return builtin.BoxLayout{ orientation = builtin.type.Orientation.Vertical, children = children,
		meta = { class = "epc-set-col" } }
end

local function row(setting, widths, changed)
	local tooltip = _(setting.description)
	local children = { text(_(setting.name), WHITE, tooltip, widths.label), gap(24, 1) }
	local now, count = settings.current(setting.key), #setting.options
	local width = (widths.buttons - (count - 1) * BUTTON_GAP) / count - BUTTON_EXTRA
	for i, option in ipairs(setting.options) do
		local on = option.value == now
		if i > 1 then children[#children + 1] = gap(BUTTON_GAP, 1) end
		children[#children + 1] = builtin.Button{
			meta = { class = on and "epc-set-on" or "epc-set", tooltip = tooltip,
				styleSheet = styleutil.makeStyle{ size = { width, -1 }, maxSize = { width, -1 } } },
			content = text(_(option.label), on and WHITE or MUTED),
			onClick = function()
				local ok, err = pcall(settings.switch, setting.key, option.value)
				if not ok then log.once("could not switch " .. setting.key .. ": " .. tostring(err)) end
				changed()
			end,
		}
	end
	return block({ 4, 8, 4, 12 }, builtin.BoxLayout{ orientation = builtin.type.Orientation.Horizontal,
		children = children, meta = { class = "epc-set-row" } }, STRIP)
end

local Content = react.RegisterRecipe("Kesso247EasyPlatformChoicesSettings", function()
	local version = react.useState(0) -- the only hook: set on a click, so the rows show the new value
	local ok, node = pcall(function()
		local groups = settings.groups()
		local widths = measure(groups)
		local rows = { text(_("epc_ms_hint"), MUTED) }
		for _i, group in ipairs(groups) do
			rows[#rows + 1] = gap(1, 14)
			rows[#rows + 1] = text(_(group.name), AMBER)
			rows[#rows + 1] = gap(1, 4)
			for j, setting in ipairs(group.settings) do
				if j > 1 then rows[#rows + 1] = gap(1, 2) end
				rows[#rows + 1] = row(setting, widths, function() version:set(version:old() + 1) end)
			end
		end
		return vertical({ block({ 4, 16, 16, 16 }, vertical(rows)) })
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
