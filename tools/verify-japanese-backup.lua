-- nvim --headless -u NONE -i NONE -n -l tools/verify-japanese-backup.lua
-- Exercise the profile commands against disposable study files.
local script = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p')
local config = vim.fs.joinpath(vim.fs.dirname(vim.fs.dirname(script)), 'nvim-jp')
local fixture = vim.fn.tempname()
local profile = 'source'
local notices = {}

vim.opt.runtimepath:prepend(config)
package.path = vim.fs.joinpath(config, 'lua', '?.lua') .. ';' .. package.path

local function eq(actual, expected, message)
  assert(vim.deep_equal(actual, expected),
    message .. ': expected ' .. vim.inspect(expected) .. ', got ' .. vim.inspect(actual))
end

local function read(path)
  return table.concat(vim.fn.readfile(path, 'b'), '\n')
end

local function run_command(command, path)
  if path then
    vim.cmd(command .. ' ' .. vim.fn.fnameescape(path))
  else
    vim.cmd(command)
  end
end

local function preview(path)
  local prompt, select
  vim.ui.select = function(items, opts, callback)
    eq(items, { 'Cancel', 'Restore study data' }, 'Restore requires the explicit selection')
    prompt, select = opts.prompt, callback
  end
  run_command('JapaneseStudyRestore', path)
  assert(vim.wait(2000, function() return select ~= nil end), 'The restore preview opens')
  return prompt, select
end

local function reject(command, path, error_prefix)
  local count = #notices
  vim.ui.select = function() error('An invalid operation opened the confirmation prompt') end
  run_command(command, path)
  assert(vim.wait(2000, function() return #notices > count end), 'The command reports the rejected operation')
  assert(notices[#notices]:find(error_prefix, 1, true), notices[#notices])
end

local function comparable(data)
  local result = vim.deepcopy(data)
  result.lesson.revision = nil
  return result
end

local function seed(state)
  local now = os.time()
  local practice = require('jp.practice')
  local question = require('jp.daily').questions()[1]
  local cards = require('jp.flashcards')

  assert(state.update(function(data)
    data.lesson.step = 3
    data.lesson.revision = 5
    data.lesson.attempts = 4
    data.lesson.correct = 3
    data.lesson.last_activity = os.date('%Y-%m-%d', now)
  end), 'Record lesson progress')
  assert(practice.record(question, false, now), 'Record a practice mistake')
  local saved = assert(cards.add('日本語', 'Japanese language', 'Vocabulary'))
  local id = assert(next(saved.cards))
  assert(cards.rate(id, 3, now, 0), 'Record a flashcard review')
  return assert(state.get())
end

local function run()
  assert(vim.fn.mkdir(fixture) == 1, 'Create disposable backup fixture directory')
  local stdpath = vim.fn.stdpath
  vim.fn.stdpath = function(kind)
    if kind == 'config' or kind == 'data' or kind == 'state' or kind == 'cache' then
      return vim.fs.joinpath(fixture, profile, kind)
    end
    return stdpath(kind)
  end
  vim.system = function() error('Study backup attempted to start a process') end
  vim.fn.system = function() error('Study backup attempted to start a shell process') end
  vim.notify = function(message) notices[#notices + 1] = tostring(message) end
  dofile(vim.fs.joinpath(config, 'init.lua'))
  vim.o.undofile, vim.o.swapfile = false, false

  local state = require('jp.study_state')
  local original = seed(state)
  local path = vim.fs.joinpath(fixture, '学習 backup.json')
  vim.ui.input = function(_, callback) callback(path) end
  run_command('JapaneseStudyBackup')
  assert(vim.wait(2000, function() return vim.fn.filereadable(path) == 1 end), 'Backup file created')
  local exported_bytes = read(path)
  local exported = vim.json.decode(exported_bytes)
  eq(exported.format, 'nvim-jp-study-backup', 'The backup identifies its format')
  eq(exported.version, 1, 'The backup has a format version')
  eq(exported.study, original, 'The backup preserves the full study state')
  eq(state.get(), original, 'Export leaves the current study state intact')

  assert(require('jp.flashcards').add('新しい', 'New', 'Vocabulary'), 'Create a card present only in the current profile')
  assert(state.update(function(data)
    data.lesson.step = 4
    local id = next(original.cards)
    data.cards[id].due = data.cards[id].due + 3600
  end), 'Create a different source state')
  reject('JapaneseStudyBackup', path, 'Could not export Japanese study data.')
  eq(read(path), exported_bytes, 'An existing export is never overwritten')

  local bad = vim.fs.joinpath(fixture, 'invalid.json')
  local current_bytes = read(state.path())
  eq(vim.fn.writefile({ '{broken' }, bad), 0, 'Create broken JSON fixture')
  reject('JapaneseStudyRestore', bad, 'Could not read the study backup.')
  eq(read(state.path()), current_bytes, 'Broken JSON leaves current study bytes intact')
  local malformed = vim.deepcopy(exported)
  malformed.study.cards = 'invalid'
  eq(vim.fn.writefile({ vim.json.encode(malformed) }, bad), 0, 'Create invalid study structure fixture')
  reject('JapaneseStudyRestore', bad, 'Could not read the study backup.')
  eq(read(state.path()), current_bytes, 'An invalid study structure leaves current data intact')
  malformed = vim.deepcopy(exported)
  malformed.version = exported.version + 1
  eq(vim.fn.writefile({ vim.json.encode(malformed) }, bad), 0, 'Create unsupported version fixture')
  reject('JapaneseStudyRestore', bad, 'Could not read the study backup.')
  eq(read(state.path()), current_bytes, 'An unsupported backup version leaves current data intact')

  profile = 'fresh'
  local prompt, select = preview(path)
  assert(prompt:find('学習 backup.json', 1, true), 'The preview identifies the chosen backup')
  assert(prompt:lower():find('lesson', 1, true) and prompt:lower():find('card', 1, true),
    'The preview describes lesson and card data')
  eq(vim.fn.filereadable(state.path()), 0, 'Opening a preview for a fresh profile creates no study file')
  select('Restore study data', 2)
  eq(comparable(assert(state.get())), comparable(original), 'A fresh profile imports the complete backup')

  profile = 'source'
  current_bytes = read(state.path())
  _, select = preview(path)
  eq(read(state.path()), current_bytes, 'Opening a preview does not write existing data')
  select('Cancel', 1)
  eq(read(state.path()), current_bytes, 'Cancelling leaves the profile unchanged')
  _, select = preview(path)
  select(nil)
  eq(read(state.path()), current_bytes, 'Dismissing the preview leaves the profile unchanged')

  _, select = preview(path)
  assert(state.update(function(data) data.lesson.step = 5 end), 'Simulate another editor saving during preview')
  local concurrent = read(state.path())
  local count = #notices
  select('Restore study data', 2)
  eq(read(state.path()), concurrent, 'Confirmation refuses to replace state that changed after preview')
  assert(#notices > count and notices[#notices]:find('Could not restore Japanese study data.', 1, true),
    'A stale preview reports why it cannot apply')

  prompt, select = preview(path)
  assert(prompt:find('Step 5 → Step 3', 1, true), 'The preview compares current and incoming lesson steps')
  assert(prompt:find('0 added, 1 replaced, 1 removed', 1, true), 'The preview reports changes to current cards')
  select('Restore study data', 2)
  eq(comparable(assert(state.get())), comparable(original), 'Restore replaces the current records intentionally')
  eq(vim.json.decode(read(state.path() .. '.bak')), vim.json.decode(concurrent),
    'The restore preserves the last active study data in the recovery copy')
  assert(state.get().lesson.revision > original.lesson.revision,
    'Restoring advances the lesson revision to invalidate already open lessons')
  eq(read(path), exported_bytes, 'Restore preserves the chosen backup file')

  local recovery_before = read(state.path() .. '.bak')
  local corrupt = '{damaged local state'
  eq(vim.fn.writefile({ corrupt }, state.path(), 'b'), 0, 'Create corrupt active state fixture')
  prompt, select = preview(path)
  assert(prompt:find('unreadable', 1, true), 'The preview describes recovery of unreadable state')
  eq(read(state.path()), corrupt, 'Preview never changes the unreadable state')
  select('Restore study data', 2)
  eq(comparable(assert(state.get())), comparable(original), 'A valid backup repairs unreadable active state')
  eq(read(state.path() .. '.bak'), recovery_before, 'Recovery keeps the existing valid recovery copy')
  local archives = vim.fn.glob(state.path() .. '.before-restore-*', false, true)
  eq(#archives, 1, 'Recovery creates one separate archive for the unreadable state')
  eq(read(archives[1]), corrupt, 'The archive preserves the exact unreadable bytes')
end

local ok, err = xpcall(run, debug.traceback)
if vim.fn.isdirectory(fixture) == 1 then vim.fn.delete(fixture, 'rf') end
if not ok then error(err, 0) end
print('PASS: Japanese study backup, preview, cancellation, stale-state protection, and restore')
