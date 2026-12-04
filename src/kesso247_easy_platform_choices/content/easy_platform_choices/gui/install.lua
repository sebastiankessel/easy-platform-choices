--- Installs the platform buttons (react-replacement-config "late", install.res.lua). Chains onto what was
-- there before: another mod (Scramjet Line View) may have replaced the same recipes earlier (probe, build
-- 40444). An error here leaves the game's UI as it was.
local P = "kesso247_easy_platform_choices::/easy_platform_choices/gui/"
local buttons = require(P .. "buttons.lua")
local log = require(P .. "log.lua")

local install = {}

-- replaces `recipe` with make(draw_previous); draw_previous calls the earlier replacement, else the original.
-- Another mod can break the way back to the original (Station Builder: Rail & Road ships an old copy of
-- react.CallOriginalRecipe): then draw_previous logs once and returns nil, and the recipe is left alone when
-- there is nothing it could draw.
local function chain(rapi, react, recipe, name, make)
	local id = react.GetRecipeId(recipe)
	local before = _react and _react.recipeReplace and _react.recipeReplace[id] or nil
	local call_original = react.CallOriginalRecipe
	if before == nil and type(call_original) ~= "function" then
		log.once("can't draw the game's " .. name .. " (CallOriginalRecipe missing); leaving it alone")
		return false
	end
	if before ~= nil then log.once("another mod replaced " .. name .. "; drawing it inside ours") end
	local function original(...)
		if type(call_original) ~= "function" then return false, "CallOriginalRecipe missing" end
		return pcall(call_original, recipe, ...)
	end
	local function draw_previous(...)
		if before ~= nil then
			local ok, node = pcall(before, ...)
			if ok then return node end
			log.once("the other mod's " .. name .. " failed, drawing the game's: " .. tostring(node))
		end
		local ok, node = original(...)
		if ok then return node end
		log.once("can't draw the game's " .. name .. ": " .. tostring(node))
		return nil
	end
	rapi.ReplaceRecipe(recipe, make(draw_previous))
	return true
end

function install.late(rapi)
	local ok, err = pcall(function()
		local react = require("::/gui/main/react.lua")
		local hud = require("::/gui/line_vehicle_mgmt/manager_hud_util.tl")
		local manager_window = require("::/gui/line_vehicle_mgmt/manager_window.tl")
		local icons = chain(rapi, react, hud.LineVehicleManagerHudIconMaster, "LineVehicleManagerHudIconMaster",
			buttons.master)
		-- without the icons the window watch has nothing to do: leave the window alone too
		if icons then chain(rapi, react, manager_window.ManagerWindowContent, "ManagerWindowContent", buttons.window) end
		log.once(icons and "installed" or "not installed")
	end)
	if not ok then log.once("install failed: " .. tostring(err)) end
end

return install
