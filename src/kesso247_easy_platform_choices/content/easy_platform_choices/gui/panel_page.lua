--- This mod's page in K247 Control Panel (k247_client.lua says what a page is): the same settings and help as in the
-- mod's own window, which stays for players without the Control Panel.
local P = "kesso247_easy_platform_choices::/easy_platform_choices/gui/"
local client = require(P .. "k247_client.lua")
local settings = require(P .. "settings.lua")

local panel_page = {}

panel_page.PAGE = {
	modId = "kesso247_easy_platform_choices",
	name = "Easy Platform Choices",
	intro = function() return _("epc_ms_hint") end,
	groups = function()
		local groups = {}
		for i, group in ipairs(settings.groups()) do
			local rows = {}
			for j, setting in ipairs(group.settings) do
				local options = {}
				for k, option in ipairs(setting.options) do options[k] = { value = option.value, label = _(option.label) } end
				rows[j] = { key = setting.key, name = _(setting.name), help = _(setting.help), description = _(setting.description),
					options = options,
					get = function() return settings.current(setting.key) end,
					set = function(value) settings.switch(setting.key, value) end }
			end
			groups[i] = { name = _(group.name), settings = rows }
		end
		return groups
	end,
	help = function() return require(P .. "settings_window.lua").help() end,
}

function panel_page.register() client.register(panel_page.PAGE) end

return panel_page
