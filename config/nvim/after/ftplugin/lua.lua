-- Undo unwanted side-effects of `$VIMRUNTIME/ftplugin/lua.lua`.
vim.wo.foldexpr = require '_.foldexpr'
