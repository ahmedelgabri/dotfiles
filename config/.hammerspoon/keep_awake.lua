-- A menu bar item for the bar's keep-awake. SketchyBar's keep_awake.sh owns
-- the one `caffeinate` and its state; this menu only runs that script, so
-- the bar and the menu always show the same state.

local log = require 'log'

local SCRIPT = os.getenv 'HOME' .. '/.config/sketchybar/keep_awake.sh'
-- Hammerspoon's PATH has only the system bash 3.2, which the script cannot
-- run.
local BASH = '/run/current-system/sw/bin/bash'
local STATE_FILE = 'sketchybar-keep-awake'
-- The Caffeine spoon's icons, MIT licensed.
local ICON_ON = hs.configdir .. '/icons/caffeine-on.pdf'
local ICON_OFF = hs.configdir .. '/icons/caffeine-off.pdf'
local DURATIONS = {
	{ minutes = '30', title = '30m' },
	{ minutes = '60', title = '1h' },
	{ minutes = '120', title = '2h' },
	{ minutes = '0', title = 'Until off' },
}
-- A timed `caffeinate` ends by itself, which changes no file.
local REFRESH_SECONDS = 30

local M = {
	menuBar = nil,
	timer = nil,
	watcher = nil,
}

-- NAME makes the script update the bar's item too.
local function run(command)
	local output, ok = hs.execute(
		string.format("NAME=keep_awake '%s' '%s' %s", BASH, SCRIPT, command)
	)
	if not ok then
		log.wf('keep_awake.sh %s failed', command)
		return ''
	end
	return output
end

local function status()
	local minutes, text = run('status'):match '^(%S+)\t([^\n]*)'
	return minutes or '-1', text or 'off'
end

local function setIcon(minutes)
	M.menuBar:setIcon(minutes == '-1' and ICON_OFF or ICON_ON)
end

function M.update()
	if M.menuBar then
		setIcon(status())
	end
end

local function action(command)
	return function()
		run(command)
		M.update()
	end
end

function M.menu()
	local minutes, text = status()
	setIcon(minutes)
	local items = {
		{ title = 'Keep awake: ' .. text, disabled = true },
		{ title = '-' },
	}
	for _, duration in ipairs(DURATIONS) do
		table.insert(items, {
			title = duration.title,
			checked = duration.minutes == minutes,
			fn = action(duration.minutes),
		})
	end
	if minutes ~= '-1' then
		table.insert(items, { title = 'Turn off', fn = action 'off' })
	end

	table.insert(items, { title = '-' })
	table.insert(items, { title = 'Held by', disabled = true })
	local held = run 'held'
	for name, time in held:gmatch '([^\t\n]+)\t([^\n]+)' do
		table.insert(items, { title = name .. '\t' .. time, disabled = true })
	end
	if held == '' then
		table.insert(items, { title = 'Nothing', disabled = true })
	end
	return items
end

function M.setup()
	M.stop()
	M.menuBar = hs.menubar.new(true, 'keep_awake')
	if not M.menuBar then
		log.e 'Unable to create keep-awake menubar item'
		return false
	end

	M.menuBar:setTooltip 'Keep awake'
	M.menuBar:setMenu(M.menu)
	M.update()
	M.timer = hs.timer.doEvery(REFRESH_SECONDS, M.update)
	-- A click on the bar writes or removes the state file.
	M.watcher = hs.pathwatcher.new(os.getenv 'TMPDIR', function(files)
		for _, file in ipairs(files) do
			if file:sub(-#STATE_FILE) == STATE_FILE then
				M.update()
				return
			end
		end
	end)
	M.watcher:start()
	return true
end

function M.stop()
	if M.timer then
		M.timer:stop()
		M.timer = nil
	end
	if M.watcher then
		M.watcher:stop()
		M.watcher = nil
	end
	if M.menuBar then
		M.menuBar:delete()
		M.menuBar = nil
	end
end

return M
