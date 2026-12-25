-- k247_loop.lua, the rule Platform Picker and Line Names share. Copy this spec along with it.
describe("k247_loop", function()
	local loop
	before_each(function()
		mock.reset()
		unload_mod()
		loop = load_mod("k247_loop")
	end)

	local function points(list)
		local out = {}
		for i, p in ipairs(list) do out[i] = { x = p[1], y = p[2], group = p[3] or i } end
		return out
	end
	local function of(list) return loop.of_points(points(list)) end

	it("tells the direction of a round line", function()
		assert.are.equal("ccw", of({ { 0, 0 }, { 100, 0 }, { 100, 100 }, { 0, 100 } }))
		assert.are.equal("cw", of({ { 0, 0 }, { 0, 100 }, { 100, 100 }, { 100, 0 } }))
		assert.are.equal("cw", of({ { 0, 0 }, { 394, 445 }, { 420, 90 } })) -- Seb's test, 2026-12-25
		assert.are.equal("cw", of({ { 0, 50 }, { 50, 100 }, { 100, 50 } })) -- three sides of a block
	end)

	it("finds no loop in a line along a street, bent or straight, or out and back", function()
		assert.is_nil(of({ { 0, 0 }, { 100, 0 }, { 200, 0 } }))
		assert.is_nil(of({ { 0, 0 }, { 100, 10 }, { 200, 60 } }))
		assert.is_nil(of({ { 0, 0 }, { 100, 0 }, { 10, 0 } })) -- no way round
		assert.is_nil(of({ { 0, 0 }, { 100, 0 } }))
		assert.is_nil(of({ { 0, 0, 1 }, { 100, 0, 2 }, { 100, 100, 3 }, { 100, 0, 2 } }))
		assert.is_nil(loop.of_points({ { group = 1, x = 0, y = 0 }, { group = 2 }, { group = 3, x = 5, y = 5 } }))
	end)

	it("reads a line of the game", function()
		local stops = {}
		for i, p in ipairs({ { 0, 0 }, { 0, 100 }, { 100, 100 } }) do
			mock.station_group(i, { 10 + i })
			mock.entity(10 + i, { STATION = { catchmentAreas = { { position = { x = p[1], y = p[2] } } } } })
			stops[i] = { stationGroup = i, station = 0, terminal = 0 }
		end
		mock.entity(77, { LINE = { stops = stops } })
		assert.are.equal("cw", loop.of_line(77))
		mock.entity(12, { STATION = {} })
		assert.is_nil(loop.of_line(77))
		assert.is_nil(loop.of_line(nil))
		assert.is_nil(loop.of_line(99))
	end)
end)
