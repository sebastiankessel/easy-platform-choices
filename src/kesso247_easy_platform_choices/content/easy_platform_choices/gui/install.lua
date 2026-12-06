--- Installs the platform buttons (react-replacement-config "late", install.res.lua). Chains onto what was
-- there before: another mod (Scramjet Line View) may have replaced the same recipes earlier (probe, build
-- 40444). An error here leaves the game's UI as it was.
local P = "kesso247_easy_platform_choices::/easy_platform_choices/gui/"
local buttons = require(P .. "buttons.lua")
local log = require(P .. "log.lua")

local install = {}

-- replaces `recipe` with make(draw_previous); draw_previous calls the earlier replacement, else the original.
-- The way back to the original: the game's react.lua keeps each recipe's original drawing function in
-- _react.originalRecipeFn[id], and react.CallOriginalRecipe looks it up there at every call (react.lua 457-465,
-- build 40444). Another mod can break that lookup (issue 10: "react.lua:464: attempt to call field '?'", and the
-- Line Manager window opened empty; Station Builder: Rail & Road ships an old copy of react.lua). So the function
-- is taken once here, while the lookup still works, and CallOriginalRecipe is only the fallback. If nothing can
-- draw the recipe, draw_previous logs once, returns nil, and hands the recipe back to the game (or the earlier
-- replacement): the window or icon is drawn as without this mod from the next time it opens.
local function chain(rapi, react, recipe, name, make)
	local id = react.GetRecipeId(recipe)
	local replace = _react and _react.recipeReplace or nil
	local originals = _react and _react.originalRecipeFn or nil
	local before = replace and id ~= nil and replace[id] or nil
	local captured = originals and id ~= nil and originals[id] or nil
	if type(captured) ~= "function" then captured = nil end
	local call_original = react.CallOriginalRecipe
	if before == nil and captured == nil and type(call_original) ~= "function" then
		log.once("can't draw the game's " .. name .. " (CallOriginalRecipe missing); leaving it alone")
		return false
	end
	if before ~= nil then log.once("another mod replaced " .. name .. "; drawing it inside ours") end
	local function original(...)
		local err = "CallOriginalRecipe missing"
		if captured then
			local ok, node = pcall(captured, ...)
			if ok then return true, node end
			err = node
		end
		if type(call_original) == "function" then
			local ok, node = pcall(call_original, recipe, ...)
			if ok then return true, node end
			err = node
		end
		return false, err
	end
	local mine = nil -- what ReplaceRecipe stored for this recipe: ours, or another mod's wrapper of ours
	local function give_back()
		if replace == nil or id == nil then return end
		local now = replace[id]
		if now ~= nil and now ~= mine then return end -- a later mod replaced it on top of ours: leave theirs
		replace[id] = before
		log.once("gave " .. name .. " back to the game; it draws as without this mod from the next time it opens")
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
		pcall(give_back)
		return nil
	end
	rapi.ReplaceRecipe(recipe, make(draw_previous))
	if replace and id ~= nil then mine = replace[id] end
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
