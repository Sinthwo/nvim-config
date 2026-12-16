local M = {}
local uv = vim.uv

function M.path()
  return vim.fs.joinpath(vim.fn.stdpath('state'), 'japanese', 'study.json')
end

local function fresh()
  return { schema = 1, lesson = { step = 1, completed = false }, cards = {}, reviews = {} }
end

local function nonnegative(value)
  return type(value) == 'number' and value >= 0 and value < math.huge
end

function M.validate(data)
  if type(data) ~= 'table' then return nil, 'Invalid study JSON' end
  if data.schema ~= 1 then return nil, 'Unsupported study schema: ' .. tostring(data.schema) end
  if type(data.lesson) ~= 'table' or type(data.lesson.step) ~= 'number' or data.lesson.step < 1
    or data.lesson.step % 1 ~= 0 or type(data.lesson.completed) ~= 'boolean'
    or type(data.cards) ~= 'table' or type(data.reviews) ~= 'table' then
    return nil, 'Invalid study data structure'
  end
  local function optional_numbers(record, fields)
    for _, field in ipairs(fields) do
      local value = record[field]
      if value ~= nil and not nonnegative(value) then
        return false
      end
    end
    return true
  end
  if not optional_numbers(data.lesson, { 'seconds', 'attempts', 'correct', 'revision' })
    or (data.lesson.last_activity ~= nil and type(data.lesson.last_activity) ~= 'string') then
    return nil, 'Invalid lesson statistics'
  end
  local drill = data.lesson.drill_state
  if drill ~= nil and (type(drill) ~= 'table' or not optional_numbers(drill, { 'index', 'score' })
    or (drill.index ~= nil and drill.index % 1 ~= 0)) then
    return nil, 'Invalid kana drill checkpoint'
  end
  local dialogue = data.lesson.dialogue_state
  local history = type(dialogue) == 'table' and dialogue.history
  if history and (type(history) ~= 'table' or (next(history) ~= nil and not vim.islist(history))) then
    return nil, 'Invalid lesson conversation history'
  end
  for _, entry in ipairs(history or {}) do
    if type(entry) ~= 'table' or type(entry.speaker) ~= 'string' or type(entry.jp) ~= 'string'
      or type(entry.romaji) ~= 'string' or (entry.de ~= nil and type(entry.de) ~= 'string') then
      return nil, 'Invalid lesson conversation history'
    end
  end
  if data.lesson.mistakes ~= nil then
    if type(data.lesson.mistakes) ~= 'table' then return nil, 'Invalid lesson mistakes' end
    for id, count in pairs(data.lesson.mistakes) do
      if type(id) ~= 'string' or not nonnegative(count) then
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
    if type(id) ~= 'string' or type(card) ~= 'table' or not nonnegative(card.due)
      or type(card.front) ~= 'string' or type(card.back) ~= 'string' or type(card.kind) ~= 'string'
      or not optional_numbers(card, { 'ease', 'repetitions', 'interval', 'lapses', 'last_review', 'review_count' })
      or ((card.repetitions or 0) >= 2 and card.interval == nil) then
      return nil, 'Invalid flashcard structure'
    end
  end
  if next(data.reviews) ~= nil and not vim.islist(data.reviews) then
    return nil, 'Invalid flashcard review history'
  end
  for _, entry in ipairs(data.reviews) do
    if type(entry) ~= 'table' or not nonnegative(entry.at) or not nonnegative(entry.rating)
      or entry.rating < 1 or entry.rating > 4 or entry.rating % 1 ~= 0
      or (entry.card ~= nil and type(entry.card) ~= 'string') then
      return nil, 'Invalid flashcard review structure'
    end
    local dated, date = pcall(os.date, '%Y-%m-%d', entry.at)
    if not dated or not date then return nil, 'Invalid flashcard review date' end
  end
  if data.practice ~= nil then
    if type(data.practice) ~= 'table' then return nil, 'Invalid practice history' end
    for id, record in pairs(data.practice) do
      if type(id) ~= 'string' or type(record) ~= 'table' or not nonnegative(record.attempts)
        or not nonnegative(record.correct) or not nonnegative(record.consecutive_days)
        or record.attempts < record.correct or record.correct < record.consecutive_days
        or type(record.due) ~= 'string' or not nonnegative(record.last_answer)
        or (record.last_success_day ~= nil and type(record.last_success_day) ~= 'string') then
        return nil, 'Invalid practice record: ' .. tostring(id)
      end
    end
  end
  if data.grammar ~= nil then
    if type(data.grammar) ~= 'table' then return nil, 'Invalid legacy grammar history' end
    for id, record in pairs(data.grammar) do
      if type(id) ~= 'string' or type(record) ~= 'table' then return nil, 'Invalid legacy grammar history' end
    end
  end
  return data
end

local function read_bytes(path)
  local stat, stat_err, code = uv.fs_stat(path)
  if not stat then return nil, stat_err, code end
  if stat.type ~= 'file' then return nil, 'Study state must be a regular file' end
  local fd, open_err, open_code = uv.fs_open(path, 'r', 0)
  if not fd then return nil, open_err, open_code end
  local chunks, offset = {}, 0
  while true do
    local bytes, read_err = uv.fs_read(fd, 262144, offset)
    if not bytes then
      uv.fs_close(fd)
      return nil, read_err
    end
    if #bytes == 0 then break end
    chunks[#chunks + 1] = bytes
    offset = offset + #bytes
  end
  local closed, close_err = uv.fs_close(fd)
  if not closed then return nil, close_err end
  return table.concat(chunks)
end

local function decode(raw)
  local ok, data = pcall(vim.json.decode, raw)
  if not ok then return nil, 'Invalid study JSON' end
  return M.validate(data)
end

local function read(path)
  local bytes, err, code = read_bytes(path)
  if not bytes then
    if code == 'ENOENT' then return fresh() end
    return nil, err
  end
  return decode(bytes)
end

local function snapshot(path)
  local bytes, err, code = read_bytes(path)
  if not bytes then
    if code == 'ENOENT' then return { data = fresh(), exists = false, revision = 'missing' } end
    return nil, err
  end
  local data, problem = decode(bytes)
  return {
    data = data,
    exists = true,
    revision = vim.fn.sha256(vim.base64.encode(bytes)),
    problem = problem,
  }, nil, bytes
end

function M.snapshot()
  local result, err = snapshot(M.path())
  return result, err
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

local function publish(path, payload)
  local fd, temp = uv.fs_mkstemp(path .. '.tmp-XXXXXX')
  if not fd then return nil, temp end
  local bytes, write_err = uv.fs_write(fd, payload, 0)
  local synced, sync_err
  if bytes == #payload then synced, sync_err = uv.fs_fsync(fd) end
  local closed, close_err = uv.fs_close(fd)
  local ok, err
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

local function publish_json(path, data)
  local encoded, payload = pcall(vim.json.encode, data)
  if not encoded then return nil, payload end
  return publish(path, payload)
end

local function with_lock(path, action)
  local parent = vim.fs.dirname(path)
  local made, mkdir_err = pcall(vim.fn.mkdir, parent, 'p')
  if not made then return nil, mkdir_err end
  -- Serialize read/modify/write across Neovim instances. A surviving lock after
  -- a crash is reported by health and can be removed with all instances closed.
  local lock = path .. '.lock'
  local acquired, lock_err = uv.fs_mkdir(lock, 448)
  if not acquired then return nil, 'Could not lock ' .. path .. ': ' .. lock_err end
  local ok, result, err = pcall(action)
  local unlocked, unlock_err = uv.fs_rmdir(lock)
  if not unlocked then report('Could not remove study lock: ' .. unlock_err) end
  if not ok then return nil, result end
  return result, err
end

function M.update(mutate)
  local path = M.path()
  local result, err = with_lock(path, function()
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
      local saved, backup_err = publish_json(path .. '.bak', previous)
      if not saved then return nil, backup_err end
    end
    local saved, save_err = publish_json(path, data)
    if not saved then return nil, save_err end
    return data
  end)
  if not result then if err then report(err) end; return nil end
  return result
end

function M.replace(data, expected_revision)
  local valid, invalid = M.validate(data)
  if not valid then return nil, invalid end
  local path = M.path()
  return with_lock(path, function()
    local current, read_err, previous = snapshot(path)
    if not current then return nil, read_err end
    if current.revision ~= expected_revision then
      return nil, 'Study data changed after the preview. Reopen the restore preview.'
    end

    -- Advance the revision even when restoring an older checkpoint so an
    -- already-open beginner lesson cannot write its stale progress back.
    local restored = vim.deepcopy(data)
    local seconds, micros = uv.gettimeofday()
    local revision = math.max(
      restored.lesson.revision or 0,
      current.data and current.data.lesson.revision or 0,
      seconds * 1000000 + micros
    )
    if revision >= 9007199254740991 then return nil, 'Study revision is out of range' end
    restored.lesson.revision = revision + 1
    local encoded, payload = pcall(vim.json.encode, restored)
    if not encoded then return nil, payload end

    local archive
    if current.exists then
      archive = current.problem and ('%s.before-restore-%d-%s'):format(path, uv.os_getpid(), tostring(uv.hrtime()))
        or path .. '.bak'
      local saved, backup_err = publish(archive, previous)
      if not saved then return nil, backup_err end
    end
    local saved, save_err = publish(path, payload)
    if not saved then return nil, save_err end
    return true, archive
  end)
end

-- Older quizzes keep writing their original study log. Surface their real
-- counts alongside the new lesson, without changing that log's schema.
function M.legacy_today()
  return require('jp.study_log').get()
end

return M
