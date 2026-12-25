--- How a platform button looks (spec "Button content and states"; user's look "C", 2026-12-01). Pure.
--
-- Three looks: "free" (neutral grey), "main" (a stop's platform, filled with the line colour), "alt" (an
-- alternative: dark plate, ring in the line colour, "alt"). No mark for the selected stop. A platform the line
-- can't use keeps its state but is dimmed (user, 2026-12-01); `usable` and the tooltip say why.
--
-- Button = { state, fill, text, ring, mark, badge, select_stop, usable, tooltip_key, key }
--   fill, text, ring  {r, g, b, a}; ring: the one-pixel border of an "alt" (the line colour, a lighter shade of a
--                     dark one, R10); nil otherwise
--   mark         "alt" or nil
--   symbol       "check" on a stop's platform in colour-blind mode, else nil; an alternative's ring is then white
--   dim          true when the line can't use the platform: fill and ring at 60 %, text at 70 % opacity
--   badge        the stop numbers using this platform, joined with "·"; select_stop the first of them (not drawn:
--                the user removed the badge as confusing, 2026-12-01)
--   tooltip      { {label, text, stop, group} } text keys, one line each (label nil for the "can't be used"
--                line); stop and group, when set, fill the text's {stop} and {name}
--   tooltip_key  what a plain click does, or why the platform can't be used
--   key          changes whenever the look does: part of the button's meta.localKey, so the game rebuilds it
--                (a node keeps an inline style it no longer gets, probe A12)
local actions = require("kesso247_easy_platform_choices::/easy_platform_choices/gui/actions.lua")

local look = {}

local GREY = { 0.31, 0.35, 0.39, 0.94 }
local PLATE = { 0.14, 0.19, 0.26, 1 }
local WHITE = { 1, 1, 1, 1 }
local DARK = { 0.08, 0.08, 0.08, 1 }
local TEAL = { r = 0.05, g = 0.43, b = 0.36 } -- a line not saved yet has no COLOR component

local function same_platform(s, station, terminal)
	return s.station == station and s.terminal == terminal
end

-- the stops whose main platform is p, and those that have p as an alternative
local function uses(ed, p)
	local mains, alts = {}, {}
	for n, s in ipairs(ed.stops or {}) do
		if s and s.group == p.group then
			if same_platform(s, p.station, p.terminal) then
				mains[#mains + 1] = n
			else
				for _, a in ipairs(s.alts or {}) do
					if same_platform(a, p.station, p.terminal) then
						alts[#alts + 1] = n
						break
					end
				end
			end
		end
	end
	return mains, alts
end

-- what an action does, as a tooltip text key
local function tip_of(a)
	if a.kind == "add" and a.before then return "epc_tip_before" end
	if a.kind == "add" then return a.insert_after and "epc_tip_insert" or "epc_tip_add" end
	if a.kind == "change_main" then return "epc_tip_move" end
	if a.kind == "move" then return "epc_tip_shift_move" end
	if a.kind == "toggle_alt" then return a.add and "epc_tip_alt_add" or "epc_tip_alt_remove" end
	if a.kind == "remove" then return "epc_tip_remove" end
	if a.kind == "new_line" then return "epc_tip_new_line" end
	if a.reason == "already" or a.reason == "no_line" then return "epc_tip_" .. a.reason end
	if a.reason == "other_station" then return "epc_tip_other_station" end -- R5: short, not the error message
	return "epc_err_" .. tostring(a.reason)
end

-- the tooltip, one line each: why the platform can't be used, then what a click, a Shift+click and a Ctrl+click
-- do (user, 2026-12-01). A modifier line shows only when it is switched on and does something other than a
-- plain click would.
local function tooltip_of(ed, p, enabled)
	local lines = {}
	if p.usable == false then lines[#lines + 1] = { text = "epc_tip_" .. tostring(p.reason) } end
	local plain = actions.resolve(ed, p, {}, enabled)
	lines[#lines + 1] = { label = "epc_tip_click", text = tip_of(plain), stop = plain.kind == "remove" and plain.stop or nil }
	if ed.moving then return lines, tip_of(plain) end -- the modifiers change nothing while the game moves a stop
	if enabled.shift ~= false and ed.selected and ed.stops[ed.selected] then
		lines[#lines + 1] = { label = "epc_tip_shift", text = tip_of(actions.resolve(ed, p, { shift = true }, enabled)) }
	end
	if enabled.ctrl ~= false and plain.kind ~= "new_line" and not (plain.kind == "none" and plain.reason == "no_line") then
		local c = actions.resolve(ed, p, { ctrl = true }, enabled)
		lines[#lines + 1] = { label = "epc_tip_ctrl", text = tip_of(c), stop = c.stop, group = c.group }
	end
	if enabled.before ~= false and plain.kind ~= "new_line" and plain.reason ~= "no_line" then
		local a = actions.resolve(ed, p, { ctrl = true, shift = true }, enabled)
		if a.before then lines[#lines + 1] = { label = "epc_tip_ctrl_shift", text = tip_of(a), stop = a.before } end
	end
	return lines, tip_of(plain)
end

local LIGHTEN = 0.8 -- R10: how far a dark line colour's outline moves towards white (0.55 wasn't enough)
local DIM_FILL, DIM_TEXT = 0.6, 0.7 -- user, 2026-12-01: 0.4/0.5 was hard to see

local function faded(c, f)
	if c == nil then return nil end
	return { c[1], c[2], c[3], c[4] * f }
end

local function key_of(t)
	if t == nil then return "-" end
	return string.format("%.3f,%.3f,%.3f,%.3f", t[1], t[2], t[3], t[4])
end

--- The look of platform p's button for the editor state ed; enabled = {ctrl, shift, before} from the settings;
-- symbols = colour-blind mode.
function look.button(ed, p, enabled, symbols)
	enabled = enabled or {}
	local c = ed.color or TEAL
	local line = { c.r, c.g, c.b, 1 }
	local light = (c.r + c.g + c.b) / 3 > 0.5
	-- R10: a dark line colour vanishes on the alternative's dark plate; outline it in a lighter shade (a stop's own
	-- platform filled with a dark colour is fine on the dark map, user 2026-12-01)
	local dark = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b < 0.2
	local edge = dark and { c.r + (1 - c.r) * LIGHTEN, c.g + (1 - c.g) * LIGHTEN, c.b + (1 - c.b) * LIGHTEN, 1 } or line
	local mains, alts = uses(ed, p)
	local b = { state = "free", fill = GREY, text = WHITE, usable = p.usable ~= false }
	local numbers = nil
	if #mains > 0 then
		b.state, b.fill, b.text = "main", line, light and DARK or WHITE
		b.symbol = symbols and "check" or nil
		numbers = mains
	elseif #alts > 0 then
		b.state, b.fill, b.ring, b.mark = "alt", PLATE, symbols and WHITE or edge, "alt"
		numbers = alts
	end
	if numbers then
		local parts = {}
		for i, n in ipairs(numbers) do parts[i] = tostring(n) end
		b.badge = table.concat(parts, "·")
		b.select_stop = numbers[1]
	end
	if not b.usable then
		b.dim, b.fill, b.ring, b.text = true, faded(b.fill, DIM_FILL), faded(b.ring, DIM_FILL), faded(b.text, DIM_TEXT)
	end
	local lines, plain = tooltip_of(ed, p, enabled)
	b.tooltip, b.tooltip_key = lines, plain
	if p.usable == false then b.tooltip_key = "epc_tip_" .. tostring(p.reason) end
	b.key = b.state .. "|" .. key_of(b.fill) .. "|" .. key_of(b.ring) .. "|" .. key_of(b.text) .. "|" .. tostring(b.symbol)
	return b
end

--- The platforms of `list` that get a button: all of them, or with `hide` (setting "Hide unusable platforms") only
-- those the line can use or already uses. The platform with flat number `keep` always stays (the undo button's).
function look.visible(ed, list, hide, keep)
	if not hide then return list end
	local out = {}
	for _, p in ipairs(list) do
		local used = false
		if p.usable == false and p.flat ~= keep then
			local mains, alts = uses(ed, p)
			used = #mains > 0 or #alts > 0
		end
		if p.usable ~= false or p.flat == keep or used then out[#out + 1] = p end
	end
	return out
end

local MAX_TILES = 8

--- How a station's collapsed pill looks when zoomed far out (Task 8): a folded copy of its row, one numbered mini
-- button per platform in the full button's own look (stop's platform, alternative, unused; dimmed when the line
-- can't use it), at most 8 and `more` for the rest, with a caret under it: it opens on hover (R4, user's pick).
-- Tile = { number, fill, text, ring, dim }. used: the line uses any of the platforms. In colour-blind mode (symbols)
-- there is no room for a symbol: a stop's platform is white with a dark number instead of the line colour.
function look.pill(ed, list, symbols)
	local used, tiles, parts = false, {}, {}
	for i, p in ipairs(list) do
		local b = look.button(ed, p, nil, symbols)
		if b.symbol then
			b.fill, b.text = b.dim and faded(WHITE, DIM_FILL) or WHITE, DARK
		end
		used = used or b.state ~= "free"
		if i <= MAX_TILES then
			tiles[i] = { number = p.flat, fill = b.fill, text = b.text, ring = b.ring, dim = b.dim }
			parts[i] = p.flat .. ":" .. b.key
		end
	end
	local more = #list > MAX_TILES and (#list - MAX_TILES) or nil
	return { count = #list, used = used, tiles = tiles, more = more,
		key = table.concat(parts, ";") .. "|" .. tostring(more) }
end

--- `text` with {stop} and {name} (any {key}) replaced from vars; unknown keys stay as they are.
function look.fill(text, vars)
	return (tostring(text):gsub("{(%w+)}", function(k)
		if vars[k] == nil then return nil end
		return tostring(vars[k])
	end))
end

--- The text key of the game message for a click that can't do anything (actions' `reason`), or nil when the
-- click should stay quiet: clicking the platform the stop already uses (user, 2026-12-01).
function look.feedback_key(reason)
	if reason == "already" then return nil end
	return "epc_err_" .. tostring(reason)
end

return look
