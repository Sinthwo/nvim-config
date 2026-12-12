local M = {}
local practice = require('jp.practice')
local state = require('jp.study_state')
local grammar = require('jp.grammar')
local kanji = require('jp.kanji_practice')
local cards = require('jp.flashcards')

function M.questions()
  return vim.list_extend(vim.list_extend(grammar.questions(), kanji.questions()), require('jp.study_vocabulary').questions())
end

function M.review(mistakes_only)
  local data = state.get()
  if not data then return end
  local queue = practice.queue(data, M.questions(), mistakes_only)
  if #queue == 0 then
    return vim.notify(mistakes_only and 'Keine fälligen Fehlerübungen.' or 'Keine fälligen Übungen.')
  end
  local function step(index)
    if not queue[index] then return vim.notify('Wiederholung abgeschlossen.') end
    practice.ask(queue[index], function()
      if queue[index + 1] then
        vim.ui.select({ 'Weiter', 'Beenden' }, { prompt = ('Wiederholung %d/%d'):format(index, #queue) },
          function(choice) if choice == 'Weiter' then vim.schedule(function() step(index + 1) end) end end)
      else
        vim.notify('Wiederholung abgeschlossen.')
      end
    end)
  end
  step(1)
end

function M.open()
  local data = state.get()
  if not data then return end
  local questions = M.questions()
  local next_stage
  for _, stage in ipairs(grammar.levels) do
    local result = practice.summary(data, grammar.questions(stage))
    if result.passed < result.total then
      next_stage = stage
      break
    end
  end
  local actions = {
    { ('Fällige Lernkarten · %d'):format(cards.summary(data, os.time()).due), cards.review },
    { ('Fällige Übungen · Grammatik, Kanji und Wortschatz · %d'):format(#practice.queue(data, questions)), M.review },
    { ('Fällige Übungen aus früheren Fehlern · %d'):format(#practice.queue(data, questions, true)),
      function() M.review(true) end },
    { next_stage and ('Grammatik fortsetzen · ' .. next_stage) or 'Grammatikthemen ansehen',
      function() grammar.open(next_stage) end },
    { 'Kanji nach Thema üben', kanji.open },
    { 'Wortschatz nach Thema üben', require('jp.study_vocabulary').open },
  }
  vim.ui.select(actions, { prompt = 'Japanisch · Tagesplan', format_item = function(action) return action[1] end },
    function(action) if action then action[2]() end end)
end

return M
