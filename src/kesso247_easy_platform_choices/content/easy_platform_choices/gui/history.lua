--- What the undo button takes back: the last clicks of ours on one line. Before a click, history.push keeps a copy of
-- the line; the game applies the click a moment later, and history.tick (every frame, main thread) then notes what
-- the line became. An entry is offered only while the line still is exactly that, so an undo never throws away a
-- change made since in the game's own windows.
--
-- Entry = { line, at, copy, before, after }: at = the caller's { group, flat, selected }, copy = line.copy before the
-- click, before and after = line.fingerprint around it (after nil until the game has applied the click)
local line = require("kesso247_easy_platform_choices::/easy_platform_choices/gui/line.lua")

local history = {}

history.LIMIT = 10  -- clicks kept
history.POLL = 5    -- frames between two looks at the line
history.QUIET = 3   -- looks without a change until a click counts as applied
history.GIVE_UP = 180 -- frames after which a click that changed nothing (the game refused it) is forgotten

local stack = {}
local version = 0 -- changes whenever the button may have to appear or go
local frames, undone_at = 0, nil

--- Keeps the line as it is now, just before a click changes it.
function history.push(entity, at)
	local now = line.fingerprint(entity)
	local entry = { line = entity, at = at, copy = line.copy(entity), before = now, frames = 0 }
	local top = stack[#stack]
	if top and top.line ~= entity then
		stack = {}
	elseif top and top.after == nil then
		-- a second click before the first settled: the line now is what the first one made, or the first did nothing yet
		if top.before == now then stack[#stack] = nil else top.after = now end
	end
	stack[#stack + 1] = entry
	if #stack > history.LIMIT then table.remove(stack, 1) end
	version = version + 1
end

--- Every frame. busy: a click still has edits to make (buttons.lua's `drop`), so the line isn't final.
function history.tick(busy)
	frames = frames + 1
	local e = stack[#stack]
	if e == nil or e.after ~= nil then return end
	e.frames = e.frames + 1
	if busy or e.frames % history.POLL ~= 0 then return end
	local now = line.fingerprint(e.line)
	if now == nil then
		stack = {}
		version = version + 1
	elseif now ~= e.before then
		if now == e.last then e.quiet = e.quiet + 1 else e.last, e.quiet = now, 0 end
		if e.quiet >= history.QUIET then
			e.after = now
			version = version + 1
		end
	elseif e.frames >= history.GIVE_UP then
		stack[#stack] = nil
		version = version + 1
	end
end

--- The entry the undo button would take back on this line, or nil. Engine reads only.
function history.top(entity)
	local e = stack[#stack]
	if e == nil or entity == nil or e.line ~= entity or e.after == nil then return nil end
	if line.fingerprint(entity) ~= e.after then return nil end
	return e
end

--- Takes back the last click on this line. Returns its entry; or nil and "changed" (the line changed since),
-- "none", or "wait" (a second click before the game applied the first undo).
function history.undo(entity)
	if undone_at and frames - undone_at < 30 and history.top(entity) == nil then return nil, "wait" end
	local e = stack[#stack]
	if e == nil or entity == nil or e.line ~= entity or e.after == nil then return nil, "none" end
	if history.top(entity) == nil then return nil, "changed" end
	line.restore(e.line, e.copy)
	stack[#stack] = nil
	version, undone_at = version + 1, frames
	return e
end

--- Changes whenever the button may have to appear or go.
function history.version() return version end

return history
