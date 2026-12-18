-- Run with nvim --headless -u NONE -i NONE -n -l tools/verify-cpu-usage.lua
vim.opt.runtimepath:prepend(vim.fn.getcwd() .. "/nvim-code")
local actual_uv, actual_cores = vim.uv, vim.env.NUMBER_OF_PROCESSORS
local now, used = 1000000000, 0
vim.uv = { hrtime = function() return now end, getrusage = function()
  return { utime = { sec = used, usec = 0 }, stime = { sec = 0, usec = 0 } }
end }
local cores = math.max(tonumber(vim.env.NUMBER_OF_PROCESSORS) or 1, 1)
local cpu = require("config.cpu_usage")
assert(cpu.get() == "CPU 0.0%%")
used, now = 1, 3000000000
assert(cpu.get() == "CPU 0.0%%", "samples must be cached")
now = 6000000000
assert(cpu.get() == string.format("CPU %.1f%%%%", 20 / cores), "CPU utilization must be scaled by elapsed time and cores")
vim.uv, vim.env.NUMBER_OF_PROCESSORS = actual_uv, actual_cores
print("PASS: process CPU sampling and caching")
