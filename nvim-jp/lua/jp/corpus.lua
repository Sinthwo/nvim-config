local M = {}
local uv = vim.uv
local pending_python = {}
local python_cache = {}
local building = false
local python_env = { PYTHONUTF8 = '1', PYTHONIOENCODING = 'utf-8' }

function M.path()
  local override = vim.g.jp_corpus_db
  if type(override) == 'string' and vim.trim(override) ~= '' then
    return vim.fs.normalize(vim.fn.fnamemodify(override, ':p'))
  end
  return vim.fs.joinpath(vim.fn.stdpath('data'), 'japanese', 'corpus.sqlite3')
end

function M.status()
  local path = M.path()
  local stat, err, code = uv.fs_stat(path)
  local exists = stat and stat.type == 'file' or false
  if stat and not exists then err = 'Corpus database path must be a file: ' .. path end
  if code == 'ENOENT' then err = nil end
  return { path = path, exists = exists, building = building, error = err }
end

local function script_path()
  local override = vim.g.jp_corpus_script
  if type(override) == 'string' and vim.trim(override) ~= '' then
    local path = vim.fn.fnamemodify(override, ':p')
    if vim.fn.filereadable(path) == 1 then return path end
    return nil, 'Corpus backend script not found: ' .. path
  end
  local path = vim.api.nvim_get_runtime_file('scripts/jp_corpus.py', false)[1]
  if path then return path end
  local source = debug.getinfo(1, 'S').source
  if source:sub(1, 1) == '@' then
    local root = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(vim.fn.fnamemodify(source:sub(2), ':p'))))
    path = vim.fs.joinpath(root, 'scripts', 'jp_corpus.py')
    if vim.fn.filereadable(path) == 1 then return path end
  end
  return nil, 'Corpus backend script scripts/jp_corpus.py not found.'
end

local function execute(command, args, timeout, callback)
  local argv = vim.list_extend(vim.deepcopy(command), args)
  local done = vim.schedule_wrap(function(result)
    local decoded, data = pcall(vim.json.decode, result.stdout or '', { luanil = { object = true } })
    if result.code == 0 and decoded and type(data) == 'table' and data.ok == true then
      return callback(data)
    end
    local message = decoded and type(data) == 'table' and data.error
    if type(message) ~= 'string' or message == '' then
      message = vim.trim(result.stderr or '')
      if message == '' then message = 'Python exited with code ' .. result.code .. ' or returned invalid JSON.' end
    end
    callback(nil, message)
  end)
  local ok, process = pcall(vim.system, argv, { env = python_env, text = true, timeout = timeout }, done)
  if not ok then
    vim.schedule_wrap(callback)(nil, tostring(process))
    return
  end
  return process
end

local function candidates(override)
  if type(override) == 'string' and vim.trim(override) ~= '' then
    local executable = vim.fn.exepath(override)
    if executable ~= '' then return { { executable } } end
    if vim.fn.filereadable(override) == 1 then return { { override } } end
    local args = vim.split(vim.trim(override), '%s+')
    local path = vim.fn.exepath(args[1])
    if path ~= '' then args[1] = path; return { args } end
    return {}
  end
  if type(override) == 'table' then
    local command = {}
    for _, argument in ipairs(override) do
      if type(argument) ~= 'string' then return {} end
      command[#command + 1] = argument
    end
    return #command > 0 and command[1] ~= '' and { command } or {}
  end

  local choices = {}
  local windows = vim.fn.has('win32') == 1
  if windows then
    local py = vim.fn.exepath('py')
    if py ~= '' then choices[#choices + 1] = { py, '-3' } end
  end
  for _, executable in ipairs({ 'python3', 'python' }) do
    local path = vim.fn.exepath(executable)
    local store_alias = windows and path:lower():gsub('\\', '/'):find('/microsoft/windowsapps/python', 1, true)
    if path ~= '' and not store_alias then choices[#choices + 1] = { path } end
  end
  return choices
end

local function python(callback)
  local override = vim.g.jp_python
  local key = vim.json.encode({ override = override, path = vim.env.PATH })
  if python_cache[key] then return callback(python_cache[key]) end
  if pending_python[key] then
    table.insert(pending_python[key], callback)
    return
  end
  pending_python[key] = { callback }
  local function finish(command, err)
    local waiting = pending_python[key]
    pending_python[key] = nil
    if command then python_cache[key] = command end
    for _, handler in ipairs(waiting) do handler(command, err) end
  end
  local choices = candidates(override)
  local function probe(index, reason)
    local command = choices[index]
    if not command then
      local message = 'Python 3 with sqlite3 is required for the optional corpus. Set vim.g.jp_python to specify it.'
      return finish(nil, reason and (message .. ' ' .. reason) or message)
    end
    execute(command, {
      '-c',
      'import json, sqlite3, sys; assert sys.version_info >= (3, 8); print(json.dumps({"ok": True}))',
    }, 5000, function(result, err)
      if result then return finish(command) end
      probe(index + 1, err)
    end)
  end
  probe(1)
end

function M.build(jmdict, kanjidic, callback)
  local done = vim.schedule_wrap(callback)
  if building then return done(nil, 'A corpus build is already in progress.') end
  if type(jmdict) ~= 'string' or vim.trim(jmdict) == ''
    or type(kanjidic) ~= 'string' or vim.trim(kanjidic) == '' then
    return done(nil, 'Supply the local JMdict and KANJIDIC2 files.')
  end
  local script, err = script_path()
  if not script then return done(nil, err) end
  jmdict, kanjidic = vim.fn.fnamemodify(jmdict, ':p'), vim.fn.fnamemodify(kanjidic, ':p')
  if vim.fn.filereadable(jmdict) ~= 1 or vim.fn.filereadable(kanjidic) ~= 1 then
    return done(nil, 'The JMdict and KANJIDIC2 input paths must be readable files.')
  end
  local db = M.path()
  building = true
  python(function(command, python_err)
    if not command then
      building = false
      return done(nil, python_err)
    end
    execute(command, {
      script, 'build', '--jmdict', jmdict, '--kanjidic', kanjidic, '--db', db, '--json',
    }, 600000, function(result, build_err)
      building = false
      done(result, build_err)
    end)
  end)
end

function M.search(query, opts, callback)
  if type(opts) == 'function' then callback, opts = opts, {} end
  opts = opts or {}
  local done = vim.schedule_wrap(callback)
  local kind = opts.kind or 'word'
  if not vim.tbl_contains({ 'word', 'kanji', 'radical' }, kind) then
    return done(nil, 'Unknown local dictionary search kind: ' .. tostring(kind))
  end
  query = vim.trim(query or '')
  if query == '' then return done({}) end
  local status = M.status()
  if not status.exists then return done(nil, status.error or 'Import the corpus with :JapaneseDictionaryImport.') end
  local script, err = script_path()
  if not script then return done(nil, err) end

  local args = {
    script, 'search', '--db', status.path, '--kind', kind, '--json',
    '--limit', tostring(math.max(1, math.min(500, math.floor(tonumber(opts.limit) or 50)))),
  }
  if opts.exact then args[#args + 1] = '--exact' end
  vim.list_extend(args, { '--', query })

  local cancelled, process = false, nil
  python(function(command, python_err)
    if cancelled then return end
    if not command then return done(nil, python_err) end
    process = execute(command, args, 15000, function(data, query_err)
      process = nil
      if cancelled then return end
      if not data then return done(nil, query_err) end
      if type(data.results) ~= 'table' then return done(nil, 'Invalid local dictionary query response.') end
      done(data.results)
    end)
  end)
  return function()
    cancelled = true
    if process then pcall(process.kill, process, 15) end
  end
end

return M
