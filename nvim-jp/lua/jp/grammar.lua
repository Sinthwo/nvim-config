local M = {}
local practice = require('jp.practice')
local state = require('jp.study_state')
local units = require('jp.curriculum')
M.levels = { 'A1', 'A2', 'B1', 'B2' }

function M.questions(level)
  local questions = {}
  for _, unit in ipairs(units) do
    if not level or unit.level == level then vim.list_extend(questions, unit.questions) end
  end
  return questions
end

function M.open(level)
  local data = state.get()
  if not data then return end
  local items = vim.tbl_filter(function(unit) return not level or unit.level == level end, units)
  if #items == 0 then return vim.notify('Choose a stage from A1, A2, B1 or B2.', vim.log.levels.WARN) end
  vim.ui.select(items, {
    prompt = 'Grammatik · Thema wählen',
    format_item = function(unit)
      local progress = practice.summary(data, unit.questions)
      return ('%s  [%d/%d richtig gelöst]'):format(unit.title, progress.passed, progress.total)
    end,
  }, function(unit)
    if not unit then return end
    vim.cmd('botright new')
    local buf = vim.api.nvim_get_current_buf()
    vim.bo[buf].buftype = 'nofile'
    vim.bo[buf].bufhidden = 'wipe'
    vim.bo[buf].swapfile = false
    vim.wo.wrap = true
    vim.wo.linebreak = true
    local function render(snapshot)
      if not vim.api.nvim_buf_is_valid(buf) then return end
      local stats = practice.summary(snapshot, unit.questions)
      local lines = vim.list_extend({ unit.title, '' }, unit.notes)
      vim.list_extend(lines, {
        '',
        ('Gelöst: %d/%d  ·  Gefestigt: %d/%d'):format(stats.passed, stats.total, stats.mastered, stats.total),
        'e  Nächste Übung  ·  n  Übung wählen  ·  f  Lernkarten hinzufügen  ·  q  Schließen',
      })
      vim.bo[buf].modifiable = true
      vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
      vim.bo[buf].modifiable = false
    end
    render(data)
    local function map(key, action)
      vim.keymap.set('n', key, action, { buffer = buf, silent = true })
    end
    map('e', function()
      local fresh = state.get()
      if fresh then practice.ask(practice.next(fresh, unit.questions), render) end
    end)
    map('n', function()
      vim.ui.select(unit.questions, { prompt = 'Übung wählen', format_item = function(question) return question.prompt end },
        function(question) if question then practice.ask(question, render) end end)
    end)
    map('f', function()
      local cards = {}
      for _, question in ipairs(unit.questions) do
        cards[#cards + 1] = { question.prompt, question.answer .. ' · ' .. question.explanation, 'Grammar' }
      end
      require('jp.flashcards').add_many(cards)
    end)
    map('q', '<cmd>close<CR>')
  end)
end

return M
