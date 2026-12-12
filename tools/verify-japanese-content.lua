-- Offline content integrity and Kana ambiguity checks.
-- Run: nvim --headless -u NONE -i NONE -n -l tools/verify-japanese-content.lua
package.path = './nvim-jp/lua/?.lua;' .. package.path
local lessons = require('jp.lessons')
local curriculum = require('jp.curriculum')
local checks = 0
local function check(ok, message)
  assert(ok, message)
  checks = checks + 1
end

local ids = {}
for _, unit in ipairs(curriculum) do
  check(type(unit.title) == 'string' and unit.title ~= '', 'Unit needs a title')
  check(#unit.notes > 0 and #unit.questions > 0, unit.id .. ' needs notes and questions')
  for _, question in ipairs(unit.questions) do
    check(not ids[question.id], 'Duplicate curriculum question: ' .. question.id)
    ids[question.id] = true
    check(question.prompt ~= '' and question.answer ~= '' and question.explanation ~= '', question.id .. ' incomplete')
    local choices = { [question.answer] = true }
    for _, distractor in ipairs(question.distractors) do
      check(distractor ~= '' and not choices[distractor], question.id .. ' has duplicate or blank choice')
      choices[distractor] = true
    end
  end
end

local steps = {}
for _, step in ipairs(lessons.steps) do
  check(type(step.id) == 'string' and not steps[step.id], 'Missing or duplicate lesson step ID')
  steps[step.id] = true
  check(type(step.title) == 'string' and step.title ~= '', step.id .. ' needs a title')
  if step.type == 'choice' then
    local correct, labels = 0, {}
    for _, option in ipairs(step.options) do
      check(type(option.label) == 'string' and not labels[option.label], step.id .. ' duplicate or missing option')
      labels[option.label] = true
      if option.correct then correct = correct + 1 end
    end
    check(correct == 1, step.id .. ' needs one correct choice')
  elseif step.type == 'dialogue' then
    check(step.nodes[step.start_node] ~= nil, step.id .. ' has no start node')
    for name, node in pairs(step.nodes) do
      local correct = 0
      for _, option in ipairs(node.options) do
        if option.correct then correct = correct + 1 end
        check(not option.next_node or step.nodes[option.next_node] ~= nil,
          step.id .. '/' .. name .. ' has a missing destination')
      end
      check(correct > 0, step.id .. '/' .. name .. ' has no correct response')
    end
  end
end

-- じ/ぢ and ず/づ have the same modern pronunciation. A romaji-only
-- prompt cannot distinguish them; either kana must be accepted via IME.
for _, script in ipairs({ 'hiragana', 'katakana' }) do
  local items = lessons.build_kana_drill({ pool = 'voiced', script = script,
    direction = 'romaji_to_kana', count = 25, seed = 42 })
  local ambiguous = 0
  for _, item in ipairs(items) do
    if item.romaji == 'ji' or item.romaji == 'zu' then
      ambiguous = ambiguous + 1
      check(#item.equivalent_symbols == 2, script .. ' ' .. item.romaji .. ' needs both spellings')
      for _, symbol in ipairs(item.equivalent_symbols) do
        check(lessons.grade_kana(item, symbol).correct, item.romaji .. ' rejected ' .. symbol)
      end
      check(not lessons.grade_kana(item, 'ああ').correct, 'Unrelated kana must not pass')
    end
  end
  check(ambiguous == 4, script .. ' should include both ji and zu spellings')
end
print(('PASS: %d Japanese content and Kana grading checks'):format(checks))
