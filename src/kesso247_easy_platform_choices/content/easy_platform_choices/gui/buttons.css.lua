-- The platform buttons' look. Selects only this mod's recipes. Colors come inline (look.lua): a node keeps an
-- inline style once it had one, so every button always gets an explicit color (probe A12).
local ssu = require("::/gui/main/stylesheetutil.lua")

local GUI = "kesso247_easy_platform_choices::/easy_platform_choices/gui/"

-- Nine-slice coordinates are in UI units, half the pixels of an @2x file (the game's fat_surface@2x.tga is 64 px
-- with slices { 0, 6, 26, 32 }). Run 4: the frame's slices were in pixels, so its edge covered the whole button.
-- a plain white square (epc_square@2x.tga, 16 x 16 px = 8 x 8 units): square corners, no drawn edge
local SURFACE = { fileName = GUI .. "epc_square.tga", horizontal = { 0, 2, 6, 8 }, vertical = { 0, 2, 6, 8 } }
-- a white frame (epc_frame@2x.tga, 8 x 8 units): its 1-unit edge is one opaque pixel and one at 55 %, about 1.5
-- screen pixels at 2x (R6: 1 was a little too thin), colored by borderColor
local FRAME = { fileName = GUI .. "epc_frame.tga", horizontal = { 0, 1, 7, 8 }, vertical = { 0, 1, 7, 8 } }

-- the "Button size" setting (buttons.SCALE in buttons.lua)
local SCALE = { small = 0.8, normal = 1, large = 1.3 }
local function scaled(n, f) return math.floor(n * f + 0.5) end

function data()
	local result = {}
	local a = ssu.makeAdder(result)
	-- the platform buttons, and the row's other buttons ("+3 alt", undo) in the same shape
	for _, recipe in ipairs({ "R::EpcPlatformButton ", "R::EpcRowButton " }) do
		a(recipe .. "Button!epc-btn", {
			backgroundImage1 = SURFACE,
			backgroundColor1 = { 0.31, 0.35, 0.39, 0.94 },
			margin = { 1, 1, 1, 1 },
		})
		a(recipe .. "Button!epc-ring", { borderImage = FRAME })
		a(recipe .. "BoxLayout!epc-line", { gravity = { 0.5, 0.5 } })
		a(recipe .. "TextView!epc-num", { color = { 1, 1, 1, 1 }, textAlignment = { 0.5, 0.5 }, gravity = { 0.5, 0.5 } })
		a(recipe .. "TextView!epc-mark", { color = { 1, 1, 1, 1 }, margin = { 0, 0, 0, 3 }, gravity = { 0.5, 0.5 } })
		a(recipe .. "TextView!epc-num-small", { fontSize = 13 })
		a(recipe .. "TextView!epc-num-large", { fontSize = 24 })
		for size, f in pairs(SCALE) do
			a(recipe .. "Button!epc-btn-" .. size, {
				padding = { 2, scaled(6, f), 2, scaled(6, f) },
				minSize = { scaled(46, f), scaled(34, f) },
				maxSize = { scaled(140, f), scaled(70, f) },
			})
			a(recipe .. "TextView!epc-len-" .. size, { color = { 1, 1, 1, 1 }, fontSize = scaled(11, f),
				textAlignment = { 0.5, 0.5 }, gravity = { 0.5, 0.5 } })
			a(recipe .. "TextView!epc-extra-" .. size, { color = { 1, 1, 1, 1 }, fontSize = scaled(14, f),
				textAlignment = { 0.5, 0.5 }, gravity = { 0.5, 0.5 } })
			a(recipe .. "ImageView!epc-arrow-" .. size, { size = { scaled(18, f), scaled(18, f) },
				margin = { 0, 0, 0, 4 }, gravity = { 0.5, 0.5 } })
			a(recipe .. "ImageView!epc-lead-" .. size, { size = { scaled(18, f), scaled(18, f) }, -- before the number
				margin = { 0, 4, 0, 0 }, gravity = { 0.5, 0.5 } })
			a(recipe .. "ImageView!epc-only-" .. size, { size = { scaled(20, f), scaled(20, f) }, gravity = { 0.5, 0.5 } })
			a(recipe .. "ImageView!epc-loop-" .. size, { size = { scaled(28, f), scaled(28, f) }, -- the opposite loop
				margin = { 0, 4, 0, 0 }, gravity = { 0.5, 0.5 } })
			a(recipe .. "ImageView!epc-goods-" .. size, { size = { scaled(14, f), scaled(14, f) },
				margin = { 0, 2, 0, 2 }, gravity = { 0.5, 0.5 } })
			-- the other lines on the platform (v2.0): a small tag with its own background, so its color shows on any button
			a(recipe .. "!epc-load-" .. size, { backgroundImage1 = SURFACE, padding = { 0, scaled(4, f), 0, scaled(4, f) },
				margin = { 1, 0, 0, 0 }, gravity = { 0.5, 0.5 } })
			a(recipe .. "TextView!epc-load-num-" .. size, { fontSize = scaled(11, f), textAlignment = { 0.5, 0.5 },
				gravity = { 0.5, 0.5 } })
			a(recipe .. "ImageView!epc-load-icon-" .. size, { size = { scaled(12, f), scaled(12, f) },
				margin = { 0, 3, 0, 0 }, gravity = { 0.5, 0.5 } })
		end
	end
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
		margin = { 0, 1, 0, 1 },
	})
	a("R::EpcPlatformPill !epc-mini-ring", { borderImage = FRAME })
	-- the number fills its mini button, centered (R4: a narrower text box sat left or right in it)
	for size, f in pairs(SCALE) do
		local side = { scaled(20, f), scaled(20, f) }
		a("R::EpcPlatformPill !epc-mini-" .. size, { minSize = side, maxSize = side })
		a("R::EpcPlatformPill TextView!epc-mini-num-" .. size, { fontSize = scaled(12, f), minSize = side, maxSize = side,
			textAlignment = { 0.5, 0.5 }, gravity = { 0.5, 0.5 } })
	end
	a("R::EpcPlatformPill TextView!epc-pill-more", { color = { 1, 1, 1, 1 }, margin = { 0, 0, 0, 3 }, gravity = { 0.5, 0.5 } })
	a("R::EpcPlatformPill ImageView!epc-pill-caret", { color = { 1, 1, 1, 1 }, size = { 14, 8 }, margin = { 2, 0, 1, 0 },
		gravity = { 0.5, 0 } })
	-- the map icon and our row above it, centered on each other (as the game centers its own icon's parts in
	-- R::LineVehicleManagerHudIconMaster): a wide row must not push the icon sideways (v1.1)
	a("R::EpcHudIconMaster !epc-stack", { gravity = { 0.5, 0.5 } })
	return result
end
