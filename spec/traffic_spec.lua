-- traffic.lua: the other lines on each platform.
describe("traffic.at", function()
	local traffic
	before_each(function()
		mock.reset()
		unload_mod()
		traffic = load_mod("traffic")
	end)

	local function line(id, name, stops) mock.entity(id, { NAME = { name = name }, LINE = { stops = stops } }) end
	local function stop(group, station, terminal, alts)
		return { stationGroup = group, station = station, terminal = terminal, alternativeTerminals = alts }
	end

	it("lists the other lines by name, without the line being edited", function()
		line(1, "Own", { stop(100, 0, 0) })
		line(2, "Zebra", { stop(100, 0, 0), stop(200, 0, 0) })
		line(3, "Apple", { stop(100, 0, 0) })
		local at = traffic.at(100, 1)
		assert.are.equal("\n- Apple\n- Zebra", traffic.names(at["0:0"]))
		assert.is_nil(at["0:1"])
	end)

	it("counts a line once per platform, and marks one that has it only as an alternative", function()
		line(2, "Loop", { stop(100, 0, 0, { { station = 1, terminal = 2 } }), stop(200, 0, 0),
			stop(100, 0, 0, { { station = 1, terminal = 2 } }) })
		local at = traffic.at(100, nil)
		assert.are.equal(1, #at["0:0"])
		assert.is_false(at["0:0"][1].alt)
		assert.are.equal("\n- Loop (alt)", traffic.names(at["1:2"]))
	end)

	it("a stop's own platform wins over an alternative of another stop", function()
		line(2, "Both", { stop(100, 0, 1, { { station = 0, terminal = 0 } }), stop(100, 0, 0) })
		assert.is_false(traffic.at(100, nil)["0:0"][1].alt)
	end)

	it("puts lines that have the platform only as an alternative last", function()
		line(2, "A", { stop(100, 0, 1, { { station = 0, terminal = 0 } }) })
		line(3, "B", { stop(100, 0, 0) })
		assert.are.equal("\n- B\n- A (alt)", traffic.names(traffic.at(100, nil)["0:0"]))
	end)

	it("reads the lines again when the stamp changes", function()
		line(2, "Old", { stop(100, 0, 0) })
		traffic.at(100, nil, "a")
		line(2, "New", { stop(100, 0, 0) })
		assert.are.equal("\n- Old", traffic.names(traffic.at(100, nil, "a")["0:0"]))
		assert.are.equal("\n- New", traffic.names(traffic.at(100, nil, "b")["0:0"]))
	end)

	it("is empty when the game can't say", function()
		api.engine.system.lineSystem.getLinesForStationGroup = function() error("no") end
		assert.are.same({}, traffic.at(100, nil))
	end)

	it("levels and shortens", function()
		local uses = {}
		assert.are.equal("free", traffic.level(uses))
		for i = 1, 10 do
			uses[i] = { line = i, name = "L" .. i }
			if i == 2 then assert.are.equal("shared", traffic.level(uses)) end
			if i == 3 then assert.are.equal("crowded", traffic.level(uses)) end
		end
		assert.are.equal("\n- L1\n- L2\n- L3\n- L4\n- L5\n- L6\n- L7\n- L8\n+2", traffic.names(uses))
	end)
end)
