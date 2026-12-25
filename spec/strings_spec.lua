-- strings.json: every text the mod uses, in every game language, and no unused ones (CLAUDE.md; plan Task 9).
local json = require("json")

local MOD = "src/" .. MOD_ID
local LANGS = { "en", "de", "fr", "it", "es", "nl", "ja", "ko", "pl", "pt_BR", "ru", "zh_CN", "zh_TW" }

-- look.lua builds these from a reason: "epc_tip_" .. a platform's `reason` (platforms.lua) or a quiet click's
-- reason, "epc_err_" .. actions' `reason` for a click that can't do anything ("already" stays quiet)
local DYNAMIC = {
	"epc_tip_cargo", "epc_tip_too_short", "epc_tip_already", "epc_tip_no_line",
	"epc_err_no_line", "epc_err_no_stop", "epc_err_other_station", "epc_err_is_main", "epc_err_last_stop",
	"epc_err_no_direction", -- actions.alternatives' reason
}

-- every "epc_..." string literal in the mod's Lua files
local function used_keys()
	local keys = {}
	for _, file in ipairs(list_files(MOD)) do
		if file:match("%.lua$") then
			for key in read_file(file):gmatch('"(epc_[%w_]+)"') do
				if key:sub(-1) ~= "_" then keys[key] = true end -- "epc_tip_" .. reason is a prefix, see DYNAMIC
			end
		end
	end
	for _, param in ipairs(json.read(MOD .. "/mod.json").params or {}) do keys[param.key] = nil end -- settings, not texts
	for _, key in ipairs(DYNAMIC) do keys[key] = true end
	return keys
end

describe("strings.json", function()
	local strings = json.read(MOD .. "/strings.json")
	local used = used_keys()

	it("has every game language", function()
		for _, lang in ipairs(LANGS) do
			assert.is_truthy(strings[lang], lang)
		end
	end)

	it("has every text the mod uses, not empty, in every language", function()
		for _, lang in ipairs(LANGS) do
			for key in pairs(used) do
				local text = strings[lang] and strings[lang][key]
				assert.is_truthy(type(text) == "string" and #text > 0, lang .. "." .. key)
			end
		end
	end)

	-- Seb's rule (2026-12-24): American spelling
	it("uses American spelling in every English text", function()
		local texts = { read_file("README.md"), json.read(MOD .. "/_metadata/modinfo.json").description }
		for _, text in pairs(strings.en) do texts[#texts + 1] = text end
		for _, param in ipairs(json.read(MOD .. "/mod.json").params) do texts[#texts + 1] = param.name .. " " .. param.tooltip end
		for _, text in ipairs(texts) do
			for _, word in ipairs({ "colour", "grey", "centre", "behaviour", "neighbour", "metres", "cancelled", "licence" }) do
				assert.is_falsy(text:lower():find(word, 1, true), word .. " in: " .. text:sub(1, 80))
			end
		end
	end)

	it("has no text the mod doesn't use", function()
		for lang, texts in pairs(strings) do
			for key in pairs(texts) do
				assert.is_truthy(used[key], "unused " .. lang .. "." .. key)
			end
		end
	end)

	it("keeps {stop}, {name} and {count} in every translation", function()
		for key, text in pairs(strings.en) do
			for slot in text:gmatch("{%w+}") do
				for _, lang in ipairs(LANGS) do
					assert.is_truthy(strings[lang][key]:find(slot, 1, true), lang .. "." .. key .. " lacks " .. slot)
				end
			end
		end
	end)
end)
