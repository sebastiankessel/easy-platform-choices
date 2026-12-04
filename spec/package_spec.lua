-- The mod folder follows the TF3 manual (modding:general:moddefinition, modtags) and CLAUDE.md.
local json = require("json")

local MOD = "src/" .. MOD_ID

local ALLOWED_TAGS = {}
for _i, tag in ipairs({ "Map", "Savegame", "Temperate", "Subarctic", "Dry", "Tropical", "Custom", "Locomotive",
	"Wagon", "Multiple Unit", "Bus", "Truck", "Tram", "Ship", "Plane", "Helicopter", "Rail Station", "Road Station",
	"Airport/Heliport", "Port", "Track", "Road", "Bridge", "Tunnel", "Signal", "Rail Crossing", "Road Construction",
	"Track Construction", "Industry", "Town Building", "Warehouse", "Landmark", "Depot", "Maintenance Building",
	"Vegetation", "Rock", "Other Asset", "Script Mod", "Car", "Resident", "Animal", "Sound", "Shader", "Campaign",
	"Localization", "Misc" }) do
	ALLOWED_TAGS[tag] = true
end

-- every file under the mod folder (list_files: tools/lua/run_specs.js)
local function files()
	return list_files(MOD)
end

local function utf8_len(s)
	return utf8.len(s) or #s
end

describe("mod.json", function()
	local mod = json.read(MOD .. "/mod.json")
	it("has a valid modId equal to the folder name", function()
		assert.is_truthy(mod.modId:match("^[a-z0-9_]+$"), mod.modId)
		assert.are.equal(MOD_ID, mod.modId)
	end)
	it("has an integer revision >= 1", function()
		assert.are.equal("number", type(mod.revision))
		assert.are.equal(mod.revision, math.tointeger(mod.revision))
		assert.is_truthy(mod.revision >= 1)
	end)
	it("is cosmetic with severity None", function()
		assert.are.equal("None", mod.severityAdd)
		assert.are.equal("None", mod.severityRemove)
		assert.is_true(mod.cosmetic)
	end)
end)

describe("modinfo.json", function()
	local info = json.read(MOD .. "/_metadata/modinfo.json")
	it("name <= 32 and summary <= 100 characters, no line breaks", function()
		assert.is_truthy(utf8_len(info.name) <= 32, info.name)
		assert.is_truthy(utf8_len(info.summary) <= 100, info.summary)
		assert.is_falsy(info.name:find("\n"))
		assert.is_falsy(info.summary:find("\n"))
		for lang, loc in pairs(info.localization or {}) do
			assert.is_truthy(utf8_len(loc.name) <= 32, lang)
			assert.is_truthy(utf8_len(loc.summary) <= 100, lang)
		end
	end)
	it("has each language's description in its own place", function()
		for _i, heading in ipairs({ "Español", "Deutsch", "简体中文" }) do
			assert.is_falsy(info.description:find("----------\n\n" .. heading, 1, true), heading)
		end
		assert.is_falsy(info.description:find("[\228-\233][\128-\191][\128-\191]"), "CJK text in the English description")
		for lang, loc in pairs(info.localization or {}) do
			assert.is_truthy(type(loc.description) == "string" and #loc.description > 0, lang)
		end
	end)
	it("ends the English description with a changelog whose newest entry is the version in the name", function()
		local version = info.name:match("%((v[%d%.]+)%)$")
		assert.is_truthy(version, "no (vX.Y) at the end of the name: " .. info.name)
		for lang, loc in pairs(info.localization or {}) do
			assert.are.equal(info.name, loc.name, lang)
		end
		local changelog = info.description:match("\nChangelog\n\n(.*)$")
		assert.is_truthy(changelog, "no Changelog section")
		local newest = changelog:match("^([^\n]+)\n%- ")
		assert.is_truthy(newest, "the changelog does not start with an entry and bullet points")
		assert.is_truthy(newest:find("(" .. version .. ")", 1, true), "newest entry is not " .. version .. ": " .. newest)
	end)
	it("has at most three allowed tags", function()
		assert.is_truthy(#info.tags >= 1 and #info.tags <= 3)
		for _i, tag in ipairs(info.tags) do assert.is_truthy(ALLOWED_TAGS[tag], tag) end
	end)
end)

describe("files", function()
	it("are lowercase, without spaces", function()
		for _i, path in ipairs(files()) do
			local rel = path:sub(#MOD + 2)
			assert.is_falsy(rel:find("[A-Z ]"), path)
		end
	end)
	it("start without a UTF-8 BOM", function()
		for _i, path in ipairs(files()) do
			if path:match("%.lua$") or path:match("%.json$") or path:match("%.txt$") or path:match("%.html$") then
				assert.is_falsy(read_file(path):sub(1, 3) == "\239\187\191", path)
			end
		end
	end)
	it("_content.json lists every content file", function()
		local index = json.read(MOD .. "/_content.json")
		local listed = {}
		for _i, f in ipairs(index.files) do listed[f] = true end
		local count = 0
		for _i, path in ipairs(files()) do
			local rel = path:match("^" .. MOD .. "/content/(.*)$")
			if rel then
				count = count + 1
				assert.is_truthy(listed[rel], rel)
			end
		end
		assert.are.equal(count, #index.files)
	end)
end)
