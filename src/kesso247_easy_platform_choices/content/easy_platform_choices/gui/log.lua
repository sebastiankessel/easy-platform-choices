--- The mod's log lines in stdout.txt: "[kesso247_easy_platform_choices] <text>".
local log = {}

local PREFIX = "[kesso247_easy_platform_choices] "
local said = {}

--- Logs `text` the first time only.
function log.once(text)
	text = tostring(text)
	if said[text] then return end
	said[text] = true
	debugPrint(PREFIX .. text)
end

--- Logs `text` every time (the debug log; callers check settings.debug()).
function log.say(text)
	debugPrint(PREFIX .. tostring(text))
end

return log
