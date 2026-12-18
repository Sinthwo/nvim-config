-- Run with nvim --headless -u NONE -i NONE -n -l tools/verify-dashboard-close.lua
vim.opt.runtimepath:prepend(vim.fn.getcwd() .. "/nvim-code")
require("config.snacks_extras").setup()

vim.api.nvim_buf_set_lines(0, 0, -1, false, { "unsaved work" })
local original = vim.api.nvim_get_current_buf()
local old_notify = vim.notify
vim.notify = function() end
vim.cmd.DashboardClose()
vim.notify = old_notify
assert(vim.api.nvim_get_current_buf() == original and vim.bo.modified, "ordinary buffer must remain untouched")

vim.cmd.enew({ bang = true })
vim.bo.buftype = "nofile"
vim.bo.bufhidden = "wipe"
vim.bo.filetype = "snacks_dashboard"
local dashboard = vim.api.nvim_get_current_buf()
vim.cmd.DashboardClose()
assert(not vim.api.nvim_buf_is_valid(dashboard), "dashboard must close")
assert(vim.bo.buftype == "" and vim.api.nvim_buf_get_name(0) == "", "close must open an empty file buffer")
print("PASS: dashboard closes without changing ordinary buffers")
