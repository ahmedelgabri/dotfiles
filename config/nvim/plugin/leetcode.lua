local pack = require '_.pack'

local leet_arg = 'leet'
local is_leet = leet_arg == vim.fn.argv()[1]

pack.add {
	-- The leetcode config loads these on `:Leet`; this file should not load them
	-- at startup.
	{ src = 'https://github.com/nvim-lua/plenary.nvim', load = false },
	{ src = 'https://github.com/MunifTanjim/nui.nvim', load = false },
	{
		src = 'https://github.com/kawre/leetcode.nvim',
		cmd = { 'Leet' },
		config = function()
			vim.cmd.packadd 'plenary.nvim'
			vim.cmd.packadd 'nui.nvim'

			-- leetcode.nvim finds the mini picker through the `:Pick` command,
			-- which only exists after setup. Setting it up here keeps it out of
			-- sessions that never run `:Leet`.
			require('mini.pick').setup {}

			local map = vim.keymap.set

			map('n', '<localleader>lc', '<Cmd>Leet console<Cr>', {
				desc = 'Leet: Console',
			})
			map('n', '<localleader>lr', '<Cmd>Leet run<Cr>', {
				desc = 'Leet: Run',
			})
			map('n', '<localleader>lt', '<Cmd>Leet test<Cr>', {
				desc = 'Leet: Test',
			})
			map('n', '<localleader>ls', '<Cmd>Leet submit<Cr>', {
				desc = 'Leet: Submit',
			})
			map('n', '<localleader>ll', '<Cmd>Leet list<Cr>', {
				desc = 'Leet: Select question (all)',
			})
			map('n', '<localleader>lL', '<Cmd>Leet list status=notac<Cr>', {
				desc = 'Leet: Select question (in progress)',
			})

			-- The repo that keeps the solutions sets this in its `.nvim.lua` (see
			-- `:h 'exrc'`), so solutions never land in whatever folder nvim
			-- started in. Without it there is nowhere safe to write.
			local home = vim.g.leetcode_home
			if type(home) ~= 'string' or home == '' then
				error(
					'vim.g.leetcode_home is not set. Start nvim in the leetcode repo; its .nvim.lua sets it.',
					0
				)
			end
			-- leetcode.nvim creates only the last directory of `storage.home`
			-- (plenary's mkdir without `parents`), so a new year or machine fails.
			vim.fn.mkdir(home, 'p')

			---@diagnostic disable-next-line: missing-fields, param-type-mismatch
			require('leetcode').setup {
				arg = leet_arg,
				lang = 'typescript',
				picker = { provider = 'mini-picker' },
				storage = {
					home = home,
					cache = vim.fn.stdpath 'cache' .. '/leetcode/',
				},
			}
		end,
		build = function()
			vim.cmd 'TSUpdate html'
		end,
	},
}

if is_leet then
	vim.schedule(function()
		vim.cmd.Leet()
	end)
end
