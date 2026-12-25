--- A small JSON reader for the specs (mod.json, modinfo.json, strings.json). Not shipped.
local json = {}
local utf8_char = utf8.char -- setup.lua takes utf8 away once this file is loaded

local function decode(s)
	local pos = 1
	local value

	local function skip()
		pos = s:find("[^ \t\r\n]", pos) or #s + 1
	end

	local function fail(what)
		error("json: " .. what .. " at " .. pos, 0)
	end

	local function str()
		local out = {}
		pos = pos + 1
		while true do
			local c = s:sub(pos, pos)
			if c == "" then fail("unterminated string") end
			if c == '"' then pos = pos + 1 break end
			if c == "\\" then
				local e = s:sub(pos + 1, pos + 1)
				local map = { n = "\n", t = "\t", r = "\r", b = "\b", f = "\f", ['"'] = '"', ["\\"] = "\\", ["/"] = "/" }
				if e == "u" then
					local code = tonumber(s:sub(pos + 2, pos + 5), 16)
					out[#out + 1] = utf8_char(code)
					pos = pos + 6
				else
					out[#out + 1] = map[e] or fail("bad escape")
					pos = pos + 2
				end
			else
				out[#out + 1] = c
				pos = pos + 1
			end
		end
		return table.concat(out)
	end

	function value()
		skip()
		local c = s:sub(pos, pos)
		if c == "{" then
			local t = {}
			pos = pos + 1
			skip()
			if s:sub(pos, pos) == "}" then pos = pos + 1 return t end
			while true do
				skip()
				local k = str()
				skip()
				if s:sub(pos, pos) ~= ":" then fail("expected :") end
				pos = pos + 1
				t[k] = value()
				skip()
				local d = s:sub(pos, pos)
				pos = pos + 1
				if d == "}" then return t end
				if d ~= "," then fail("expected , or }") end
			end
		elseif c == "[" then
			local t = {}
			pos = pos + 1
			skip()
			if s:sub(pos, pos) == "]" then pos = pos + 1 return t end
			while true do
				t[#t + 1] = value()
				skip()
				local d = s:sub(pos, pos)
				pos = pos + 1
				if d == "]" then return t end
				if d ~= "," then fail("expected , or ]") end
			end
		elseif c == '"' then
			return str()
		elseif s:sub(pos, pos + 3) == "true" then pos = pos + 4 return true
		elseif s:sub(pos, pos + 4) == "false" then pos = pos + 5 return false
		elseif s:sub(pos, pos + 3) == "null" then pos = pos + 4 return json.null
		else
			local num = s:match("^-?%d+%.?%d*[eE]?[-+]?%d*", pos)
			if not num or num == "" then fail("unexpected " .. c) end
			pos = pos + #num
			return math.tointeger(tonumber(num)) or tonumber(num)
		end
	end

	local result = value()
	skip()
	if pos <= #s then fail("trailing data") end
	return result
end

json.null = setmetatable({}, { __tostring = function() return "null" end })
json.decode = decode

function json.read(path) return decode(read_file(path)) end

return json
