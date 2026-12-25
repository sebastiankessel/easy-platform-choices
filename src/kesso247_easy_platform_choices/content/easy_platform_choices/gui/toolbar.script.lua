--- The settings button in the mod button area at the top of the screen, as in Seb's other mods. With K247 Control
-- Panel it draws nothing: the settings are on the panel's page for this mod (panel_page.lua). It also takes the
-- settings kept in the save and writes changes back, on the UI's step. It loads while the game UI starts, so
-- the window's module loads on the first click, inside pcall: an error is logged and never stops the game UI.
local P = "kesso247_easy_platform_choices::/easy_platform_choices/gui/"
local req = ug_require or require -- luacheck: ignore 113

local react = req("::/gui/main/react.lua")
local builtin = req("::/gui/main/builtin.lua")
local styleutil = req("::/gui/main/styleutil.tl")
local log = require(P .. "log.lua")
local settings = require(P .. "settings.lua")
local client = require(P .. "k247_client.lua")

local page_ok, page_err = pcall(function() require(P .. "panel_page.lua").register() end)
if not page_ok then log.once("no page in K247 Control Panel: " .. tostring(page_err)) end

local area_ok, area = pcall(req, "::/gui/main/main_mod_button_area.tl")
local extension = area_ok and type(area) == "table" and area.MainModButtonAreaExtension or nil

local function step()
	local ok, err = pcall(function()
		settings.load()
		settings.step()
	end)
	if not ok then log.once("settings in the save failed: " .. tostring(err)) end
end

-- the mod's own icon (tools/make_toolbar_icon.py draws it); a short text when it can't be shown
local function icon()
	local ok, node = pcall(function()
		return builtin.ImageView{
			meta = { styleSheet = styleutil.makeStyle{ size = { 26, 26 } } },
			path = P .. "epc_toolbar.tga",
			scaling = builtin.type.ImageViewScaling.AutoFit,
		}
	end)
	if ok then return node end
	log.once("toolbar icon failed: " .. tostring(node))
	return builtin.TextView{ text = "EPC" }
end

-- with the panel running (and icons shown there), one window has the settings: the panel's
local function open()
	if client.open() then return end
	local ok, err = pcall(function() require(P .. "settings_window.lua").open() end)
	if not ok then log.once("could not open the settings: " .. tostring(err)) end
end

local function button()
	if react.onStep then react.onStep(step) end -- also while the button is hidden
	local hidden = client.useHidden()
	local ok, node = pcall(function()
		if hidden then return builtin.BoxLayout{ orientation = builtin.type.Orientation.Horizontal, children = {} } end
		return builtin.BoxLayout{
			orientation = builtin.type.Orientation.Horizontal,
			children = {
				builtin.Button{
					meta = { class = "epc-toolbar", tooltip = "Easy Platform Choices\n" .. _("epc_ms_about") },
					content = icon(),
					onClick = open,
				},
			},
		}
	end)
	if ok then return node end
	log.once("toolbar button failed: " .. tostring(node))
	return builtin.BoxLayout{ children = {} }
end

local ModButton
if extension then
	ModButton = react.RegisterPluginRecipe(extension, "Kesso247EasyPlatformChoicesButton", button)
else
	log.once("mod button area not found; no settings button")
	ModButton = react.RegisterRecipe("Kesso247EasyPlatformChoicesButton", button)
end

local M = { ModButton = ModButton }

-- the game loads *.script.lua resources by calling data()
function data()
	return M
end

return M
