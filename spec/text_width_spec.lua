-- text_width: how wide a text is, by letter and by the game's "Text Scaling".
describe("text_width", function()
	-- seen cut off in the game in K247 Control Panel (Seb, 2026-12-25); 31.355 wide in Lato for each unit of the size
	local COST, COST_WIDTH = "The price of each unit you move. You pay when the goods have moved.", 31.355

	it("is never less than the real width, at each text size", function()
		local text_width = load_mod("text_width")
		local class
		api.util = api.util or {}
		api.type.enum = api.type.enum or {}
		api.type.enum.FontScaleClass = { Small = 0, Medium = 1, Large = 2 }
		api.util.getFontScaleClass = function() return class end
		for i, size in ipairs({ 14, 17, 19 }) do
			class = i - 1
			assert.are.equal(size, text_width.font_size())
			assert.is_true(text_width.of(COST) >= COST_WIDTH * size)
			assert.is_true(text_width.of(COST) < COST_WIDTH * size * 1.1)
		end
		api.util.getFontScaleClass = nil
		assert.are.equal(14, text_width.font_size())
	end)
end)
