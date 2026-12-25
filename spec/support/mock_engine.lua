--- A small mock of the parts of the Transport Fever 3 engine API this mod reads. Each spec fills the
-- world it needs (`mock.reset()` starts an empty one). Installs the globals `api`, `debugPrint` and
-- `LOG` (the debugPrint lines).
local mock = {}

local WORLD = 0

local function concat(...)
	local parts = {}
	for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
	return table.concat(parts, "")
end

--- Starts an empty world: no entities, game time 0, a year of 60 000 ms, no mod params.
function mock.reset()
	local state = {
		params = nil, ---@type table|false|nil false: getModParams raises
		components = { [WORLD] = { GAME_TIME = { gameTime = 0 } } },
		line_vehicles = {}, ---@type table<integer, integer[]>
		balances = {}, ---@type table<integer, integer>
		balance_calls = {},
		year = 60000,
		generic = {}, ---@type table<integer, { name: string, data: table }>
		generic_error = false,
		cargo_names = {},
		carriers = {}, ---@type table<string, integer[]> "group:station0:terminal0" -> carriers
		overlength = {}, ---@type table<string, {station: integer, terminal: integer}[]> "line:stop0" -> terminals
	}
	mock.state = state
	LOG = {}
	debugPrint = function(...) LOG[#LOG + 1] = concat(...) end -- luacheck: ignore 121

	api = { -- luacheck: ignore 121
		type = { ComponentType = { LINE = "LINE", TRANSPORT_VEHICLE = "TRANSPORT_VEHICLE", GAME_TIME = "GAME_TIME",
			COLOR = "COLOR", STATION_GROUP = "STATION_GROUP", STATION = "STATION",
			TRANSPORT_NETWORK = "TRANSPORT_NETWORK", NAME = "NAME" },
			enum = { Carrier = { ROAD = 0, RAIL = 1, TRAM = 2, AIR = 3, WATER = 4 } } },
		engine = {
			config = {
				getModParams = function()
					if state.params == false then error("getModParams not available") end
					return state.params
				end,
			},
			entityExists = function(e) return type(e) == "number" and state.components[e] ~= nil end,
			getComponent = function(e, t)
				local c = state.components[e]
				return c and c[t] or nil
			end,
			system = {
				lineSystem = {
					getLinesForStationGroup = function(group)
						local out = {}
						for id, c in pairs(state.components) do
							for _, stop in ipairs(c.LINE and c.LINE.stops or {}) do
								if stop.stationGroup == group then
									out[#out + 1] = id
									break
								end
							end
						end
						table.sort(out)
						return out
					end,
				},
				transportVehicleSystem = {
					getLineVehicles = function(line) return state.line_vehicles[line] or {} end,
					checkLineStopForVehicleOverlength = function(line, stop0)
						local out = {}
						for _, t in ipairs(state.overlength[line .. ":" .. stop0] or {}) do out[t] = true end
						return out
					end,
				},
				stationGroupSystem = {
					getCarriers = function(group, station0, terminal0)
						return { state.carriers[group .. ":" .. station0 .. ":" .. terminal0] or {}, {} }
					end,
				},
			},
			util = {
				getWorld = function() return WORLD end,
				finance = {
					calculateBalance = function(entities, from, to, flag)
						state.balance_calls[#state.balance_calls + 1] = { entities = entities, from = from, to = to, flag = flag }
						return state.balances[entities[1]] or 0
					end,
				},
				formatAge = function(from, to) return tostring(math.floor((to - from) / state.year)) .. " years" end,
				stock = { isCargoTypeCurrentlyProduced = function() return true end },
			},
		},
		res = {
			genericRep = {
				getAllOfType = function(type_name)
					if state.generic_error then error("genericRep not available") end
					local ids = {}
					for id, res in pairs(state.generic) do
						if res.type == type_name then ids[#ids + 1] = id end
					end
					table.sort(ids)
					return ids
				end,
				getName = function(id) return state.generic[id].name end,
				get = function(id) return state.generic[id] end,
			},
			cargoTypeRep = { get = function(id) return { name = state.cargo_names[id] or ("cargo " .. tostring(id)) } end },
		},
		util = {
			getDefaultYearDuration = function() return state.year end,
			getAppConfig = function() return { moneyPrefix = "$" } end,
			formatKMB = function(n) return tostring(n) end,
			formatMoney = function(n) return "$" .. tostring(n) end,
			toStringPercentPrecision = function(f, p) return string.format("%." .. p .. "f%%", f * 100) end,
		},
	}
end

--- What api.engine.config.getModParams() returns; false makes it raise.
function mock.mod_params(params) mock.state.params = params end

--- The game time now (ms).
function mock.now(t) mock.state.components[WORLD].GAME_TIME.gameTime = t end

--- An entity with these components (component type -> table).
function mock.entity(id, components) mock.state.components[id] = components or {} end

--- Removes an entity (a line deleted, a vehicle sold).
function mock.remove(id) mock.state.components[id] = nil end

--- A line: its vehicles and its balance over the last year.
function mock.line(id, line_component, vehicles, balance)
	mock.entity(id, { LINE = line_component or { stops = {} } })
	mock.state.line_vehicles[id] = vehicles or {}
	mock.state.balances[id] = balance or 0
end

--- A station group of these station entities.
function mock.station_group(id, stations)
	mock.entity(id, { STATION_GROUP = { stations = stations } })
end

--- A station with these terminals (Terminal tables: passengersLoad, cargoLoad, vehicleNodeId, ...) whose
-- carriers are `carriers[i]` (a list) for terminal i, in station group `group` at 1-based index `index1`.
function mock.station(id, group, index1, terminals, carriers)
	mock.entity(id, { STATION = { terminals = terminals } })
	for i, c in ipairs(carriers or {}) do mock.state.carriers[group .. ":" .. (index1 - 1) .. ":" .. (i - 1)] = c end
end

--- checkLineStopForVehicleOverlength(line, stop0) answers these {station = s0, terminal = t0} (0-based).
function mock.overlength(line, stop0, terminals) mock.state.overlength[line .. ":" .. stop0] = terminals end

--- A generic resource (react-replacement-config by default).
function mock.generic(id, name, data, type_name)
	mock.state.generic[id] = { type = type_name or "react-replacement-config", name = name, data = data or {} }
end

return mock
