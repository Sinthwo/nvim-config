local M = {}

local ns = vim.api.nvim_create_namespace('jp_reading')

local function scratch(lines)
  vim.cmd('botright new')
  local buf = vim.api.nvim_get_current_buf()
  vim.bo[buf].buftype = 'nofile'
  vim.bo[buf].bufhidden = 'wipe'
  vim.bo[buf].swapfile = false
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.wo.wrap = true
  vim.wo.linebreak = true
  vim.keymap.set('n', 'q', '<cmd>close<CR>', { buffer = buf, silent = true })
  return buf
end

function M.furigana(word)
  local dictionary = require('jp.dictionary')
  local function show(value, token)
    if value == '' then return vim.notify('Move the cursor to a word or give its spelling.') end
    dictionary.find(value, { exact = true }, function(results, err)
      local readings, seen = {}, {}
      if err then vim.notify(err, vim.log.levels.WARN) end
      if token and token.reading and token.reading ~= '' then
        readings[#readings + 1] = token.surface .. '  [' .. token.reading .. ']  ·  ' .. (token.backend or 'text analysis')
        if token.surface == value then seen[token.reading] = true end
      end
      for _, entry in ipairs(results) do
        if entry.word == value and entry.reading and entry.reading ~= '' and not seen[entry.reading] then
          seen[entry.reading] = true
          local text = entry.reading .. '  —  ' .. (entry.meaning or '') .. '  [' .. (entry.source or 'local') .. ']'
          readings[#readings + 1] = text:gsub('[\r\n]', ' ')
        end
      end
      if #readings == 0 then return vim.notify('No exact local dictionary reading for ' .. value .. '.') end
      scratch(vim.list_extend({ value, '' }, readings))
    end)
  end
  word = vim.trim(word or '')
  if word ~= '' then return show(word) end
  dictionary.cursor(show)
end

function M.inspect(text)
  if not text or vim.trim(text) == '' then text = vim.api.nvim_get_current_line() end
  if vim.trim(text) == '' then return vim.notify('Give Japanese text or select a line range to inspect.') end
  local tokenizer = require('jp.tokenizer')
  if #text > tokenizer.max_bytes then
    return vim.notify(('Select a shorter excerpt (up to %d KiB).'):format(tokenizer.max_bytes / 1024), vim.log.levels.WARN)
  end
  local lines = vim.split(text, '\n', { plain = true })
  local width, start_bytes, offset = 0, {}, 0
  for i, line in ipairs(lines) do
    width = math.max(width, vim.fn.strdisplaywidth(line))
    start_bytes[i] = offset
    offset = offset + #line + 1
  end
  local chars = require('jp.progress')
  local count = chars.count(text)
  local header = {
    '日本語  |  Reading',
    '',
    ('%d Hiragana  ·  %d Katakana  ·  %d Han characters'):format(count.hiragana, count.katakana, count.kanji),
    ('%d Unicode code points  ·  %d cells on the widest line'):format(vim.fn.strchars(text), width),
    'Analyzing locally…',
    '',
    'Enter  Dictionary  ·  f  Furigana  ·  q  Close',
    '',
  }
  local first_text_row = #header
  local buf = scratch(vim.list_extend(header, lines))
  vim.bo[buf].filetype = 'jp_reading'
  local tokens, readings = {}, false
  local function lookup()
    local cursor = vim.api.nvim_win_get_cursor(0)
    local row = cursor[1] - first_text_row
    local token = start_bytes[row] and tokenizer.token_at(tokens, start_bytes[row] + cursor[2])
    if not token then return vim.notify('Move the cursor to a token in the excerpt.') end
    require('jp.dictionary').lookup(token.lemma or token.surface)
  end
  vim.keymap.set('n', '<CR>', lookup, { buffer = buf, silent = true })

  vim.api.nvim_set_hl(0, 'JPReadingKnown', { link = 'DiagnosticOk', default = true })
  vim.api.nvim_set_hl(0, 'JPReadingUnsaved', { link = 'Underlined', default = true })
  local known = {}
  if require('jp.settings').root() then
    for _, note in ipairs(require('jp.vocabulary').all() or {}) do
      if note.study_status == 'known' then known[note.word] = true end
    end
  end
  local function draw()
    vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    local row = 1
    for _, token in ipairs(tokens) do
      while row < #lines and token.start_byte >= start_bytes[row + 1] do row = row + 1 end
      local start_col = token.start_byte - start_bytes[row]
      local end_col = token.end_byte - start_bytes[row]
      local kinds = chars.count(token.surface)
      if start_col >= 0 and end_col > start_col and end_col <= #lines[row]
        and kinds.hiragana + kinds.katakana + kinds.kanji > 0 then
        local marked_known = known[token.lemma or token.surface] or known[token.surface]
        local row_index = first_text_row + row - 1
        vim.api.nvim_buf_set_extmark(buf, ns, row_index, start_col, {
          end_col = end_col, hl_group = marked_known and 'JPReadingKnown' or 'JPReadingUnsaved',
        })
        if readings and kinds.kanji > 0 and token.reading and token.reading ~= '' then
          vim.api.nvim_buf_set_extmark(buf, ns, row_index, end_col, {
            virt_text = { { '〈' .. token.reading .. '〉', 'Comment' } },
            virt_text_pos = 'inline',
          })
        end
      end
    end
  end
  vim.keymap.set('n', 'f', function() readings = not readings; draw() end, { buffer = buf, silent = true })
  tokenizer.analyze(text, function(result, info)
    if not vim.api.nvim_buf_is_valid(buf) then return end
    tokens = result or {}
    local source = info and info.backend or 'unavailable'
    local status = ('Tokenizer: %s  ·  Highlight: marked known  ·  Underline: unmarked'):format(source)
    if info and info.warning then status = status .. '  ·  ' .. info.warning end
    vim.bo[buf].modifiable = true
    vim.api.nvim_buf_set_lines(buf, 4, 5, false, { (status:gsub('[\r\n]', ' ')) })
    vim.bo[buf].modifiable = false
    draw()
  end)
end

function M.stroke_order(character)
  character = vim.trim(character ~= '' and character or vim.fn.expand('<cword>'))
  if vim.fn.strchars(character) ~= 1 or require('jp.progress').count(character).kanji ~= 1 then
    return vim.notify('Enter one Han character, for example :JapaneseStrokeOrder 学.')
  end
  local root = vim.g.jp_kanjivg_dir
  if type(root) ~= 'string' or root == '' then
    return vim.notify('Set vim.g.jp_kanjivg_dir to the directory with your local KanjiVG SVG files. See :JPHelp.')
  end
  local path = vim.fs.joinpath(root, ('%05x.svg'):format(vim.fn.char2nr(character)))
  if vim.fn.filereadable(path) ~= 1 then return vim.notify('No local KanjiVG diagram for ' .. character .. '.') end
  local _, err = vim.ui.open(path)
  if err then vim.notify(tostring(err), vim.log.levels.ERROR) end
end

return M
