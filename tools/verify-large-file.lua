-- Run with a local Snacks installation passed as the first argument:
-- nvim --headless -u NONE -i NONE -n -l tools/verify-large-file.lua <snacks-path>
local plugin = assert(arg[1], "Pass the path to the installed snacks.nvim directory")
vim.opt.runtimepath:prepend(plugin)
require("snacks").setup({ bigfile = { enabled = true, notify = false } })
vim.cmd("filetype on")
local path = vim.fn.tempname() .. ".lua"
local file = assert(io.open(path, "wb"))
file:write(string.rep("local value = 1\n", 100000))
file:close()
vim.cmd.edit(vim.fn.fnameescape(path))
assert(vim.bo.filetype == "bigfile", "large file should use the guarded filetype")
assert(vim.b.completion == false, "completion should be disabled for large files")
assert(vim.wo.foldmethod == "manual", "large file should use manual folds")
local git = dofile("nvim-code/lua/plugins/git.lua")[1]
assert(git.opts.on_attach(0) == false, "Git signs should skip big-file buffers")
vim.cmd.enew()
vim.bo.filetype = "lua"
assert(git.opts.on_attach(0) == true, "Git signs should remain enabled for normal files")
vim.fn.delete(path)
print("PASS: large-file detection and safeguards")
