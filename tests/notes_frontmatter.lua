local frontmatter = dofile 'config/nvim/lua/_/notes/frontmatter.lua'

local expected = {
	'---',
	"id: '202601011200'",
	"title: 'Original'",
	"aliases: ['Original']",
	'---',
	'# Body',
}

for _, closing in ipairs { '---', '...', '--- ', '---\t' } do
	local buf = vim.api.nvim_create_buf(false, true)
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, {
		'---',
		'id: 202601011200',
		'title: Original',
		closing,
		'# Body',
	})
	frontmatter.normalize(buf)
	local actual = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
	assert(vim.deep_equal(actual, expected), vim.inspect(actual))
end
