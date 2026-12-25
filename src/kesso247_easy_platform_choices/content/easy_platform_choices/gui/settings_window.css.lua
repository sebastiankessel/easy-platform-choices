-- The look of the settings button and window: this mod's own classes only, in the colors of Line Name Studio.
local ssu = require("::/gui/main/stylesheetutil.lua")

function data()
	local result = {}
	local a = ssu.makeAdder(result)
	a("Window#kesso247-epc-window", { anchorPoint = { 0.5, 0.5 }, gravity = { 0.5, 0.5 } })
	a("BoxLayout!epc-set-col, BoxLayout!epc-set-row", { gravity = { 0, 0 } })
	a("!epc-set-col > *", { gravity = { 0, 0 } })
	a("!epc-set-row > *", { gravity = { 0, 0.5 } })
	-- the values not chosen are quiet, so the chosen one stands out
	a("Button!epc-set", { backgroundColor1 = { 0.114, 0.129, 0.153, 1 }, borderColor = { 0.263, 0.306, 0.349, 1 } })
	a("Button!epc-set:hover", { backgroundColor1 = { 0.322, 0.376, 0.431, 1 }, borderColor = { 0.616, 0.765, 0.918, 1 } })
	a("Button!epc-set-on", { backgroundColor1 = { 0.227, 0.388, 0.565, 1 }, borderColor = { 0.498, 0.698, 0.902, 1 } })
	a("Button!epc-set-on:hover", { backgroundColor1 = { 0.267, 0.455, 0.659, 1 }, borderColor = { 1, 1, 1, 1 } })
	-- tabs: no button frame, the open one on a strip
	local none = { 0, 0, 0, 0 }
	a("Button!epc-tab", { backgroundColor1 = none, borderColor = none })
	a("Button!epc-tab:hover", { backgroundColor1 = none, borderColor = { 0.451, 0.537, 0.627, 1 } })
	a("Button!epc-tab-on, Button!epc-tab-on:hover", { backgroundColor1 = { 0.227, 0.278, 0.325, 1 }, borderColor = none })
	local ok, colors = pcall(function()
		return api.gui.genericRep.get(api.gui.genericRep.find("::/gui/main/default_colors.gres")).data
	end)
	if ok and colors then
		-- filled like the other buttons up there (a plain Button has no fill)
		a("Button!epc-toolbar", { backgroundColor1 = colors.BaseDark })
		a("Button!epc-toolbar:hover", { backgroundColor1 = colors.BaseDarkMedium })
	end
	return result
end
