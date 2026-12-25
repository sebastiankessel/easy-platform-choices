--- How wide a text is: the game's TextViews don't wrap, and cut off what is wider than they are. The same as in
-- K247 Control Panel's text.lua.
local text_width = {}

-- How wide each letter from " " to "~" is in the game's font, Lato, in hundredths of the font size
local LETTERS = {
	26, 27, 38, 58, 58, 81, 72, 21, 27, 27, 43, 58, 23, 38, 24, 46, 58, 58, 58, 58, 58, 58, 58, 58,
	58, 58, 25, 27, 58, 58, 58, 45, 84, 68, 65, 67, 77, 58, 57, 74, 77, 28, 43, 67, 52, 93, 77, 81,
	61, 81, 63, 55, 60, 74, 68, 104, 65, 63, 61, 31, 46, 31, 58, 46, 40, 50, 56, 48, 56, 53, 36, 52,
	56, 24, 24, 51, 24, 83, 56, 57, 57, 56, 37, 44, 36, 56, 52, 79, 50, 52, 46, 31, 26, 31, 58,
}
-- letters of 2 bytes in UTF-8, Latin and others, small and capital, and of 3 bytes; on the safe side
local ACCENT, ACCENT_CAPITAL, CYRILLIC, CYRILLIC_CAPITAL, ASIAN = 60, 78, 66, 80, 100
local SPARE = 1.03

--- The size of body text at the player's "Text Scaling" (Settings, Interface): the game's font_scaling.css.lua.
function text_width.font_size()
	local ok, size = pcall(function()
		local class, classes = api.util.getFontScaleClass(), api.type["enum"].FontScaleClass
		return class == classes.Small and 14 or class == classes.Medium and 17 or 19
	end)
	return ok and size or 14
end

--- How wide a text is in the font "font-scale-body", a little on the safe side.
local function width_of(value)
	local width = 0
	for i = 1, #value do
		local b = value:byte(i)
		if b < 128 then width = width + (LETTERS[b - 31] or 0)
		elseif b >= 224 then width = width + ASIAN
		elseif b >= 208 then
			local capital = b == 208 and (value:byte(i + 1) or 0) < 176
			width = width + (capital and CYRILLIC_CAPITAL or CYRILLIC)
		elseif b >= 192 then
			local capital = b == 195 and (value:byte(i + 1) or 0) < 160
			width = width + (capital and ACCENT_CAPITAL or ACCENT)
		end
	end
	return math.ceil(width / 100 * text_width.font_size() * SPARE)
end
text_width.of = width_of

return text_width
