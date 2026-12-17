local function setup()
	ps.sub('ind-sort-dir', function(opt)
		if opt.url:ends_with 'Downloads' then
			opt.by, opt.reverse, opt.dir_first = 'mtime', true, false
		else
			opt.by, opt.reverse, opt.dir_first = 'natural', false, true
		end
		return opt
	end)
end

return { setup = setup }
