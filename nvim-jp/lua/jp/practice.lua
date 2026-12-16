local M = {}
local state = require('jp.study_state')

local function day(at, offset)
  local date = os.date('*t', at)
  date.day = date.day + (offset or 0)
  date.hour, date.min, date.sec, date.isdst = 12, 0, 0, nil
  return os.date('%Y-%m-%d', os.time(date))
end

function M.history(data, question)
  local saved = data.practice and data.practice[question.id]
  if saved then return saved end
  local old = question.legacy_title and data.grammar and data.grammar[question.legacy_title]
  return {
    attempts = tonumber(old and old.attempts) or 0,
    correct = tonumber(old and old.correct) or 0,
    consecutive_days = 0,
  }
end

function M.record(question, correct, now)
  now = now or os.time()
  local date = day(now)
  return state.update(function(data)
    local history = M.history(data, question)
    history.attempts = history.attempts + 1
    if correct then
      history.correct = history.correct + 1
      if not history.last_success_day or date > history.last_success_day then
        history.consecutive_days = history.consecutive_days + 1
        history.last_success_day = date
      end
      local offset = ({ 1, 3 })[history.consecutive_days] or 7
      history.due = day(now, offset)
    else
      history.consecutive_days = 0
      history.last_success_day = nil
      history.due = date
    end
    history.last_answer = now
    data.practice = data.practice or {}
    data.practice[question.id] = history
    data.daily = data.daily or {}
    local totals = data.daily[date] or { seconds = 0, answers = 0 }
    totals.practice_answers = (totals.practice_answers or 0) + 1
    data.daily[date] = totals
  end)
end

function M.summary(data, questions)
  local result = { passed = 0, mastered = 0, total = #questions }
  for _, question in ipairs(questions) do
    local history = M.history(data, question)
    if history.correct > 0 then result.passed = result.passed + 1 end
    if history.consecutive_days >= 3 then result.mastered = result.mastered + 1 end
  end
  return result
end

function M.queue(data, questions, mistakes_only, now)
  local date = day(now or os.time())
  local due = {}
  for _, question in ipairs(questions) do
    local history = M.history(data, question)
    local misses = history.attempts - history.correct
    if history.attempts > 0 and (history.due or date) <= date
      and (not mistakes_only or (misses > 0 and history.consecutive_days < 3)) then
      due[#due + 1] = {
        question = question, due = history.due or date, misses = misses, last_answer = history.last_answer or 0,
      }
    end
  end
  table.sort(due, function(a, b)
    if a.due ~= b.due then return a.due < b.due end
    if a.misses ~= b.misses then return a.misses > b.misses end
    if a.last_answer ~= b.last_answer then return a.last_answer < b.last_answer end
    return a.question.id < b.question.id
  end)
  return vim.tbl_map(function(item) return item.question end, due)
end

function M.next(data, questions)
  return M.queue(data, questions)[1] or vim.iter(questions):find(function(question)
    return M.history(data, question).correct == 0
  end) or questions[1]
end

local function normalized(text)
  return vim.fn.tolower(vim.trim(text)):gsub('[.!?]+$', ''):gsub('。$', '')
end

function M.ask(question, completed, cancelled, prefix)
  local prompt = (prefix or '') .. question.prompt
  local function answer(correct)
    local saved = M.record(question, correct)
    if saved then
      vim.notify((correct and 'Richtig. ' or 'Lösung: ' .. question.answer .. '. ') .. question.explanation)
      if completed then completed(saved) end
    elseif cancelled then
      cancelled('save_failed')
    end
  end
  if question.distractors then
    local choices = vim.deepcopy(question.distractors)
    table.insert(choices, math.random(#choices + 1), question.answer)
    return vim.ui.select(choices, { prompt = prompt }, function(choice)
      if choice then
        answer(choice == question.answer)
      elseif cancelled then
        cancelled()
      end
    end)
  end
  vim.ui.input({ prompt = prompt .. ' ' }, function(input)
    if not input or vim.trim(input) == '' then
      if cancelled then cancelled() end
      return
    end
    local value = normalized(input)
    local expected = { normalized(question.answer) }
    for _, alias in ipairs(question.aliases or {}) do expected[#expected + 1] = normalized(alias) end
    if question.reading then
      value = require('jp.romaji').to_hiragana(value)
      value = value:gsub('\227[\130\131][\128-\191]', function(character)
        local point = vim.fn.char2nr(character)
        return point >= 0x30a1 and point <= 0x30f6 and vim.fn.nr2char(point - 0x60) or character
      end)
    end
    answer(vim.tbl_contains(expected, value))
  end)
end

return M
