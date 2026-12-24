-- The agents menu: how much of the Claude, Codex and Antigravity plan limits
-- is used, and uses the Codex limit resets. It has a gauge in the menu bar.
-- The limits are checked every 5 minutes. A source whose command is missing is
-- left out.

local log = require 'log'
local utils = require 'utils'

local REFRESH_SECONDS = 300
local TASK_TIMEOUT_SECONDS = 20
local WARN_USED = 70
local ALERT_USED = 90
-- A 120-point track, 6 points high, after a 56-point column for the agent's
-- name.
local KEY_WIDTH = 56
local BAR_WIDTH = 120
local BAR_HEIGHT = 6
local ROW_HEIGHT = 16
-- The order of the limits in the menu. `gemini` and `agy` are Antigravity's
-- two model groups, which have their own quotas.
local LIMIT_AGENTS = { 'claude', 'codex', 'gemini', 'agy' }
local CLAUDE_USAGE_URL = 'https://api.anthropic.com/api/oauth/usage'
local CLAUDE_SETTINGS_URL = 'https://claude.ai/settings/usage'

-- plain-dark, as in config/nvim/colors/plain.lua.
local FG = { hex = '#c5c8c6' }
local MUTED = { hex = '#969896' }
local DIM = { hex = '#666666' }
local TRACK = { hex = '#303030' }
local RED = { hex = '#f2777a' }
local YELLOW = { hex = '#f0c674' }
local GREEN = { hex = '#b5bd68' }

local M = {
	limits = {},
	menu = nil,
	-- The checks that have not answered yet, and when the refresh started.
	refreshing = 0,
	refreshStarted = 0,
	-- The idempotency key of each Codex reset that has had no clear answer yet,
	-- by its ID, so that a second try cannot use another reset.
	resetKeys = {},
	resetting = false,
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

-- The check status of an `account/rateLimits/read` answer: 0 for rate
-- limits, 3 when Codex is not logged in, 1 for any other error.
function M.codexStatus(answer)
	local err = type(answer) == 'table' and answer.error
	if type(err) ~= 'table' then
		return 0
	end
	local message = type(err.message) == 'string' and err.message or ''
	return message:find('authentication required', 1, true) and 3 or 1
end

-- The resets that an `account/rateLimits/read` answer offers: {id, title,
-- expires (Unix time or nil)}. Codex can send only their count; then there is
-- one reset with no ID, and Codex picks which one to use.
function M.codexResets(answer)
	local resets = {}
	local result = type(answer) == 'table' and answer.result
	local summary = type(result) == 'table' and result.rateLimitResetCredits
	if type(summary) ~= 'table' then
		return resets
	end
	if type(summary.credits) ~= 'table' then
		if (summary.availableCount or 0) > 0 then
			table.insert(resets, { title = 'Limit reset' })
		end
		return resets
	end
	for _, credit in ipairs(summary.credits) do
		if credit.status == 'available' then
			table.insert(resets, {
				id = credit.id,
				title = credit.title or 'Limit reset',
				expires = credit.expiresAt,
			})
		end
	end
	return resets
end

-- The resets that have not expired. The last check can be older than an expiry.
function M.usableResets(resets, now)
	return hs.fnutils.ifilter(resets or {}, function(reset)
		return not reset.expires or reset.expires > now
	end)
end

-- What an `account/rateLimitResetCredit/consume` answer means, and whether it
-- is clear. With no clear answer, the reset may have been used.
function M.resetOutcome(answer)
	local result = type(answer) == 'table' and answer.result
	local message = type(result) == 'table'
		and ({
			reset = 'The limits are reset',
			nothingToReset = 'No limit to reset. The reset was not used',
			noCredit = 'No reset is available',
			alreadyRedeemed = 'This reset was already used',
		})[result.outcome]
	if message then
		return message, true
	end
	return 'Unable to confirm the reset. Check the limits', false
end

-- A reset's label. The weekday alone is not clear a week or more ahead.
function M.resetLabel(reset, now)
	if not reset.expires then
		return reset.title
	end
	local format = reset.expires - now < 6 * 86400 and '%a %H:%M' or '%d %b'
	return reset.title .. ', expires ' .. os.date(format, reset.expires)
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

-- Records agent's windows and resets checked at `now`. A failed check, with
-- status 2 for a rejected Claude token or 3 for a Codex that is not logged in,
-- keeps the last ones and their time, and says why.
function M.merge(limits, agent, windows, now, status, resets)
	if status == 0 and windows and #windows > 0 then
		limits[agent] =
			{ windows = windows, resets = resets, checked = now, error = '' }
		return
	end
	local last = limits[agent] or { windows = {}, checked = 0 }
	limits[agent] = {
		windows = last.windows,
		resets = last.resets,
		checked = last.checked,
		error = status == 2 and 'paused until Claude Code runs'
			or status == 3 and 'not logged in'
			or 'check failed',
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

-- Groups limit rows by agent, in their order: {agent, rows, top}. `top` is
-- the most-used row, the first one on a tie. Only a row with a reset time
-- counts, so `top` is nil when the agent has not used any window yet.
function M.agentSummaries(rows)
	local summaries = {}
	local byAgent = {}
	for _, row in ipairs(rows) do
		local summary = byAgent[row.agent]
		if not summary then
			summary = { agent = row.agent, rows = {} }
			byAgent[row.agent] = summary
			table.insert(summaries, summary)
		end
		table.insert(summary.rows, row)
		if row.reset and (not summary.top or row.used > summary.top.used) then
			summary.top = row
		end
	end
	return summaries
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
local function finishCheck(agent, windows, status, resets)
	M.merge(M.limits, agent, windows, os.time(), status, resets)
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
	-- Hammerspoon starts from launchd, so it never gets the CODEX_HOME that
	-- nix/parts/modules/shared/ai.nix sets for shells.
	environment.CODEX_HOME = os.getenv 'CODEX_HOME'
		or (os.getenv 'HOME' or '') .. '/.config/codex'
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

-- Sends one request to the Codex app server. Calls `done(answer)` once, with
-- nil when there is no answer.
local function codexRequest(codex, method, params, done)
	local buffer = ''
	local task = startTask(codex, { 'app-server' }, function(code, stdout)
		local ok, answer = pcall(hs.json.decode, stdout or '')
		done(code == 0 and ok and answer or nil)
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
			hs.json.encode {
				jsonrpc = '2.0',
				id = 2,
				method = method,
				params = params,
			},
			'',
		}, '\n'))
	end
end

-- The Codex windows and resets, from `account/rateLimits/read`.
local function checkCodex()
	local codex = utils.findCommand 'codex'
	if not codex then
		return
	end
	M.refreshing = M.refreshing + 1
	codexRequest(codex, 'account/rateLimits/read', nil, function(answer)
		if answer then
			finishCheck(
				'codex',
				M.codexWindows(answer),
				M.codexStatus(answer),
				M.codexResets(answer)
			)
		else
			finishCheck('codex', nil, 1)
		end
	end)
end

-- Uses a Codex reset, after the user confirms, and checks the limits again.
function M.useReset(reset)
	local codex = utils.findCommand 'codex'
	if not codex or M.resetting then
		return
	end
	M.resetting = true
	hs.focus()
	local choice = hs.dialog.blockAlert(
		'Use this Codex reset?',
		M.resetLabel(reset, os.time()) .. '\n\nYou cannot undo this.',
		'Use reset',
		'Cancel'
	)
	if choice ~= 'Use reset' then
		M.resetting = false
		return
	end
	local keyName = reset.id or 'any'
	M.resetKeys[keyName] = M.resetKeys[keyName] or hs.host.uuid()
	codexRequest(codex, 'account/rateLimitResetCredit/consume', {
		creditId = reset.id,
		idempotencyKey = M.resetKeys[keyName],
	}, function(answer)
		M.resetting = false
		local message, clear = M.resetOutcome(answer)
		if clear then
			M.resetKeys[keyName] = nil
		else
			log.ef('Codex reset: %s', hs.inspect(answer))
		end
		hs.notify.show('Codex', '', message)
		checkCodex()
	end)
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

-- The image of a menu item, which goes before its title, as a native menu
-- has no bars: the agent's name when `agent` is given, then the bar of a
-- limit when `used` is given.
local function rowImage(agent, used, color)
	local left = agent and KEY_WIDTH or 0
	local width = left + (used and BAR_WIDTH or 0)
	local canvas = hs.canvas.new { x = 0, y = 0, w = width, h = ROW_HEIGHT }
	if agent then
		canvas:appendElements {
			type = 'text',
			text = text(agent, MUTED),
			frame = { x = 0, y = 0, w = KEY_WIDTH, h = ROW_HEIGHT },
		}
	end
	if used then
		local top = (ROW_HEIGHT - BAR_HEIGHT) / 2
		local radii = { xRadius = BAR_HEIGHT / 2, yRadius = BAR_HEIGHT / 2 }
		canvas:appendElements {
			type = 'rectangle',
			action = 'fill',
			fillColor = TRACK,
			roundedRectRadii = radii,
			frame = { x = left, y = top, w = BAR_WIDTH, h = BAR_HEIGHT },
		}
		local filled = M.filledWidth(used, BAR_WIDTH)
		if filled > 0 then
			canvas:appendElements {
				type = 'rectangle',
				action = 'fill',
				fillColor = color,
				roundedRectRadii = radii,
				frame = { x = left, y = top, w = filled, h = BAR_HEIGHT },
			}
		end
	end
	local image = canvas:imageFromCanvas()
	canvas:delete()
	return image
end

-- One window: its bar, percent used, name and reset. Fixed-width parts give
-- every row the same width, so the times line up.
local function windowItem(row)
	local color = M.limitColor(row.used) or FG
	return {
		title = text(
			string.format('%4s  %-5s %6s', row.used .. '%', row.name, row.reset or ''),
			color
		),
		image = rowImage(nil, row.used, color),
		disabled = true,
	}
end

-- The items to click in an agent's submenu. The Claude API answers that
-- resets are not for this client, so Claude's item opens the settings page.
local function actionItems(agent, resets, now)
	local items = {}
	if agent == 'claude' then
		table.insert(items, {
			title = text 'Open usage settings',
			fn = function()
				utils.openURL(CLAUDE_SETTINGS_URL)
			end,
		})
	end
	for _, reset in ipairs(resets) do
		table.insert(items, {
			title = text('Use reset: ' .. M.resetLabel(reset, now)),
			disabled = M.resetting,
			fn = function()
				M.useReset(reset)
			end,
		})
	end
	return items
end

-- One row per agent with its most-used window, and a submenu with all its
-- windows and actions. The row stays enabled when it has a submenu, because a
-- disabled item opens none. It has an icon when a reset is available, so that
-- you see it without the submenu.
local function agentItem(summary, now)
	local name = summary.agent:gsub('^%l', string.upper)
	local top = summary.top
	local resets = M.usableResets(M.limits[summary.agent].resets, now)
	local actions = actionItems(summary.agent, resets, now)
	local marker = text(#resets > 0 and '  ↺' or '', GREEN)
	if not top and #actions == 0 then
		return {
			title = text('not used yet', DIM),
			image = rowImage(name),
			disabled = true,
		}
	end
	local windows = {}
	for _, row in ipairs(summary.rows) do
		table.insert(windows, windowItem(row))
	end
	if #actions > 0 then
		table.insert(windows, { title = '-' })
		for _, action in ipairs(actions) do
			table.insert(windows, action)
		end
	end
	if not top then
		return {
			title = text('not used yet', DIM) .. marker,
			image = rowImage(name),
			menu = windows,
		}
	end
	local color = M.limitColor(top.used) or FG
	return {
		title = text(string.format('%4s  %-5s', top.used .. '%', top.name), color)
			.. marker,
		image = rowImage(name, top.used, color),
		menu = windows,
	}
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
		{ title = text('Limits used' .. checked, DIM), disabled = true }
	)
	table.insert(items, { title = '-' })
	for _, summary in ipairs(M.agentSummaries(M.limitRows(M.limits, now))) do
		table.insert(items, agentItem(summary, now))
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
