--- The player's settings (the gear next to the mod in the game's mod list), from mod.json's params. The game
-- hands each param over as the 1-based index of the chosen value. Read once, on the first question; when the
-- params can't be read, every setting has its default.
--   epc_ctrl   Ctrl+click   On (1) / Off (2), default On
--   epc_shift  Shift+click  On (1) / Off (2), default On
--   epc_before Ctrl+Shift+click  On (1) / Off (2), default On
--   epc_all    All platforms button  Off (1) / Same direction (2) / All platforms (3), default Same direction (Seb)
--   epc_undo   Undo button  On (1) / Off (2), default On
--   epc_track_side  Two-way tracks  Off (1) / Right-hand (2) / Left-hand (3), default Right-hand (user)
--   epc_goods  Passenger and cargo icons  On (1) / Off (2), default On
--   epc_hide   Hide unusable platforms  Off (1) / On (2), default Off
--   epc_size   Button size  Small (1) / Normal (2) / Large (3), default Normal
--   epc_symbols  Color-blind mode  Off (1) / On (2), default Off
--   epc_traffic  Lines per platform  Off (1) / Number (2) / Number and color (3), default Number and color
--   epc_suggest  Suggested platform  On (1) / Off (2), default On
--   epc_facing   Wrong-side warning  On (1) / Off (2), default On
--   epc_return   Return trip button  On (1) / Off (2), default On
--   epc_debug  Debug log    Off (1) / On (2), default Off
--
-- The mod's own window (settings_window.lua, opened from the toolbar) switches each of these while the game runs.
-- A switched value applies at once (the icons redraw: settings.revision is in their signature). The switched
-- values that differ from the params are kept in the save, in this mod's GUI save data: switchesVersion = 1,
-- switches = "key=n;key=n" (n 1-based as the params). That is the format v1.2 used when the Mod Settings mod did
-- the switching, so choices made there stay. A switch kept in the save wins over the params at each load, until it
-- is switched back in the window. The debug log is switched for the session only, never saved: each load starts
-- with the param's value, as a bug report asks for.
local settings = {}

local MOD_ID = "kesso247_easy_platform_choices"
local SAVE_VERSION = 1

-- the params the window can switch, with the number of values each has in mod.json
local COUNTS = { epc_ctrl = 2, epc_shift = 2, epc_before = 2, epc_all = 3, epc_undo = 2, epc_return = 2, epc_traffic = 3,
	epc_suggest = 2, epc_facing = 2, epc_track_side = 3,
	epc_goods = 2, epc_hide = 2, epc_size = 3, epc_symbols = 2, epc_debug = 2 }
local ORDER = { "epc_ctrl", "epc_shift", "epc_before", "epc_all", "epc_undo", "epc_return", "epc_traffic",
	"epc_suggest", "epc_facing", "epc_track_side", "epc_goods",
	"epc_hide", "epc_size", "epc_symbols", "epc_debug" } -- mod.json order
local SESSION_ONLY = { epc_debug = true }
-- the 1-based value each param has when the params don't say (mod.json defaultIndex + 1)
local DEFAULTS = { epc_ctrl = 1, epc_shift = 1, epc_before = 1, epc_all = 2, epc_undo = 1, epc_return = 1, epc_traffic = 3,
	epc_suggest = 1, epc_facing = 1, epc_track_side = 2,
	epc_goods = 1, epc_hide = 1, epc_size = 2, epc_symbols = 1, epc_debug = 1 }

local params -- this mod's params once read; false when they could not be read
local switched = {} -- key -> 1-based value switched in the window, only where it differs
local revision = 0 -- bumped on every switch
local loaded, dirty, save_failed = false, false, false

local function read()
	if params ~= nil then return params end
	local ok, all = pcall(function() return api.engine.config.getModParams() end)
	local own = ok and type(all) == "table" and all[MOD_ID] or nil
	params = type(own) == "table" and own or false
	return params
end

-- the value in the mod settings, 1-based, or nil when the params don't say
local function param(key)
	local p = read()
	local v = p and tonumber(p[key]) or nil
	return v and math.floor(v) or nil
end

-- the value now: switched in the game, else the mod settings
local function value(key)
	return switched[key] or param(key)
end

--- {ctrl, shift, before}: which modifier clicks are switched on (actions.resolve's `enabled`).
function settings.modifiers()
	return { ctrl = value("epc_ctrl") ~= 2, shift = value("epc_shift") ~= 2, before = value("epc_before") ~= 2 }
end

--- What the button that adds a station's platforms as alternatives offers: "same" (those in the same direction,
-- default), "all", or nil (Off: no button).
function settings.alternatives()
	local v = value("epc_all")
	if v == 1 then return nil end
	return v == 3 and "all" or "same"
end

--- Whether the undo button shows after a click.
function settings.undo() return value("epc_undo") ~= 2 end

--- Whether a line without a way back gets the button that adds it.
function settings.return_trip() return value("epc_return") ~= 2 end

--- How the buttons show the other lines on a platform: "color" (default), "number", or nil (Off).
function settings.traffic()
	local v = value("epc_traffic")
	if v == 1 then return nil end
	return v == 2 and "number" or "color"
end

--- Whether a star marks the platform that suits the line best.
function settings.suggest() return value("epc_suggest") ~= 2 end

--- Whether a stop that faces against the line's direction gets a warning.
function settings.facing() return value("epc_facing") ~= 2 end

--- Whether the buttons show passenger and cargo icons.
function settings.goods() return value("epc_goods") ~= 2 end

--- Whether platforms the line can't use get no button.
function settings.hide_unusable() return value("epc_hide") == 2 end

--- The buttons' size: "small", "normal" (default) or "large".
function settings.size()
	local v = value("epc_size")
	return v == 1 and "small" or v == 3 and "large" or "normal"
end

--- Color-blind mode: symbols and white outlines, so no state depends on the line color.
function settings.symbols() return value("epc_symbols") == 2 end

--- Whether the debug log is on.
function settings.debug()
	return value("epc_debug") == 2
end

--- The side trains keep to on two-way tracks, as the player says: "right" (default), "left", or nil (Off: no
-- arrow there).
function settings.track_side()
	local v = value("epc_track_side")
	if v == 1 then return nil end
	if v == 3 then return "left" end
	return "right"
end

--- A number that changes whenever a setting is switched in the game, for what is drawn from the settings.
function settings.revision()
	return revision
end

--- Switches param `key` to the 1-based value v for this game (the settings window). False when nothing changed.
function settings.switch(key, v)
	v = tonumber(v)
	if COUNTS[key] == nil or v == nil then return false end
	v = math.floor(v)
	if v < 1 or v > COUNTS[key] then return false end
	local new = v
	if v == (param(key) or DEFAULTS[key]) then new = nil end -- the mod settings' value: nothing switched
	if switched[key] == new then return false end
	switched[key] = new
	revision = revision + 1
	if not SESSION_ONLY[key] then dirty = true end
	return true
end

-- the switches to keep in the save: "key=n;key=n"
local function switches_text()
	local parts = {}
	for _i, key in ipairs(ORDER) do
		if not SESSION_ONLY[key] and switched[key] ~= nil then parts[#parts + 1] = key .. "=" .. switched[key] end
	end
	return table.concat(parts, ";")
end

--- Called on the toolbar button's steps, does its work once: takes the switches kept in the save.
function settings.load()
	if loaded or save_failed then return end
	local ok, data = pcall(function() return api.gui.game.getGuiSaveData(MOD_ID) end)
	if not ok then
		save_failed = true -- nothing is written this session, so the save keeps what it had
		return
	end
	loaded = true
	if type(data) ~= "table" or tonumber(data.switchesVersion) ~= SAVE_VERSION or type(data.switches) ~= "string" then
		return
	end
	-- a setting already switched in this session (before the load) keeps its value, and stays to be saved
	local was_dirty, before = dirty, {}
	for key, v in pairs(switched) do before[key] = v end
	for key, n in string.gmatch(data.switches, "([%w_]+)=(%d+)") do
		if not SESSION_ONLY[key] and before[key] == nil then settings.switch(key, n) end
	end
	dirty = was_dirty
end

--- Called on the toolbar button's steps: writes a switch into the save.
function settings.step()
	if not dirty or not loaded or save_failed then return end
	dirty = false
	local ok, data = pcall(function() return api.gui.game.getGuiSaveData(MOD_ID) end)
	if not ok then
		save_failed = true -- writing now would drop what else the save keeps for this mod
		return
	end
	local copy = {}
	if type(data) == "table" then
		for k, v in pairs(data) do copy[k] = v end
	end
	copy.switchesVersion = SAVE_VERSION
	copy.switches = switches_text()
	if not pcall(function() api.gui.game.setGuiSaveData(MOD_ID, copy) end) then save_failed = true end
end

--- The 1-based value param `key` has now.
function settings.current(key)
	return value(key) or DEFAULTS[key]
end

-- name, help (the short explanation under the name) and description (the tooltip) are strings.json keys.
-- an on/off setting whose On is value `on` (1 or 2: its place in mod.json's values); Off is always shown first
local function toggle(key, name, help, description, on)
	return { key = key, name = name, help = help, description = description,
		options = { { value = 3 - on, label = "epc_ms_off" }, { value = on, label = "epc_ms_on" } } }
end

-- a setting with several values: labels in the values' order
local function choice(key, name, help, description, labels)
	local options = {}
	for i, label in ipairs(labels) do options[i] = { value = i, label = label } end
	return { key = key, name = name, help = help, description = description, options = options }
end

local GROUPS = {
	{ name = "epc_ms_group_clicks", settings = {
		toggle("epc_ctrl", "epc_ms_ctrl", "epc_ms_ctrl_help", "epc_ms_ctrl_desc", 1),
		toggle("epc_shift", "epc_ms_shift", "epc_ms_shift_help", "epc_ms_shift_desc", 1),
		toggle("epc_before", "epc_ms_before", "epc_ms_before_help", "epc_ms_before_desc", 1),
	} },
	{ name = "epc_ms_group_extra", settings = {
		choice("epc_all", "epc_ms_all", "epc_ms_all_help", "epc_ms_all_desc",
			{ "epc_ms_off", "epc_ms_all_same", "epc_ms_all_every" }),
		toggle("epc_undo", "epc_ms_undo", "epc_ms_undo_help", "epc_ms_undo_desc", 1),
		toggle("epc_return", "epc_ms_return", "epc_ms_return_help", "epc_ms_return_desc", 1),
	} },
	{ name = "epc_ms_group_choice", settings = {
		choice("epc_traffic", "epc_ms_traffic", "epc_ms_traffic_help", "epc_ms_traffic_desc",
			{ "epc_ms_off", "epc_ms_traffic_number", "epc_ms_traffic_color" }),
		toggle("epc_suggest", "epc_ms_suggest", "epc_ms_suggest_help", "epc_ms_suggest_desc", 1),
		toggle("epc_facing", "epc_ms_facing", "epc_ms_facing_help", "epc_ms_facing_desc", 1),
	} },
	{ name = "epc_ms_group_look", settings = {
		choice("epc_size", "epc_ms_size", "epc_ms_size_help", "epc_ms_size_desc",
			{ "epc_ms_size_small", "epc_ms_size_normal", "epc_ms_size_large" }),
		choice("epc_track_side", "epc_ms_side", "epc_ms_side_help", "epc_ms_side_desc",
			{ "epc_ms_off", "epc_ms_side_right", "epc_ms_side_left" }),
		toggle("epc_goods", "epc_ms_goods", "epc_ms_goods_help", "epc_ms_goods_desc", 1),
		toggle("epc_hide", "epc_ms_hide", "epc_ms_hide_help", "epc_ms_hide_desc", 2),
		toggle("epc_symbols", "epc_ms_symbols", "epc_ms_symbols_help", "epc_ms_symbols_desc", 2),
	} },
	{ name = "epc_ms_group_problem", settings = {
		toggle("epc_debug", "epc_ms_debug", "epc_ms_debug_help", "epc_ms_debug_desc", 2),
	} },
}

--- The window's settings in groups, in order: { name, settings = { { key, name, help, description,
-- options = { { value, label } } } } }; the texts are strings.json keys.
function settings.groups() return GROUPS end

--- Forgets the params read, so the next question reads them again.
function settings.reset()
	params = nil
end

return settings
