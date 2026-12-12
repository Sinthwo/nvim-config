local M = {}
local settings = require('jp.settings')

local function message(value, level)
  vim.notify(value, level or vim.log.levels.INFO, { title = 'Japanese Anki' })
end

local function escape(value)
  return tostring(value or ''):gsub('&', '&amp;'):gsub('<', '&lt;'):gsub('>', '&gt;')
    :gsub('"', '&quot;'):gsub("'", '&#39;'):gsub('\n', '<br>')
end

local function resume(thread, ...)
  local ok, err = coroutine.resume(thread, ...)
  if not ok then message(tostring(err), vim.log.levels.ERROR) end
end

local function await(start)
  local thread = coroutine.running()
  start(vim.schedule_wrap(function(...) resume(thread, ...) end))
  return coroutine.yield()
end

local function pick(items, prompt)
  return await(function(done) vim.ui.select(items, { prompt = prompt }, done) end)
end

local function input(prompt, default)
  return await(function(done) vim.ui.input({ prompt = prompt, default = default or '' }, done) end)
end

local function send(action, params)
  local configured_port = vim.g.jp_anki_port
  local port = tonumber(configured_port) or 8765
  if (configured_port ~= nil and tonumber(configured_port) == nil) or port % 1 ~= 0 or port < 1 or port > 65535 then
    return nil, 'Invalid jp_anki_port. Choose a local port from 1 to 65535.'
  end
  local exe = vim.fn.exepath('curl.exe')
  if exe == '' then exe = vim.fn.exepath('curl') end
  if exe == '' then return nil, 'curl is not on PATH.' end
  local command = {
    exe, '--silent', '--show-error', '--max-time', '6', '--noproxy', '*',
    '--header', 'Content-Type: application/json', '--data-binary', '@-', ('http://127.0.0.1:%d'):format(port),
  }
  local payload = vim.json.encode({ action = action, version = 6, params = params or vim.empty_dict() })
  local result, launch_error = await(function(done)
    local ok, err = pcall(vim.system, command, { text = true, stdin = payload, timeout = 8000 }, done)
    if not ok then done(nil, tostring(err)) end
  end)
  if launch_error then return nil, launch_error end
  if not result or result.code ~= 0 then
    return nil, 'AnkiConnect inaccessible or timed out. ' .. (result and (result.stderr or '') or '')
  end
  local decoded, response = pcall(vim.json.decode, result.stdout or '', { luanil = { object = true } })
  if not decoded or type(response) ~= 'table' then return nil, 'Invalid AnkiConnect response.' end
  if response.error then return nil, tostring(response.error) end
  return response.result
end

local function endpoint_version()
  local version, err = send('version')
  if type(version) ~= 'number' or version < 6 then
    return nil, 'AnkiConnect API 6 unavailable. ' .. tostring(err or version)
  end
  return version
end

local function mapping(s)
  local decks, deck_err = send('deckNames')
  if not decks then return nil, deck_err end
  local models, model_err = send('modelNames')
  if not models then return nil, model_err end
  if not vim.tbl_contains(decks, s.anki.deck) or not vim.tbl_contains(models, s.anki.model) then
    return nil, 'Deck or note type changed. Run :JPAnkiSetup.'
  end
  local fields, field_err = send('modelFieldNames', { modelName = s.anki.model })
  if not fields then return nil, field_err end
  if not vim.tbl_contains(fields, s.anki.front_field) or not vim.tbl_contains(fields, s.anki.back_field)
    or s.anki.front_field == s.anki.back_field then
    return nil, 'Field mapping changed. Run :JPAnkiSetup.'
  end
  return true
end

function M.setup()
  resume(coroutine.create(function()
    local version, err = endpoint_version()
    if not version then return message(err, vim.log.levels.WARN) end
    local decks, deck_err = send('deckNames')
    if not decks or #decks == 0 then return message(deck_err or 'Create a deck in Anki first.', vim.log.levels.WARN) end
    local deck = pick(decks, 'Choose an existing Anki deck')
    if not deck then return end
    local models, model_err = send('modelNames')
    if not models or #models == 0 then return message(model_err or 'Create an Anki note type first.', vim.log.levels.WARN) end
    local model = pick(models, 'Choose an existing Anki note type')
    if not model then return end
    local fields, field_err = send('modelFieldNames', { modelName = model })
    if not fields or #fields < 2 then return message(field_err or 'The note type needs two fields.', vim.log.levels.WARN) end
    local front = pick(fields, 'Map Japanese front to field')
    if not front then return end
    local back = pick(vim.tbl_filter(function(field) return field ~= front end, fields), 'Map meaning/reading to field')
    if not back then return end
    local preview = ('%s · %s · %s → %s'):format(deck, model, front, back)
    if pick({ 'Cancel', 'Enable with this mapping' }, preview) ~= 'Enable with this mapping' then return end
    local s = settings.load()
    s.anki = { enabled = true, deck = deck, model = model, front_field = front, back_field = back }
    if settings.save(s) then message('Anki mapping enabled. Review and confirm each note before adding it.') end
  end))
end

local function configured()
  local s = settings.load()
  if not s.anki.enabled then return message('Anki disabled. Run :JPAnkiSetup first.', vim.log.levels.WARN) end
  local valid, err = mapping(s)
  if not valid then return message(err, vim.log.levels.WARN) end
  return s
end

local function submit(s, category, front, back)
  local note = {
    deckName = s.anki.deck, modelName = s.anki.model,
    fields = { [s.anki.front_field] = escape(front), [s.anki.back_field] = escape(back) },
    tags = { 'nvim_japanese', category:lower() },
  }
  message(table.concat({
    'Review one Anki note', s.anki.deck .. ' · ' .. s.anki.model,
    s.anki.front_field .. ' · ' .. front, s.anki.back_field .. ' · ' .. back,
  }, '\n'))
  if pick({ 'Cancel - create nothing', 'CONFIRM - add ONE note' }, 'Review the note in the notification')
    ~= 'CONFIRM - add ONE note' then return end
  local possible, precheck = send('canAddNotes', { notes = { note } })
  if not possible then return message(tostring(precheck), vim.log.levels.WARN) end
  if possible[1] ~= true then return message('Anki rejected this note. Check for a duplicate or invalid fields.', vim.log.levels.WARN) end
  local id, err = send('addNote', { note = note })
  if id then
    message('Created one Anki note (ID ' .. tostring(id) .. ').')
  else
    message('Check Anki before retrying. ' .. tostring(err or 'No note ID was returned.'), vim.log.levels.ERROR)
  end
end

function M.prepare(selected)
  resume(coroutine.create(function()
    local s = configured()
    if not s then return end
    local category = pick({ 'Vocabulary', 'Kanji', 'Sentence', 'Grammar', 'Hiragana', 'Katakana' }, 'Card category')
    if not category then return end
    local front = input('Japanese front: ', selected)
    if not front or vim.trim(front) == '' then return end
    local meaning = input('Meaning: ')
    if not meaning or vim.trim(meaning) == '' then return end
    local reading = input('Reading (optional): ')
    if reading == nil then return end
    local example = input('Example/source (optional): ')
    if example == nil then return end
    local back = meaning .. (reading ~= '' and '\nReading: ' .. reading or '')
      .. (example ~= '' and '\nExample/source: ' .. example or '')
    submit(s, category, front, back)
  end))
end

function M.from_cards()
  local data = require('jp.study_state').get()
  if not data then return end
  local cards = vim.tbl_values(data.cards)
  if #cards == 0 then return message('Your local flashcard library is empty.') end
  table.sort(cards, function(a, b) return a.front < b.front end)
  vim.ui.select(cards, {
    prompt = 'Select a local card for Anki',
    format_item = function(card) return card.kind .. ' · ' .. card.front end,
  }, function(card)
    if not card then return end
    resume(coroutine.create(function()
      local s = configured()
      if s then submit(s, card.kind, card.front, card.back) end
    end))
  end)
end

function M.check()
  resume(coroutine.create(function()
    local version, err = endpoint_version()
    if not version then return message(err, vim.log.levels.WARN) end
    local s = settings.load()
    if not s.anki.enabled then return message('AnkiConnect API ' .. version .. ' responds. Run :JPAnkiSetup to choose a mapping.') end
    local valid, problem = mapping(s)
    if not valid then return message(problem, vim.log.levels.WARN) end
    message('AnkiConnect API ' .. version .. ' responds and the selected deck and fields are available.')
  end))
end

function M.status()
  local s = settings.load()
  message(s.anki.enabled and ('Enabled for deck: ' .. s.anki.deck .. ', type: ' .. s.anki.model) or 'Disabled. Run :JPAnkiSetup')
end

M._escape = escape
return M
