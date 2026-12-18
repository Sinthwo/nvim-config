local M = {}
local uv = vim.uv or vim.loop
local last_time, last_cpu
local text = "CPU 0.0%%"
local cores = math.max(tonumber(vim.env.NUMBER_OF_PROCESSORS) or 1, 1)

function M.get()
  if not uv or not uv.getrusage or not uv.hrtime then return "CPU N/A" end
  local now = uv.hrtime() / 1e9
  if last_time and now - last_time < 5 then return text end
  local ok, usage = pcall(uv.getrusage)
  if not ok or not usage or not usage.utime or not usage.stime then return "CPU N/A" end
  local cpu = usage.utime.sec + usage.stime.sec
    + (usage.utime.usec + usage.stime.usec) / 1e6
  if last_time and now > last_time then
    local percent = math.max(0, (cpu - last_cpu) / (now - last_time) * 100 / cores)
    text = string.format("CPU %.1f%%%%", percent)
  end
  last_time, last_cpu = now, cpu
  return text
end

return M
