--- Installs the platform buttons (react-replacement-config "late", install.res.lua). Chains onto what was
-- there before: another mod (Scramjet Line View) may have replaced the same recipes earlier (probe, build
-- 40444). An error here leaves the game's UI as it was.
local P = "kesso247_easy_platform_choices::/easy_platform_choices/gui/"
local buttons = require(P .. "buttons.lua")
local log = require(P .. "log.lua")
local settings = require(P .. "settings.lua")

local install = {}

-- replaces `recipe` with make(draw_previous); draw_previous calls the earlier replacement, else the original.
-- The way back to the original: the game's react.lua keeps each recipe's original drawing function in
-- _react.originalRecipeFn[id], and react.CallOriginalRecipe looks it up there at every call (react.lua 457-465,
-- build 40444). With some mod lists that lookup fails (issue 10: "react.lua:464: attempt to call field '?'", and
-- the Line Manager window opened empty). It can fail because the react module this mod gets does not know the
-- recipe (GetRecipeId gives nil), so the id is not taken from it: ReplaceRecipe goes through the game's own code,
-- and the slot of _react.recipeReplace it fills names the recipe's real id. With that id this mod takes the
-- earlier replacement and the original function itself, and CallOriginalRecipe is only the fallback.
-- If, after replacing, there is a known id but nothing to draw, the recipe goes straight back to the game. If
-- drawing fails later, draw_previous logs once, returns nil, and hands the recipe back to the game (or the earlier
-- replacement): the window or icon is drawn as without this mod from the next time it opens.
local function chain(rapi, react, recipe, name, make)
	local replace = _react and _react.recipeReplace or nil
	local originals = _react and _react.originalRecipeFn or nil
	local call_original = react.CallOriginalRecipe
	local id = react.GetRecipeId(recipe)
	local function original_of(key)
		local fn = originals and key ~= nil and originals[key] or nil
		return type(fn) == "function" and fn or nil
	end
	local before = replace and id ~= nil and replace[id] or nil
	local captured = original_of(id)
	if before == nil and captured == nil and type(call_original) ~= "function" then
		log.once("can't draw the game's " .. name .. " (CallOriginalRecipe missing); leaving it alone")
		return false
	end
	local snapshot = {}
	if replace then
		for k, v in pairs(replace) do snapshot[k] = v end
	end

	local key, mine = id, nil -- the recipe's slot in _react.recipeReplace, and what ReplaceRecipe put there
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
	local function give_back()
		if replace == nil or key == nil then return false end
		local now = replace[key]
		if now ~= nil and now ~= mine then return false end -- a later mod replaced it on top of ours: leave theirs
		replace[key] = before
		return true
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
		local back, gave = pcall(give_back)
		if back and gave then
			log.once("gave " .. name .. " back to the game; it draws as without this mod from the next time it opens")
		end
		return nil
	end
	local ours = make(draw_previous)
	rapi.ReplaceRecipe(recipe, ours)

	if replace then
		-- the slot ReplaceRecipe filled: ours, else the one slot that changed (a mod may wrap what is stored)
		if key == nil or replace[key] == snapshot[key] then
			local found, changed, count = nil, nil, 0
			for k, v in pairs(replace) do
				if v == ours then found = k end
				if v ~= snapshot[k] then changed, count = k, count + 1 end
			end
			key = found or (count == 1 and changed or nil)
			if key ~= nil and id == nil then log.once("found " .. name .. " without react.GetRecipeId") end
		end
		if key ~= nil then
			mine = replace[key]
			before = snapshot[key]
			captured = original_of(key) or captured
			if before == nil and captured == nil then
				replace[key] = nil
				log.once("can't draw the game's " .. name .. " (no original function); leaving it alone")
				return false
			end
		end
	end
	if before ~= nil then log.once("another mod replaced " .. name .. "; drawing it inside ours") end
	return true
end

function install.late(rapi)
	-- Mod Settings' page (when that mod is in the game): its own pcall, so a failure there installs the buttons
	local registered, rerr = pcall(settings.register)
	if not registered then log.once("Mod Settings page failed: " .. tostring(rerr)) end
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
