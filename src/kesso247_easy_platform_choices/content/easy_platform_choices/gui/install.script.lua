-- The react-replacement-config's script (install.res.lua): hands the game install.late.
local ok, install = pcall(require, "kesso247_easy_platform_choices::/easy_platform_choices/gui/install.lua")
if not ok then
	debugPrint("[kesso247_easy_platform_choices] load failed: " .. tostring(install))
	install = { late = function() end }
end

function data()
	return install
end

return install
