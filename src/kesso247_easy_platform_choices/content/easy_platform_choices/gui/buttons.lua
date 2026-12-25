--- The platform buttons on the line editor's map icons (spec "Design"; layout from the probe, build 40444,
-- .planning/01-probe-results.md).
--
-- Far out, one row of buttons below each station group's icon. Zoomed in, the game swaps that icon for one per
-- terminal (often more than one per platform). Icons of one station that are close on screen, or whose rows would
-- overlap, form a cluster: its top icon draws a single row above it, one button per platform in the cluster, in
-- platform order; the other icons draw none (buttons.plan). Arrows follow the camera: a main-thread tick in a wrapper of the editor
-- window projects each platform's stopping direction onto the screen (the HUD icons render on worker threads,
-- where the camera can't be read).
--
-- buttons.master(draw_previous) -> the recipe that replaces LineVehicleManagerHudIconMaster
-- buttons.window(draw_previous) -> the recipe that wraps ManagerWindowContent (the main-thread tick)
-- buttons.row_layout(count)     -> {rows, per_row}, at most 6 per row
-- buttons.shows(mode, creating, moving) -> whether the buttons show in this editor mode (spec "When the buttons show")
-- buttons.plan(entries, prev)   -> which terminal icon draws which buttons (see there)
local P = "kesso247_easy_platform_choices::/easy_platform_choices/gui/"
local actions = require(P .. "actions.lua")
local advice = require(P .. "advice.lua")
local editor = require(P .. "editor.lua")
local history = require(P .. "history.lua")
local line = require(P .. "line.lua")
local loops = require(P .. "k247_loop.lua")
local log = require(P .. "log.lua")
local look = require(P .. "look.lua")
local platforms = require(P .. "platforms.lua")
local settings = require(P .. "settings.lua")
local traffic = require(P .. "traffic.lua")

local buttons = {}

local ARROW = "kesso247_easy_platform_choices::/easy_platform_choices/gui/epc_arrow.tga"
-- a platform the line can't use: a no-entry sign, so it differs from a usable one in shape, not only shade (R5)
local NO_ENTRY = "kesso247_easy_platform_choices::/easy_platform_choices/gui/epc_no_entry.tga"
local NO_ENTRY_COLOR = { 1, 0.45, 0.4, 1 }
local CARET = "kesso247_easy_platform_choices::/easy_platform_choices/gui/epc_caret.tga" -- under a collapsed pill
-- white images, colored by the style (tools/make_icons.py)
local CHECK = "kesso247_easy_platform_choices::/easy_platform_choices/gui/epc_check.tga"
local PASSENGER = "kesso247_easy_platform_choices::/easy_platform_choices/gui/epc_passenger.tga"
local CARGO = "kesso247_easy_platform_choices::/easy_platform_choices/gui/epc_cargo.tga"
local UNDO = "kesso247_easy_platform_choices::/easy_platform_choices/gui/epc_undo.tga"
local RETURN = "kesso247_easy_platform_choices::/easy_platform_choices/gui/epc_return.tga"
local OPPOSITE = { cw = "kesso247_easy_platform_choices::/easy_platform_choices/gui/epc_loop_cw.tga",
	ccw = "kesso247_easy_platform_choices::/easy_platform_choices/gui/epc_loop_ccw.tga" } -- by the way the new line goes
local STAR = "kesso247_easy_platform_choices::/easy_platform_choices/gui/epc_star.tga"
local WARNING = "kesso247_easy_platform_choices::/easy_platform_choices/gui/epc_warning.tga"
local LINE_ICON = "kesso247_easy_platform_choices::/easy_platform_choices/gui/epc_line.tga"
local STAR_COLOR = { 0.941, 0.722, 0.251, 1 }
-- the tag with the number of other lines: fill and text by traffic.level, or plain
local LOAD = {
	free = { { 0.36, 0.75, 0.42, 1 }, { 0.08, 0.08, 0.08, 1 } },
	shared = { { 0.96, 0.75, 0.26, 1 }, { 0.08, 0.08, 0.08, 1 } },
	crowded = { { 0.80, 0.20, 0.17, 1 }, { 1, 1, 1, 1 } },
	plain = { { 0.08, 0.11, 0.15, 1 }, { 1, 1, 1, 1 } },
}
local PER_ROW = 6

-- the "Button size" setting: how much larger than normal a button is (buttons.css.lua has the same factors)
buttons.SCALE = { small = 0.8, normal = 1, large = 1.3 }
-- normal keeps the game's own title size, which follows the player's font size; the others have a fixed size
buttons.NUMBER_CLASS = { small = "epc-num, epc-num-small", normal = "epc-num, font-scale-title-4",
	large = "epc-num, epc-num-large" }

function buttons.row_layout(count)
	if count <= 0 then return { rows = 0, per_row = 0 } end
	local rows = math.ceil(count / PER_ROW)
	return { rows = rows, per_row = math.ceil(count / rows) }
end

-- Far out, each station's row collapses to a pill (Task 8). Camera distance in meters, read on the main thread
-- (api.gui.camera.getCameraData().z, probe 6); a band between the two values keeps it from flickering. Starting
-- values, tuned in game: the debug log prints the distance at each switch.
buttons.COLLAPSE_AT = 1000 -- Task 8 R1: 1500 was too late (switches logged at 1525-1585 m)
buttons.EXPAND_AT = 800

function buttons.collapsed(distance, was)
	if distance == nil then return false end
	if was then return distance > buttons.EXPAND_AT end
	return distance > buttons.COLLAPSE_AT
end

-- Zoomed-in layout (v1.1). Before, every terminal icon drew its own platform's button and buttons of icons that
-- overlapped were pushed sideways. That jittered: a platform with several icons kept one screen position, taken
-- from whichever icon drew last, and the pushed buttons widened the icon, which moved the measured position again.
-- Now each icon has its own position and a cluster's row is drawn once. Clusters and hosts change only past a
-- margin (STAY, ROW_GAP), so small moves of the camera or of the icons don't redraw anything.
--
-- How close two icons must be to share a row, {x, y} on screen: "icon" = the game icons' boxes (UI units),
-- "street" = road stops' stopping points (world2Screen, as Task 9 tuned them).
buttons.NEAR = { icon = { 84, 64 }, street = { 160, 120 } }
buttons.STAY = 1.4 -- icons that shared a row keep sharing it until this much farther apart
-- A row's size in UI units (buttons.css.lua: up to 80 x 52 with margins), how far above the measured bottom of
-- the game's icon it starts (the icon with its number badge), and the space two rows of one station keep: rows
-- that would come closer than a button's width join (in game, v1.1 run 1: a busy rail station drew three rows
-- over or right beside each other, often with the same platforms)
buttons.BUTTON_W = 80
buttons.ROW_H = 52
buttons.LOAD_H = 16 -- added to it while the buttons show the lines per platform
buttons.ICON_H = 70
buttons.ROW_GAP = 80
buttons.TOP_BAND = 24 -- icons this close to the top one count as top when picking the row's icon
buttons.ROW_STAY = 120 -- joined rows split only once this much space would be between them

local function by_top(u, v)
	if u.iy ~= v.iy then return u.iy < v.iy end
	if u.ix ~= v.ix then return u.ix < v.ix end
	return u.ikey < v.ikey
end

--- entries: the terminal icons on screen, { ikey (the icon), key (its platform), flat, group, x, y, kind ("icon"
-- or "street"), ix, iy (the icon box, also for "street"; default x, y), solo (harbors and airports: never share
-- a row) }. prev: the last result, or nil.
-- Returns { host_of = { ikey -> the ikey that draws its row }, rows = { host ikey -> platform keys by number } }.
-- Icons of one station group form a cluster when a chain of close pairs links them (icons of different kinds,
-- a bus stop beside a train platform, are compared by their icon boxes), or when their rows would overlap. A
-- cluster's row is drawn by the icon that drew it before, else by a top icon near its middle, so it sits above
-- the cluster. It has one button per platform, in platform order, so a platform with several icons in it gets one button.
-- scale: the buttons' size (buttons.SCALE), 1 when nil. row_h: a row's height, buttons.ROW_H when nil.
function buttons.plan(entries, prev, scale, row_h)
	scale, row_h = scale or 1, row_h or buttons.ROW_H
	prev = prev or {}
	local prev_host = prev.host_of or {}
	local list = {}
	for i, e in ipairs(entries) do
		list[i] = { ikey = e.ikey, key = e.key, flat = e.flat, group = e.group, x = e.x, y = e.y, kind = e.kind,
			ix = e.ix or e.x, iy = e.iy or e.y, solo = e.solo }
	end
	table.sort(list, function(u, v) return u.ikey < v.ikey end)
	local parent = {}
	for i = 1, #list do parent[i] = i end
	local function root(i)
		while parent[i] ~= i do
			parent[i] = parent[parent[i]]
			i = parent[i]
		end
		return i
	end
	local function shared(a, b) return prev_host[a.ikey] ~= nil and prev_host[a.ikey] == prev_host[b.ikey] end
	for i = 1, #list do
		local a = list[i]
		for j = i + 1, #list do
			local b = list[j]
			if not a.solo and not b.solo and a.group == b.group then
				local same = a.kind == b.kind
				local near = same and buttons.NEAR[a.kind] or buttons.NEAR.icon
				local ax, ay, bx, by = a.x, a.y, b.x, b.y
				if not same then ax, ay, bx, by = a.ix, a.iy, b.ix, b.iy end
				local f = (shared(a, b) and buttons.STAY or 1) * scale
				if math.abs(ax - bx) < near[1] * f and math.abs(ay - by) < near[2] * f then
					parent[root(j)] = root(i)
				end
			end
		end
	end
	local clusters, roots
	local function gather()
		clusters, roots = {}, {}
		for i, e in ipairs(list) do
			local r = root(i)
			if clusters[r] == nil then
				clusters[r] = { members = {}, idx = {} }
				roots[#roots + 1] = r
			end
			local c = clusters[r]
			c.members[#c.members + 1] = e
			c.idx[#c.idx + 1] = i
		end
		for _, r in ipairs(roots) do
			local c = clusters[r]
			local host = nil
			local hosts = {}
			for _, m in ipairs(c.members) do
				if prev_host[m.ikey] == m.ikey then hosts[#hosts + 1] = m end
			end
			table.sort(hosts, by_top)
			host = hosts[1]
			if host == nil then
				-- the top icons (within TOP_BAND of the highest), the one nearest the cluster's middle
				local sorted, sum = {}, 0
				for i, m in ipairs(c.members) do
					sorted[i] = m
					sum = sum + m.ix
				end
				table.sort(sorted, by_top)
				local mid, top = sum / #sorted, sorted[1].iy
				for _, m in ipairs(sorted) do
					if m.iy <= top + buttons.TOP_BAND
						and (host == nil or math.abs(m.ix - mid) < math.abs(host.ix - mid)) then host = m end
				end
			end
			local seen_key, n = {}, 0
			for _, m in ipairs(c.members) do
				if not seen_key[m.key] then
					seen_key[m.key] = true
					n = n + 1
				end
			end
			local layout = buttons.row_layout(n)
			local half = layout.per_row * buttons.BUTTON_W * scale / 2
			local bottom = host.iy - buttons.ICON_H
			c.host, c.keys = host, seen_key
			c.box = { host.ix - half, bottom - layout.rows * row_h * scale, host.ix + half, bottom }
		end
	end
	-- join clusters of one station whose rows would overlap, until none do
	for _ = 1, #list do
		gather()
		local joined = false
		for i = 1, #roots do
			local a = clusters[roots[i]]
			for j = i + 1, #roots do
				local b = clusters[roots[j]]
				if a.host.group == b.host.group and not a.host.solo and not b.host.solo then
					local was = false
					for _, u in ipairs(a.members) do
						for _, v in ipairs(b.members) do if shared(u, v) then was = true break end end
						if was then break end
					end
					local gap = (was and buttons.ROW_STAY or buttons.ROW_GAP) * scale
					local A, B = a.box, b.box
					if A[1] < B[3] + gap and B[1] < A[3] + gap and A[2] < B[4] + gap and B[2] < A[4] + gap then
						parent[root(b.idx[1])] = root(a.idx[1])
						joined = true
					end
				end
			end
		end
		if not joined then break end
	end
	gather()
	local out = { host_of = {}, rows = {} }
	for _, r in ipairs(roots) do
		local c = clusters[r]
		local row, flat = {}, {}
		for _, m in ipairs(c.members) do
			if flat[m.key] == nil then
				flat[m.key] = m.flat
				row[#row + 1] = m.key
			end
		end
		table.sort(row, function(u, v)
			if flat[u] ~= flat[v] then return flat[u] < flat[v] end
			return u < v
		end)
		out.rows[c.host.ikey] = row
		for _, m in ipairs(c.members) do out.host_of[m.ikey] = c.host.ikey end
	end
	return out
end

-- the plan as text: equal when nothing on screen has to change
function buttons.plan_text(plan)
	local parts = {}
	for ikey, row in pairs(plan.rows or {}) do parts[#parts + 1] = ikey .. "=" .. table.concat(row, ",") end
	table.sort(parts)
	return table.concat(parts, " ")
end

function buttons.shows(mode, creating, moving)
	local m = mode or {}
	if m[1] == "SEGMENT" then return m[2] ~= -1 end
	if m[1] == "MAIN" then return creating == true end
	if m[1] == "MOVE_STOP" then return moving ~= nil end -- off for a waypoint
	return false
end

-- the line as text, for the debug log: "1:group/station/terminal+alt[s/t] 2:waypoint ..."
local function path_text(ed)
	local parts = {}
	for i, s in ipairs(ed.stops) do
		if s then
			local alts = {}
			for _, a in ipairs(s.alts) do alts[#alts + 1] = a.station .. "/" .. a.terminal end
			parts[#parts + 1] = i .. ":" .. tostring(s.group) .. "/" .. tostring(s.station) .. "/" .. tostring(s.terminal)
				.. (#alts > 0 and ("+alt[" .. table.concat(alts, ",") .. "]") or "")
		else
			parts[#parts + 1] = i .. ":waypoint"
		end
	end
	return table.concat(parts, " ")
end
buttons.path_text = path_text

-- a station group's name (its NAME component), for messages that say which station to pick (R2)
local function name_of(group)
	if group == nil then return nil end
	local ok, c = pcall(api.engine.getComponent, group, api.type.ComponentType.NAME)
	if ok and c and c.name then return c.name end
	return "#" .. tostring(group)
end

local function key_of(p) return tostring(p.group) .. ":" .. tostring(p.flat) end

local function road_less(p) -- harbors and airports keep their buttons centered
	local c = p.carriers or {}
	local E = api.type.enum.Carrier
	return c[E.WATER] or c[E.AIR] or false
end

-- Screen state, written on the main thread (hover, click, the window's tick) and read while drawing.
local seen = {}         -- key -> platform drawn recently
local angle = {}        -- key -> screen angle of the stopping direction, degrees, clockwise from right
local spos = {}         -- key -> screen position of the stopping point
-- ikey -> { ref, p }: the node ref around one of the game's terminal icons (its screen box says where the icon
-- is; works for every carrier and follows the camera, Task 7, R9) and the platform it stands for. Keyed by icon:
-- a platform often has several icons.
local icons = {}
local plan_now = { host_of = {}, rows = {} } -- buttons.plan, from the window's tick
local zoomed_out = false -- buttons.collapsed, from the window's tick
local opened = {}        -- group -> { hovering, left = frame }: a pill opened by hovering it
local frame = 0
local screen_version = 0

-- An icon's step timer runs while it is mounted, but the icon only re-renders on change, so "last drawn" goes
-- stale. The terminal icons' timers count ticks; the group icon's timer checks them (probe A8).
local terminal_ticks = {} -- group -> ticks of its terminal icons' timers
local group_poll = {}     -- group -> { ticks, misses }
local function terminal_icons_showing(group)
	local g = group_poll[group]
	return g ~= nil and g.misses < 3
end
local function poll_terminal_icons(group)
	local t = terminal_ticks[group] or 0
	local g = group_poll[group] or { ticks = -1, misses = 99 }
	if g.ticks ~= t then g.ticks, g.misses = t, 0 else g.misses = g.misses + 1 end
	group_poll[group] = g
end

-- Some groups have a second station-level icon (probe A10): only one draws the row, the icon whose entity is
-- the group, else the first one whose timer ticks; another takes over once the owner's timer is quiet.
local icon_group = {} -- "entity:index" -> station group
local row_owner = {}  -- group -> { ikey, stale }
local function owns_row(ikey)
	local g = icon_group[ikey]
	local o = g and row_owner[g]
	return o == nil or o.ikey == ikey
end
local function claim_row(group, ikey)
	local o = row_owner[group]
	local prefix = tostring(group) .. ":"
	local own = ikey:sub(1, #prefix) == prefix
	local o_own = o ~= nil and o.ikey:sub(1, #prefix) == prefix
	if o == nil or o.ikey == ikey or o.stale > 6 or (own and not o_own) then
		row_owner[group] = { ikey = ikey, stale = 0 }
	else
		o.stale = o.stale + 1
	end
end

local atan2 = math.atan2 or math.atan

-- Main thread only. Projects each recent platform's stopping point, and a point 8 m further along its
-- stopping direction, onto the screen and stores the angle; reads where each terminal icon is and lays out the
-- zoomed-in rows (buttons.plan, kept in plan_now).
local function update_screen()
	local cam = api.gui.camera
	local changed = false
	local okd, data = pcall(cam.getCameraData)
	local distance = okd and data and data.z or nil
	local now = buttons.collapsed(distance, zoomed_out)
	if now ~= zoomed_out then
		zoomed_out = now
		changed = true
		if settings.debug() then log.say("zoom: " .. (now and "collapsed" or "expanded") .. " at distance " .. tostring(distance)) end
	end
	for group, o in pairs(opened) do
		if not o.hovering and frame - o.left > 12 then -- R3: about 0.2 s after the mouse leaves (0.5 s was too long)
			opened[group] = nil
			changed = true
		end
	end
	for k, p in pairs(seen) do
		if p.pos then
			local a = cam.world2Screen(api.type.Vec3f.new(p.pos.x, p.pos.y, p.pos.z))
			spos[k] = { x = a.x, y = a.y }
			local len = p.tangent and math.sqrt(p.tangent.x * p.tangent.x + p.tangent.y * p.tangent.y) or 0
			if len > 0 then
				local b = cam.world2Screen(api.type.Vec3f.new(p.pos.x + 8 * p.tangent.x / len,
					p.pos.y + 8 * p.tangent.y / len, p.pos.z))
				local deg = math.deg(atan2(b.y - a.y, b.x - a.x))
				local old = angle[k]
				if old == nil or math.abs(((deg - old + 180) % 360) - 180) > 4 then
					angle[k] = deg
					changed = true
				end
			end
		end
	end
	-- where each mounted terminal icon is on screen now (bottom center of the game's icon). A selected stop's icon
	-- gets the game's name label, which widens its box (Task 9): a platform with a stopping point on the street
	-- uses that point instead; trains have none and keep the icon box.
	local entries = {}
	for ikey, e in pairs(icons) do
		-- an unmounted icon's ref has expired: get() on it makes the game log a stack trace, so ask first
		-- (only an expired ref drops the icon: one not laid out yet keeps its last position, or waits for one)
		local expired = false
		local ok, pos = pcall(function()
			if e.ref:hasExpired() then expired = true return nil end
			local node = e.ref:get()
			return node and node:getPosition(0.5, 1.0)
		end)
		if expired then
			icons[ikey] = nil
		else
			if ok and pos then e.last = { x = pos.x, y = pos.y } end
			pos = e.last
			if pos then
				local k = key_of(e.p)
				local w = e.p.street and spos[k]
				entries[#entries + 1] = { ikey = ikey, key = k, flat = e.p.flat, group = e.p.group, ix = pos.x, iy = pos.y,
					x = w and w.x or pos.x, y = w and w.y or pos.y, kind = w and "street" or "icon", solo = road_less(e.p) }
			end
		end
	end
	local plan = buttons.plan(entries, plan_now, buttons.SCALE[settings.size()],
		buttons.ROW_H + (settings.traffic() and buttons.LOAD_H or 0))
	local before, after = buttons.plan_text(plan_now), buttons.plan_text(plan)
	plan_now = plan
	if before ~= after then
		changed = true
		if settings.debug() then log.say("layout: " .. after) end
	end
	if changed then screen_version = screen_version + 1 end
end

-- Work for the window's tick: a click's line logged again once the editor has applied it (the editor
-- updates lineState a moment later), and the alternative the game keeps after a stop moves onto it.
local settle = nil -- { cp, frames, text }
local drop = nil   -- { cp, stop, p, old, frames, removed, added }: a stop moved onto one of its alternatives
local watch = nil  -- { cp, text, quiet }: the debug log's view of the line

local function after_click()
	if settle and settle.frames > 0 then
		settle.frames = settle.frames - 1
		if settle.frames == 0 then
			local ok, ed = pcall(editor.snapshot, settle.cp)
			if ok then log.say("click: settled " .. path_text(ed) .. " selected=" .. tostring(ed.selected)) end
			settle = nil
		end
	end
	if drop then
		drop.frames = drop.frames - 1
		local ok, ed = pcall(editor.snapshot, drop.cp)
		local s = ok and ed.stops[drop.stop] or nil
		local p, old = drop.p, drop.old
		local function has_alt(station, terminal)
			for _, a in ipairs(s.alts) do
				if a.station == station and a.terminal == terminal then return true end
			end
			return false
		end
		-- one edit per step: each game function commits a copy of lineState:old(), which updates a frame later
		if s == nil or s.group ~= p.group or s.station ~= p.station or s.terminal ~= p.terminal then
			if drop.frames <= 0 then drop = nil end
		elseif has_alt(p.station, p.terminal) then
			if not drop.removed then
				drop.cp.selectAlternativeTerminal(drop.stop, p.station, p.terminal, false)
				drop.removed = true
				if settings.debug() then log.say("click: removed the new platform from the alternatives") end
			elseif drop.frames <= 0 then
				drop = nil
			end
		elseif old and not has_alt(old.station, old.terminal) and not drop.added then
			drop.cp.selectAlternativeTerminal(drop.stop, old.station, old.terminal, true)
			drop.added = true
			if settings.debug() then log.say("click: kept the old platform as an alternative") end
		else
			drop = nil
		end
	end
	history.tick(drop ~= nil)
	-- debug log: a line change that no click of ours made in the last second (the game's own clicks, other mods)
	if watch then
		watch.quiet = watch.quiet + 1
		local ok, ed = pcall(editor.snapshot, watch.cp)
		if ok then
			local text = path_text(ed)
			if text ~= watch.text then
				if watch.text ~= nil and watch.quiet > 60 then
					log.say("line changed without a click of ours: " .. watch.text .. " -> " .. text)
				end
				watch.text = text
			end
		end
	end
end

-- remembers the line as it is before a click of ours, for the undo button (p: the platform clicked)
local function remember(ed, p)
	if ed.line == nil or not settings.undo() then return end
	local ok, err = pcall(history.push, ed.line, { group = p.group, flat = p.flat, selected = ed.selected })
	if not ok then log.once("undo not available: " .. tostring(err)) end
end

local function click(cp, p)
	local mods = {
		shift = api.gui.inputAction.modifierOnlyActionIsActive("IA_PRECISION_MODE"),
		ctrl = api.gui.inputAction.modifierOnlyActionIsActive("IA_SECONDARY_MODE"),
	}
	-- the game adds the hovered station when a map click reaches it; ours must be the only one (Task 7 run 1:
	-- clicks on a platform of the same station sometimes added a stop)
	pcall(function() cp.addStopHoveredStationRef:set(nil) end)
	local ed = editor.snapshot(cp)
	p = buttons.refresh(p, ed) -- the station may have been rebuilt since the button was drawn
	if p == nil then
		log.once("click on a platform that no longer exists")
		return
	end
	local a = actions.resolve(ed, p, mods, settings.modifiers())
	local debug = settings.debug()
	if debug then
		log.say("click: platform " .. p.flat .. " (group " .. p.group .. " station " .. p.station .. " terminal "
			.. p.terminal .. ") shift=" .. tostring(mods.shift) .. " ctrl=" .. tostring(mods.ctrl) .. " selected="
			.. tostring(ed.selected) .. " moving=" .. tostring(ed.moving) .. " -> " .. a.kind .. (a.reason and (" " .. a.reason) or ""))
		log.say("click: before " .. path_text(ed))
	end
	if debug then
		watch = watch and watch.cp == cp and watch or { cp = cp, text = path_text(ed), quiet = 0 }
		watch.quiet = 0
	end
	if a.kind == "none" then
		local key = look.feedback_key(a.reason)
		if key then cp.addFeedback(look.fill(_(key), { stop = a.stop, name = name_of(a.group) }), "Error", nil, 1) end
		return
	end
	remember(ed, p)
	actions.apply(cp, ed, p, a)
	if a.drop_alt then
		-- the stop's platform until now stays as an alternative (user, 2026-12-01)
		local s = ed.stops[a.stop]
		drop = { cp = cp, stop = a.stop, p = p, old = { station = s.station, terminal = s.terminal }, frames = 90 }
	end
	if debug then settle = { cp = cp, frames = 20 } end
end

-- the "+n alt" button: adds the station's platforms (actions.alternatives, read afresh) to the selected stop
local function click_alternatives(cp, group)
	pcall(function() cp.addStopHoveredStationRef:set(nil) end)
	local ed = editor.snapshot(cp)
	local r = actions.alternatives(ed, platforms.list(group, ed), settings.alternatives())
	if r == nil or ed.line == nil then return end
	if r.reason then
		cp.addFeedback(look.fill(_("epc_err_" .. r.reason), { number = r.main.flat }), "Error", nil, 1)
		return
	end
	remember(ed, r.main)
	line.add_alternatives(ed.line, r.stop, r.add)
	if settings.debug() then
		log.say("click: " .. #r.add .. " alternatives for stop " .. r.stop .. ", before " .. path_text(ed))
		settle = { cp = cp, frames = 20 }
	end
end

-- the return trip button: adds the way back (advice.return_trip, read afresh) at the end of the line
local function click_return(cp)
	pcall(function() cp.addStopHoveredStationRef:set(nil) end)
	local ed = editor.snapshot(cp)
	local trip = advice.return_trip(ed, function(group) return platforms.list(group, ed) end)
	if trip == nil or ed.line == nil then return end
	local last = ed.stops[advice.one_way(ed)]
	for _, p in ipairs(platforms.list(last.group, ed)) do
		if p.station == last.station and p.terminal == last.terminal then remember(ed, p) end
	end
	local details = {}
	for i, p in ipairs(trip.stops) do details[i] = actions.details(p) end
	line.append_stops(ed.line, details)
	if trip.same > 0 then
		cp.addFeedback(look.fill(_("epc_msg_return_same"), { count = trip.same }), "Warning", nil, 1)
	end
	if settings.debug() then
		log.say("click: return trip, " .. #details .. " stops, " .. trip.same .. " on the same platform, before " .. path_text(ed))
		settle = { cp = cp, frames = 20 }
	end
end

local function codes() return { cw = _("epc_loop_cw"), ccw = _("epc_loop_ccw") } end

-- the station groups the line stops at, in its order
local function groups_of(ed)
	local out = {}
	for _, s in ipairs(ed.stops) do if s then out[#out + 1] = s.group end end
	return out
end

local hints = {} -- hints_of below

-- the opposite-loop button: asks first (the game's own question, as before deleting a line), then makes a new line that
-- goes round the other way (advice.opposite). The line being edited stays as it is, and stays open.
local function click_opposite(cp)
	pcall(function() cp.addStopHoveredStationRef:set(nil) end)
	local ed = editor.snapshot(cp)
	local direction = loops.of_line(ed.line)
	local plan = direction and advice.opposite(ed, function(group) return platforms.list(group, ed) end)
	if not plan then return end
	local entity, code = ed.line, codes()[advice.OTHER[direction]]
	local name = advice.opposite_name(name_of(entity), direction, codes())
	local names, details = {}, {}
	for i, p in ipairs(plan.stops) do names[i], details[i] = name_of(p.group), actions.details(p) end
	local question = look.fill(_("epc_ask_opposite"), { direction = code, name = name, list = table.concat(names, " - ") })
	if plan.same > 0 then question = question .. " " .. look.fill(_("epc_ask_opposite_same"), { count = plan.same }) end
	local answered = false
	cp.addFeedback(question, "Question", { acceptText = _("epc_ask_opposite_yes"), onAccept = function()
		if answered then return end
		answered = true
		local ok, err = pcall(function()
			for _, p in ipairs(plan.stops) do -- the question can stay open while a station is rebuilt
				local now = buttons.refresh(p, ed)
				if now == nil or now.entity ~= p.entity then error("a station changed") end
			end
			line.create(entity, name, details, plan.from, function(success)
				hints = {}
				screen_version = screen_version + 1
				if settings.debug() then log.say("opposite loop: " .. (success and "created " or "refused ") .. name) end
				if success then cp.addFeedback(look.fill(_("epc_msg_opposite"), { name = name }), nil, nil, 1)
				else cp.addFeedback(_("epc_err_opposite"), "Error", nil, 1) end
			end)
		end)
		if not ok then
			log.once("opposite loop failed: " .. tostring(err))
			cp.addFeedback(_("epc_err_opposite"), "Error", nil, 1)
		end
	end }, 2)
end

-- the undo button: the line as it was before the last click of ours, and that stop selected again
local function click_undo(cp)
	pcall(function() cp.addStopHoveredStationRef:set(nil) end)
	local ed = editor.snapshot(cp)
	local entry, reason = history.undo(ed.line)
	if settings.debug() then
		log.say("click: undo -> " .. (entry and "done" or tostring(reason)) .. ", before " .. path_text(ed))
		settle = { cp = cp, frames = 20 }
	end
	if entry then
		drop = nil
		cp.switchMode({ "SEGMENT", entry.at.selected })
	elseif reason == "changed" then
		cp.addFeedback(_("epc_err_undo_changed"), "Error", nil, 1)
	end
end

local function safely(name, fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then log.once(name .. " failed: " .. tostring(err)) end
end

-- a station group's stations and their terminal counts: changes when a station is rebuilt (its entities are
-- replaced) or gets more platforms (final review, Important 2)
function buttons.structure_key(group)
	local ok, key = pcall(function()
		local sg = api.engine.getComponent(group, api.type.ComponentType.STATION_GROUP)
		local parts = {}
		for i, station in ipairs(sg and sg.stations or {}) do
			local st = api.engine.getComponent(station, api.type.ComponentType.STATION)
			parts[i] = tostring(station) .. "/" .. tostring(st and st.terminals and #st.terminals or 0)
		end
		return table.concat(parts, ",")
	end)
	return ok and key or "?"
end

--- Platform p as the engine has it now (same station and terminal index), or nil when it is gone: a click
-- must not send a station entity that a rebuild replaced.
function buttons.refresh(p, ed)
	for _, q in ipairs(platforms.list(p.group, ed)) do
		if q.station == p.station and q.terminal == p.terminal then return q end
	end
	return nil
end

-- the engine reads for a group's buttons, kept while the line, its selection and the station stay the same
local cache = {}
local renders = 0
local function list_of(group, ed, sig)
	sig = sig .. "|" .. buttons.structure_key(group) .. "|" .. settings.revision()
	local hit = cache[group]
	if hit and hit.sig == sig and renders - hit.at < 600 then return hit.list end
	local list = platforms.list(group, ed, path_text(ed) .. "|" .. tostring(ed.line) .. "|" .. math.floor(renders / 600))
	cache[group] = { sig = sig, at = renders, list = list }
	return list
end

-- the star and the wrong-side warnings for a group's list (advice.lua), kept while the list and the stop the next
-- click is about stay the same
local function hints_of(group, ed, list)
	local at = tostring(ed.selected) .. "|" .. tostring(ed.moving)
	local hit = hints[group]
	if hit and hit.list == list and hit.at == at then return hit end
	local known = {} -- a stop's position, read once
	local function pos_of(stop)
		if known[stop] == nil then known[stop] = platforms.position(stop) or false end
		return known[stop] or nil
	end
	ed.loop = loops.of_line(ed.line)
	local new = ed.loop and settings.return_trip() and advice.OTHER[ed.loop] or nil
	if new and traffic.opposite(groups_of(ed), ed.line) then new = nil end -- the player has that line already
	hit = { list = list, at = at, loop = ed.loop, opposite = new, star = settings.suggest() and advice.suggest(ed, list, pos_of) or nil,
		wrong = settings.facing() and advice.wrong_side(ed, list, pos_of) or {} }
	hints[group] = hit
	return hit
end

-- everything the buttons depend on, so an icon re-renders when it changes (read in a step timer: engine
-- reads only)
local function signature(cp, ikey, index)
	local group = icon_group[ikey]
	if group ~= nil then
		if index >= 0 then
			terminal_ticks[group] = (terminal_ticks[group] or 0) + 1
		else
			poll_terminal_icons(group)
			claim_row(group, ikey)
		end
	end
	local m = cp.getModeState() or {}
	local ed = editor.snapshot(cp)
	local c = ed.color
	return tostring(m[1]) .. ":" .. tostring(type(m[2]) == "number" and m[2] or ed.moving or "") .. ":" .. tostring(ed.creating)
		.. ":" .. (c and string.format("%.3f,%.3f,%.3f", c.r, c.g, c.b) or "-") .. ":" .. screen_version
		.. ":" .. tostring(group ~= nil and index < 0 and terminal_icons_showing(group)) .. ":" .. tostring(owns_row(ikey))
		.. ":" .. path_text(ed) .. ":" .. settings.revision() .. ":" .. history.version()
end

local registered = nil

local function register()
	if registered then return registered end
	local react = require("::/gui/main/react.lua")
	local builtin = require("::/gui/main/builtin.lua")
	local styleutil = require("::/gui/main/styleutil.tl")

	local function style(t) return styleutil.makeStyle(t) end

	local Button = react.RegisterRecipe("EpcPlatformButton", function(params)
		local p, cp, b = params.p, params.cp, params.b
		react.onMouseEvent(function(evt)
			safely("hover", function()
				if evt.type == api.gui.mouse.Event.Type.Entered then
					if opened[p.group] then opened[p.group].hovering = true end
					seen[key_of(p)] = p
					update_screen()
					-- the panel previews this as a stop to add, so not while the game moves one
					if (cp.getModeState() or {})[1] ~= "MOVE_STOP" then cp.addStopHoveredStationRef:set(actions.details(p)) end
				elseif evt.type == api.gui.mouse.Event.Type.Exited then
					if opened[p.group] then opened[p.group].hovering, opened[p.group].left = false, frame end
					cp.addStopHoveredStationRef:set(nil)
				end
			end)
			return false
		end)
		-- after the hook, everything guarded: an error here must not drop the game's UI (final review, Important 1)
		local ok, node = pcall(function()
		local fg = style{ color = b.text }
		local size = params.size or "normal"
		local function icon(class, path, color)
			return builtin.ImageView{ meta = { class = class .. size, styleSheet = color and style{ color = color } or fg },
				path = path, scaling = builtin.type.ImageViewScaling.AutoFit }
		end
		-- line 1: number, "alt", no-entry sign, arrow; line 2 (rail): the platform length, small. Narrow, so
		-- neighboring platforms' buttons overlap less (run 3)
		local top = {}
		if params.star then top[1] = icon("epc-lead-", STAR, STAR_COLOR) end
		if params.wrong then top[#top + 1] = icon("epc-lead-", WARNING, { 1, 1, 1, 1 }) -- its image has its own colors
		end
		if b.symbol == "check" then top[#top + 1] = icon("epc-lead-", CHECK) end -- color-blind mode: this stop's platform
		top[#top + 1] = builtin.TextView{ meta = { class = buttons.NUMBER_CLASS[size], styleSheet = fg },
			text = tostring(p.flat) }
		if b.mark == "alt" then
			top[#top + 1] = builtin.TextView{ meta = { class = "epc-mark", styleSheet = fg }, text = "alt" }
		end
		if b.dim then
			top[#top + 1] = icon("epc-arrow-", NO_ENTRY, NO_ENTRY_COLOR)
		end
		if params.rotation then
			top[#top + 1] = builtin.ImageView{ meta = { class = "epc-arrow-" .. size, styleSheet = fg }, path = ARROW,
				rotation = params.rotation, scaling = builtin.type.ImageViewScaling.AutoFit }
		end
		local lines = { builtin.BoxLayout{ meta = { class = "epc-line" }, orientation = builtin.type.Orientation.Horizontal,
			children = top } }
		-- line 2: what the platform handles, and its length
		local second = {}
		if params.goods and params.goods.passengers then second[1] = icon("epc-goods-", PASSENGER) end
		if params.goods and params.goods.cargo then second[#second + 1] = icon("epc-goods-", CARGO) end
		if p.length and p.length > 0 then
			second[#second + 1] = builtin.TextView{ meta = { class = "epc-len-" .. size, styleSheet = fg },
				text = string.format("%dm", math.floor(p.length + 0.5)) }
		end
		if #second > 0 then
			lines[#lines + 1] = builtin.BoxLayout{ meta = { class = "epc-line" },
				orientation = builtin.type.Orientation.Horizontal, children = second }
		end
		if params.load then
			local colors = LOAD[params.load]
			lines[#lines + 1] = builtin.Component{
				meta = { class = "epc-load-" .. size, styleSheet = style{ backgroundColor1 = colors[1] } },
				layout = builtin.BoxLayout{ meta = { class = "epc-line" }, orientation = builtin.type.Orientation.Horizontal,
					children = {
						builtin.ImageView{ meta = { class = "epc-load-icon-" .. size, styleSheet = style{ color = colors[2] } },
							path = LINE_ICON, scaling = builtin.type.ImageViewScaling.AutoFit },
						builtin.TextView{ meta = { class = "epc-load-num-" .. size, styleSheet = style{ color = colors[2] } },
							text = tostring(#p.lines) },
					} },
			}
		end
		local inner = builtin.BoxLayout{ children = lines }
		-- an alternative: dark fill with a one-pixel border in the line color (borderImage, as the game draws its
		-- own stop numbers); every button gets an explicit border color, transparent when it has none (probe A12)
		local bstyle = style{ backgroundColor1 = b.fill, borderColor = b.ring or { 0, 0, 0, 0 } }
		local tip = {}
		for i, line in ipairs(b.tooltip or { { text = b.tooltip_key } }) do
			tip[i] = (line.label and (_(line.label) .. " ") or "")
				.. look.fill(_(line.text), { stop = line.stop, name = name_of(line.group) })
		end
		-- a blank row between what the clicks do, the advice and the other lines
		if params.star or params.wrong then tip[#tip + 1] = " " end
		if params.star then tip[#tip + 1] = _(params.star == "direction" and "epc_tip_star_way" or "epc_tip_star") end
		if params.wrong then
			tip[#tip + 1] = params.wrong == true and _("epc_tip_wrong_side")
				or _("epc_tip_wrong_side") .. " " .. look.fill(_("epc_tip_right_side"), { number = params.wrong })
		end
		if params.load then
			tip[#tip + 1] = " "
			tip[#tip + 1] = #p.lines == 0 and _("epc_tip_free")
				or look.fill(_("epc_tip_lines"), { list = traffic.names(p.lines) })
		end
		-- each clickable in its own HudIconChildConfig, as the game's own HUD buttons are
		local function hud(item)
			return builtin.HudIconChildConfig{ selectorSupport = false, overrideSelectionDetails = true, item = item }
		end
		local children = {
			hud(builtin.Button{
				meta = { tooltip = table.concat(tip, "\n"), class = "epc-btn, epc-btn-" .. size .. (b.ring and ", epc-ring" or ""),
					styleSheet = bstyle },
				content = inner,
				onClick = function() safely("click", click, cp, p) end,
			}),
		}
		return builtin.BoxLayout{ children = children }
		end)
		if ok then return node end
		log.once("platform button failed: " .. tostring(node))
		return builtin.BoxLayout{}
	end)

	-- a button at the end of a row that isn't a platform: "+3 alt" (params.text) or undo (params.image), or both. onClick(cp) runs
	-- on the main thread.
	local Extra = react.RegisterRecipe("EpcRowButton", function(params)
		local group, cp = params.group, params.cp
		react.onMouseEvent(function(evt)
			safely("hover", function()
				local o = opened[group] -- keeps a pill's row open, as a platform button does
				if o and evt.type == api.gui.mouse.Event.Type.Entered then
					o.hovering = true
				elseif o and evt.type == api.gui.mouse.Event.Type.Exited then
					o.hovering, o.left = false, frame
				end
			end)
			return false
		end)
		local ok, node = pcall(function()
			local size = params.size or "normal"
			local fg = style{ color = { 1, 1, 1, 1 } }
			local both = params.image and params.text
			local picture = params.image and builtin.ImageView{ meta = { class = (both and "epc-loop-" or "epc-only-") .. size, styleSheet = fg },
				path = params.image, scaling = builtin.type.ImageViewScaling.AutoFit }
			local label = params.text and builtin.TextView{ meta = { class = "epc-extra-" .. size, styleSheet = fg }, text = params.text }
			return builtin.BoxLayout{ children = {
				builtin.HudIconChildConfig{ selectorSupport = false, overrideSelectionDetails = true, item = builtin.Button{
					meta = { tooltip = params.tooltip, class = "epc-btn, epc-btn-" .. size,
						styleSheet = style{ backgroundColor1 = { 0.14, 0.19, 0.26, 0.94 }, borderColor = { 0, 0, 0, 0 } } },
					content = builtin.BoxLayout{ meta = { class = "epc-line" },
						orientation = builtin.type.Orientation.Horizontal,
						children = both and { picture, label } or { picture or label } },
					onClick = function() safely(params.name .. " click", params.onClick, cp) end,
				} },
			} }
		end)
		if ok then return node end
		log.once("row button failed: " .. tostring(node))
		return builtin.BoxLayout{}
	end)

	-- a collapsed station (Task 8): its platform count; hovering opens the full row
	local Pill = react.RegisterRecipe("EpcPlatformPill", function(params)
		local group, pl = params.group, params.pill
		react.onMouseEvent(function(evt)
			safely("pill hover", function()
				if evt.type == api.gui.mouse.Event.Type.Entered then
					opened[group] = { hovering = false, left = frame + 30 } -- closes about 0.7 s later unless a button is hovered
					screen_version = screen_version + 1
				end
			end)
			return false
		end)
		local ok, node = pcall(function()
		-- numbered mini buttons in the full buttons' looks, a caret under them: a folded row that opens (R4)
		local minis = {}
		local size = params.size or "normal"
		for i, t in ipairs(pl.tiles) do
			minis[i] = builtin.Component{
				meta = { class = "epc-mini, epc-mini-" .. size .. (t.ring and ", epc-mini-ring" or ""),
					styleSheet = style{ backgroundColor1 = t.fill, borderColor = t.ring or { 0, 0, 0, 0 } } },
				layout = builtin.BoxLayout{ children = {
					builtin.TextView{ meta = { class = "epc-mini-num-" .. size, styleSheet = style{ color = t.text } }, text = tostring(t.number) },
				} },
			}
		end
		if pl.more then
			minis[#minis + 1] = builtin.TextView{ meta = { class = "epc-pill-more" }, text = "+" .. pl.more }
		end
		local parts = {
			builtin.BoxLayout{ meta = { class = "epc-pill-row" }, orientation = builtin.type.Orientation.Horizontal, children = minis },
			builtin.ImageView{ meta = { class = "epc-pill-caret" }, path = CARET, scaling = builtin.type.ImageViewScaling.AutoFit },
		}
		local open = function()
			safely("pill click", function()
				opened[group] = { hovering = false, left = frame + 30 } -- closes about 0.7 s later unless a button is hovered
				screen_version = screen_version + 1
			end)
		end
		return builtin.BoxLayout{ children = {
			builtin.HudIconChildConfig{ selectorSupport = false, overrideSelectionDetails = true, item = builtin.Button{
				meta = { class = "epc-pill", tooltip = look.fill(_("epc_tip_pill"), { count = pl.count }) },
				content = builtin.BoxLayout{ children = parts },
				onClick = open,
			} },
		} }
		end)
		if ok then return node end
		log.once("pill failed: " .. tostring(node))
		return builtin.BoxLayout{}
	end)

	-- the row (or zoomed in: the single button) for one map icon, or nil
	local function row_for(hip, cp, ikey, icon_ref)
		local line_util = require("::/gui/line_vehicle_mgmt/line_util.tl")
		local m = cp.getModeState() or {}
		local ed = editor.snapshot(cp)
		if m[1] == "MOVE_STOP" and ed.moving == nil then log.once("moving, but no stop to move: no buttons") end
		if not buttons.shows(m, ed.creating, ed.moving) then return nil end
		local d = line_util.convertDetails(hip.entity, hip.details)
		local st = d and d.station
		if st == nil or st.stationGroup == nil then return nil end
		local group = st.stationGroup
		local terminal_icon = st.terminalIndex1 ~= nil
		icon_group[ikey] = group
		if not terminal_icon and (terminal_icons_showing(group) or not owns_row(ikey)) then return nil end
		local list = list_of(group, ed, path_text(ed) .. "|" .. tostring(ed.line))
		local mods, size, symbols = settings.modifiers(), settings.size(), settings.symbols()
		-- the undo button sits in the row of the platform last clicked
		local undo = m[1] == "SEGMENT" and settings.undo() and history.top(ed.line) or nil
		if undo and undo.at.group ~= group then undo = nil end
		local shown = look.visible(ed, list, settings.hide_unusable(), undo and undo.at.flat)
		if #shown == 0 and not terminal_icon then return nil end
		-- a station with one platform keeps its button (user, Task 8)
		if not terminal_icon and zoomed_out and not opened[group] and #shown > 1 then
			local pl = look.pill(ed, shown, symbols)
			return { above = false, node = Pill{ meta = { localKey = "pill:" .. group .. ":" .. size .. ":" .. pl.key },
				group = group, pill = pl, size = size } }
		end
		-- which platforms' buttons this icon draws: far out, all of the group's; zoomed in, its cluster's row
		-- (buttons.plan), or none when another icon of its cluster draws it
		local drawn = shown
		if terminal_icon then
			local own = nil
			for _, p in ipairs(list) do
				if p.station == st.stationIndex1 and p.terminal == st.terminalIndex1 then
					own = key_of(p)
					seen[own] = p
					local e = icons[ikey]
					if e and e.ref == icon_ref then e.p = p else icons[ikey] = { ref = icon_ref, p = p } end
				end
			end
			if own == nil then return nil end
			-- an icon the plan doesn't know yet (just mounted) draws its own platform's button, as before v1.1
			local row = plan_now.rows[ikey]
			if row == nil and plan_now.host_of[ikey] == nil then row = { own } end
			if row == nil then return nil end
			local by_key = {}
			for _, p in ipairs(shown) do by_key[key_of(p)] = p end
			drawn = {}
			for _, k in ipairs(row) do drawn[#drawn + 1] = by_key[k] end
		end
		local nodes, drawn_flat = {}, {}
		local goods_on, load_mode = settings.goods(), settings.traffic()
		local ok_hints, hint = pcall(hints_of, group, ed, list) -- extras: without them the buttons still work
		if not ok_hints then
			log.once("no suggestions: " .. tostring(hint))
			hint = { wrong = {} }
		end
		for _, p in ipairs(drawn) do
			drawn_flat[p.flat] = true
			local b = look.button(ed, p, mods, symbols)
			local rotation = nil
			if p.arrow == "one_way" then
				seen[key_of(p)] = p
				rotation = angle[key_of(p)]
			end
			local star = hint.star and hint.star.flat == p.flat and (hint.star.direction and "direction" or "lines") or nil
			local wrong = hint.wrong[p.flat]
			if wrong == false then wrong = true end -- no platform here faces the right way
			local load = load_mode and (load_mode == "color" and traffic.level(p.lines) or "plain") or nil
			nodes[#nodes + 1] = Button{ meta = { localKey = table.concat({ key_of(p), size, tostring(goods_on), b.key,
				tostring(star), tostring(wrong), tostring(load) }, ":") },
				cp = cp, p = p, b = b, rotation = rotation, size = size, goods = goods_on and p.goods or nil,
				star = star, wrong = wrong, load = load }
		end
		if #nodes == 0 then return nil end
		local layout = buttons.row_layout(#nodes)
		-- after the platforms: add the others as alternatives (beside the selected stop's platform), and undo
		local extras = {}
		local alt = actions.alternatives(ed, list, settings.alternatives())
		if alt and ed.line and m[1] == "SEGMENT" and drawn_flat[alt.main.flat] then
			local numbers = {}
			for i, p in ipairs(alt.add) do numbers[i] = tostring(p.flat) end
			local names = table.concat(numbers, ", ")
			extras[#extras + 1] = Extra{ meta = { localKey = "alt:" .. group .. ":" .. size .. ":" .. alt.stop .. ":" .. names },
				name = "alternatives", group = group, cp = cp, size = size,
				text = alt.reason and "+ alt" or ("+" .. #alt.add .. " alt"),
				tooltip = alt.reason and look.fill(_("epc_err_" .. alt.reason), { number = alt.main.flat })
					or look.fill(_("epc_tip_all"), { stop = alt.stop, list = names }),
				onClick = function(c) click_alternatives(c, group) end }
		end
		-- the way back, or for a loop a line the other way round, beside the line's last stop
		local last = ed.line and m[1] == "SEGMENT" and settings.return_trip() and advice.one_way(ed)
		if last and (hint.opposite or not hint.loop) and ed.stops[last].group == group then
			local here = false
			for _, p in ipairs(drawn) do
				here = here or (p.station == ed.stops[last].station and p.terminal == ed.stops[last].terminal)
			end
			local names = {}
			for i = last - 1, 1, -1 do
				if ed.stops[i] then names[#names + 1] = name_of(ed.stops[i].group) end
			end
			if here and hint.opposite then
				local code = codes()[hint.opposite]
				extras[#extras + 1] = Extra{ meta = { localKey = "opposite:" .. group .. ":" .. size .. ":" .. hint.opposite },
					name = "opposite loop", group = group, cp = cp, size = size, image = OPPOSITE[hint.opposite], text = "+ " .. code,
					tooltip = look.fill(_("epc_tip_opposite"), { direction = code }), onClick = click_opposite }
			elseif here then
				extras[#extras + 1] = Extra{ meta = { localKey = "return:" .. group .. ":" .. size }, name = "return trip",
					group = group, cp = cp, size = size, image = RETURN,
					tooltip = look.fill(_("epc_tip_return"), { list = table.concat(names, " - ") }), onClick = click_return }
			end
		end
		if undo and drawn_flat[undo.at.flat] then
			extras[#extras + 1] = Extra{ meta = { localKey = "undo:" .. group .. ":" .. size }, name = "undo", group = group,
				cp = cp, size = size, image = UNDO, tooltip = _("epc_tip_undo"), onClick = click_undo }
		end
		local rows, current = {}, {}
		for i, n in ipairs(nodes) do
			current[#current + 1] = n
			if i == #nodes then
				for _, extra in ipairs(extras) do current[#current + 1] = extra end
			end
			if #current >= layout.per_row or i == #nodes then
				rows[#rows + 1] = builtin.BoxLayout{ orientation = builtin.type.Orientation.Horizontal, children = current }
				current = {}
			end
		end
		local item = builtin.BoxLayout{ meta = { class = "epc-stack" }, children = rows }
		return { above = terminal_icon, node = item }
	end

	registered = { react = react, builtin = builtin, row_for = row_for }
	return registered
end

--- The recipe that replaces LineVehicleManagerHudIconMaster. draw_previous(hip, cp) draws what was there before
-- (the game's original, or another mod's replacement).
function buttons.master(draw_previous)
	local r = register()
	local react, builtin = r.react, r.builtin
	local engine_react_util = require("::/gui/main/engine_react_util.tl")
	return react.RegisterRecipe("EpcHudIconMaster", function(hip, cp)
		react.setMouseTransparent(true)
		-- the one hook, declared first on every render: re-renders the icon when the editor or the screen changes
		local ikey, index = tostring(hip.entity) .. ":" .. tostring(hip.index), hip.index or -1
		local icon_ref = react.useNodeRef()
		engine_react_util.useStepStateTimer(function()
			local ok, sig = pcall(signature, cp, ikey, index)
			if ok then return sig end
			log.once("signature failed: " .. tostring(sig))
			return "error"
		end, 0.25)
		renders = renders + 1
		-- the game's icon, in a component whose ref gives its screen position
		-- (centered, epc-stack: a row wider than the icon no longer pushes the icon sideways, which moved the measured
		-- position and so the layout, v1.1)
		local previous = builtin.Component(react.ref(icon_ref), { meta = { class = "epc-stack" },
			layout = builtin.BoxLayout{ children = { draw_previous(hip, cp) } } })
		local ok, row = pcall(r.row_for, hip, cp, ikey, icon_ref)
		if not ok then
			log.once("buttons failed: " .. tostring(row))
			row = nil
		end
		if row == nil then return builtin.BoxLayout{ children = { previous } } end
		if row.above then return builtin.BoxLayout{ children = { row.node, previous } } end
		return builtin.BoxLayout{ children = { previous, row.node } }
	end)
end

--- The recipe that wraps ManagerWindowContent: a plain onStep there runs on the main thread, where the camera
-- can be read (probe A6).
function buttons.window(draw_previous)
	local r = register()
	local react, builtin = r.react, r.builtin
	local frames = 0
	return react.RegisterRecipe("EpcWindowWatch", function(params)
		react.onStep(function()
			frames = frames + 1
			frame = frames
			safely("after click", after_click)
			if frames % 4 == 0 then safely("screen update", update_screen) end
		end)
		return builtin.BoxLayout{ children = { draw_previous(params) } }
	end)
end

return buttons
