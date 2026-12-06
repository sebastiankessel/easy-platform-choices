--- The player's settings (the gear next to the mod in the game's mod list), from mod.json's params. The game
-- hands each param over as the 1-based index of the chosen value. Read once, on the first question; when the
-- params can't be read, every setting has its default.
--   epc_ctrl   Ctrl+click   On (1) / Off (2), default On
--   epc_shift  Shift+click  On (1) / Off (2), default On
--   epc_debug  Debug log    Off (1) / On (2), default Off
--   epc_track_side  Two-way tracks  Off (1) / Right-hand (2) / Left-hand (3), default Right-hand (user)
local settings = {}

local MOD_ID = "kesso247_easy_platform_choices"

local params -- this mod's params once read; false when they could not be read

local function read()
	if params ~= nil then return params end
	local ok, all = pcall(function() return api.engine.config.getModParams() end)
	local own = ok and type(all) == "table" and all[MOD_ID] or nil
	params = type(own) == "table" and own or false
	return params
end

local function value(key)
	local p = read()
	return p and p[key] or nil
end

--- {ctrl, shift}: which modifier clicks are switched on (actions.resolve's `enabled`).
function settings.modifiers()
	return { ctrl = value("epc_ctrl") ~= 2, shift = value("epc_shift") ~= 2 }
end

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

--- Forgets the params read, so the next question reads them again.
function settings.reset()
	params = nil
end

return settings
