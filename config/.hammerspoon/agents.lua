-- The agents menu: how much of the Claude, Codex and Antigravity plan limits
-- is used. It has a gauge in the menu bar, and SketchyBar's agent items open
-- it too, through show() and the `hs` CLI. The limits are checked every 5
-- minutes, and when the menu opens on data older than a minute. A source
-- whose command is missing is left out.

local log = require 'log'
local utils = require 'utils'

local REFRESH_SECONDS = 300
local MAX_AGE_SECONDS = 60
local TASK_TIMEOUT_SECONDS = 20
local WARN_USED = 70
local ALERT_USED = 90
-- The bars of the old SketchyBar popup: a 120-point track, 6 points high,
-- after a 56-point column for the agent's name.
local KEY_WIDTH = 56
local BAR_WIDTH = 120
local BAR_HEIGHT = 6
local ROW_HEIGHT = 16
-- The order of the limits in the menu. `gemini` and `agy` are Antigravity's
-- two model groups, which have their own quotas.
local LIMIT_AGENTS = { 'claude', 'codex', 'gemini', 'agy' }
local CLAUDE_USAGE_URL = 'https://api.anthropic.com/api/oauth/usage'

-- plain-dark, as in config/sketchybar/segments.sh.
local FG = { hex = '#c5c8c6' }
local MUTED = { hex = '#969896' }
local DIM = { hex = '#666666' }
local TRACK = { hex = '#303030' }
local RED = { hex = '#f2777a' }
local YELLOW = { hex = '#f0c674' }

local M = {
	limits = {},
	menu = nil,
	-- The checks that have not answered yet, and when the refresh started.
	refreshing = 0,
	refreshStarted = 0,
	tasks = {},
	timer = nil,
}

-- Days since 1970-01-01 for a Gregorian date (Howard Hinnant's
-- days_from_civil).
local function daysFromCivil(y, m, d)
	if m <= 2 then
		y = y - 1
	end
	local era = (y >= 0 and y or y - 399) // 400
	local yoe = y - era * 400
	local doy = (153 * ((m + 9) % 12) + 2) // 5 + d - 1
	local doe = yoe * 365 + yoe // 4 - yoe // 100 + doy
	return era * 146097 + doe - 719468
end

-- Turns an ISO 8601 time with `Z` or an offset, such as
-- 2026-12-07T13:30:00.269468+00:00, into Unix time.
function M.isoTime(value)
	if type(value) ~= 'string' then
		return nil
	end
	local y, mo, d, h, mi, s, rest =
		value:match '^(%d+)-(%d+)-(%d+)T(%d+):(%d+):(%d+)%.?%d*(.*)$'
	if not y then
		return nil
	end
	local time = daysFromCivil(tonumber(y), tonumber(mo), tonumber(d)) * 86400
		+ tonumber(h) * 3600
		+ tonumber(mi) * 60
		+ tonumber(s)
	local sign, oh, om = rest:match '^([+-])(%d%d):?(%d%d)$'
	if sign then
		local offset = tonumber(oh) * 3600 + tonumber(om) * 60
		time = sign == '+' and time - offset or time + offset
	end
	return time
end

function M.shortDuration(seconds)
	local h, m = seconds // 3600, seconds % 3600 // 60
	if h > 0 then
		return string.format('%dh %dm', h, m)
	end
	return string.format('%dm', m)
end

-- A window is {name, used (percent), resets (Unix time or nil), long (more
-- than a day)}.

-- Turns the Claude usage endpoint's `limits` into windows.
function M.claudeWindows(usage)
	local windows = {}
	for _, limit in ipairs(type(usage) == 'table' and usage.limits or {}) do
		local name
		if limit.kind == 'session' then
			name = '5h'
		elseif limit.kind == 'weekly_all' then
			name = 'week'
		else
			local model = type(limit.scope) == 'table'
				and type(limit.scope.model) == 'table'
				and limit.scope.model
			name = ((model and model.display_name) or limit.kind or '?'):lower()
		end
		table.insert(windows, {
			name = name,
			used = limit.percent,
			resets = M.isoTime(limit.resets_at),
			long = limit.group == 'weekly',
		})
	end
	return windows
end

-- Turns an `account/rateLimits/read` answer of the Codex app server into
-- windows.
function M.codexWindows(answer)
	local windows = {}
	local result = type(answer) == 'table' and answer.result
	local limits = type(result) == 'table' and result.rateLimits
	if type(limits) ~= 'table' then
		return windows
	end
	for _, key in ipairs { 'primary', 'secondary' } do
		local window = limits[key]
		if
			type(window) == 'table' and type(window.windowDurationMins) == 'number'
		then
			local minutes = window.windowDurationMins
			local name = minutes == 300 and '5h'
				or minutes == 10080 and 'week'
				or string.format('%dh', math.floor(minutes / 60))
			table.insert(windows, {
				name = name,
				used = window.usedPercent,
				resets = window.resetsAt,
				long = minutes > 1440,
			})
		end
	end
	return windows
end

-- Turns `agy usage --json` into windows for the model group whose bucket IDs
-- start with "<group>-", or nil when the check failed. A bucket that is not
-- used has no reset time.
function M.antigravityWindows(usage, group)
	if type(usage) ~= 'table' or usage.status ~= 'SUCCESS' then
		return nil
	end
	local data = type(usage.command) == 'table' and usage.command.data
	local windows = {}
	for _, modelGroup in ipairs(type(data) == 'table' and data.groups or {}) do
		for _, bucket in ipairs(modelGroup.buckets or {}) do
			if
				type(bucket.id) == 'string'
				and bucket.id:sub(1, #group + 1) == group .. '-'
			then
				table.insert(windows, {
					name = bucket.window == 'weekly' and 'week' or bucket.window,
					used = (1 - bucket.remaining_fraction) * 100,
					resets = M.isoTime(bucket.reset_time),
					long = bucket.window == 'weekly',
				})
			end
		end
	end
	table.sort(windows, function(a, b)
		return not a.long and b.long
	end)
	return windows
end

-- Records agent's windows checked at `now`. A failed check, with status 2 for
-- a rejected Claude token, keeps the last windows and their time, and says
-- why.
function M.merge(limits, agent, windows, now, status)
	if status == 0 and windows and #windows > 0 then
		limits[agent] = { windows = windows, checked = now, error = '' }
		return
	end
	local last = limits[agent] or { windows = {}, checked = 0 }
	limits[agent] = {
		windows = last.windows,
		checked = last.checked,
		error = status == 2 and 'paused until Claude Code runs' or 'check failed',
	}
end

-- One row per window, in LIMIT_AGENTS order: {agent, name, used, reset}. A
-- window whose reset time has passed, or that has none, has none of it used
-- and no reset. The reset is the time left, or the weekday for long windows.
function M.limitRows(limits, now)
	local rows = {}
	for _, agent in ipairs(LIMIT_AGENTS) do
		for _, window in ipairs(limits[agent] and limits[agent].windows or {}) do
			local row = { agent = agent, name = window.name, used = 0 }
			if (window.resets or 0) > now then
				row.used = math.floor((window.used or 0) + 0.5)
				row.reset = window.long and os.date('%a', window.resets)
					or M.shortDuration(window.resets - now)
			end
			table.insert(rows, row)
		end
	end
	return rows
end

function M.limitColor(used)
	if used >= ALERT_USED then
		return RED
	elseif used >= WARN_USED then
		return YELLOW
	end
	return nil
end

-- The width of the filled part of a bar `width` points wide. A used bar is at
-- least as wide as it is high, so its rounded end stays round.
function M.filledWidth(used, width)
	if used <= 0 then
		return 0
	end
	return math.max(BAR_HEIGHT, width * math.min(used, 100) / 100)
end

-- Finishes one source's check, and the refresh with the last one.
local function finishCheck(agent, windows, status)
	M.merge(M.limits, agent, windows, os.time(), status)
	M.refreshing = math.max(0, M.refreshing - 1)
end

-- Runs command `name` with arguments with the bar's PATH, keeps the task from
-- being garbage-collected, and stops it after TASK_TIMEOUT_SECONDS. Calls
-- `done(exitCode, stdout)` once; a timeout counts as exit code -1.
local function startTask(path, args, done, streaming)
	local finished = false
	local task
	local function finish(code, stdout)
		if finished then
			return
		end
		finished = true
		M.tasks[task] = nil
		if task:isRunning() then
			task:terminate()
		end
		done(code, stdout)
	end
	local function exited(code, stdout)
		finish(code, stdout)
	end
	if streaming then
		task = hs.task.new(path, exited, function(_, stdout)
			return streaming(stdout, finish)
		end, args)
	else
		task = hs.task.new(path, exited, args)
	end
	if not task then
		finished = true
		done(-1, '')
		return nil
	end
	local environment = {
		HOME = os.getenv 'HOME',
		USER = os.getenv 'USER',
		PATH = utils.toolPath(),
	}
	environment.CODEX_HOME = os.getenv 'CODEX_HOME'
	task:setEnvironment(environment)
	M.tasks[task] = true
	if not task:start() then
		finish(-1, '')
		return nil
	end
	hs.timer.doAfter(TASK_TIMEOUT_SECONDS, function()
		finish(-1, '')
	end)
	return task
end

-- The Claude windows, from the usage endpoint with Claude Code's OAuth token.
-- The token stays in Hammerspoon, so it never shows in a process list. The
-- check never refreshes the token; Claude Code does when it runs.
local function checkClaude()
	local security = utils.findCommand 'security'
	if not security then
		return
	end
	M.refreshing = M.refreshing + 1
	startTask(
		security,
		{ 'find-generic-password', '-s', 'Claude Code-credentials', '-w' },
		function(code, stdout)
			local ok, credentials = pcall(hs.json.decode, stdout or '')
			local oauth = code == 0
				and ok
				and type(credentials) == 'table'
				and credentials.claudeAiOauth
			local token = type(oauth) == 'table' and oauth.accessToken
			if not token then
				finishCheck('claude', nil, 1)
				return
			end
			hs.http.asyncGet(CLAUDE_USAGE_URL, {
				Authorization = 'Bearer ' .. token,
				['anthropic-beta'] = 'oauth-2025-04-20',
			}, function(status, body)
				if status == 200 then
					local decoded, usage = pcall(hs.json.decode, body)
					finishCheck(
						'claude',
						decoded and M.claudeWindows(usage) or nil,
						decoded and 0 or 1
					)
				else
					finishCheck('claude', nil, status == 401 and 2 or 1)
				end
			end)
		end
	)
end

-- The Codex windows, from `account/rateLimits/read` of the Codex app server.
local function checkCodex()
	local codex = utils.findCommand 'codex'
	if not codex then
		return
	end
	M.refreshing = M.refreshing + 1
	local buffer = ''
	local task = startTask(codex, { 'app-server' }, function(code, stdout)
		local ok, answer = pcall(hs.json.decode, stdout or '')
		if code == 0 and ok then
			finishCheck('codex', M.codexWindows(answer), 0)
		else
			finishCheck('codex', nil, 1)
		end
	end, function(stdout, finish)
		buffer = buffer .. (stdout or '')
		while true do
			local line, rest = buffer:match '^([^\n]*)\n(.*)$'
			if not line then
				return true
			end
			buffer = rest
			local ok, answer = pcall(hs.json.decode, line)
			if ok and type(answer) == 'table' and answer.id == 2 then
				finish(0, line)
				return false
			end
		end
	end)
	if task then
		task:setInput(table.concat({
			'{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"clientInfo":{"name":"hammerspoon","version":"0"}}}',
			'{"jsonrpc":"2.0","method":"initialized"}',
			'{"jsonrpc":"2.0","id":2,"method":"account/rateLimits/read"}',
			'',
		}, '\n'))
	end
end

-- The windows of Antigravity's two model groups, from one `agy usage`.
local function checkAntigravity()
	local agy = utils.findCommand 'agy'
	if not agy then
		return
	end
	-- One answer for both model groups.
	M.refreshing = M.refreshing + 2
	startTask(agy, { 'usage', '--json' }, function(code, stdout)
		local ok, usage = pcall(hs.json.decode, stdout or '')
		usage = code == 0 and ok and usage or nil
		for agent, group in pairs { gemini = 'gemini', agy = '3p' } do
			local windows = M.antigravityWindows(usage, group)
			finishCheck(agent, windows, windows and 0 or 1)
		end
	end)
end

-- Starts a check of every source whose command exists, unless a refresh
-- runs. The Claude request has no timeout of its own, so a refresh that has
-- not ended after three task timeouts stops holding up the next one.
function M.refresh()
	local now = os.time()
	if M.refreshing > 0 and now - M.refreshStarted < 3 * TASK_TIMEOUT_SECONDS then
		return
	end
	M.refreshing = 0
	M.refreshStarted = now
	checkClaude()
	checkCodex()
	checkAntigravity()
end

local FIXED_FONT =
	{ name = hs.styledtext.defaultFonts.userFixedPitch.name, size = 13 }

local function text(value, color)
	local attributes = { font = FIXED_FONT }
	if color then
		attributes.color = color
	end
	return hs.styledtext.new(value, attributes)
end

-- A gauge, drawn as a template image, so it takes the menu bar's colour.
local function gaugeIcon()
	local black = { white = 0 }
	local canvas = hs.canvas.new { x = 0, y = 0, w = 18, h = 18 }
	canvas:appendElements({
		type = 'arc',
		action = 'stroke',
		strokeColor = black,
		strokeWidth = 2,
		center = { x = 9, y = 12 },
		radius = 7,
		startAngle = -90,
		endAngle = 90,
		arcRadii = false,
	}, {
		type = 'segments',
		action = 'stroke',
		strokeColor = black,
		strokeWidth = 2,
		strokeCapStyle = 'round',
		coordinates = { { x = 9, y = 12 }, { x = 13, y = 7 } },
	}, {
		type = 'circle',
		action = 'fill',
		fillColor = black,
		center = { x = 9, y = 12 },
		radius = 2,
	})
	local image = canvas:imageFromCanvas()
	canvas:delete()
	return image
end

-- The agent's name and the bar of one limit row, drawn as the image of its
-- menu item: a native menu has no bars, and an image goes before the title.
local function rowImage(agent, used, color)
	local canvas =
		hs.canvas.new { x = 0, y = 0, w = KEY_WIDTH + BAR_WIDTH, h = ROW_HEIGHT }
	local top = (ROW_HEIGHT - BAR_HEIGHT) / 2
	local radii = { xRadius = BAR_HEIGHT / 2, yRadius = BAR_HEIGHT / 2 }
	canvas:appendElements({
		type = 'text',
		text = text(agent, MUTED),
		frame = { x = 0, y = 0, w = KEY_WIDTH, h = ROW_HEIGHT },
	}, {
		type = 'rectangle',
		action = 'fill',
		fillColor = TRACK,
		roundedRectRadii = radii,
		frame = { x = KEY_WIDTH, y = top, w = BAR_WIDTH, h = BAR_HEIGHT },
	})
	local filled = M.filledWidth(used, BAR_WIDTH)
	if filled > 0 then
		canvas:appendElements {
			type = 'rectangle',
			action = 'fill',
			fillColor = color,
			roundedRectRadii = radii,
			frame = { x = KEY_WIDTH, y = top, w = filled, h = BAR_HEIGHT },
		}
	end
	local image = canvas:imageFromCanvas()
	canvas:delete()
	return image
end

function M.menuItems()
	local now = os.time()
	local items = {}
	local oldest
	for _, limit in pairs(M.limits) do
		if limit.checked > 0 and (not oldest or limit.checked < oldest) then
			oldest = limit.checked
		end
	end
	local checked = ''
	if oldest then
		checked = now - oldest < 60 and '  checked just now'
			or '  checked ' .. M.shortDuration(now - oldest) .. ' ago'
	end
	table.insert(
		items,
		{ title = text('LIMITS USED' .. checked, DIM), disabled = true }
	)
	local shown
	for _, row in ipairs(M.limitRows(M.limits, now)) do
		-- Only the first window of an agent names it.
		-- Fixed-width parts give every row the same width, so the times line
		-- up.
		local line =
			string.format('%4s  %-5s %6s', row.used .. '%', row.name, row.reset or '')
		local color = M.limitColor(row.used) or FG
		table.insert(items, {
			title = text(line, color),
			image = rowImage(row.agent ~= shown and row.agent or '', row.used, color),
			disabled = true,
		})
		shown = row.agent
	end
	for _, agent in ipairs(LIMIT_AGENTS) do
		local limit = M.limits[agent]
		if limit and limit.error ~= '' then
			table.insert(
				items,
				{ title = text(agent .. ': ' .. limit.error, DIM), disabled = true }
			)
		end
	end
	if not next(M.limits) then
		table.insert(
			items,
			{ title = text('Not checked yet', DIM), disabled = true }
		)
	end
	return items
end

-- Opens the menu at the pointer, where the click on SketchyBar's agent item
-- was. The `hs` CLI waits for this call, and the menu blocks until it closes,
-- so the menu opens after the call returns.
function M.show()
	hs.timer.doAfter(0, function()
		local oldest = os.time()
		for _, limit in pairs(M.limits) do
			oldest = math.min(oldest, limit.checked)
		end
		if not next(M.limits) or os.time() - oldest > MAX_AGE_SECONDS then
			M.refresh()
		end
		if M.menu then
			M.menu:popupMenu(hs.mouse.absolutePosition())
		end
	end)
	return true
end

function M.setup()
	M.stop()
	M.menu = hs.menubar.new(true, 'agents')
	if not M.menu then
		log.e 'Unable to create the agents menu'
		return false
	end
	M.menu:setIcon(gaugeIcon(), true)
	M.menu:setMenu(M.menuItems)
	M.refresh()
	M.timer = hs.timer.doEvery(REFRESH_SECONDS, M.refresh)
	return true
end

function M.stop()
	if M.timer then
		M.timer:stop()
		M.timer = nil
	end
	for task in pairs(M.tasks) do
		if task:isRunning() then
			task:terminate()
		end
	end
	M.tasks = {}
	M.refreshing = 0
	if M.menu then
		M.menu:delete()
		M.menu = nil
	end
end

return M
