--- The settings window (the toolbar button opens it): the settings in groups, a row for each with its values as
-- buttons. Each row's buttons fill the same width, so they line up at both sides. A click applies at once;
-- settings.step keeps it in the save. What a setting does is under its name, with more in its tooltip. A second
-- tab, Help, says what each click and icon on the map does.
--
-- What the game does with sizes and alignment (learned in Line Names): a layout ignores a size, a Component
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

local LABEL_GAP = 24
local MIN_LABEL = 520 -- room for the help under a setting's name
local SMALL = 0.9 -- small text's width beside body text's, on the safe side (about 6/7 in the game)

-- the Help tab's rows: { label (a strings.json key), plain (a fixed text) or image (and its color), text, on (a
-- function: false when the player switched it off) }
local HELP = {
	{ name = "epc_help_clicks", rows = {
		{ label = "epc_tip_click", text = "epc_help_add" },
		{ label = "epc_help_same_station", text = "epc_help_move" },
		{ label = "epc_help_same_platform", text = "epc_help_remove" },
		{ label = "epc_tip_shift", text = "epc_help_shift", on = function() return settings.modifiers().shift end },
		{ label = "epc_tip_ctrl", text = "epc_help_ctrl", on = function() return settings.modifiers().ctrl end },
		{ label = "epc_tip_ctrl_shift", text = "epc_help_before", on = function() return settings.modifiers().before end },
		{ plain = "+3 alt", text = "epc_help_all", on = function() return settings.alternatives() ~= nil end },
		{ image = "epc_undo.tga", text = "epc_tip_undo", on = settings.undo },
		{ image = "epc_return.tga", text = "epc_help_return", on = settings.return_trip },
	} },
	{ name = "epc_help_icons", rows = {
		{ image = "epc_star.tga", color = { 0.941, 0.722, 0.251, 1 }, text = "epc_help_star", on = settings.suggest },
		{ image = "epc_line.tga", text = "epc_help_traffic", on = function() return settings.traffic() ~= nil end },
		{ image = "epc_warning.tga", color = { 1, 0.65, 0.2, 1 }, text = "epc_help_facing", on = settings.facing },
		{ image = "epc_arrow.tga", text = "epc_help_arrow" },
		{ image = "epc_passenger.tga", text = "epc_help_passenger", on = settings.goods },
		{ image = "epc_cargo.tga", text = "epc_help_cargo", on = settings.goods },
		{ image = "epc_no_entry.tga", color = { 1, 0.45, 0.4, 1 }, text = "epc_help_no_entry" },
		{ image = "epc_caret.tga", text = "epc_help_zoom" },
	} },
}

local is_open, nonce = false, 0
local Window

local function text(value, color, tooltip, width, class)
	local style = { color = color }
	if width then style.size, style.maxSize = { width, -1 }, { width, -1 } end
	return builtin.TextView{
		text = value,
		meta = { class = class or "font-scale-body", styleSheet = styleutil.makeStyle(style), tooltip = tooltip },
	}
end

local function gap(w, h)
	return builtin.TextView{ text = "", meta = { styleSheet = styleutil.makeStyle{ size = { w, h }, maxSize = { w, h } } } }
end

-- About how wide a text is, on the safe side (the game can't be asked, and its Lua has no utf8 library): by
-- letters, wider ones for Cyrillic and accents (2 bytes in UTF-8) and for Chinese, Japanese and Korean (3 bytes).
local function width_of(value)
	local width = 0
	for i = 1, #value do
		local b = value:byte(i)
		if b < 128 then width = width + 6.8 elseif b >= 224 then width = width + 14 elseif b >= 192 then width = width + 7.9 end
	end
	return math.ceil(width)
end
window.width_of = width_of

local function set_of(marks)
	local set = {}
	for mark in marks:gmatch("%S+") do set[mark] = true end
	return set
end
-- marks that never start a line, and marks that never end one
local CLOSING = set_of("。 、 ， ： ； ！ ？ 」 』 ” ） 》 . , : ; ! ? ) ー "
	.. "っ ゃ ゅ ょ ッ ャ ュ ョ ァ ィ ゥ ェ ォ")
local OPENING = set_of("「 『 “ （ 《 (")

-- the parts of a word that a line may break between: for Chinese and Japanese (3 bytes, first byte 227 to 233)
-- each character, with Latin text and numbers inside kept whole; any other word is one part
local function parts_of(word)
	if not word:find("[\227-\233]") then return { word } end
	local parts, latin, glue = {}, false, false
	for char in word:gmatch("[^\128-\191][\128-\191]*") do
		local is_latin = #char < 3
		if #parts > 0 and (glue or CLOSING[char] or (latin and is_latin)) then
			parts[#parts] = parts[#parts] .. char
		else
			parts[#parts + 1] = char
		end
		glue, latin = OPENING[char] or false, is_latin
	end
	return parts
end

--- Splits a text into lines about `width` wide, since the game's TextViews don't wrap: at spaces, and between
-- Chinese and Japanese characters, which have no spaces.
local function wrap(value, width)
	local lines, line = {}, ""
	for word in value:gmatch("%S+") do
		for i, part in ipairs(parts_of(word)) do
			local longer = line .. (i == 1 and line ~= "" and " " or "") .. part
			if line ~= "" and width_of(longer) > width then
				lines[#lines + 1] = line
				line = part
			else
				line = longer
			end
		end
	end
	lines[#lines + 1] = line
	return table.concat(lines, "\n")
end
window.wrap = wrap

-- a click's name without the colon the map's tooltips end it with
local function name_of(item)
	return item.plain or item.label and _(item.label):gsub("\194\160", " "):gsub("%s*:$", ""):gsub("：$", "") or ""
end

local function help_text(item)
	if item.on and not item.on() then return _(item.text) .. " (" .. _("epc_ms_off") .. ")", MUTED end
	return _(item.text), WHITE
end

--- The Help tab for K247 Control Panel's page of this mod (k247_client.lua says how it looks).
function window.help()
	local groups = {}
	for i, group in ipairs(HELP) do
		local rows = {}
		for j, item in ipairs(group.rows) do
			local value, color = help_text(item)
			rows[j] = { text = value, off = color == MUTED, image = item.image and P .. item.image, color = item.color,
				label = not item.image and name_of(item) or nil }
		end
		groups[i] = { name = _(group.name), rows = rows }
	end
	return { intro = _("epc_help_intro"), groups = groups }
end

-- the widths the rows use in the game's language: { label, buttons } for the settings and { name, text } for the
-- help. Both kinds of row are equally wide, so the window keeps its size from tab to tab.
local function measure()
	local label, button = MIN_LABEL, MIN_BUTTON
	for _i, group in ipairs(settings.groups()) do
		for _j, setting in ipairs(group.settings) do
			label = math.max(label, width_of(_(setting.name)))
			for _k, option in ipairs(setting.options) do
				if #setting.options == 3 then button = math.max(button, width_of(_(option.label)) + 20) end
			end
		end
	end
	if button % 2 == 1 then button = button + 1 end -- so two buttons split the width evenly
	local buttons = 3 * button + 2 * BUTTON_GAP
	local name, help = 0, 0
	local off = width_of(" (" .. _("epc_ms_off") .. ")") -- room for it on every row: a switch must not move the window
	for _i, group in ipairs(HELP) do
		for _j, item in ipairs(group.rows) do
			name = math.max(name, width_of(name_of(item)))
			help = math.max(help, width_of(_(item.text)) + (item.on and off or 0))
		end
	end
	local total = math.max(label + buttons, name + help)
	return { label = total - buttons, buttons = buttons, name = name, text = total - name, row = total + LABEL_GAP }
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
	local children = {
		vertical({
			text(_(setting.name), WHITE, tooltip, widths.label),
			text(wrap(_(setting.help), widths.label / SMALL), MUTED, tooltip, widths.label, "font-scale-small"),
		}),
		gap(LABEL_GAP, 1),
	}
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

local function help_row(item, widths)
	local first
	if item.image then
		-- the icon at the left of the names' width
		first = builtin.BoxLayout{ orientation = builtin.type.Orientation.Horizontal, meta = { class = "epc-set-row" },
			children = {
				builtin.ImageView{ path = P .. item.image, scaling = builtin.type.ImageViewScaling.AutoFit,
					meta = { styleSheet = styleutil.makeStyle{ size = { 18, 18 }, maxSize = { 18, 18 },
						color = item.color or WHITE } } },
				gap(widths.name - 18, 1),
			} }
	else
		first = text(name_of(item), WHITE, nil, widths.name)
	end
	local value, color = help_text(item)
	return block({ 7, 8, 7, 12 }, builtin.BoxLayout{ orientation = builtin.type.Orientation.Horizontal,
		children = { first, gap(LABEL_GAP, 1), text(value, color, nil, widths.text) },
		meta = { class = "epc-set-row" } }, STRIP)
end

-- a line of text (at most `width` wide), then the groups: a heading and the rows make_row(item) draws
local function page(intro, width, groups, items, make_row)
	local rows = { text(wrap(_(intro), width), MUTED) }
	for _i, group in ipairs(groups) do
		rows[#rows + 1] = gap(1, 14)
		rows[#rows + 1] = text(_(group.name), AMBER)
		rows[#rows + 1] = gap(1, 4)
		for j, item in ipairs(group[items]) do
			if j > 1 then rows[#rows + 1] = gap(1, 2) end
			rows[#rows + 1] = make_row(item)
		end
	end
	return vertical(rows)
end

local function tab_button(label, on, pick)
	return builtin.Button{
		meta = { class = on and "epc-tab-on" or "epc-tab" },
		content = text(_(label), on and WHITE or MUTED),
		onClick = pick,
	}
end

local Content = react.RegisterRecipe("Kesso247EasyPlatformChoicesSettings", function()
	-- the hooks, always both: version is set on a click, so the rows show the new value
	local version = react.useState(0)
	local help = react.useState(false)
	local ok, node = pcall(function()
		local widths = measure()
		local show_help = help:old()
		local tabs = builtin.BoxLayout{ orientation = builtin.type.Orientation.Horizontal,
			meta = { class = "epc-set-row" }, children = {
				tab_button("epc_ms_tab_settings", not show_help, function() help:set(false) end),
				gap(4, 1),
				tab_button("epc_ms_tab_help", show_help, function() help:set(true) end),
			} }
		local body
		if show_help then
			body = page("epc_help_intro", widths.row, HELP, "rows", function(item) return help_row(item, widths) end)
		else
			body = page("epc_ms_hint", widths.row, settings.groups(), "settings", function(setting)
				return row(setting, widths, function() version:set(version:old() + 1) end)
			end)
		end
		return vertical({ block({ 4, 16, 16, 16 }, vertical({ tabs, gap(1, 10), body })) })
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
		title = "Platform Picker",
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
