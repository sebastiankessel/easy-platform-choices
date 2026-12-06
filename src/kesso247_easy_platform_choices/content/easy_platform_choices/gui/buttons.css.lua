-- The platform buttons' look. Selects only this mod's recipes. Colours come inline (look.lua): a node keeps an
-- inline style once it had one, so every button always gets an explicit colour (probe A12).
local ssu = require("::/gui/main/stylesheetutil.lua")

local GUI = "kesso247_easy_platform_choices::/easy_platform_choices/gui/"

-- Nine-slice coordinates are in UI units, half the pixels of an @2x file (the game's fat_surface@2x.tga is 64 px
-- with slices { 0, 6, 26, 32 }). Run 4: the frame's slices were in pixels, so its edge covered the whole button.
-- a plain white square (epc_square@2x.tga, 16 x 16 px = 8 x 8 units): square corners, no drawn edge
local SURFACE = { fileName = GUI .. "epc_square.tga", horizontal = { 0, 2, 6, 8 }, vertical = { 0, 2, 6, 8 } }
-- a white frame (epc_frame@2x.tga, 8 x 8 units): its 1-unit edge is one opaque pixel and one at 55 %, about 1.5
-- screen pixels at 2x (R6: 1 was a little too thin), coloured by borderColor
local FRAME = { fileName = GUI .. "epc_frame.tga", horizontal = { 0, 1, 7, 8 }, vertical = { 0, 1, 7, 8 } }

function data()
	local result = {}
	local a = ssu.makeAdder(result)
	a("R::EpcPlatformButton Button!epc-btn", {
		backgroundImage1 = SURFACE,
		backgroundColor1 = { 0.31, 0.35, 0.39, 0.94 },
		padding = { 2, 6, 2, 6 },
		minSize = { 46, 34 },
		maxSize = { 120, 52 },
		margin = { 1, 1, 1, 1 },
	})
	a("R::EpcPlatformButton Button!epc-ring", { borderImage = FRAME })
	a("R::EpcPlatformButton BoxLayout!epc-line", { gravity = { 0.5, 0.5 } })
	a("R::EpcPlatformButton TextView!epc-num", { color = { 1, 1, 1, 1 }, textAlignment = { 0.5, 0.5 }, gravity = { 0.5, 0.5 } })
	a("R::EpcPlatformButton TextView!epc-mark", { color = { 1, 1, 1, 1 }, margin = { 0, 0, 0, 3 }, gravity = { 0.5, 0.5 } })
	a("R::EpcPlatformButton TextView!epc-len", { color = { 1, 1, 1, 1 }, fontSize = 11, textAlignment = { 0.5, 0.5 },
		gravity = { 0.5, 0.5 } })
	a("R::EpcPlatformButton ImageView!epc-arrow", { size = { 18, 18 }, margin = { 0, 0, 0, 4 }, gravity = { 0.5, 0.5 } })
	-- a collapsed station far out (Task 8): a dark plate with one numbered mini button per platform, in the
	-- buttons' own looks, and a caret under them (R4)
	a("R::EpcPlatformPill Button!epc-pill", {
		backgroundImage1 = SURFACE,
		backgroundColor1 = { 0.14, 0.19, 0.26, 0.94 },
		padding = { 4, 5, 1, 5 },
		margin = { 1, 1, 1, 1 },
	})
	a("R::EpcPlatformPill BoxLayout!epc-pill-row", { gravity = { 0.5, 0.5 } })
	a("R::EpcPlatformPill !epc-mini", {
		backgroundImage1 = SURFACE,
		padding = { 0, 0, 0, 0 },
		minSize = { 20, 20 },
		maxSize = { 20, 20 },
		margin = { 0, 1, 0, 1 },
	})
	a("R::EpcPlatformPill !epc-mini-ring", { borderImage = FRAME })
	-- the number fills its mini button, centred (R4: a narrower text box sat left or right in it)
	a("R::EpcPlatformPill TextView!epc-mini-num", { fontSize = 12, minSize = { 20, 20 }, maxSize = { 20, 20 },
		textAlignment = { 0.5, 0.5 }, gravity = { 0.5, 0.5 } })
	a("R::EpcPlatformPill TextView!epc-pill-more", { color = { 1, 1, 1, 1 }, margin = { 0, 0, 0, 3 }, gravity = { 0.5, 0.5 } })
	a("R::EpcPlatformPill ImageView!epc-pill-caret", { color = { 1, 1, 1, 1 }, size = { 14, 8 }, margin = { 2, 0, 1, 0 },
		gravity = { 0.5, 0 } })
	-- the map icon and our row above it, centred on each other (as the game centres its own icon's parts in
	-- R::LineVehicleManagerHudIconMaster): a wide row must not push the icon sideways (v1.1)
	a("R::EpcHudIconMaster !epc-stack", { gravity = { 0.5, 0.5 } })
	return result
end
