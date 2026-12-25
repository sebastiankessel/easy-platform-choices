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

-- a text's length in characters: every byte that doesn't continue one
local function utf8_len(s)
	return select(2, s:gsub("[^\128-\191]", ""))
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
			assert.is_falsy(info.description:find("----------</p><p>" .. heading, 1, true), heading)
		end
		assert.is_falsy(info.description:find("[\228-\233][\128-\191][\128-\191]"), "CJK text in the English description")
		for lang, loc in pairs(info.localization or {}) do
			assert.is_truthy(type(loc.description) == "string" and #loc.description > 0, lang)
		end
	end)
	-- mod.io joins the languages into one text, so every language's description ends with a divider line.
	-- A changelog is optional, but once there is one, every language has it, just before the divider: an <h4>
	-- heading in caps, then "<p><strong>vX.Y.Z (type)</strong></p>" with a <ul> of bullets. Only the latest version is
	-- listed, with its type (Seb, 2026-12-24); the name ends with its X.Y, no "v" or parentheses (Seb, 2026-12-25).
	local DIVIDER = "<p>----------</p>"
	local CHANGELOG = { en = "CHANGELOG", es = "REGISTRO DE CAMBIOS", de = "ÄNDERUNGEN", zh_CN = "更新日志" }
	local TYPES = { -- major, minor, patch
		en = { "major", "minor", "patch" }, es = { "mayor", "menor", "parche" },
		de = { "Major", "Minor", "Patch" }, zh_CN = { "主版本", "次版本", "补丁" },
	}
	it("ends every language's description with a divider, after a changelog in every language or in none", function()
		local version = info.name:match(" (%d+%.%d+)$")
		assert.is_truthy(version, "no X.Y at the end of the name: " .. info.name)
		local descriptions = { en = info.description }
		for lang, loc in pairs(info.localization or {}) do
			assert.are.equal(info.name, loc.name, lang)
			descriptions[lang] = loc.description
		end
		local with, without = {}, {}
		for lang, text in pairs(descriptions) do
			assert.is_truthy(CHANGELOG[lang], "no changelog heading known for " .. lang)
			assert.are.equal(DIVIDER, text:sub(-#DIVIDER), lang .. ": no divider at the end")
			local body = text:sub(1, -#DIVIDER - 1)
			assert.is_falsy(body:find("----------", 1, true), lang .. ": divider inside the description")
			local changelog = body:match("<h4>" .. CHANGELOG[lang] .. "</h4>(.*)$")
			if changelog then
				table.insert(with, lang)
				local latest, kind = changelog:match("^<p><strong>(v%d+%.%d+%.%d+) %(([^<]+)%)</strong></p><ul><li>")
				assert.is_truthy(latest, lang .. ": no vX.Y.Z (type) entry")
				assert.are.equal(version, latest:match("^v(%d+%.%d+)"), lang .. ": changelog version")
				local n = latest:match("%.0%.0$") and 1 or latest:match("%.0$") and 2 or 3
				assert.are.equal(TYPES[lang][n], kind, lang .. ": release type")
				local _s, count = changelog:gsub("<strong>v%d", "")
				assert.are.equal(1, count, lang .. ": versions listed")
			else
				table.insert(without, lang)
			end
		end
		assert.is_truthy(#with == 0 or #without == 0,
			"changelog in " .. table.concat(with, ", ") .. " but not in " .. table.concat(without, ", "))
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

-- Seb's rule: a link to a mod page never ends in "#description" (mod.io adds it when you copy the address from the
-- description tab). Checks every text file in the mod folder, plus the README and docs.
describe("mod page links", function()
	it("never end in #description", function()
		local paths = { "README.md" }
		for _i, list in ipairs({ files(), list_files("docs") }) do
			for _j, path in ipairs(list) do
				if path:match("%.json$") or path:match("%.lua$") or path:match("%.md$") or path:match("%.txt$") then
					paths[#paths + 1] = path
				end
			end
		end
		for _i, path in ipairs(paths) do
			assert.is_falsy(read_file(path):find("#description", 1, true), path)
		end
	end)

	-- Seb's rule (2026-12-12, revision 9): every description is HTML for mod.io (<p>, <ul><li>, <h4>), so plain
	-- line breaks are gone, every URL sits inside <a href="...">, & < > in text are escaped, and each language links
	-- the Kesso247's Mods collection (Seb's rule 2026-12-21: no "My other mods" list) and SJ Line Manager UI.
	it("are HTML links in every language of the mod description", function()
		local info = json.read(MOD .. "/_metadata/modinfo.json")
		local descriptions = { en = info.description }
		for lang, loc in pairs(info.localization or {}) do descriptions[lang] = loc.description end
		for lang, desc in pairs(descriptions) do
			assert.is_truthy(desc:find("^<p>"), lang .. ": starts with <p>")
			assert.is_falsy(desc:find("\n", 1, true), lang .. ": no plain line breaks")
			assert.is_truthy(desc:find('<a href="https://mod.io/g/transportfever3/c/kesso247s-mods">Kesso247\'s Mods</a>',
				1, true), lang .. ": links the Kesso247's Mods collection")
			assert.is_truthy(desc:find('<a href="https://mod.io/g/transportfever3/m/sj-advanced-line-view-10">SJ Line Manager UI</a>',
				1, true), lang .. ": links SJ Line Manager UI")
			for amp in desc:gmatch("&[^;]*;?") do
				assert.is_truthy(amp == "&amp;" or amp == "&lt;" or amp == "&gt;", lang .. ": " .. amp)
			end
			for tag in desc:gmatch("<(/?%a*%d?)") do
				local name = tag:gsub("^/", "")
				assert.is_truthy(({ p = 1, ul = 1, li = 1, h4 = 1, a = 1, strong = 1 })[name], lang .. ": <" .. tag)
			end
			-- every URL is an href, or the text of the link to itself; never bare or in brackets
			local stripped = desc:gsub('<a href="https?://[^"]+">', "")
			for url in stripped:gmatch("https?://[^%s<\"]+") do
				assert.is_truthy(desc:find('">' .. url .. "</a>", 1, true), lang .. ": bare " .. url)
			end
			assert.is_falsy(desc:find("( http", 1, true) or desc:find("\239\188\136 http", 1, true),
				lang .. ": URL in brackets")
		end
	end)
end)
