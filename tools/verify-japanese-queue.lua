-- nvim --headless -u NONE -i NONE -n -l tools/verify-japanese-queue.lua
-- Exercise the dashboard and command against disposable, offline study state.
local script = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p')
local repo = vim.fs.dirname(vim.fs.dirname(script))
local config = vim.fs.joinpath(repo, 'nvim-jp')
local restart = vim.env.NVIM_JP_QUEUE_TEST_RESTART
local fixture = restart or vim.fn.tempname()
local notices = {}

vim.opt.runtimepath:prepend(config)
package.path = vim.fs.joinpath(config, 'lua', '?.lua') .. ';' .. package.path

local function eq(actual, expected, message)
  assert(vim.deep_equal(actual, expected),
    message .. ': expected ' .. vim.inspect(expected) .. ', got ' .. vim.inspect(actual))
end

local function activate_profile()
  local stdpath = vim.fn.stdpath
  vim.fn.stdpath = function(kind)
    if kind == 'config' or kind == 'data' or kind == 'state' or kind == 'cache' then
      return vim.fs.joinpath(fixture, kind)
    end
    return stdpath(kind)
  end
  vim.system = function() error('An offline study action attempted to start a process') end
  vim.fn.system = function() error('An offline study action attempted to start a shell process') end
  vim.notify = function(message) notices[#notices + 1] = message end
  dofile(vim.fs.joinpath(config, 'init.lua'))
  vim.o.undofile, vim.o.swapfile = false, false
end

local function body()
  return table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), '\n')
end

local function choose(items, callback, item)
  for index, option in ipairs(items) do
    if option == item then
      callback(option, index)
      return
    end
  end
  error('Missing option ' .. vim.inspect(item))
end

local function saw_stop()
  return vim.iter(notices):any(function(message)
    return message:find('Daily study stopped.', 1, true)
  end)
end

local function restart_check(state, queue)
  local data = assert(state.get())
  eq(#data.reviews, 4, 'Completed card ratings survived restarting')
  eq(data.lesson.step, 2, 'The saved lesson checkpoint survived restarting')
  local plan = queue.plan(data, os.time())
  eq({ plan.due_cards, plan.due_mistakes }, { 0, 0 }, 'The restarted queue has no due reviews')
  local saw_resume = false
  vim.ui.select = function(items, opts, callback)
    assert(vim.tbl_contains(items, 'Continue lesson'), 'An empty queue still offers the next lesson')
    if opts.format_item then
      assert(opts.format_item('Continue lesson'):find('Step 2/', 1, true), 'The action identifies the saved step')
    end
    saw_resume = true
    choose(items, callback, 'Continue lesson')
  end
  vim.ui.input = function() error('An empty queue must not ask a practice question') end
  vim.cmd('JapaneseStudyQueue')
  assert(vim.wait(5000, function() return saw_resume and vim.bo.filetype == 'jp_lesson' end),
    'Continuing opens the actual beginner lesson')
  assert(body():find('SCHRITT 2 /', 1, true), 'Continuing opens the saved step')
  eq(#state.get().reviews, 4, 'Continuing without reviews adds no ratings')
end

local system = vim.system
local function run()
  activate_profile()
  local queue, state = require('jp.study_queue'), require('jp.study_state')
  if restart then return restart_check(state, queue) end

  local questions = require('jp.daily').questions()
  local now = os.time()
  assert(state.update(function(data)
    data.lesson.step = 2
    data.lesson.last_activity = os.date('%Y-%m-%d', now)
    for i = 1, 6 do
      data.cards['card-' .. i] = {
        front = 'Card ' .. i,
        back = 'Answer ' .. i,
        kind = 'Vocabulary',
        due = i == 6 and now + 86400 or now - 10 + i,
      }
    end
    data.practice = {}
    for i = 1, 6 do
      data.practice[questions[i].id] = {
        attempts = 1,
        correct = i == 5 and 1 or 0,
        consecutive_days = i == 5 and 1 or 0,
        due = i == 6 and '9999-01-01' or '2000-01-01',
        last_answer = now - 10 + i,
      }
    end
  end), 'Seed review fixture')

  local plan = queue.plan(assert(state.get()), now)
  eq({ plan.due_cards, plan.due_mistakes }, { 5, 4 }, 'Count due cards and due mistakes only')
  eq(plan.cards, { 'card-1', 'card-2', 'card-3' }, 'Review caps cards and starts with the oldest due card')
  eq(vim.tbl_map(function(question) return question.id end, plan.mistakes), { questions[4].id, questions[3].id },
    'Review prioritizes the most recent due mistakes')

  local expected = {}
  for _, question in ipairs(plan.mistakes) do expected[question.prompt] = question.answer end
  local function prompt_text(prompt)
    return vim.trim((prompt:gsub('^%[%d+/%d+%] ', '')))
  end
  local function answer_for(prompt)
    return assert(expected[prompt_text(prompt)], 'Unexpected practice prompt ' .. prompt)
  end
  local completed, recap
  vim.ui.select = function(items, opts, callback)
    if vim.tbl_contains(items, 'Reveal') then
      choose(items, callback, 'Reveal')
    elseif vim.tbl_contains(items, 'Good') then
      choose(items, callback, 'Good')
    elseif vim.tbl_contains(items, 'Finish') then
      recap = opts.prompt
      choose(items, callback, 'Finish')
      completed = true
    else
      choose(items, callback, answer_for(opts.prompt))
    end
  end
  vim.ui.input = function(opts, callback)
    callback(answer_for(opts.prompt))
  end

  vim.cmd('Japanese')
  eq(vim.bo.filetype, 'jp_dashboard', 'Open the real dashboard')
  assert(body():find('5 due cards, 4 due mistakes', 1, true), 'The dashboard shows the full due counts')
  eq(vim.fn.maparg('S', 'n'):lower(), '<cmd>japanesestudyqueue<cr>', 'Dashboard action opens the queue')
  eq(vim.fn.maparg('s', 'n'):lower(), '<cmd>jpsearch<cr>', 'Dashboard still offers note search')
  vim.api.nvim_feedkeys('S', 'mx', false)
  assert(vim.wait(10000, function() return completed end), 'Dashboard queue reaches its stopping point')
  assert(recap:find('3 flashcards reviewed', 1, true) and recap:find('2 mistake exercises answered', 1, true),
    'The summary shows the number of completed reviews')
  assert(vim.wait(5000, function() return body():find('2 due cards, 2 due mistakes', 1, true) end),
    'The dashboard refreshes its due counts after the queue')

  local saved = assert(state.get())
  eq(vim.tbl_map(function(review) return review.card end, saved.reviews), plan.cards,
    'The normal review history records only the selected flashcards')
  for i = 1, 4 do
    eq(saved.practice[questions[i].id].attempts, i >= 3 and 2 or 1, 'The queue saves only the planned exercises')
    eq(saved.practice[questions[i].id].correct, i >= 3 and 1 or 0, 'The normal grader records the correct answers')
  end
  eq(saved.lesson.step, 2, 'Finishing review preserves the pending lesson')

  local ratings = 0
  vim.ui.select = function(items, _, callback)
    if vim.tbl_contains(items, 'Reveal') then
      choose(items, callback, 'Reveal')
    else
      assert(vim.tbl_contains(items, 'Good'), 'Cancelling during review must leave practice untouched')
      ratings = ratings + 1
      if ratings == 1 then choose(items, callback, 'Good') else callback(nil) end
    end
  end
  vim.cmd('JapaneseStudyQueue')
  assert(vim.wait(10000, saw_stop), 'Escape stops the command-driven review')
  saved = assert(state.get())
  eq(#saved.reviews, 4, 'A rating saved before Escape persists')
  eq(saved.cards['card-5'].review_count, nil, 'Escape at the rating prompt leaves the current card due')
  eq(saved.practice[questions[2].id].attempts, 1, 'Escape skips the remaining exercises')
  eq(saved.lesson.step, 2, 'Escape leaves the lesson checkpoint intact')
  for _, command in ipairs({ 'JapaneseDaily', 'JapaneseReview', 'JapaneseMistakes' }) do
    eq(vim.fn.exists(':' .. command), 2, 'Standalone command remains available')
  end

  assert(state.update(function(data) data.cards['card-5'].due = now + 86400 end),
    'Prepare a mistakes-only queue')
  notices = {}
  local function cancel_practice(opts, callback)
    eq(prompt_text(opts.prompt), questions[2].prompt, 'The remaining queue starts with its latest mistake')
    callback(nil)
  end
  vim.ui.input = cancel_practice
  vim.ui.select = function(_, opts, callback) cancel_practice(opts, callback) end
  vim.cmd('JapaneseStudyQueue')
  assert(vim.wait(10000, saw_stop), 'Escape also stops a practice prompt')
  eq(state.get().practice[questions[2].id].attempts, 1, 'Escape at a practice prompt records no attempt')

  assert(state.update(function(data)
    for _, record in pairs(data.practice) do record.due = '9999-01-01' end
  end), 'Prepare an empty review queue after restart')
  local child = system({ vim.v.progpath, '--headless', '-u', 'NONE', '-i', 'NONE', '-n', '-l', script }, {
    cwd = repo,
    env = { NVIM_JP_QUEUE_TEST_RESTART = fixture },
    text = true,
  }):wait(20000)
  assert(child.code == 0, (child.stdout or '') .. (child.stderr or ''))
end

local ok, err = xpcall(run, debug.traceback)
if not restart then vim.fn.delete(fixture, 'rf') end
if not ok then error(err, 0) end
if not restart then print('PASS: Japanese dashboard queue, saved reviews, cancellation, and lesson resume after restart') end
