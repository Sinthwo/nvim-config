-- nvim --headless -u NONE -i NONE -n -l tools/verify-focus.lua
package.path = './nvim-jp/lua/?.lua;' .. package.path
local core = require('jp.core')
core.setup()
vim.o.laststatus = 2
local first = vim.api.nvim_get_current_win()
vim.wo.number = true
core.focus_toggle()
assert(vim.o.laststatus == 0 and not vim.wo.number, 'Focus hides status and line numbers')
vim.cmd('vsplit')
local second = vim.api.nvim_get_current_win()
core.focus_toggle()
vim.api.nvim_set_current_win(first)
core.focus_toggle()
assert(vim.o.laststatus == 0 and vim.wo.number, 'Other focused window keeps status hidden')
vim.api.nvim_set_current_win(second)
vim.cmd('close')
assert(vim.o.laststatus == 2, 'Closing last focused window restores status')
io.write('PASS: Japanese focus mode restores window and global settings\n')
