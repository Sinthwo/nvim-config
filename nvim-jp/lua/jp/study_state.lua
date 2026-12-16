local M = {}
local uv = vim.uv

function M.path()
  return vim.fs.joinpath(vim.fn.stdpath('state'), 'japanese', 'study.json')
end

local function fresh()
  return { schema = 1, lesson = { step = 1, completed = false }, cards = {}, reviews = {} }
end

local function read(path)
  local exists, err, code = uv.fs_stat(path)
  if not exists then
    if code == 'ENOENT' then return fresh() end
    return nil, err
  end
  local ok, raw = pcall(vim.fn.readfile, path, 'b')
  if not ok then return nil, raw end
  local decoded, data = pcall(vim.json.decode, table.concat(raw, '\n'))
  if not decoded or type(data) ~= 'table' then return nil, 'Invalid study JSON' end
  if data.schema ~= 1 then return nil, 'Unsupported study schema: ' .. tostring(data.schema) end
  if type(data.lesson) ~= 'table' or type(data.lesson.step) ~= 'number' or data.lesson.step < 1
    or data.lesson.step % 1 ~= 0 or type(data.lesson.completed) ~= 'boolean'
    or type(data.cards) ~= 'table' or type(data.reviews) ~= 'table' then
    return nil, 'Invalid study data structure'
  end
  local function optional_numbers(record, fields)
    for _, field in ipairs(fields) do
      local value = record[field]
      if value ~= nil and (type(value) ~= 'number' or value ~= value or value < 0 or value == math.huge) then
        return false
      end
    end
    return true
  end
  if not optional_numbers(data.lesson, { 'seconds', 'attempts', 'correct' })
    or (data.lesson.last_activity ~= nil and type(data.lesson.last_activity) ~= 'string') then
    return nil, 'Invalid lesson statistics'
  end
  if data.lesson.mistakes ~= nil then
    if type(data.lesson.mistakes) ~= 'table' then return nil, 'Invalid lesson mistakes' end
    for id, count in pairs(data.lesson.mistakes) do
      if type(id) ~= 'string' or type(count) ~= 'number' or count ~= count or count < 0 or count == math.huge then
        return nil, 'Invalid lesson mistakes'
      end
    end
  end
  if data.lesson_days ~= nil then
    if type(data.lesson_days) ~= 'table' then return nil, 'Invalid lesson days' end
    for date, active in pairs(data.lesson_days) do
      if type(date) ~= 'string' or type(active) ~= 'boolean' then return nil, 'Invalid lesson days' end
    end
  end
  if data.daily ~= nil then
    if type(data.daily) ~= 'table' then return nil, 'Invalid daily statistics' end
    for date, totals in pairs(data.daily) do
      if type(date) ~= 'string' or type(totals) ~= 'table'
        or not optional_numbers(totals, { 'seconds', 'answers', 'practice_answers' }) then
        return nil, 'Invalid daily statistics'
      end
    end
  end
  for _, section in ipairs({ 'listening', 'conversation' }) do
    local stats = data[section]
    if stats ~= nil and (type(stats) ~= 'table' or not optional_numbers(stats,
      { 'correct', 'attempts', 'comprehension_correct', 'comprehension_attempts', 'shadowed', 'completed' })) then
      return nil, 'Invalid ' .. section .. ' statistics'
    end
  end
  if data.listening and data.listening.items ~= nil then
    if type(data.listening.items) ~= 'table' then return nil, 'Invalid listening history' end
    for id, entry in pairs(data.listening.items) do
      if type(id) ~= 'string' or type(entry) ~= 'table' or not optional_numbers(entry, { 'attempts' })
        or (entry.last_correct ~= nil and type(entry.last_correct) ~= 'boolean') then
        return nil, 'Invalid listening history'
      end
    end
  end
  if data.conversation and data.conversation.scenarios ~= nil then
    if type(data.conversation.scenarios) ~= 'table' then return nil, 'Invalid conversation history' end
    for id, entry in pairs(data.conversation.scenarios) do
      if type(id) ~= 'string' or type(entry) ~= 'table'
        or not optional_numbers(entry, { 'attempts', 'correct', 'completed' }) then
        return nil, 'Invalid conversation history'
      end
    end
  end
  for id, card in pairs(data.cards) do
    if type(id) ~= 'string' or type(card) ~= 'table' or type(card.due) ~= 'number'
      or type(card.front) ~= 'string' or type(card.back) ~= 'string' or type(card.kind) ~= 'string' then
      return nil, 'Invalid flashcard structure'
    end
  end
  for _, entry in ipairs(data.reviews) do
    if type(entry) ~= 'table' or type(entry.at) ~= 'number' or type(entry.rating) ~= 'number'
      or entry.rating < 1 or entry.rating > 4 then return nil, 'Invalid flashcard review structure' end
  end
  if data.practice ~= nil then
    if type(data.practice) ~= 'table' then return nil, 'Invalid practice history' end
    for id, record in pairs(data.practice) do
      if type(id) ~= 'string' or type(record) ~= 'table' or type(record.attempts) ~= 'number'
        or type(record.correct) ~= 'number' or type(record.consecutive_days) ~= 'number'
        or record.attempts < record.correct or record.correct < record.consecutive_days
        or record.consecutive_days < 0 or type(record.due) ~= 'string' or type(record.last_answer) ~= 'number'
        or (record.last_success_day ~= nil and type(record.last_success_day) ~= 'string') then
        return nil, 'Invalid practice record: ' .. tostring(id)
      end
    end
  end
  return data
end

function M.status()
  return read(M.path())
end

local function report(err)
  vim.notify('Japanese study: ' .. tostring(err), vim.log.levels.ERROR)
end

function M.get()
  local data, err = M.status()
  if not data then report(err) end
  return data
end

local function publish(path, data)
  local encoded, payload = pcall(vim.json.encode, data)
  if not encoded then return nil, payload end
  local temp = path .. '.tmp'
  local fd, err = uv.fs_open(temp, 'w', 384)
  if not fd then return nil, err end
  local bytes, write_err = uv.fs_write(fd, payload, 0)
  local synced, sync_err
  if bytes == #payload then synced, sync_err = uv.fs_fsync(fd) end
  local closed, close_err = uv.fs_close(fd)
  local ok
  if synced and closed then
    local code
    ok, err, code = uv.fs_rename(temp, path)
    if vim.fn.has('win32') == 1 then
      -- A short-lived file handle can block replacement on Windows.
      -- Keep the lock and the synced temp file throughout the retry.
      for _, delay in ipairs({ 10, 20, 40, 80 }) do
        if ok or (code ~= 'EPERM' and code ~= 'EACCES' and code ~= 'EBUSY') then break end
        uv.sleep(delay)
        ok, err, code = uv.fs_rename(temp, path)
      end
    end
  end
  if ok then return true end
  uv.fs_unlink(temp)
  return nil, err or write_err or sync_err or close_err or 'Incomplete write'
end

function M.update(mutate)
  local path = M.path()
  local parent = vim.fs.dirname(path)
  local made, mkdir_err = pcall(vim.fn.mkdir, parent, 'p')
  if not made then report(mkdir_err); return nil end
  -- Serialize read/modify/write across Neovim instances. A surviving lock after
  -- a crash is reported by health and can be removed with all instances closed.
  local lock = path .. '.lock'
  local acquired, lock_err = uv.fs_mkdir(lock, 448)
  if not acquired then report('Could not lock ' .. path .. ': ' .. lock_err); return nil end
  local ok, result, err = pcall(function()
    local data, load_err = read(path)
    if not data then return nil, load_err end
    local previous = vim.deepcopy(data)
    local changed, reason = mutate(data)
    if changed == false then return nil, reason end
    if vim.deep_equal(previous, data) then return data end
    local activity = data.lesson.last_activity
    if type(activity) == 'string' and not vim.deep_equal(previous.lesson, data.lesson) then
      data.lesson_days = data.lesson_days or {}
      data.lesson_days[activity] = true
      data.daily = data.daily or {}
      local totals = data.daily[activity] or { seconds = 0, answers = 0 }
      local function increase(field)
        return math.max(0, (data.lesson[field] or 0) - (previous.lesson[field] or 0))
      end
      totals.seconds = (totals.seconds or 0) + increase('seconds')
      totals.answers = (totals.answers or 0) + increase('attempts')
      data.daily[activity] = totals
    end
    if uv.fs_stat(path) then
      local saved, backup_err = publish(path .. '.bak', previous)
      if not saved then return nil, backup_err end
    end
    local saved, save_err = publish(path, data)
    if not saved then return nil, save_err end
    return data
  end)
  local unlocked, unlock_err = uv.fs_rmdir(lock)
  if not unlocked then report('Could not remove study lock: ' .. unlock_err) end
  if not ok then report(result); return nil end
  if not result then if err then report(err) end; return nil end
  return result
end

-- Older quizzes keep writing their original study log. Surface their real
-- counts alongside the new lesson, without changing that log's schema.
function M.legacy_today()
  return require('jp.study_log').get()
end

return M
