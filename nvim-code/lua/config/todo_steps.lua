local M = {}

function M.valid_date(date)
  if type(date) ~= "string" then return false end
  local year, month, day = date:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
  year, month, day = tonumber(year), tonumber(month), tonumber(day)
  if not year or year < 1 or month < 1 or month > 12 or day < 1 then return false end
  local days = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
  if month == 2 and year % 4 == 0 and (year % 100 ~= 0 or year % 400 == 0) then
    return day <= 29
  end
  return day <= days[month]
end

function M.progress(steps)
  local done, nearest = 0, nil
  for _, step in ipairs(steps) do
    if step.done then
      done = done + 1
    elseif step.date and (not nearest or step.date < nearest) then
      nearest = step.date
    end
  end
  return done, nearest
end

return M
