-- Run with nvim --headless -u NONE -i NONE -n -l tools/verify-fzf-preview.lua
vim.opt.runtimepath:prepend(vim.fn.getcwd() .. "/nvim-code")
if vim.fn.has("win32") ~= 1 then
  print("SKIP: Windows-specific preview guard")
  return
end
local calls = 0
local utils = { read_file_async = function(_, callback) calls = calls + 1; callback("file") end }
package.loaded["fzf-lua.utils"] = utils
local guard = require("config.fzf_preview")
guard.setup()
guard.setup()
local dir = vim.fn.tempname()
assert(vim.fn.mkdir(dir) == 1)
local result
utils.read_file_async(dir, function(data) result = data end)
assert(result == "" and calls == 0, "directory must not be read as a file")
utils.read_file_async(vim.fs.joinpath(dir, "missing"), function(data) result = data end)
assert(result == "file" and calls == 1, "other paths must retain upstream behavior")
assert(vim.fn.delete(dir, "d") == 0)
print("PASS: Windows directory preview guard")
