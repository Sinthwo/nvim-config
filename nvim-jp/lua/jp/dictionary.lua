local M={}
local writing = require('jp.writing')
local romaji = require('jp.romaji')
local starter = require('jp.dictionary_seed')
local uv = vim.uv
local open_cache

local function trim(text)
  return (tostring(text or ''):gsub('^%s+', ''):gsub('%s+$', ''))
end

local function normalize(text)
  -- Hiragana and full-width katakana share a codepoint offset of 0x60.
  return (vim.fn.tolower(trim(text)):gsub('\227[\130\131][\128-\191]', function(character)
    local point = vim.fn.char2nr(character)
    if point >= 0x30a1 and point <= 0x30f6 then
      return vim.fn.nr2char(point - 0x60)
    end
    return character
  end))
end

local function entry(word, reading, meaning, word_type, source)
  return {
    word = word, reading = reading, meaning = meaning, word_type = word_type, source = source,
    keys = {
      normalize(word), normalize(reading), vim.fn.tolower(romaji.convert(reading)), vim.fn.tolower(meaning),
    },
  }
end

local stock
local function starter_entries()
  if not stock then
    stock = {}
    for _, row in ipairs(starter) do
      stock[#stock + 1] = entry(row[1], row[2], row[5] .. ' / ' .. row[3], row[4], 'Bundled beginner dictionary')
    end
  end
  return stock
end

local function local_file()
  local override = vim.g.jp_dictionary_tsv
  if type(override) == 'string' and trim(override) ~= '' then
    return vim.fn.fnamemodify(override, ':p'), true
  end
  return vim.fs.joinpath(vim.fn.stdpath('data'), 'japanese', 'dictionary.tsv'), false
end

local function read_entries(path)
  local lines = vim.fn.readfile(path)
  local columns = {}
  for index, value in ipairs(vim.split((lines[1] or ''):gsub('^\239\187\191', ''), '\t', {plain = true})) do
    columns[trim(value):lower()] = index
  end
  if not columns.word or not columns.reading or not columns.meaning then
    return {}, 0, 'Expected TSV columns Word, Reading, and Meaning.'
  end
  local entries = {}
  local skipped = 0
  for index = 2, #lines do
    if trim(lines[index]) ~= '' then
      local fields = vim.split(lines[index], '\t', {plain = true})
      local function field(key) return trim(fields[columns[key]]) end
      local word, reading, meaning = field('word'), field('reading'), field('meaning')
      if word ~= '' and meaning ~= '' then
        local source = field('source')
        entries[#entries + 1] = entry(word, reading, meaning, field('word type'),
          source ~= '' and source or vim.fs.basename(path))
      else
        skipped = skipped + 1
      end
    end
  end
  return entries, skipped
end

local function local_state()
  local path, configured = local_file()
  local stat, stat_error = uv.fs_stat(path)
  if not stat then
    if stat_error and stat_error:find('ENOENT', 1, true) then stat_error = nil end
    return path, configured, false, nil, stat_error
  end
  if stat.type ~= 'file' then return path, configured, false, nil, 'Expected a regular TSV file.' end
  if stat.size > 8 * 1024 * 1024 then
    return path, configured, true, nil, 'Optional dictionary TSV exceeds 8 MiB.'
  end
  local signature = table.concat({stat.size, stat.mtime.sec, stat.mtime.nsec, stat.ino}, ':')
  return path, configured, true, signature
end

function M.status()
  local path, configured, exists, signature, stat_error = local_state()
  local cache = open_cache and open_cache.path == path and open_cache.signature == signature and open_cache
  local err = stat_error or (cache and cache.error)
  return {
    starter_entries = #starter, path = path, configured = configured, exists = exists,
    state = err and 'error' or (cache and 'loaded' or (exists and 'available' or 'missing')),
    loaded_entries = cache and #cache.entries or 0, skipped = cache and cache.skipped or 0,
    error = err or nil,
  }
end

local function local_entries()
  local path, _, exists, signature, stat_error = local_state()
  if not exists or stat_error then return {}, stat_error end
  if not open_cache or open_cache.path ~= path or open_cache.signature ~= signature then
    local ok, entries, skipped, err = pcall(read_entries, path)
    if not ok then entries, skipped, err = {}, 0, tostring(entries) end
    open_cache = {path = path, signature = signature, entries = entries, skipped = skipped, error = err}
  end
  return open_cache.entries, open_cache.error
end

local function score(keys, query, kana_query, whole_word)
  local best
  for index, key in ipairs(keys) do
    local needle = index <= 2 and kana_query or query
    if key == needle then return 1 end
    local start = key:find(needle, 1, true)
    if start then
      local rank = start == 1 and 2 or 3
      if index == 4 and key:find(whole_word) then rank = 2 end
      best = math.min(best or rank, rank)
    end
  end
  return best
end

function M.search(text)
  local query = normalize(text)
  if query == '' then return {} end
  local imported, err = local_entries()
  local kana_query = romaji.to_hiragana(query)
  local whole_word = '%f[%w]' .. vim.pesc(query) .. '%f[%W]'
  local buckets = {{}, {}, {}}
  local seen = {}
  local max_results = 50
  for _, entries in ipairs({starter_entries(), imported}) do
    for _, result in ipairs(entries) do
      local rank = score(result.keys, query, kana_query, whole_word)
      if rank and #buckets[rank] < max_results then
        local key = table.concat({result.word, result.reading, result.meaning}, '\t')
        if not seen[key] then
          seen[key] = true
          buckets[rank][#buckets[rank] + 1] = result
        end
      end
    end
  end
  local results = {}
  for _, bucket in ipairs(buckets) do
    for _, result in ipairs(bucket) do
      results[#results + 1] = {
        word = result.word, reading = result.reading, meaning = result.meaning,
        word_type = result.word_type, source = result.source,
      }
      if #results == max_results then return results, err end
    end
  end
  return results, err
end

local function exact_match(entry, query)
  local normalized = normalize(query)
  local reading = normalize(entry.reading)
  return normalize(entry.word) == normalized or (reading ~= ''
    and (reading == normalized or reading == romaji.to_hiragana(normalized)
      or normalize(romaji.convert(entry.reading)) == normalized))
end

function M.find(query, opts, callback)
  local local_results, local_err = {}, nil
  if not opts.kind or opts.kind == 'word' then
    local_results, local_err = M.search(query)
    if opts.exact then
      local_results = vim.tbl_filter(function(entry) return exact_match(entry, query) end, local_results)
    end
  end
  local limit = opts.limit or 50
  if #local_results > limit then
    local_results = vim.list_slice(local_results, 1, limit)
  end

  local corpus = require('jp.corpus')
  if not uv.fs_stat(corpus.path()) then
    return callback(local_results, local_err)
  end
  return corpus.search(query, opts, function(indexed, err)
    if not indexed then return callback(local_results, err or local_err) end
    local results, seen = {}, {}
    for _, dataset in ipairs({ indexed, local_results }) do
      for _, record in ipairs(dataset) do
        local key = table.concat({ record.word, record.reading or '', record.meaning or '', record.source or '' }, '\t')
        if not seen[key] then
          results[#results + 1] = record
          seen[key] = true
          if #results == limit then return callback(results, local_err) end
        end
      end
    end
    callback(results, local_err)
  end)
end

function M.encode(text)
  return (text:gsub("([^A-Za-z0-9%-._~])",function(c) return string.format("%%%02X",string.byte(c)) end))
end
function M.open(url)
  if vim.ui and vim.ui.open then
    local ok,err=vim.ui.open(url)
    if not ok then vim.notify("Could not open browser: "..tostring(err),vim.log.levels.ERROR) end
    return
  end
  -- Windows shell-independent fallback; do not concatenate into cmd /c.
  local result=vim.fn.jobstart({"rundll32.exe","url.dll,FileProtocolHandler",url},{detach=true})
  if result<=0 then vim.notify("Could not open URL. Copy manually: "..url,vim.log.levels.ERROR) end
end
function M.selected()
  return writing.selected()
end
function M.online(text)
  text = trim(text)
  if text ~= '' then
    M.open("https://jisho.org/search/"..M.encode(text))
  else
    vim.ui.input({prompt = 'Jisho search (opens browser): ', default = writing.cursor_word() or ''}, function(value)
      if trim(value) ~= '' then M.online(value) end
    end)
  end
end

local function notify(text, level)
  vim.notify(text, level or vim.log.levels.INFO, {title = 'Japanese Dictionary'})
end

local function display(result)
  local reading = result.reading and result.reading ~= '' and result.reading ~= result.word and ' [' .. result.reading .. ']' or ''
  local gloss = result.meaning or ''
  if vim.fn.strchars(gloss) > 75 then gloss = vim.fn.strcharpart(gloss, 0, 72) .. '…' end
  return result.word .. reading .. (gloss ~= '' and (' — ' .. gloss) or '')
end

local function detail(result, kanji)
  local lines = { result.word, '' }
  local function add(label, value)
    if type(value) == 'table' then value = table.concat(value, ', ') end
    if value and value ~= '' and value ~= vim.NIL then
      lines[#lines + 1] = label .. '  ' .. tostring(value)
    end
  end
  if not kanji and result.reading ~= result.word then add('Reading', result.reading) end
  add('Type', result.word_type)
  if result.meaning_de or result.meaning_en then
    add('Deutsch', result.meaning_de)
    add('English', result.meaning_en)
  else
    add('Meaning', result.meaning)
  end
  if kanji then
    add('Onyomi', result.on)
    add('Kunyomi', result.kun)
    add('Strokes', result.strokes)
    if result.radical_glyph and result.radical_glyph ~= vim.NIL and result.radical ~= vim.NIL then
      add('Classical radical', tostring(result.radical) .. '  ' .. result.radical_glyph)
    else
      add('Classical radical number', result.radical)
    end
    add('Grade (KANJIDIC2)', result.grade_label ~= vim.NIL and result.grade_label or result.grade)
    add('Frequency rank (KANJIDIC2 newspapers)', result.frequency)
  end
  add('Source', result.source)
  lines[#lines + 1] = ''
  lines[#lines + 1] = kanji and 'f  Flashcard  ·  s  Stroke order  ·  q  Close'
    or 'v  Vocabulary note  ·  f  Flashcard  ·  q  Close'
  -- Glosses originate in local data. Keep each API buffer line on one line.
  lines = vim.tbl_map(function(line) return (line:gsub('[\r\n]', ' ')) end, lines)
  local width = math.max(1, math.min(72, vim.o.columns - 4))
  local height = 0
  for _, line in ipairs(lines) do
    height = height + math.max(1, math.ceil(vim.fn.strdisplaywidth(line) / width))
  end
  height = math.max(1, math.min(height, vim.o.lines - 4))
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = 'wipe'
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  local win = vim.api.nvim_open_win(buf, true, {
    relative = 'editor', border = 'rounded', style = 'minimal', width = width, height = height,
    row = math.max(0, math.floor((vim.o.lines - height - 2) / 2)),
    col = math.max(0, math.floor((vim.o.columns - width - 2) / 2)),
  })
  vim.wo[win].wrap = true
  vim.wo[win].linebreak = true
  local function action(key, handler)
    vim.keymap.set('n', key, function()
      vim.api.nvim_win_close(win, true)
      if handler then handler() end
    end, { buffer = buf, silent = true, nowait = true })
  end
  action('q')
  action('<Esc>')
  if kanji then
    action('s', function() require('jp.reading').stroke_order(result.word) end)
  else
    action('v', function() require('jp.vocabulary').add(result) end)
  end
  action('f', function()
    local back = result.meaning or ''
    if result.reading and result.reading ~= '' and result.reading ~= result.word then
      back = result.reading .. (back ~= '' and ' — ' .. back or '')
    end
    require('jp.flashcards').prompt_add(result.word, back)
  end)
end

local function present(results, query, kind)
  local kanji = kind ~= 'word'
  if #results == 0 then
    return notify(kanji and 'No matching character in the local corpus.' or 'No local entry for ' .. query .. '.')
  end
  vim.ui.select(results, {prompt = 'Offline dictionary · ' .. query, format_item = display}, function(result)
    if result then detail(result, kanji) end
  end)
end

local function full_word(query, tokens)
  local token = tokens and tokens[1]
  if not token or token.start_byte ~= 0 then return end
  local ending = token.end_byte
  for i = 2, #tokens do
    local next_token = tokens[i]
    if token.pos ~= '動詞' or next_token.pos ~= '助動詞' or next_token.start_byte ~= ending then return end
    ending = next_token.end_byte
  end
  if ending == #query then return token end
end

local function show(query)
  M.find(query, {}, function(results, err)
    if err then notify(err, vim.log.levels.WARN) end
    if #results > 0 then return present(results, query, 'word') end
    require('jp.tokenizer').analyze(query, function(tokens)
      local token = full_word(query, tokens)
      local terms = {}
      if token and token.lemma then
        if token.lemma ~= query then terms[#terms + 1] = token.lemma end
        if token.pos == 'suru verb' and token.lemma ~= 'する' and vim.endswith(token.lemma, 'する') then
          terms[#terms + 1] = token.lemma:sub(1, -#'する' - 1)
        end
      end
      local function try_base(i)
        local term = terms[i]
        if not term then return present({}, query, 'word') end
        M.find(term, { exact = true }, function(base_results, base_err)
          if base_err and base_err ~= err then notify(base_err, vim.log.levels.WARN) end
          if #base_results == 0 then return try_base(i + 1) end
          present(base_results, query .. ' → ' .. term, 'word')
        end)
      end
      try_base(1)
    end)
  end)
end

function M.cursor(callback)
  local line = vim.api.nvim_get_current_line()
  local col = vim.api.nvim_win_get_cursor(0)[2]
  local span = writing.cursor_word()
  local tokenizer = require('jp.tokenizer')
  tokenizer.analyze(line, function(tokens)
    local token = tokens and tokenizer.token_at(tokens, col)
    if not token or token.kind == 'other' then return callback(span or '') end
    if token.pos == '助動詞' then
      local adjacent = token
      for i = #tokens, 1, -1 do
        local previous = tokens[i]
        if previous.end_byte == adjacent.start_byte then
          if previous.pos == '動詞' then return callback(previous.lemma, previous) end
          if previous.pos ~= '助動詞' then break end
          adjacent = previous
        end
      end
    end
    callback(token.lemma or token.surface or span or '', token)
  end)
end

function M.lookup(text)
  text = trim(text)
  if text ~= '' then return show(text) end
  M.cursor(function(word)
    vim.ui.input({prompt = 'Offline dictionary: ', default = word}, function(value)
      if trim(value) ~= '' then show(trim(value)) end
    end)
  end)
end

function M.lookup_cursor()
  M.cursor(function(word)
    if word ~= '' then show(word) else notify('Move the cursor to a word or select some text.') end
  end)
end

function M.lookup_kanji(query, kind)
  local function search(value)
    value = trim(value)
    if value == '' then return end
    if kind == 'radical' then
      local number = tonumber(value)
      if number and (number % 1 ~= 0 or number < 1 or number > 214) then
        return notify('Use a classical radical glyph or an integer from 1 to 214.', vim.log.levels.WARN)
      end
      if number then value = tostring(number) end
    end
    if not uv.fs_stat(require('jp.corpus').path()) then
      if kind == 'kanji' then return require('jp.reference').search(value) end
      return notify('Import KANJIDIC2 with :JapaneseDictionaryImport to search radicals.', vim.log.levels.WARN)
    end
    M.find(value, { kind = kind }, function(results, err)
      if err then return notify(err, vim.log.levels.WARN) end
      present(results, value, kind)
    end)
  end
  if trim(query) ~= '' then return search(query) end
  local line = vim.api.nvim_get_current_line()
  local column = vim.fn.charidx(line, vim.api.nvim_win_get_cursor(0)[2])
  local char = column >= 0 and vim.fn.strcharpart(line, column, 1) or ''
  vim.ui.input({ prompt = kind == 'radical' and 'Classical radical (glyph or number): ' or 'Kanji, reading or meaning: ',
    default = kind == 'kanji' and char or '' }, search)
end

function M.import_corpus()
  local function select_file(label, callback)
    vim.ui.input({ prompt = label .. ' XML or .gz path: ', completion = 'file' }, function(path)
      if not path or trim(path) == '' then return end
      path = vim.fn.fnamemodify(path, ':p')
      if vim.fn.filereadable(path) ~= 1 then return notify('Cannot read ' .. path, vim.log.levels.ERROR) end
      callback(path)
    end)
  end
  select_file('JMdict', function(jmdict)
    select_file('KANJIDIC2', function(kanjidic)
      local corpus = require('jp.corpus')
      notify('Building the local dictionary index. You can continue editing.')
      corpus.build(jmdict, kanjidic, function(result, err)
        if err or not result then return notify(err or 'Dictionary import failed.', vim.log.levels.ERROR) end
        notify(('Local dictionary ready: %d word entries, %d with German glosses, and %d Kanji.\n%s'):format(
          result.word_count, result.word_german_count, result.kanji_count, corpus.path()))
      end)
    end)
  end)
end

return M
