-- advice.lua: suggested platform, wrong-side warning, way back. Stations lie west to east at x = group * 1000; platform
-- 1 of each faces east, platform 2 west.
describe("advice", function()
	local advice
	before_each(function()
		mock.reset()
		unload_mod()
		advice = load_mod("advice")
	end)

	local EAST, WEST = { x = 1, y = 0 }, { x = -1, y = 0 }
	local function pos_of(s) return { x = s.group * 1000, y = 0 } end
	local function platform(group, flat, tangent, lines)
		local uses = {}
		for i = 1, lines or 0 do uses[i] = { line = i, name = "L" } end
		return { group = group, station = 1, terminal = flat, flat = flat, tangent = tangent, usable = true, lines = uses,
			pos = { x = group * 1000, y = 0 }, goods = { passengers = true } }
	end
	local function station(group, busy1, busy2)
		return { platform(group, 1, EAST, busy1), platform(group, 2, WEST, busy2) }
	end
	local function stop(group, terminal) return { group = group, station = 1, terminal = terminal or 1, alts = {} } end
	local function ed(stops, selected) return { stops = stops, selected = selected } end

	describe("suggest", function()
		it("takes the direction of travel over an emptier platform", function()
			assert.are.same({ flat = 1, direction = true }, advice.suggest(ed({ stop(1), stop(2) }), station(3, 5, 0), pos_of))
			assert.are.same({ flat = 2, direction = true }, advice.suggest(ed({ stop(3), stop(2) }), station(1, 0, 5), pos_of))
		end)

		it("takes the fewest other lines among those in the direction, then the lowest number", function()
			local list = { platform(3, 1, EAST, 2), platform(3, 2, WEST), platform(3, 3, EAST, 1), platform(3, 4, EAST, 1) }
			assert.are.equal(3, advice.suggest(ed({ stop(2) }), list, pos_of).flat)
		end)

		it("only counts lines when the direction isn't known", function()
			local list = { platform(3, 1, nil, 2), platform(3, 2, nil, 1) }
			assert.are.same({ flat = 2, direction = false }, advice.suggest(ed({ stop(2) }), list, pos_of))
			assert.are.same({ flat = 1, direction = false }, advice.suggest(ed({}), station(3), pos_of))
		end)

		it("goes by the stop after the selected one too", function()
			-- inserting between 4 and 2: westward
			assert.are.equal(2, advice.suggest(ed({ stop(4), stop(2) }, 1), station(3), pos_of).flat)
		end)

		it("keeps the stop's own platform when another is no better", function()
			local list = { platform(3, 1, EAST), platform(3, 2, EAST) }
			assert.are.equal(2, advice.suggest(ed({ stop(2), stop(3, 2), stop(4) }, 2), list, pos_of).flat)
		end)

		it("skips platforms the line can't use, and needs a choice", function()
			local list = station(3)
			list[1].usable = false
			assert.are.equal(2, advice.suggest(ed({ stop(2) }), list, pos_of).flat)
			list[2].usable = false
			assert.is_nil(advice.suggest(ed({ stop(2) }), list, pos_of))
			assert.is_nil(advice.suggest(ed({ stop(2) }), { platform(3, 1, EAST) }, pos_of))
		end)

		it("ignores the direction where the line turns around", function()
			local line = ed({ stop(1), stop(2), stop(3), stop(2, 2) }, 3)
			assert.are.same({ flat = 2, direction = false }, advice.suggest(line, station(3, 1, 0), pos_of))
		end)
	end)

	describe("wrong_side", function()
		it("names the platform that faces the right way", function()
			local line = ed({ stop(1), stop(2, 2), stop(3) })
			assert.are.same({ [2] = 1 }, advice.wrong_side(line, station(2), pos_of))
			assert.are.same({ [2] = false }, advice.wrong_side(line, { station(2)[2] }, pos_of))
		end)

		it("is quiet for the right way, end points and directions the player assumed", function()
			assert.are.same({}, advice.wrong_side(ed({ stop(1), stop(2), stop(3) }), station(2), pos_of))
			assert.are.same({}, advice.wrong_side(ed({ stop(1), stop(2, 2) }), station(2), pos_of))
			assert.are.same({}, advice.wrong_side(ed({ stop(1), stop(2), stop(3, 2), stop(2, 2) }), station(3), pos_of))
			local list = station(2)
			list[2].assumed = true
			assert.are.same({}, advice.wrong_side(ed({ stop(1), stop(2, 2), stop(3) }), list, pos_of))
		end)
	end)

	describe("on a loop", function()
		local function loop_ed(stops) local e = ed(stops) e.loop = "cw" return e end

		it("gives no warning at the stop where the loop closes with a sharp turn", function()
			local at = { { x = 0, y = 0 }, { x = 394, y = -445 }, { x = 420, y = -90 } } -- Seb's test, 2026-12-25
			local function here(flat, y) local p = platform(1, flat, { x = 0, y = y }) p.pos = at[1] return p end
			assert.are.same({}, advice.wrong_side(loop_ed({ stop(1), stop(2), stop(3) }), { here(1, 1), here(2, -1) },
				function(s) return at[s.group] end))
		end)

		it("knows the direction past the last stop", function()
			-- a square, clockwise; its last stop faces the wrong way
			local corner = { { x = 0, y = 0 }, { x = 0, y = 100 }, { x = 100, y = 100 }, { x = 100, y = 0 } }
			local p = platform(4, 1, { x = 1, y = 1 })
			p.pos = corner[4]
			assert.are.same({ [1] = false }, advice.wrong_side(loop_ed({ stop(1), stop(2), stop(3), stop(4) }), { p },
				function(s) return corner[s.group] end))
		end)

		it("goes round the other way from the same first stop, on the other sides, without waypoints", function()
			local plan = advice.opposite(loop_ed({ stop(1), false, stop(2), stop(3) }), station)
			local out = {}
			for i, p in ipairs(plan.stops) do out[i] = p.group .. "/" .. p.flat .. "<" .. plan.from[i] end
			assert.are.same({ "1/2<1", "3/2<4", "2/2<3" }, out)
			assert.are.equal(0, plan.same)
			assert.is_nil(advice.opposite(loop_ed({ stop(1), stop(2) }), station))
		end)

		it("names the opposite line", function()
			local codes = { cw = "H", ccw = "AH" }
			assert.are.equal("LC-1 | AH | Ring", advice.opposite_name("LC-1 | H | Ring", "cw", codes))
			assert.are.equal("Ring H", advice.opposite_name("Ring CCW", "ccw", codes))
			assert.are.equal("Line 1 AH", advice.opposite_name("Line 1", "cw", codes))
			assert.are.equal("CWM AH", advice.opposite_name("CWM", "cw", codes))
		end)
	end)

	it("gives no warning at the ends of a line that only goes out so far", function()
		assert.are.same({}, advice.wrong_side(ed({ stop(1, 2), stop(2), stop(3) }), station(1), pos_of))
	end)

	describe("return_trip", function()
		local function flats(trip)
			local out = {}
			for i, p in ipairs(trip.stops) do out[i] = p.group .. "/" .. p.flat end
			return out
		end

		it("goes back over the other side, leaving out both ends and waypoints", function()
			local trip = advice.return_trip(ed({ stop(1), stop(2), false, stop(3), stop(4) }), station)
			assert.are.same({ "3/2", "2/2" }, flats(trip))
			assert.are.equal(0, trip.same)
		end)

		it("takes the emptier platform on the other side", function()
			local trip = advice.return_trip(ed({ stop(1), stop(2), stop(3) }), function(g)
				return { platform(g, 1, EAST), platform(g, 2, WEST, 2), platform(g, 3, WEST, 1) }
			end)
			assert.are.same({ "2/3" }, flats(trip))
		end)

		it("uses the same platform where there is no other side, and counts those", function()
			local trip = advice.return_trip(ed({ stop(1), stop(2), stop(3) }), function(g) return { platform(g, 1, EAST) } end)
			assert.are.same({ "2/1" }, flats(trip))
			assert.are.equal(1, trip.same)
		end)

		it("is only for three or more stops at different stations", function()
			assert.is_nil(advice.one_way(ed({ stop(1), stop(2) })))
			assert.is_nil(advice.one_way(ed({ stop(1), stop(2), stop(3), stop(2, 2) })))
			assert.are.equal(4, advice.one_way(ed({ stop(1), stop(2), false, stop(3) })))
		end)
	end)
end)
