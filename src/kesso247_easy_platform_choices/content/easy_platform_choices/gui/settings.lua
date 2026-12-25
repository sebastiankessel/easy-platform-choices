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
--   epc_symbols  Colour-blind mode  Off (1) / On (2), default Off
--   epc_debug  Debug log    Off (1) / On (2), default Off
--
-- Mod Settings (tuatara_mod_settings, another mod): when it is in the game, its window (a gear button at the
-- top left) switches each of these while the game runs. settings.register hands it this mod's page through its
-- hub: a plain table on the game's react module, field tuataraModSettings, made by whichever mod comes first
-- (the API in tuatara_mod_settings' gui/tuatara_mod_settings/hub.script.tl, version 1). This mod requires no
-- file of Mod Settings and works the same without it: nothing is then switched and every setting follows the
-- mod settings. A switched value applies at once (the icons redraw: settings.revision is in their signature).
-- The switched values that differ from the mod settings are kept in the save, in this mod's GUI save data, in
-- the format Mod Settings' own client uses: switchesVersion = 1, switches = "key=n;key=n" (n 1-based as the
-- params). A switch kept in the save wins over the mod settings at each load, until it is switched back in the
-- window. The debug log is switched for the session only, never saved: each load starts with the mod
-- settings' value, as a bug report asks for.
local settings = {}

local MOD_ID = "kesso247_easy_platform_choices"
local HUB_FIELD = "tuataraModSettings"
local SAVE_VERSION = 1

-- the params Mod Settings can switch, with the number of values each has in mod.json
local COUNTS = { epc_ctrl = 2, epc_shift = 2, epc_before = 2, epc_all = 3, epc_undo = 2, epc_track_side = 3,
	epc_goods = 2, epc_hide = 2, epc_size = 3, epc_symbols = 2, epc_debug = 2 }
local ORDER = { "epc_ctrl", "epc_shift", "epc_before", "epc_all", "epc_undo", "epc_track_side", "epc_goods",
	"epc_hide", "epc_size", "epc_symbols", "epc_debug" } -- mod.json order
local SESSION_ONLY = { epc_debug = true }
-- the 1-based value each param has when the params don't say (mod.json defaultIndex + 1)
local DEFAULTS = { epc_ctrl = 1, epc_shift = 1, epc_before = 1, epc_all = 2, epc_undo = 1, epc_track_side = 2,
	epc_goods = 1, epc_hide = 1, epc_size = 2, epc_symbols = 1, epc_debug = 1 }

local params -- this mod's params once read; false when they could not be read
local switched = {} -- key -> 1-based value switched in the game (Mod Settings), only where it differs
local revision = 0 -- bumped on every switch
local loaded, dirty, save_failed = false, false, false
local registered = false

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

--- Whether the buttons show passenger and cargo icons.
function settings.goods() return value("epc_goods") ~= 2 end

--- Whether platforms the line can't use get no button.
function settings.hide_unusable() return value("epc_hide") == 2 end

--- The buttons' size: "small", "normal" (default) or "large".
function settings.size()
	local v = value("epc_size")
	return v == 1 and "small" or v == 3 and "large" or "normal"
end

--- Colour-blind mode: symbols and white outlines, so no state depends on the line colour.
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

--- Switches param `key` to the 1-based value v for this game (Mod Settings' window). False when nothing changed.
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

--- The page's load (Mod Settings calls it once, on the main thread): takes the switches kept in the save.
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

--- The page's step (Mod Settings calls it every frame, on the main thread): writes a switch into the save.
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

-- a text through the game's translation (strings.json)
local function tr(key)
	return function() return _(key) end
end

-- a toggle for param `key` whose On is value `on` (1 or 2: its place in mod.json's values)
local function toggle(key, name, description, on)
	return {
		key = key,
		name = tr(name),
		description = tr(description),
		kind = "toggle",
		get = function() return (value(key) or DEFAULTS[key]) == on end,
		set = function(v) settings.switch(key, v and on or 3 - on) end,
	}
end

-- a choice for param `key`: labels = the values' text keys, in order
local function choice(key, name, description, labels)
	local choices = {}
	for i, label in ipairs(labels) do choices[i] = { value = i, label = tr(label) } end
	return {
		key = key,
		name = tr(name),
		description = tr(description),
		kind = "choice",
		choices = choices,
		get = function() return value(key) or DEFAULTS[key] end,
		set = function(v) settings.switch(key, v) end,
	}
end

--- Mod Settings' page for this mod (hub.script.tl's Page).
function settings.page()
	return {
		modId = MOD_ID,
		name = function() return "Easy Platform Choices" end,
		description = tr("epc_ms_about"),
		tags = { "Line", "Station" },
		settings = {
			toggle("epc_ctrl", "epc_ms_ctrl", "epc_ms_ctrl_desc", 1),
			toggle("epc_shift", "epc_ms_shift", "epc_ms_shift_desc", 1),
			toggle("epc_before", "epc_ms_before", "epc_ms_before_desc", 1),
			choice("epc_all", "epc_ms_all", "epc_ms_all_desc", { "epc_ms_off", "epc_ms_all_same", "epc_ms_all_every" }),
			toggle("epc_undo", "epc_ms_undo", "epc_ms_undo_desc", 1),
			choice("epc_track_side", "epc_ms_side", "epc_ms_side_desc",
				{ "epc_ms_off", "epc_ms_side_right", "epc_ms_side_left" }),
			toggle("epc_goods", "epc_ms_goods", "epc_ms_goods_desc", 1),
			toggle("epc_hide", "epc_ms_hide", "epc_ms_hide_desc", 2),
			choice("epc_size", "epc_ms_size", "epc_ms_size_desc",
				{ "epc_ms_size_small", "epc_ms_size_normal", "epc_ms_size_large" }),
			toggle("epc_symbols", "epc_ms_symbols", "epc_ms_symbols_desc", 2),
			toggle("epc_debug", "epc_ms_debug", "epc_ms_debug_desc", 2),
		},
		load = settings.load,
		step = settings.step,
		revision = settings.revision,
	}
end

-- the game's react module, the instance its UI uses: found as Mod Settings finds it (its hub.script.tl), in the
-- game's table of loaded modules by a path ending in gui/main/react.lua, so both look at the same table; one
-- that already holds a hub wins. Else, and when that table can't be read, require's.
local function react_module()
	local found, modules = pcall(function() return _ug_loadedModules end) -- luacheck: ignore 113
	local first = nil
	if found and type(modules) == "table" then
		for path, module in pairs(modules) do
			if type(path) == "string" and path:match("gui/main/react%.lua$") and type(module) == "table" then
				if module[HUB_FIELD] ~= nil then return module end
				first = first or module
			end
		end
	end
	return first or require("::/gui/main/react.lua")
end

--- Hands Mod Settings this mod's page, once (at GUI bootstrap: install.late). Not when the mod settings show
-- that Mod Settings isn't in the game, so nothing is written onto the game's react module without it (when they
-- can't be read, the page goes in: a table nobody reads does no harm). True when the page is in the hub.
function settings.register()
	if registered then return true end
	local ok, all = pcall(function() return api.engine.config.getModParams() end)
	if ok and type(all) == "table" and all.tuatara_mod_settings == nil then return false end
	local react = react_module()
	if type(react) ~= "table" then return false end
	local hub = react[HUB_FIELD]
	if hub == nil then
		hub = { apiVersion = 1, pages = {}, revision = 0 }
		react[HUB_FIELD] = hub
	end
	if type(hub) ~= "table" then return false end
	if type(hub.pages) ~= "table" then hub.pages = {} end
	hub.pages[MOD_ID] = settings.page()
	hub.revision = (tonumber(hub.revision) or 0) + 1
	registered = true
	return true
end

--- Forgets the params read, so the next question reads them again.
function settings.reset()
	params = nil
end

return settings
