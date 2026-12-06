-- platforms.list: a station group's platforms, as buttons need them.

local ROAD, RAIL, TRAM, AIR, WATER = 0, 1, 2, 3, 4

local function pax(extra)
	local t = { passengersLoad = true, passengersUnload = true, cargoLoad = false, cargoUnload = false,
		cargoTransferSpeeds = {} }
	for k, v in pairs(extra or {}) do t[k] = v end
	return t
end

local function cargo(extra)
	local t = pax(extra)
	t.passengersLoad, t.passengersUnload, t.cargoLoad, t.cargoUnload = false, false, true, true
	return t
end

local function ed(extra)
	local e = { mode = "SEGMENT", creating = false, stops = {} }
	for k, v in pairs(extra or {}) do e[k] = v end
	return e
end

local function flats(list)
	local out = {}
	for i, p in ipairs(list) do out[i] = p.flat end
	return out
end

describe("platforms.list", function()
	local platforms
	before_each(function()
		mock.reset()
		unload_mod()
		platforms = load_mod("platforms")
	end)

	it("numbers the terminals of all stations in the group 1..n by flat index", function()
		mock.station_group(100, { 101, 102 })
		mock.station(101, 100, 1, { pax(), pax() }, { { ROAD }, { ROAD } })
		mock.station(102, 100, 2, { pax(), pax() }, { { ROAD }, { ROAD } })
		local list = platforms.list(100, ed())
		assert.are.same({ 1, 2, 3, 4 }, flats(list))
		assert.are.same({ group = 100, station = 2, terminal = 1, flat = 3, entity = 102 },
			{ group = list[3].group, station = list[3].station, terminal = list[3].terminal, flat = list[3].flat,
				entity = list[3].entity })
		assert.is_true(list[1].usable)
		assert.is_nil(list[1].reason)
	end)

	it("leaves out a tram terminal in a bus group for a bus line, keeps it with no carrier filter", function()
		mock.station_group(100, { 101 })
		mock.station(101, 100, 1, { pax(), pax() }, { { ROAD }, { TRAM } })
		assert.are.same({ 1 }, flats(platforms.list(100, ed({ carriers = { [ROAD] = true } }))))
		assert.are.same({ 1, 2 }, flats(platforms.list(100, ed({ carriers = nil }))))
	end)

	it("marks a cargo-only terminal on a passenger line as unusable, reason cargo", function()
		mock.station_group(200, { 201 })
		mock.station(201, 200, 1, { pax() }, { { ROAD } })
		mock.station_group(100, { 101 })
		mock.station(101, 100, 1, { pax(), cargo() }, { { ROAD }, { ROAD } })
		local line = ed({ stops = { { group = 200, station = 1, terminal = 1, alts = {} } } })
		local list = platforms.list(100, line)
		assert.is_true(list[1].usable)
		assert.is_false(list[2].usable)
		assert.are.equal("cargo", list[2].reason)
	end)

	it("knows nothing about goods for a line with no stops yet", function()
		mock.station_group(100, { 101 })
		mock.station(101, 100, 1, { cargo() }, { { ROAD } })
		assert.is_true(platforms.list(100, ed())[1].usable)
	end)

	it("marks an overlength terminal as unusable, reason too_short", function()
		mock.station_group(200, { 201 })
		mock.station(201, 200, 1, { pax() }, { { RAIL } })
		mock.station_group(100, { 101 })
		mock.station(101, 100, 1, { pax(), pax() }, { { RAIL }, { RAIL } })
		-- stop 3 of the path is the line's second stop (index 1): a waypoint sits in between
		local line = ed({ line = 77, stops = {
			{ group = 200, station = 1, terminal = 1, alts = {} },
			false,
			{ group = 100, station = 1, terminal = 1, alts = {} },
		} })
		mock.overlength(77, 1, { { station = 0, terminal = 1 } })
		local list = platforms.list(100, line)
		assert.is_true(list[1].usable)
		assert.is_false(list[2].usable)
		assert.are.equal("too_short", list[2].reason)
	end)

	it("gives rail terminals their length, others none", function()
		mock.station_group(100, { 101 })
		mock.station(101, 100, 1, {
			pax({ cargoTransferSpeeds = { { length = 80 }, { length = 160 } } }),
			pax({ cargoTransferSpeeds = { { length = 40 } } }),
		}, { { RAIL }, { ROAD } })
		local list = platforms.list(100, ed())
		assert.are.equal(160, list[1].length)
		assert.is_nil(list[2].length)
	end)

	it("has no arrow for harbour, airport and rail terminals", function()
		mock.station_group(100, { 101 })
		local node = { vehicleNodeId = { entity = 900, index = 0 } }
		mock.station(101, 100, 1, { pax(node), pax(node), pax(node) }, { { WATER }, { AIR }, { RAIL } })
		mock.entity(900, { TRANSPORT_NETWORK = { edges = {} } })
		local list = platforms.list(100, ed())
		for i = 1, 3 do assert.are.equal("none", list[i].arrow) end
	end)

	it("keeps a bus stop's arrow on any lane, also one not marked one-way (user: the probe's rule works)", function()
		mock.station_group(100, { 101 })
		mock.station(101, 100, 1, { pax({ vehicleNodeId = { entity = 900, index = 2 } }) }, { { ROAD } })
		mock.entity(900, { TRANSPORT_NETWORK = { edges = {
			{ conns = { { entity = 900, index = 1 }, { entity = 900, index = 2 } },
				geometry = { params = { pos = { { x = 0, y = 0 }, { x = 10, y = 5 } },
					tangent = { { x = 1, y = 0 }, { x = 0, y = 3 } } }, height = { x = 1, y = 2 } } },
		} } })
		assert.are.equal("one_way", platforms.list(100, ed())[1].arrow)
	end)

	it("reads a road terminal's stopping direction from the edge that meets its vehicle node", function()
		mock.station_group(100, { 101 })
		mock.station(101, 100, 1, { pax({ vehicleNodeId = { entity = 900, index = 2 } }) }, { { ROAD } })
		mock.entity(900, { TRANSPORT_NETWORK = { edges = {
			{ conns = { { entity = 900, index = 1 }, { entity = 900, index = 2 } }, forwardOnly = true,
				geometry = { params = { pos = { { x = 0, y = 0 }, { x = 10, y = 5 } },
					tangent = { { x = 1, y = 0 }, { x = 0, y = 3 } } }, height = { x = 1, y = 2 } } },
		} } })
		local p = platforms.list(100, ed())[1]
		assert.are.equal("one_way", p.arrow)
		assert.are.same({ x = 0, y = 3 }, p.tangent)
		assert.are.same({ x = 10, y = 5, z = 2 }, p.pos)
	end)

	it("has no arrow where the lane or track at the stop is two-way (metro, light rail; user, v1.1 run 1)", function()
		mock.station_group(100, { 101 })
		mock.station(101, 100, 1, { pax({ vehicleNodeId = { entity = 900, index = 2 } }) }, { { TRAM } })
		mock.entity(900, { TRANSPORT_NETWORK = { edges = {
			{ conns = { { entity = 900, index = 1 }, { entity = 900, index = 2 } }, forwardOnly = false,
				geometry = { params = { pos = { { x = 0, y = 0 }, { x = 10, y = 5 } },
					tangent = { { x = 1, y = 0 }, { x = 0, y = 3 } } }, height = { x = 1, y = 2 } } },
		} } })
		local p = platforms.list(100, ed())[1]
		assert.are.equal("none", p.arrow)
		assert.is_nil(p.tangent)
	end)

	it("has no arrow for a road terminal whose node meets no edge", function()
		mock.station_group(100, { 101 })
		mock.station(101, 100, 1, { pax({ vehicleNodeId = { entity = 900, index = 2 } }) }, { { ROAD } })
		mock.entity(900, { TRANSPORT_NETWORK = { edges = {} } })
		local p = platforms.list(100, ed())[1]
		assert.are.equal("none", p.arrow)
		assert.is_nil(p.tangent)
	end)

	it("keeps each platform's carriers", function()
		mock.station_group(100, { 101 })
		mock.station(101, 100, 1, { pax() }, { { ROAD, TRAM } })
		assert.are.same({ [ROAD] = true, [TRAM] = true }, platforms.list(100, ed())[1].carriers)
	end)

	it("is empty for an entity that is not a station group", function()
		assert.are.same({}, platforms.list(555, ed()))
	end)
end)

-- v1.1: the player says which side trains keep to on two-way tracks (metro, light rail, trains)
describe("platforms on two-way tracks", function()
	local platforms
	before_each(function()
		mock.reset()
		unload_mod()
		platforms = load_mod("platforms")
	end)

	local function track(x, y, ax, ay) return { pos = { x = x, y = y }, axis = { x = ax, y = ay } } end

	it("keeping right, the track right of the middle runs along the axis, the other against it", function()
		-- axis east; track 1 north of the middle, track 2 south
		local d = platforms.assume({ track(0, 5, 1, 0), track(0, -5, 1, 0) }, "right")
		assert.are.same({ x = -1, y = 0 }, d[1])
		assert.are.same({ x = 1, y = 0 }, d[2])
	end)

	it("keeping left, the other way round", function()
		local d = platforms.assume({ track(0, 5, 1, 0), track(0, -5, 1, 0) }, "left")
		assert.are.same({ x = 1, y = 0 }, d[1])
		assert.are.same({ x = -1, y = 0 }, d[2])
	end)

	it("doesn't care which way round a track was laid", function()
		local d = platforms.assume({ track(0, 5, 1, 0), track(0, -5, -1, 0) }, "right")
		assert.are.same({ x = -1, y = 0 }, d[1])
		assert.are.same({ x = 1, y = 0 }, d[2])
	end)

	it("gives no arrow to a lone track or one in the middle", function()
		assert.are.same({}, platforms.assume({ track(0, 0, 1, 0) }, "right"))
		local d = platforms.assume({ track(0, 5, 1, 0), track(0, 0, 1, 0), track(0, -5, 1, 0) }, "right")
		assert.is_nil(d[2])
		assert.is_truthy(d[1] and d[3])
	end)

	local function two_way_tram(index, y)
		return { conns = { { entity = 900, index = index }, { entity = 900, index = index + 10 } }, forwardOnly = false,
			geometry = { params = { pos = { { x = 0, y = y }, { x = 10, y = y } },
				tangent = { { x = 1, y = 0 }, { x = 1, y = 0 } } }, height = { x = 0, y = 0 } } }
	end

	it("draws the assumed arrows unless the player switched them off", function()
		mock.station_group(100, { 101 })
		mock.station(101, 100, 1, { pax({ vehicleNodeId = { entity = 900, index = 1 } }),
			pax({ vehicleNodeId = { entity = 900, index = 2 } }) }, { { TRAM }, { TRAM } })
		mock.entity(900, { TRANSPORT_NETWORK = { edges = { two_way_tram(1, 5), two_way_tram(2, -5) } } })
		unload_mod()
		mock.mod_params({ kesso247_easy_platform_choices = { epc_track_side = 1 } })
		platforms = load_mod("platforms")
		local list = platforms.list(100, { stops = {} })
		assert.are.equal("none", list[1].arrow)
		unload_mod()
		mock.mod_params({ kesso247_easy_platform_choices = { epc_track_side = 2 } })
		platforms = load_mod("platforms")
		list = platforms.list(100, { stops = {} })
		assert.are.equal("one_way", list[1].arrow)
		assert.is_true(list[1].assumed)
		assert.are.same({ x = -1, y = 0 }, list[1].tangent)
		assert.are.same({ x = 1, y = 0 }, list[2].tangent)
		assert.is_nil(list[1].street)
	end)
end)
