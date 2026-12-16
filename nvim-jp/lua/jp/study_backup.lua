local M = {}
local state = require('jp.study_state')
local uv = vim.uv

local format = 'nvim-jp-study-backup'
local version = 1
local max_bytes = 64 * 1024 * 1024

local function absolute_path(path)
  if type(path) ~= 'string' or path == '' or path:find('\0', 1, true) then
    return nil, 'Choose a backup file.'
  end
  if path:match('^%a[%w+.-]*://') then return nil, 'Choose a local backup file.' end
  return vim.fs.normalize(vim.fn.fnamemodify(path, ':p'), { expand_env = false })
end

local function path_key(path)
  local normalized = vim.fs.normalize(path, { expand_env = false })
  return vim.fn.has('win32') == 1 and vim.fn.tolower(normalized) or normalized
end

local function study_path(path, directory)
  local active = state.path()
  local active_directory = uv.fs_realpath(vim.fs.dirname(active))
  if not active_directory or path_key(active_directory) ~= path_key(directory) then return false end
  local basename = path_key(vim.fs.basename(path))
  local study_basename = path_key(vim.fs.basename(active))
  return basename == study_basename or basename == study_basename .. '.bak'
    or basename == study_basename .. '.tmp' or basename == study_basename .. '.bak.tmp'
    or basename == study_basename .. '.lock'
end

local function publish(target, directory, payload)
  local fd, staged = uv.fs_mkstemp(vim.fs.joinpath(directory, '.jp-study-backup-XXXXXX'))
  if not fd then return nil, staged end

  local bytes, write_err = uv.fs_write(fd, payload, 0)
  local synced, sync_err
  if bytes == #payload then synced, sync_err = uv.fs_fsync(fd) end
  local closed, close_err = uv.fs_close(fd)
  if not synced or not closed then
    uv.fs_unlink(staged)
    return nil, write_err or sync_err or close_err or 'Could not write the complete backup.'
  end

  -- A hard link publishes the synced content without replacing a file created
  -- after the initial check. Removable and mounted drives may lack hard links.
  local ok, err, code = uv.fs_link(staged, target)
  if not ok and (code == 'ENOSYS' or code == 'ENOTSUP' or code == 'EOPNOTSUPP'
    or code == 'EPERM' or code == 'EACCES' or code == 'EXDEV') then
    ok, err, code = uv.fs_copyfile(staged, target, { excl = true })
  end
  uv.fs_unlink(staged)
  if not ok then
    if code == 'EEXIST' then return nil, 'A file already exists at the backup destination.' end
    return nil, err
  end
  return target
end

function M.export(path)
  local target, path_err = absolute_path(path)
  if not target then return nil, path_err end
  local directory, dir_err = uv.fs_realpath(vim.fs.dirname(target))
  if not directory then return nil, dir_err end
  if study_path(target, directory) then return nil, 'Choose a destination outside the active study files.' end
  target = vim.fs.joinpath(directory, vim.fs.basename(target))
  local existing, existing_err, code = uv.fs_lstat(target)
  if existing then return nil, 'A file already exists at the backup destination.' end
  if code ~= 'ENOENT' then return nil, existing_err end

  local snapshot, snapshot_err = state.snapshot()
  if not snapshot then return nil, snapshot_err end
  if not snapshot.data then return nil, snapshot.problem or 'The current study data is unavailable.' end
  local data, validation_err = state.validate(snapshot.data)
  if not data then return nil, validation_err end

  local encoded, payload = pcall(vim.json.encode, {
    format = format,
    version = version,
    created_at = os.date('!%Y-%m-%dT%H:%M:%SZ'),
    study = data,
  })
  if not encoded then return nil, 'Could not encode the study backup. ' .. tostring(payload) end
  if #payload + 1 > max_bytes then return nil, 'The study backup exceeds the 64 MiB file limit.' end
  return publish(target, directory, payload .. '\n')
end

local function read_file(path)
  local file, file_err = uv.fs_stat(path)
  if not file then return nil, file_err end
  if file.type ~= 'file' then return nil, 'Choose a regular backup file.' end
  if file.size > max_bytes then return nil, 'The study backup exceeds the 64 MiB file limit.' end

  local fd, open_err = uv.fs_open(path, 'r', 0)
  if not fd then return nil, open_err end
  local info, info_err = uv.fs_fstat(fd)
  local payload, read_err
  if info and info.type == 'file' and info.size <= max_bytes then
    payload, read_err = uv.fs_read(fd, info.size + 1, 0)
  end
  local closed, close_err = uv.fs_close(fd)
  if not payload or not closed then
    return nil, info_err or read_err or close_err or 'The backup is not a regular file or exceeds the size limit.'
  end
  if #payload ~= info.size then return nil, 'The backup changed while it was being read. Open it again.' end
  return payload
end

function M.read(path)
  local source, path_err = absolute_path(path)
  if not source then return nil, path_err end
  local payload, read_err = read_file(source)
  if not payload then return nil, read_err end
  local decoded, record = pcall(vim.json.decode, payload)
  if not decoded or type(record) ~= 'table' or record.format ~= format then
    return nil, 'This is not a Japanese study backup.'
  end
  if record.version ~= version then
    return nil, 'Unsupported Japanese study backup version ' .. tostring(record.version) .. '.'
  end
  if type(record.created_at) ~= 'string' or not record.created_at:match('^%d%d%d%d%-%d%d%-%d%dT%d%d:%d%d:%d%dZ$') then
    return nil, 'Invalid backup creation date.'
  end
  local data, validation_err = state.validate(record.study)
  if not data then return nil, validation_err end
  return record
end

local function lesson_label(lesson)
  if lesson.completed then return 'Complete' end
  return 'Step ' .. tostring(lesson.step)
end

local function remember_example(examples, change, id, entry)
  if examples and (not examples[change] or id < examples[change].id) then
    examples[change] = { id = id, front = entry.front }
  end
end

local function progress_label(name, from, to, examples)
  local added, changed, removed = 0, 0, 0
  for id, entry in pairs(to) do
    if from[id] == nil then
      added = added + 1
      remember_example(examples, 'Added', id, entry)
    elseif not vim.deep_equal(entry, from[id]) then
      changed = changed + 1
      remember_example(examples, 'Replaced', id, entry)
    end
  end
  for id, entry in pairs(from) do
    if to[id] == nil then
      removed = removed + 1
      remember_example(examples, 'Removed', id, entry)
    end
  end
  return ('%s  %d → %d  (%d added, %d replaced, %d removed)'):format(
    name, vim.tbl_count(from), vim.tbl_count(to), added, changed, removed)
end

function M.preview(current, incoming)
  local lesson = lesson_label(incoming.lesson)
  if not current then
    return {
      'Current study data could not be compared.',
      'Lesson  ' .. lesson,
      'Flashcards  ' .. vim.tbl_count(incoming.cards),
      'Card reviews  ' .. #incoming.reviews,
      'Practice records  ' .. vim.tbl_count(incoming.practice or {}),
      'Daily history  ' .. vim.tbl_count(incoming.daily or {}),
    }
  end

  local examples = {}
  local lines = {
    'Lesson  ' .. lesson_label(current.lesson) .. ' → ' .. lesson,
    progress_label('Flashcards', current.cards, incoming.cards, examples),
  }
  for _, change in ipairs({ 'Added', 'Replaced', 'Removed' }) do
    local example = examples[change]
    if example then
      local front = example.front:gsub('%c', ' ')
      local excerpt = vim.fn.strcharpart(front, 0, 60)
      lines[#lines + 1] = '  ' .. change .. ' card example  ' .. excerpt .. (#excerpt < #front and '…' or '')
    end
  end
  vim.list_extend(lines, {
    progress_label('Practice records', current.practice or {}, incoming.practice or {}),
    progress_label('Daily history', current.daily or {}, incoming.daily or {}),
    ('Card review history  %d → %d  (%s)'):format(
      #current.reviews, #incoming.reviews, vim.deep_equal(current.reviews, incoming.reviews) and 'same records' or 'replaced'),
  })
  local histories = {
    { key = 'lesson_days', name = 'Lesson activity dates' },
    { key = 'grammar', name = 'Grammar history' },
    { key = 'listening', name = 'Listening progress' },
    { key = 'conversation', name = 'Conversation progress' },
  }
  for _, history in ipairs(histories) do
    if not vim.deep_equal(current[history.key], incoming[history.key]) then
      lines[#lines + 1] = history.name .. (incoming[history.key] ~= nil and '  replaced' or '  removed')
    end
  end
  return lines
end

return M
