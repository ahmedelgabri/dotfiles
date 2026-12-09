local log = require 'log'

local APP_SPECS = {
	chrome = {
		paths = {
			'/Applications/Google Chrome.app',
		},
		bundleIDs = { 'com.google.Chrome' },
	},
	firefox = {
		paths = { '/Applications/Firefox.app' },
		bundleIDs = { 'org.mozilla.firefox' },
	},
	helium = {
		paths = { '/Applications/Helium.app' },
		bundleIDs = { 'net.imput.helium' }, -- spellchecker:disable-line
	},
	safari = {
		paths = {
			'/Applications/Safari.app',
		},
		bundleIDs = { 'com.apple.Safari' },
	},
	kitty = {
		paths = { '/Applications/kitty.app' },
		bundleIDs = { 'net.kovidgoyal.kitty' },
	},
	rex = {
		paths = { '/Applications/Rex.app' },
		bundleIDs = { 'com.superlogical.rex' },
	},
	x = {
		paths = {
			'~/Applications/Chrome Apps.localized/X.app',
			'/Applications/X.app',
		},
		bundleIDs = {},
	},
	discord = {
		paths = { '/Applications/Discord.app' },
		bundleIDs = { 'com.hnc.Discord' },
	},
	slack = {
		paths = { '/Applications/Slack.app' },
		bundleIDs = { 'com.tinyspeck.slackmacgap' },
	},
	imessage = {
		paths = { '/System/Applications/Messages.app' },
		bundleIDs = { 'com.apple.MobileSMS' },
	},
	calendar = {
		paths = { '/Applications/Notion Calendar.app' },
		bundleIDs = { 'notion.id.calendar' },
	},
	['1password'] = {
		paths = { '/Applications/1Password.app' },
		bundleIDs = { 'com.1password.1password' },
	},
	zoom = {
		paths = { '/Applications/zoom.us.app' },
		bundleIDs = { 'us.zoom.xos' },
	},
	meet = {
		paths = { '~/Applications/Chrome Apps.localized/Google Meet.app' },
		bundleIDs = {},
	},
}

local DEFAULT_BROWSER_PRIORITY = {
	'helium',
	'firefox',
	'safari',
	'chrome',
}

local M = {
	appMap = {},
	debouncers = {},
	fileWatchers = {},
}

function M.deepCopy(value)
	if type(value) ~= 'table' then
		return value
	end

	local copy = {}
	for key, item in pairs(value) do
		copy[M.deepCopy(key)] = M.deepCopy(item)
	end
	return copy
end

function M.isArray(value)
	if type(value) ~= 'table' then
		return false
	end

	if next(value) == nil then
		return false
	end

	local count = 0
	for key in pairs(value) do
		if type(key) ~= 'number' or key < 1 or key % 1 ~= 0 then
			return false
		end
		count = count + 1
	end

	for index = 1, count do
		if value[index] == nil then
			return false
		end
	end

	return true
end

function M.deepMerge(base, override)
	if override == nil then
		return M.deepCopy(base)
	end

	if base == nil then
		return M.deepCopy(override)
	end

	if type(base) ~= 'table' or type(override) ~= 'table' then
		return M.deepCopy(override)
	end

	if M.isArray(base) or M.isArray(override) then
		return M.deepCopy(override)
	end

	local merged = M.deepCopy(base)
	for key, value in pairs(override) do
		merged[key] = M.deepMerge(merged[key], value)
	end

	return merged
end

function M.expandPath(path)
	if type(path) ~= 'string' or path == '' then
		return path
	end

	if path:sub(1, 2) == '~/' then
		return os.getenv 'HOME' .. path:sub(2)
	end

	if path == '~' then
		return os.getenv 'HOME'
	end

	return path
end

function M.pathExists(path)
	local expanded = M.expandPath(path)
	return expanded ~= nil and hs.fs.attributes(expanded) ~= nil
end

function M.firstExistingPath(paths)
	for _, path in ipairs(paths or {}) do
		local expanded = M.expandPath(path)
		if M.pathExists(expanded) then
			return expanded
		end
	end
end

-- Hammerspoon's PATH has none of the Nix, Rex or Homebrew tools, so commands
-- are looked up on the same PATH as config/sketchybar/segments.sh. It is built
-- on each call, because HOME and USER are not always set.
function M.toolPath()
	local home = os.getenv 'HOME' or ''
	return table.concat({
		home .. '/.config/zsh/bin',
		'/etc/profiles/per-user/' .. (os.getenv 'USER' or '') .. '/bin',
		'/run/current-system/sw/bin',
		'/nix/var/nix/profiles/default/bin',
		home
			.. '/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS',
		'/opt/homebrew/bin',
		'/usr/bin',
		'/bin',
		'/usr/sbin',
		'/sbin',
	}, ':')
end

-- Returns the full path of command `name` on M.toolPath(), or nil when it is
-- missing.
function M.findCommand(name)
	for dir in M.toolPath():gmatch '[^:]+' do
		local path = dir .. '/' .. name
		if hs.fs.attributes(path, 'mode') == 'file' then
			return path
		end
	end
	return nil
end

function M.bundleIDForPath(path)
	local expanded = M.expandPath(path)
	if not expanded then
		return nil
	end

	local info = hs.application.infoForBundlePath(expanded)
	if info then
		return info.CFBundleIdentifier
	end
end

function M.resolveApp(spec)
	if type(spec) == 'string' then
		return spec
	end

	if type(spec) ~= 'table' then
		return nil
	end

	local path = M.firstExistingPath(spec.paths or {})
	if path then
		local bundleID = M.bundleIDForPath(path)
		if bundleID then
			return bundleID
		end
	end

	for _, bundleID in ipairs(spec.bundleIDs or {}) do
		if hs.application.infoForBundleID(bundleID) then
			return bundleID
		end
	end

	return nil
end

function M.resolveApps(appConfig)
	local resolved = {}
	for key, spec in pairs(appConfig or {}) do
		resolved[key] = M.resolveApp(spec)
	end
	return resolved
end

function M.hostName()
	-- ~/.local/share/host-name is written by Home Manager with the logical
	-- host name (the flake attribute). Never derive this from the machine's
	-- own names (ComputerName/LocalHostName/HostName): the MDM owns those and
	-- resets them to the serial number.
	local f = io.open(os.getenv 'HOME' .. '/.local/share/host-name')
	if not f then
		return nil
	end
	local name = f:read '*l'
	f:close()
	return name
end

function M.setup()
	M.appMap = M.resolveApps(APP_SPECS)
	return M.appMap
end

function M.getAppBundleID(appKey)
	return M.appMap[appKey]
end

function M.getBrowserPriority()
	return M.deepCopy(DEFAULT_BROWSER_PRIORITY)
end

function M.resolvePreferredBrowser(priority)
	for _, appKey in ipairs(priority or DEFAULT_BROWSER_PRIORITY) do
		local bundleID = M.getAppBundleID(appKey)
		if bundleID then
			return bundleID, appKey
		end
	end

	return nil, nil
end

function M.launchOrFocus(appKey, opts)
	opts = opts or {}
	local bundleID = M.getAppBundleID(appKey)

	if not bundleID then
		log.wf(
			"App '%s' is not installed or could not be resolved",
			tostring(appKey)
		)
		if opts.notify ~= false then
			hs.notify.show('Hammerspoon', 'App not found', tostring(appKey))
		end
		return false
	end

	local ok = hs.application.launchOrFocusByBundleID(bundleID)
	if not ok then
		log.wf("Unable to launch or focus '%s' (%s)", tostring(appKey), bundleID)
		if opts.notify ~= false then
			hs.notify.show('Hammerspoon', 'Unable to open app', tostring(appKey))
		end
		return false
	end

	return true
end

function M.openURL(url, appKey)
	if appKey then
		local bundleID = M.getAppBundleID(appKey)
		if bundleID then
			hs.application.launchOrFocusByBundleID(bundleID)
			hs.urlevent.openURLWithBundle(url, bundleID)
			return true
		end

		log.wf(
			"No bundle ID available for '%s'; opening URL with system handler",
			tostring(appKey)
		)
	end

	hs.urlevent.openURL(url)
	return true
end

function M.debounce(id, seconds, fn)
	if M.debouncers[id] then
		M.debouncers[id]:stop()
	end

	M.debouncers[id] = hs.timer.delayed.new(seconds, function()
		M.debouncers[id] = nil
		fn()
	end)
	M.debouncers[id]:start()
end

function M.cancelDebounce(id)
	if M.debouncers[id] then
		M.debouncers[id]:stop()
		M.debouncers[id] = nil
	end
end

local function shouldReload(files)
	for _, file in ipairs(files or {}) do
		if file:match '%.lua$' or file:match '%.json$' or file:match '%.jsonc$' then
			return true
		end
	end
	return false
end

function M.stopConfigWatcher()
	for _, watcher in ipairs(M.fileWatchers) do
		watcher:stop()
	end
	M.fileWatchers = {}
	M.cancelDebounce 'config.reload'
end

function M.startConfigWatcher(paths, debounceSeconds)
	M.stopConfigWatcher()

	local watchPaths = paths or { hs.configdir }
	if type(watchPaths) == 'string' then
		watchPaths = { watchPaths }
	end

	local started = false
	for _, path in ipairs(watchPaths) do
		local expanded = M.expandPath(path)
		if expanded and M.pathExists(expanded) then
			local watcher = hs.pathwatcher.new(expanded, function(files)
				if not shouldReload(files) then
					return
				end

				M.debounce('config.reload', debounceSeconds or 0.5, hs.reload)
			end)
			watcher:start()
			table.insert(M.fileWatchers, watcher)
			started = true
		else
			log.wf(
				"Skipping missing config watch path '%s'",
				tostring(expanded or path)
			)
		end
	end

	if not started then
		log.w 'No config watchers started'
	end
end

return M
