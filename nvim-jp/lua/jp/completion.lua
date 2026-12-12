local M = {}
local configured = false

function M.new()
  return setmetatable({}, { __index = M })
end

function M:enabled()
  return vim.b.jp_completion == true
end

function M:get_completions(context, callback)
  local items, seen = {}, {}
  local romaji = require('jp.romaji')
  local function add(word, reading, meaning)
    if seen[word] then return end
    seen[word] = true
    items[#items + 1] = {
      label = word,
      labelDetails = { description = reading },
      filterText = table.concat({ word, reading, romaji.convert(reading) }, ' '),
      documentation = meaning,
      kind = vim.lsp.protocol.CompletionItemKind.Text,
      insertText = word,
    }
  end
  for _, note in ipairs(vim.b[context.bufnr].jp_completion_words or {}) do
    add(note[1], note[2], note[3])
  end
  for _, row in ipairs(require('jp.dictionary_seed')) do add(row[1], row[2], row[5] .. ' / ' .. row[3]) end
  callback({ items = items, is_incomplete_forward = false, is_incomplete_backward = false })

  -- Blink reuses this result as the user types. Query the local index only
  -- once per explicit completion request and keep notes available immediately.
  if not context.trigger or context.trigger.kind ~= 'manual' or not context.get_keyword then return end
  local query = context.get_keyword()
  if not query or #query < 2 or #query > 64 then return end
  local corpus = require('jp.corpus')
  if not vim.uv.fs_stat(corpus.path()) then return end
  items = {}
  local cancelled = false
  local cancel = corpus.search(query, { kind = 'word', limit = 24 }, function(results)
    if cancelled then return end
    for _, result in ipairs(results or {}) do add(result.word, result.reading or '', result.meaning or '') end
    if #items > 0 then callback({ items = items, is_incomplete_forward = false, is_incomplete_backward = false }) end
  end)
  return function()
    cancelled = true
    if cancel then cancel() end
  end
end

function M.toggle()
  if vim.b.jp_completion then
    vim.b.jp_completion = nil
    vim.b.jp_completion_words = nil
    return vim.notify('Japanese completion disabled in this buffer.')
  end
  local ok, blink = pcall(require, 'blink.cmp')
  if not ok then
    pcall(vim.cmd.packadd, 'blink.cmp')
    ok, blink = pcall(require, 'blink.cmp')
  end
  if not ok then
    return vim.notify('Install the optional Blink package for this Japanese profile. See :JPHelp.', vim.log.levels.WARN)
  end
  if not configured then
    blink.setup({
      enabled = function() return vim.b.jp_completion == true end,
      fuzzy = { implementation = 'lua' },
      keymap = {
        preset = 'none', ['<C-Space>'] = { 'show', 'fallback' },
        ['<C-y>'] = { 'accept', 'fallback' }, ['<C-e>'] = { 'hide', 'fallback' },
        ['<C-n>'] = { 'select_next', 'fallback' }, ['<C-p>'] = { 'select_prev', 'fallback' },
      },
      completion = { menu = { auto_show = false }, list = { selection = { preselect = false, auto_insert = false } } },
      sources = { default = { 'japanese' }, providers = { japanese = { name = 'Japanese', module = 'jp.completion' } } },
    })
    configured = true
  end
  local words = {}
  if require('jp.settings').root() then
    for _, record in ipairs(require('jp.vocabulary').all() or {}) do
      words[#words + 1] = { record.word, record.reading, record.meaning }
    end
  end
  vim.b.jp_completion_words = words
  vim.b.jp_completion = true
  vim.notify('Japanese completion enabled in this buffer. Press Ctrl+Space after typing a reading.')
end

return M
