local M = {}
local cards = require('jp.flashcards')
local daily = require('jp.daily')
local practice = require('jp.practice')
local state = require('jp.study_state')

local running = false

local function refresh_dashboard()
  if vim.bo.filetype == 'jp_dashboard' then require('jp.dashboard').show() end
end

function M.plan(data, now)
  now = now or os.time()
  local due_cards = cards.due_cards(data, now)
  local mistakes = practice.queue(data, daily.questions(), true, now)
  local last_answer = {}
  for _, question in ipairs(mistakes) do
    last_answer[question.id] = practice.history(data, question).last_answer or 0
  end
  table.sort(mistakes, function(a, b)
    if last_answer[a.id] ~= last_answer[b.id] then
      return last_answer[a.id] > last_answer[b.id]
    end
    return a.id < b.id
  end)
  return {
    cards = vim.list_slice(due_cards, 1, 3),
    mistakes = vim.list_slice(mistakes, 1, 2),
    due_cards = #due_cards,
    due_mistakes = #mistakes,
  }
end

function M.start()
  if running then
    return vim.notify('The daily study queue is already open.', vim.log.levels.INFO)
  end
  local data = state.get()
  if not data then return end
  local plan = M.plan(data)
  local items = {}
  for _, id in ipairs(plan.cards) do items[#items + 1] = { card = id } end
  for _, question in ipairs(plan.mistakes) do items[#items + 1] = { question = question } end
  running = true

  local reviewed, practiced = 0, 0
  local function results()
    return ('%d flashcards reviewed · %d mistake exercises answered'):format(reviewed, practiced)
  end

  local function stop(reason)
    running = false
    if reason ~= 'save_failed' then refresh_dashboard() end
    local message = reason == 'save_failed' and 'Daily study stopped after a state error. ' or 'Daily study stopped. '
    vim.notify(message .. results())
  end

  local function finish()
    local latest = state.get()
    if not latest then return stop('save_failed') end
    refresh_dashboard()
    local recap = results()
    local remaining = M.plan(latest)
    if remaining.due_cards > 0 or remaining.due_mistakes > 0 then
      recap = ('%s · Still due %d cards and %d mistakes'):format(recap, remaining.due_cards, remaining.due_mistakes)
    elseif #items == 0 then
      recap = 'No flashcards or mistake exercises are due.'
    end
    if latest.lesson.completed then
      running = false
      return vim.notify(recap .. ' · Beginner lesson complete.')
    end
    local lesson = require('jp.lesson')
    local next_step = lesson.describe(latest.lesson)
    vim.ui.select({ 'Continue lesson', 'Finish' }, {
      prompt = recap,
      format_item = function(choice)
        if choice == 'Continue lesson' then
          return ('%s · Step %d/%d · %s'):format(choice, next_step.step, next_step.total_steps, next_step.title)
        end
        return choice
      end,
    }, function(choice)
      running = false
      if choice == 'Continue lesson' then
        local current = state.get()
        if current and not current.lesson.completed then lesson.start() end
      end
    end)
  end

  local function step(index)
    local item = items[index]
    if not item then return finish() end
    local prefix = ('[%d/%d] '):format(index, #items)
    local function advance()
      vim.schedule(function() step(index + 1) end)
    end
    local function completed()
      if item.card then
        reviewed = reviewed + 1
      else
        practiced = practiced + 1
      end
      advance()
    end
    if item.card then
      cards.review_card(item.card, completed, function(reason)
        if reason == 'unavailable' then advance() else stop(reason) end
      end, prefix)
    else
      local latest = state.get()
      if not latest then return stop('save_failed') end
      local eligible = practice.queue(latest, { item.question }, true)
      if #eligible == 0 then return advance() end
      practice.ask(item.question, completed, stop, prefix)
    end
  end
  step(1)
end

return M
