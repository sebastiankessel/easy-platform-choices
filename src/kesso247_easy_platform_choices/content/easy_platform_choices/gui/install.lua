--- Installs the platform buttons (react-replacement-config "late", install.res.lua). Chains onto what was
-- there before: another mod (Scramjet Line View) may have replaced the same recipes earlier (probe, build
-- 40444). An error here leaves the game's UI as it was.
local P = "kesso247_easy_platform_choices::/easy_platform_choices/gui/"
local buttons = require(P .. "buttons.lua")
local log = require(P .. "log.lua")

local install = {}

-- replaces `recipe` with make(draw_previous); draw_previous calls the earlier replacement, else the original
local function chain(rapi, react, recipe, name, make)
	local id = react.GetRecipeId(recipe)
	local before = _react and _react.recipeReplace and _react.recipeReplace[id] or nil
	if before ~= nil then log.once("another mod replaced " .. name .. "; drawing it inside ours") end
	local function draw_previous(...)
		if before ~= nil then return before(...) end
		return react.CallOriginalRecipe(recipe, ...)
	end
	rapi.ReplaceRecipe(recipe, make(draw_previous))
end

function install.late(rapi)
	local ok, err = pcall(function()
		local react = require("::/gui/main/react.lua")
		local hud = require("::/gui/line_vehicle_mgmt/manager_hud_util.tl")
		local manager_window = require("::/gui/line_vehicle_mgmt/manager_window.tl")
		chain(rapi, react, hud.LineVehicleManagerHudIconMaster, "LineVehicleManagerHudIconMaster", buttons.master)
		chain(rapi, react, manager_window.ManagerWindowContent, "ManagerWindowContent", buttons.window)
		log.once("installed")
	end)
	if not ok then log.once("install failed: " .. tostring(err)) end
end

return install
