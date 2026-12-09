-- Keep-awake, with a cup in the menu bar. A click on the cup, or on
-- SketchyBar's cup, which calls this module through the `hs` CLI, turns it on
-- or off. Hammerspoon holds the assertion itself, so it ends when Hammerspoon
-- quits and no stray `caffeinate` outlives it.

local log = require 'log'
local utils = require 'utils'

-- Keeping the display awake keeps the system awake too, like
-- `caffeinate -di`.
local KIND = 'displayIdle'

local M = {
	menu = nil,
	-- Keeps the running trigger from being garbage-collected.
	barTask = nil,
}

function M.isOn()
	return hs.caffeinate.get(KIND)
end

-- A cup like the Caffeine spoon's, 16 points square: full and steaming when
-- on, empty when off. It is drawn as a template image, so it takes the menu
-- bar's colour.
local function cupIcon(on)
	local black = { white = 0 }
	local function bowl(top)
		return {
			{ x = 1.5, y = top },
			{ x = 11.5, y = top },
			{ x = 6.5, y = 15, c1x = 11.5, c1y = 12.5, c2x = 9.5, c2y = 15 },
			{ x = 1.5, y = top, c1x = 3.5, c1y = 15, c2x = 1.5, c2y = 12.5 },
		}
	end
	local canvas = hs.canvas.new { x = 0, y = 0, w = 16, h = 16 }
	canvas:appendElements {
		type = 'circle',
		action = 'stroke',
		strokeColor = black,
		strokeWidth = 1.8,
		center = { x = 12.9, y = 9.2 },
		radius = 2.1,
	}
	if on then
		-- The rim and the coffee, with a gap between them.
		canvas:appendElements({
			type = 'segments',
			action = 'stroke',
			strokeColor = black,
			strokeWidth = 1.8,
			coordinates = { { x = 0.6, y = 6.9 }, { x = 12.4, y = 6.9 } },
		}, {
			type = 'segments',
			action = 'fill',
			fillColor = black,
			closed = true,
			coordinates = bowl(8.6),
		})
		for _, x in ipairs { 4.6, 7.6 } do
			canvas:appendElements {
				type = 'segments',
				action = 'stroke',
				strokeColor = black,
				strokeWidth = 1.4,
				strokeCapStyle = 'round',
				coordinates = {
					{ x = x, y = 5 },
					{ x = x, y = 3, c1x = x - 1, c1y = 4.4, c2x = x - 1, c2y = 3.6 },
					{ x = x, y = 1, c1x = x + 1, c1y = 2.4, c2x = x + 1, c2y = 1.6 },
				},
			}
		end
	else
		canvas:appendElements {
			type = 'segments',
			action = 'stroke',
			strokeColor = black,
			strokeWidth = 1.8,
			strokeJoinStyle = 'round',
			closed = true,
			coordinates = bowl(7),
		}
	end
	local image = canvas:imageFromCanvas()
	canvas:delete()
	return image
end

local function showState()
	if not M.menu then
		return
	end
	local on = M.isOn()
	M.menu:setIcon(cupIcon(on), true)
	M.menu:setTooltip(on and 'Keep awake: on' or 'Keep awake: off')
end

-- SketchyBar's cup checks only every 30 seconds, so a change tells it at once.
local function tellBar()
	local sketchybar = utils.findCommand 'sketchybar'
	if sketchybar then
		M.barTask =
			hs.task.new(sketchybar, nil, { '--trigger', 'keep_awake_changed' })
		if M.barTask then
			M.barTask:start()
		end
	end
end

-- Returns the new state.
function M.toggle()
	local on = hs.caffeinate.toggle(KIND)
	showState()
	tellBar()
	return on
end

function M.setup()
	M.stop()
	M.menu = hs.menubar.new(true, 'keep-awake')
	if not M.menu then
		log.e 'Unable to create the keep-awake menu bar item'
		return false
	end
	M.menu:setClickCallback(function()
		M.toggle()
	end)
	showState()
	return true
end

function M.stop()
	if M.menu then
		M.menu:delete()
		M.menu = nil
	end
end

return M
