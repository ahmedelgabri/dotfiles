local root = assert(arg[1], 'pass the repository root')
local function equal(actual, expected, name)
	assert(
		actual == expected,
		name .. ': ' .. tostring(actual) .. ' ~= ' .. tostring(expected)
	)
end
local function windows(list)
	local parts = {}
	for _, w in ipairs(list) do
		table.insert(
			parts,
			string.format(
				'%s %d %s %s',
				w.name,
				math.floor(w.used + 0.5),
				tostring(w.resets),
				tostring(w.long)
			)
		)
	end
	return table.concat(parts, ', ')
end

local env = setmetatable({}, { __index = _G })
-- Weekdays in UTC, whatever the machine's zone.
env.os = setmetatable({
	date = function(format, time)
		return os.date('!' .. format, time)
	end,
}, { __index = os })
env.hs = {
	fnutils = {
		ifilter = function(list, keep)
			local kept = {}
			for _, item in ipairs(list) do
				if keep(item) then
					table.insert(kept, item)
				end
			end
			return kept
		end,
	},
	styledtext = { defaultFonts = { userFixedPitch = { name = 'Menlo' } } },
}
env.require = function(name)
	assert(name == 'log' or name == 'utils', 'unexpected require ' .. name)
	return {}
end
local agents =
	assert(loadfile(root .. '/config/.hammerspoon/agents.lua', 't', env))()

-- 2026-12-07T12:00:00Z, a Monday.
local NOON = 1796644800

equal(agents.isoTime '2026-12-07T13:30:00Z', 1796650200, 'Z time')
equal(
	agents.isoTime '2026-12-07T13:30:00.269468+00:00',
	1796650200,
	'fraction and zero offset'
)
equal(agents.isoTime '2026-12-07T14:30:00+01:00', 1796650200, 'plus offset')
equal(agents.isoTime '2026-12-07T08:30:00-05:00', 1796650200, 'minus offset')
equal(agents.isoTime(nil), nil, 'no time')

local claude = agents.claudeWindows {
	limits = {
		{
			kind = 'session',
			group = 'session',
			percent = 4,
			resets_at = '2026-12-07T13:30:00.269468+00:00',
		},
		{
			kind = 'weekly_all',
			group = 'weekly',
			percent = 24,
			resets_at = '2026-12-10T01:00:00.269490+00:00',
		},
		{
			kind = 'weekly_scoped',
			group = 'weekly',
			percent = 10,
			resets_at = '2026-12-10T01:00:00+00:00',
			scope = { model = { display_name = 'Fable' } },
		},
	},
}
equal(
	windows(claude),
	'5h 4 1796650200 false, week 24 1796864400 true, fable 10 1796864400 true',
	'claude windows'
)

equal(
	windows(agents.codexWindows {
		id = 2,
		result = {
			rateLimits = {
				primary = {
					usedPercent = 48,
					windowDurationMins = 300,
					resetsAt = 1796650200,
				},
				secondary = {
					usedPercent = 12,
					windowDurationMins = 10080,
					resetsAt = 1796864400,
				},
			},
		},
	}),
	'5h 48 1796650200 false, week 12 1796864400 true',
	'codex windows'
)
equal(windows(agents.codexWindows { id = 2, error = {} }), '', 'codex error')

local function resets(list)
	local parts = {}
	for _, reset in ipairs(list) do
		table.insert(
			parts,
			(reset.id or '-') .. ' ' .. agents.resetLabel(reset, NOON)
		)
	end
	return table.concat(parts, '; ')
end
local function resetAnswer(summary)
	return { id = 2, result = { rateLimitResetCredits = summary } }
end
local codexResets = agents.codexResets(resetAnswer {
	availableCount = 3,
	credits = {
		{
			id = 'a',
			status = 'available',
			title = 'Full reset',
			expiresAt = 1796650200,
		},
		{ id = 'b', status = 'redeeming', title = 'Full reset' },
		{ id = 'c', status = 'available', expiresAt = 1798260254 },
		{ id = 'd', status = 'available', title = 'Full reset' },
	},
})
equal(
	resets(codexResets),
	'a Full reset, expires Mon 13:30; c Limit reset, expires 26 Dec; d Full reset',
	'available codex resets'
)
equal(
	resets(agents.usableResets(codexResets, 1796650200)),
	'c Limit reset, expires 26 Dec; d Full reset',
	'expired codex reset'
)
equal(#agents.usableResets(nil, NOON), 0, 'an agent with no resets')
equal(
	resets(agents.codexResets(resetAnswer { availableCount = 2 })),
	'- Limit reset',
	'codex resets with only a count'
)
equal(
	resets(agents.codexResets(resetAnswer { availableCount = 0 })),
	'',
	'no codex resets'
)
equal(resets(agents.codexResets { id = 2, error = {} }), '', 'resets error')

local function outcome(answer)
	local message, clear = agents.resetOutcome(answer)
	return message .. ' ' .. tostring(clear)
end
equal(
	outcome { id = 2, result = { outcome = 'reset' } },
	'The limits are reset true',
	'used reset'
)
-- The reset may have been used, so the next try must be the same attempt.
for name, answer in pairs {
	['no answer'] = false,
	['reset error'] = { id = 2, error = { message = 'timeout' } },
	['unknown outcome'] = { id = 2, result = { outcome = 'other' } },
} do
	equal(
		outcome(answer),
		'Unable to confirm the reset. Check the limits false',
		name
	)
end

local agy = {
	status = 'SUCCESS',
	command = {
		data = {
			groups = {
				{
					buckets = {
						{
							id = 'gemini-weekly',
							window = 'weekly',
							remaining_fraction = 0.75,
							reset_time = '2026-12-11T12:00:00Z',
						},
						{
							id = 'gemini-5h',
							window = '5h',
							remaining_fraction = 0.0087,
							reset_time = '2026-12-07T13:30:00.5Z',
						},
					},
				},
				{
					buckets = {
						{ id = '3p-weekly', window = 'weekly', remaining_fraction = 1 },
						{ id = '3p-5h', window = '5h', remaining_fraction = 1 },
					},
				},
			},
		},
	},
}
equal(
	windows(agents.antigravityWindows(agy, 'gemini')),
	'5h 99 1796650200 false, week 25 1796990400 true',
	'antigravity windows, 5h first'
)
equal(
	agents.antigravityWindows({ status = 'ERROR' }, 'gemini'),
	nil,
	'antigravity error'
)

local limits = {}
agents.merge(limits, 'claude', claude, NOON, 0)
agents.merge(limits, 'claude', nil, NOON + 3600, 1)
equal(limits.claude.windows, claude, 'failed check keeps the windows')
equal(limits.claude.checked, NOON, 'failed check keeps the time')
equal(limits.claude.error, 'check failed', 'failed check message')
local withResets = {}
agents.merge(withResets, 'codex', claude, NOON, 0, codexResets)
agents.merge(withResets, 'codex', nil, NOON + 3600, 1)
equal(withResets.codex.resets, codexResets, 'failed check keeps the resets')
local rejected = {}
agents.merge(rejected, 'claude', nil, NOON, 2)
equal(rejected.claude.error, 'paused until Claude Code runs', 'rejected token')
-- The answer of a Codex app server that has no `auth.json` in CODEX_HOME.
local loggedOut = {
	id = 2,
	error = {
		code = -32600,
		message = 'codex account authentication required to read rate limits',
	},
}
equal(agents.codexStatus(loggedOut), 3, 'codex not logged in')
equal(agents.codexStatus { id = 2, error = {} }, 1, 'codex other error')
equal(agents.codexStatus { id = 2, result = {} }, 0, 'codex answer')
agents.merge(rejected, 'codex', agents.codexWindows(loggedOut), NOON, 3)
equal(rejected.codex.error, 'not logged in', 'codex not logged in message')

local function rows(list)
	local parts = {}
	for _, row in ipairs(list) do
		table.insert(
			parts,
			table.concat({ row.agent, row.name, row.used, row.reset or '-' }, ' ')
		)
	end
	return table.concat(parts, ', ')
end
limits.agy = { windows = agents.antigravityWindows(agy, '3p'), checked = NOON }
-- Codex comes before Antigravity, whatever the order of the table.
limits.codex = {
	windows = { { name = '5h', used = 50, resets = NOON + 60, long = false } },
	checked = NOON,
}
equal(
	rows(agents.limitRows(limits, NOON)),
	'claude 5h 4 1h 30m, claude week 24 Thu, claude fable 10 Thu, codex 5h 50 1m, agy 5h 0 -, agy week 0 -',
	'limit rows'
)
equal(
	rows(agents.limitRows({ claude = limits.claude }, 1796650200)),
	'claude 5h 0 -, claude week 24 Thu, claude fable 10 Thu',
	'reset window'
)

local function summaries(list)
	local parts = {}
	for _, summary in ipairs(list) do
		local top = summary.top and (summary.top.name .. ' ' .. summary.top.used)
			or '-'
		table.insert(
			parts,
			string.format('%s %d %s', summary.agent, #summary.rows, top)
		)
	end
	return table.concat(parts, ', ')
end
-- Claude's most-used window is the weekly one; Antigravity's windows have no
-- reset, so none is in use.
equal(
	summaries(agents.agentSummaries(agents.limitRows(limits, NOON))),
	'claude 3 week 24, codex 1 5h 50, agy 2 -',
	'agent summaries'
)
-- A window past its reset does not count, and a tie keeps the first window.
equal(
	summaries(agents.agentSummaries {
		{ agent = 'claude', name = '5h', used = 0 },
		{ agent = 'claude', name = 'week', used = 7, reset = 'Thu' },
		{ agent = 'claude', name = 'fable', used = 7, reset = 'Thu' },
	}),
	'claude 3 week 7',
	'agent summary ties'
)

equal(agents.filledWidth(0, 120), 0, 'empty bar')
equal(agents.filledWidth(1, 120), 6, 'a used bar keeps its round end')
equal(agents.filledWidth(50, 120), 60, 'half bar')
equal(agents.filledWidth(120, 120), 120, 'full bar')
equal(agents.limitColor(69), nil, 'no colour below 70%')
equal(agents.limitColor(70).hex, '#f0c674', 'yellow at 70%')
equal(agents.limitColor(90).hex, '#f2777a', 'red at 90%')

print 'hammerspoon agents: ok'
