local M = { max_bytes = 32768 }
local starter_index

local function characters(text)
  local positions = vim.str_utf_pos(text)
  positions[#positions + 1] = #text + 1
  local chars = {}
  for i = 1, #positions - 1 do
    chars[i] = text:sub(positions[i], positions[i + 1] - 1)
  end
  return chars, positions
end

local function script(char)
  local point = vim.fn.char2nr(char)
  if point == 0x3000 or char:match('^%s$') then return 'space' end
  if point >= 0x3041 and point <= 0x309f then return 'hiragana' end
  if (point >= 0x30a1 and point <= 0x30ff and point ~= 0x30fb)
    or (point >= 0x31f0 and point <= 0x31ff) or (point >= 0xff66 and point <= 0xff9f) then
    return 'katakana'
  end
  if point == 0x3005 or point == 0x3006 or point == 0x3007
    or (point >= 0x3400 and point <= 0x9fff) or (point >= 0xf900 and point <= 0xfaff)
    or (point >= 0x20000 and point <= 0x323af) then
    return 'han'
  end
  if char:match('^[%w_]$') or (point >= 0xc0 and point <= 0x24f) then return 'latin' end
  return 'other'
end

local function token(surface, lemma, reading, pos, first, last, backend, kind)
  return {
    surface = surface,
    lemma = lemma or surface,
    reading = reading,
    pos = pos,
    start_byte = first,
    end_byte = last,
    backend = backend,
    known = pos ~= nil,
    kind = kind,
  }
end

local godan = {
  ['う'] = { 'い', 'わ', 'って', 'った' },
  ['く'] = { 'き', 'か', 'いて', 'いた' },
  ['ぐ'] = { 'ぎ', 'が', 'いで', 'いだ' },
  ['す'] = { 'し', 'さ', 'して', 'した' },
  ['つ'] = { 'ち', 'た', 'って', 'った' },
  ['ぬ'] = { 'に', 'な', 'んで', 'んだ' },
  ['ぶ'] = { 'び', 'ば', 'んで', 'んだ' },
  ['む'] = { 'み', 'ま', 'んで', 'んだ' },
  ['る'] = { 'り', 'ら', 'って', 'った' },
}

local function verb_forms(add, word, reading, pos, polite, negative, te, past)
  local stem, sound = word:sub(1, -4), reading:sub(1, -4)
  local function extend(suffix)
    add(stem .. suffix, word, sound .. suffix, pos)
  end
  for _, ending in ipairs({ 'ます', 'ました', 'ません', 'ませんでした' }) do extend(polite .. ending) end
  if negative then
    extend(negative .. 'ない')
    extend(negative .. 'なかった')
  end
  extend(te)
  extend(past)
end

local function suru_forms(add, word, reading)
  local lemma = word .. 'する'
  for _, ending in ipairs({ 'する', 'します', 'しました', 'しません', 'しませんでした', 'しない', 'しなかった', 'して', 'した' }) do
    add(word .. ending, lemma, reading .. ending, 'suru verb')
  end
end

local function index_starter()
  if starter_index then return starter_index end
  local index = {}
  local function add(surface, lemma, reading, pos)
    local node = index
    for _, char in ipairs(characters(surface)) do
      node[char] = node[char] or {}
      node = node[char]
    end
    -- Store no reading when the same spelling has multiple starter readings.
    local first = node.entry
    if not first then
      node.entry = { lemma = lemma, reading = reading, pos = pos }
    elseif first.lemma ~= lemma then
      node.entry = { lemma = false, pos = false }
    elseif first.reading ~= reading then
      first.reading = nil
    end
  end
  for _, row in ipairs(require('jp.dictionary_seed')) do
    local word, reading, pos = row[1], row[2], row[4]
    add(word, word, reading, pos)
    if pos == 'ichidan verb' then
      verb_forms(add, word, reading, pos, '', '', 'て', 'た')
    elseif pos == 'godan verb' then
      local forms = word == '行く' and { 'き', 'か', 'って', 'った' } or godan[word:sub(-3)]
      if forms then
        local negative = forms[2]
        if word == 'ある' then negative = nil end -- bare ない is ambiguous
        verb_forms(add, word, reading, pos, forms[1], negative, forms[3], forms[4])
      end
    elseif pos == 'i-adjective' then
      for _, ending in ipairs({ 'くない', 'くなかった', 'かった', 'くて' }) do
        add(word:sub(1, -4) .. ending, word, reading:sub(1, -4) .. ending, pos)
      end
    elseif pos == 'noun with する' then
      suru_forms(add, word, reading)
    end
  end
  suru_forms(add, '', '')
  for _, pair in ipairs({
    { '来ます', 'きます' }, { '来ました', 'きました' }, { '来ません', 'きません' },
    { '来ませんでした', 'きませんでした' }, { '来ない', 'こない' }, { '来なかった', 'こなかった' },
    { '来て', 'きて' }, { '来た', 'きた' },
  }) do
    add(pair[1], '来る', pair[2], 'irregular verb')
  end
  for _, copula in ipairs({ 'です', 'でした', 'ではありません', 'ではありませんでした' }) do
    add(copula, 'です', copula, 'copula')
  end
  starter_index = index
  return index
end

local particles = {
  ['は'] = 'わ', ['が'] = 'が', ['を'] = 'お', ['に'] = 'に', ['へ'] = 'え',
  ['と'] = 'と', ['で'] = 'で', ['も'] = 'も', ['の'] = 'の',
}

local function starter(text, starts, chars)
  local index = index_starter()
  local classes = {}
  for i, char in ipairs(chars) do classes[i] = script(char) end

  local function match(first)
    local node, entry, ending = index, nil, nil
    local i = first
    while chars[i] and node[chars[i]] do
      node = node[chars[i]]
      if node.entry then entry, ending = node.entry, i + 1 end
      i = i + 1
    end
    return entry, ending
  end

  local tokens = {}
  local i = 1
  while chars[i] do
    local class = classes[i]
    if class == 'space' then
      i = i + 1
    else
      local entry, ending = match(i)
      local particle = particles[chars[i]]
      local prior = tokens[#tokens]
      local following = classes[i + 1]
      local follows_word = prior and prior.end_byte == starts[i] - 1 and prior.kind ~= 'other'
      local leads_to_boundary = following ~= 'hiragana' or match(i + 1) ~= nil
      local kind, lemma, reading, pos = 'word'
      if entry then
        lemma, reading, pos = entry.lemma, entry.reading, entry.pos or nil
      elseif particle and follows_word and leads_to_boundary then
        ending, reading, pos, kind = i + 1, particle, 'particle', 'particle'
      elseif class == 'other' then
        ending, kind = i + 1, 'other'
      else
        ending = i + 1
        while classes[ending] == class and not match(ending) do ending = ending + 1 end
      end
      local surface = text:sub(starts[i], starts[ending] - 1)
      tokens[#tokens + 1] = token(surface, lemma, reading, pos, starts[i] - 1, starts[ending] - 1, 'starter', kind)
      i = ending
    end
  end
  return tokens
end

local formats = {
  -- MeCab IPADIC dicrc names fields 6/7 as base form and kana reading.
  ipadic = [=[%f[6]\t%f[7]\t%f[0]]=],
  -- UniDic 3.x: orthBase (10) and kanaToken (17), rather than pronunciation.
  unidic = [=[%f[10]\t%f[17]\t%f[0]]=],
}

local function option(key)
  local value = vim.g[key]
  return type(value) == 'string' and value ~= '' and value or nil
end

function M.status()
  local command = option('jp_mecab_command')
  if not command then return { backend = 'starter', available = true, configured = false } end
  local config = {
    backend = 'starter',
    available = false,
    configured = true,
    command = command,
    dictionary = option('jp_mecab_dict'),
    rcfile = option('jp_mecab_rc'),
    schema = option('jp_mecab_schema') or 'ipadic',
  }
  local executable = vim.fn.exepath(command)
  if executable == '' then
    config.warning = 'MeCab executable not found: ' .. command
  elseif not formats[config.schema] then
    config.warning = 'Set jp_mecab_schema to ipadic or unidic.'
  elseif config.dictionary and vim.fn.isdirectory(config.dictionary) ~= 1 then
    config.warning = 'MeCab dictionary directory not found: ' .. config.dictionary
  elseif config.rcfile and vim.fn.filereadable(config.rcfile) ~= 1 then
    config.warning = 'MeCab configuration file not found: ' .. config.rcfile
  else
    config.backend, config.available, config.executable = 'mecab', true, executable
  end
  return config
end

local function parse_mecab(output, text, input)
  local result, input_lines = {}, vim.split(input, '\n', { plain = true, trimempty = false })
  local line, offset, last = 1, 0, 0
  local function only_space(gap)
    return gap:gsub('　', ''):match('^%s*$') ~= nil
  end
  for row in output:gmatch('[^\r\n]+') do
    local original = input_lines[line]
    if not original then return nil end
    if row == 'EOS' then
      if not only_space(original:sub(last + 1)) then return nil end
      line, offset, last = line + 1, offset + #original + 1, 0
    else
      local a, b, surface, lemma, reading, pos = row:match('^(%d+)\t(%d+)\t([^\t]+)\t([^\t]*)\t([^\t]*)\t([^\t]*)$')
      local first, ending = tonumber(a), tonumber(b)
      if not first or first < last or ending <= first or ending > #original
        or original:sub(first + 1, ending) ~= surface
        or not only_space(original:sub(last + 1, first)) then return nil end
      local kind = 'word'
      if pos == '記号' or pos == '補助記号' then
        kind, reading = 'other', ''
      else
        if pos == '助詞' then kind = 'particle' end
        for _, char in ipairs(characters(reading)) do
          local class = script(char)
          if class ~= 'hiragana' and class ~= 'katakana' and char ~= '・' then return nil end
        end
      end
      result[#result + 1] = token(text:sub(offset + first + 1, offset + ending), lemma ~= '' and lemma or nil,
        reading ~= '' and reading or nil, pos ~= '' and pos or nil, offset + first, offset + ending, 'mecab', kind)
      last = ending
    end
  end
  if line ~= #input_lines then return nil end -- the last element is the final newline
  return result
end

local function mecab(text, config, callback)
  local args = { config.executable }
  if config.dictionary then vim.list_extend(args, { '--dicdir', config.dictionary }) end
  if config.rcfile then vim.list_extend(args, { '--rcfile', config.rcfile }) end
  local function run(extra, stdin, completed)
    local command = vim.list_extend(vim.deepcopy(args), extra)
    local ok = pcall(vim.system, command, { text = true, stdin = stdin, timeout = 5000 }, vim.schedule_wrap(completed))
    if not ok then callback(nil, 'Could not start MeCab.') end
  end
  run({ '--dictionary-info' }, nil, function(info)
    -- Upstream MeCab prints dictionary info with exit code 1.
    local warning = 'Could not inspect the MeCab dictionary. Check the installation and dictionary path.'
    if (info.code ~= 0 and info.code ~= 1) or (info.signal and info.signal ~= 0) then
      return callback(nil, warning)
    end
    local output = info.stdout or ''
    local charsets = 0
    for charset in output:gmatch('charset:[ \t]*([^%s]+)') do
      if charset:lower():gsub('-', '') ~= 'utf8' then
        return callback(nil, 'MeCab requires a UTF-8 dictionary.')
      end
      charsets = charsets + 1
    end
    if charsets == 0 or not output:find('filename:', 1, true) then
      return callback(nil, warning)
    end
    -- Preserve offsets while preventing tab delimiters from entering token rows.
    local input = text:gsub('[\r\t]', ' ')
    if input:sub(-1) ~= '\n' then input = input .. '\n' end
    run({
      '--output-format-type=',
      '--input-buffer-size=65536',
      [[--node-format=%ps\t%pe\t%m\t]] .. formats[config.schema] .. [[\n]],
      [[--unk-format=%ps\t%pe\t%m\t\t\t\n]],
      [[--eos-format=EOS\n]],
    }, input, function(result)
      if result.code ~= 0 then
        return callback(nil, 'MeCab could not analyze the selection. Check the dictionary schema.')
      end
      local tokens = parse_mecab(result.stdout or '', text, input)
      if not tokens then return callback(nil, 'MeCab returned unexpected fields or UTF-8 offsets.') end
      callback(tokens)
    end)
  end)
end

---Analyze UTF-8 text on the main loop. Token byte ranges are zero-based and end-exclusive.
function M.analyze(text, callback)
  vim.schedule(function()
    if type(text) ~= 'string' or text:find('\0', 1, true) or #text > M.max_bytes then
      return callback(nil, { backend = 'starter', warning = 'Select at most 32 KiB of UTF-8 text without NUL bytes.' })
    end
    local chars, starts = characters(text)
    if #chars == 0 then return callback({}, { backend = 'starter' }) end
    local config = M.status()
    local function builtin(warning)
      callback(starter(text, starts, chars), { backend = 'starter', warning = warning })
    end
    if config.backend == 'starter' then return builtin(config.warning) end
    mecab(text, config, function(tokens, warning)
      if not tokens then return builtin(warning) end
      callback(tokens, { backend = 'mecab' })
    end)
  end)
end

---Return the token containing a zero-based cursor byte.
function M.token_at(tokens, byte)
  for _, entry in ipairs(tokens or {}) do
    if entry.start_byte > byte then break end
    if byte < entry.end_byte then return entry end
  end
end

return M
