local state = require('jp.study_state')
local M = {}
local ratings = { 'Again', 'Hard', 'Good', 'Easy' }
local qualities = { 2, 3, 4, 5 }
local kinds = { 'Vocabulary', 'Kanji', 'Grammar', 'Sentence' }
local day = 86400

-- SM-2 intervals and ease, with a four-button quality scale and a ten-minute
-- lapse delay. See https://www.super-memory.com/english/ol/sm2.htm
function M.schedule(card, rating, now)
  local quality = assert(qualities[rating], 'Invalid review rating')
  local next_card = vim.deepcopy(card)
  if quality < 3 then
    next_card.repetitions = 0
    next_card.interval = 0
    next_card.due = now + 600
    next_card.lapses = (card.lapses or 0) + 1
  else
    next_card.ease = math.max(1.3, (card.ease or 2.5) + 0.1 - (5 - quality) * (0.08 + (5 - quality) * 0.02))
    next_card.repetitions = (card.repetitions or 0) + 1
    if next_card.repetitions == 1 then
      next_card.interval = 1
    elseif next_card.repetitions == 2 then
      next_card.interval = 6
    else
      next_card.interval = math.min(36500, math.ceil(card.interval * next_card.ease))
    end
    next_card.due = now + next_card.interval * day
  end
  next_card.last_review = now
  next_card.review_count = (card.review_count or 0) + 1
  return next_card
end

local function clean(text)
  return vim.trim((text or ''):gsub('%s+', ' '))
end

local function insert(data, front, back, kind)
  local id = vim.fn.sha256(vim.json.encode({ kind, front, back }))
  if data.cards[id] then return false end
  data.cards[id] = { front = front, back = back, kind = kind, due = 0, ease = 2.5 }
  return true
end

function M.add(front, back, kind, reverse)
  front, back = clean(front), clean(back)
  if front == '' or back == '' or not vim.tbl_contains(kinds, kind) then return end
  local count = 0
  local saved = state.update(function(data)
    if insert(data, front, back, kind) then count = count + 1 end
    if reverse and insert(data, back, front, kind) then count = count + 1 end
    return count > 0
  end)
  if saved then
    vim.notify(('Added %d Japanese flashcard(s).'):format(count))
  elseif count == 0 then
    local data = state.status()
    local key = vim.fn.sha256(vim.json.encode({ kind, front, back }))
    if data and data.cards[key] then vim.notify('This flashcard already exists.') end
  end
  return saved
end

function M.prompt_add(front, back)
  vim.ui.select(kinds, { prompt = 'Flashcard category' }, function(kind)
    if not kind then return end
    vim.ui.input({ prompt = 'Front: ', default = front or '' }, function(question)
      if clean(question) == '' then return end
      vim.ui.input({ prompt = 'Back: ', default = back or '' }, function(answer)
        if clean(answer) == '' then return end
        vim.ui.select({ 'Front → Back', 'Both directions' }, { prompt = 'Create flashcard' }, function(direction)
          if direction then M.add(question, answer, kind, direction == 'Both directions') end
        end)
      end)
    end)
  end)
end

function M.add_many(entries)
  local count = 0
  local saved = state.update(function(data)
    for _, entry in ipairs(entries) do
      local front, back, kind = clean(entry[1]), clean(entry[2]), entry[3]
      if front ~= '' and back ~= '' and vim.tbl_contains(kinds, kind) and insert(data, front, back, kind) then
        count = count + 1
      end
    end
  end)
  if saved then
    vim.notify(count == 0 and 'Diese Lernkarten sind schon in deiner Sammlung.'
      or ('%d Lernkarten hinzugefügt.'):format(count))
  end
  return saved, count
end

function M.summary(data, now)
  local result = { total = 0, due = 0, retained = 0, reviews = 0, successes = 0 }
  for _, card in pairs(data.cards) do
    result.total = result.total + 1
    if card.due <= now then result.due = result.due + 1 end
    if (card.repetitions or 0) >= 3 and (card.interval or 0) >= 7 then
      result.retained = result.retained + 1
    end
  end
  for _, entry in ipairs(data.reviews) do
    result.reviews = result.reviews + 1
    if entry.rating >= 2 then result.successes = result.successes + 1 end
  end
  return result
end

function M.rate(id, rating, now, previous_review_count)
  return state.update(function(data)
    local card = data.cards[id]
    if not card or (card.review_count or 0) ~= previous_review_count then
      return false, 'This card changed in another session. Reopen the review queue.'
    end
    data.cards[id] = M.schedule(card, rating, now)
    table.insert(data.reviews, { card = id, rating = rating, at = now })
  end)
end

function M.due_cards(data, now, kind)
  local due = {}
  for id, card in pairs(data.cards) do
    if card.due <= now and (not kind or kind == card.kind) then due[#due + 1] = id end
  end
  table.sort(due, function(a, b)
    if data.cards[a].due == data.cards[b].due then return a < b end
    return data.cards[a].due < data.cards[b].due
  end)
  return due
end

function M.review_card(id, completed, cancelled, prefix)
  local data = state.get()
  if not data then
    if cancelled then cancelled('save_failed') end
    return
  end
  local card = data.cards[id]
  if not card or card.due > os.time() then
    if cancelled then cancelled('unavailable') end
    return
  end

  vim.ui.select({ 'Reveal', 'Stop' }, { prompt = (prefix or '') .. card.front }, function(action)
    if action ~= 'Reveal' then
      if cancelled then cancelled() end
      return
    end
    vim.ui.select(ratings, { prompt = card.front .. '  →  ' .. card.back }, function(_, rating)
      if not rating then
        if cancelled then cancelled() end
        return
      end
      local saved = M.rate(id, rating, os.time(), card.review_count or 0)
      if saved then
        if completed then completed(saved) end
      elseif cancelled then
        cancelled('save_failed')
      end
    end)
  end)
end

local function review_cards(due)
  if #due == 0 then return vim.notify('No Japanese flashcards due.') end
  local function show(index)
    local id = due[index]
    if not id then return vim.notify('Japanese flashcard review complete.') end
    M.review_card(id, function()
      vim.schedule(function() show(index + 1) end)
    end, function(reason)
      if reason == 'unavailable' then
        vim.notify('This flashcard is no longer due. Reopen the review queue.', vim.log.levels.WARN)
      end
    end, ('[%d/%d] '):format(index, #due))
  end
  show(1)
end

function M.review(kind)
  if kind and not vim.tbl_contains(kinds, kind) then
    return vim.notify('Choose Vocabulary, Kanji, Grammar or Sentence.', vim.log.levels.WARN)
  end
  local data = state.get()
  if data then review_cards(M.due_cards(data, os.time(), kind)) end
end

function M.difficult(data)
  local result = {}
  for id, card in pairs(data.cards) do
    if (card.lapses or 0) > 0 then
      result[#result + 1] = { id = id, card = card }
    end
  end
  table.sort(result, function(a, b)
    if a.card.lapses ~= b.card.lapses then return a.card.lapses > b.card.lapses end
    if a.card.due ~= b.card.due then return a.card.due < b.card.due end
    return a.id < b.id
  end)
  return result
end

function M.browse_difficult()
  local data = state.get()
  if not data then return end
  local entries = M.difficult(data)
  if #entries == 0 then return vim.notify('Bisher keine Lernkarte mit „Again“ bewertet.') end
  local now = os.time()
  vim.ui.select(entries, {
    prompt = 'Schwierige Lernkarten',
    format_item = function(entry)
      local card = entry.card
      local due = card.due <= now and 'fällig' or ('ab ' .. os.date('%Y-%m-%d', card.due))
      return ('%s · %s · %d× Again · %s'):format(card.front, card.kind, card.lapses, due)
    end,
  }, function(entry)
    if not entry then return end
    if entry.card.due <= now then return review_cards({ entry.id }) end
    vim.notify(entry.card.front .. '  →  ' .. entry.card.back)
  end)
end

local starter = {
  { 'こんにちは', 'Guten Tag / Hallo', 'Vocabulary' },
  { '初めまして（はじめまして）', 'Freut mich, Sie kennenzulernen.', 'Vocabulary' },
  { '日', 'ひ・にち — Tag / Sonne', 'Kanji' },
  { 'Topic particle は', 'Read わ when used as the topic particle.', 'Grammar' },
  { '私は学生です。', 'Ich bin Student/in.（わたしは がくせいです。）', 'Sentence' },
}

function M.menu()
  vim.ui.select({ 'Review due cards', 'Create a card', 'Add beginner cards', 'Review by category', 'Difficult cards' },
    { prompt = 'Japanese flashcards' }, function(choice)
    if choice == 'Review due cards' then M.review() end
    if choice == 'Create a card' then M.prompt_add() end
    if choice == 'Add beginner cards' then M.add_many(starter) end
    if choice == 'Difficult cards' then M.browse_difficult() end
    if choice == 'Review by category' then
      vim.ui.select(kinds, { prompt = 'Review category' }, function(kind) if kind then M.review(kind) end end)
    end
  end)
end

local function file_prompt(path, prompt, handler)
  local function choose(input)
    if input and vim.trim(input) ~= '' then handler(vim.fn.fnamemodify(input, ':p')) end
  end
  if path == '' then vim.ui.input({ prompt = prompt, completion = 'file' }, choose) else choose(path) end
end

local function esc_field(value)
  if value:find('"', 1, true) or value:sub(1, 1) == '#' then return '"' .. value:gsub('"', '""') .. '"' end
  return value
end

function M.export_tsv(path)
  file_prompt(path, 'New Anki UTF-8 TSV file: ', function(file)
    local data = state.get()
    if not data then return end
    local ids = vim.tbl_keys(data.cards)
    if #ids == 0 then return vim.notify('No flashcards to export.') end
    table.sort(ids)
    local rows = { '#separator:Tab', '#html:false', '#tags column:3', '#columns:Front\tBack\tTags' }
    for _, id in ipairs(ids) do
      local card = data.cards[id]
      rows[#rows + 1] = table.concat({ esc_field(card.front), esc_field(card.back), 'jp_' .. card.kind:lower() }, '\t')
    end
    local fd, open_err = vim.uv.fs_open(file, 'wx', 384)
    if not fd then return vim.notify('Could not create export: ' .. open_err, vim.log.levels.ERROR) end
    local payload = table.concat(rows, '\n') .. '\n'
    local bytes, write_err = vim.uv.fs_write(fd, payload, 0)
    local closed, close_err = vim.uv.fs_close(fd)
    if bytes ~= #payload or not closed then
      vim.uv.fs_unlink(file)
      return vim.notify('Could not write export: ' .. tostring(write_err or close_err or 'Incomplete write'), vim.log.levels.ERROR)
    end
    vim.notify(('Exported %d flashcards to %s'):format(#ids, file))
  end)
end

local function fields(line)
  local result = {}
  local start = 1
  repeat
    if line:sub(start, start) == '"' then
      local segments = {}
      local next_char = start + 1
      while true do
        local quote = line:find('"', next_char, true)
        if not quote then return nil end
        segments[#segments + 1] = line:sub(next_char, quote - 1)
        if line:sub(quote + 1, quote + 1) ~= '"' then
          local suffix = line:sub(quote + 1, quote + 1)
          if suffix ~= '' and suffix ~= '\t' then return nil end
          start = suffix == '' and #line + 2 or quote + 2
          break
        end
        segments[#segments + 1] = '"'
        next_char = quote + 2
      end
      result[#result + 1] = table.concat(segments)
    else
      local tab = line:find('\t', start, true)
      result[#result + 1] = line:sub(start, tab and tab - 1 or #line)
      start = tab and tab + 1 or #line + 2
    end
  until start > #line + 1
  return result
end

function M.import_tsv(path)
  file_prompt(path, 'Anki UTF-8 TSV file: ', function(file)
    local stat = vim.uv.fs_stat(file)
    if not stat or stat.type ~= 'file' or stat.size > 2 * 1024 * 1024 then
      return vim.notify('Choose a plain UTF-8 TSV file up to 2 MiB.', vim.log.levels.ERROR)
    end
    local ok, rows = pcall(vim.fn.readfile, file)
    if not ok then return vim.notify(tostring(rows), vim.log.levels.ERROR) end
    local records = {}
    for i, row in ipairs(rows) do
      if i == 1 then row = row:gsub('^\239\187\191', '') end
      if row:sub(1, 1) ~= '#' and vim.trim(row) ~= '' then
        local columns = fields(row)
        if not columns or #columns < 2 or columns[1] == '' or columns[2] == '' then
          return vim.notify('Expected a single-line front and back separated by a tab on row ' .. i .. '.', vim.log.levels.ERROR)
        end
        local kind = 'Vocabulary'
        for _, name in ipairs(kinds) do
          if vim.tbl_contains(vim.split(columns[3] or '', ' ', { plain = true }), 'jp_' .. name:lower()) then kind = name; break end
        end
        records[#records + 1] = { columns[1], columns[2], kind }
      end
    end
    if #records == 0 then return vim.notify('No flashcards to import.') end
    vim.ui.select({ 'Import ' .. #records .. ' cards', 'Cancel' }, { prompt = file }, function(choice)
      if not choice or choice == 'Cancel' then return end
      local count = 0
      local saved = state.update(function(data)
        for _, card in ipairs(records) do
          local front, back = clean(card[1]), clean(card[2])
          if front ~= '' and back ~= '' and insert(data, front, back, card[3]) then count = count + 1 end
        end
        return count > 0, 'No new flashcards found.'
      end)
      if saved then vim.notify(('Imported %d/%d flashcards.'):format(count, #records)) end
    end)
  end)
end

return M
