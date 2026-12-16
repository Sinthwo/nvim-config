local M = {}

function M.check()
  local h = vim.health
  h.start('Japanese study')
  if vim.fn.has('nvim-0.12') == 1 then
    h.ok('Neovim 0.12 or newer')
  else
    h.error('This profile requires Neovim 0.12 or newer.')
  end

  local state = require('jp.study_state')
  local data, err = state.status()
  if data then
    h.ok('Study data: ' .. state.path())
  else
    h.error(tostring(err), { 'Keep the original file. See the recovery steps in JP-HELP.md.' })
  end
  if vim.uv.fs_stat(state.path() .. '.lock') then
    h.warn('Study data is locked by a Neovim instance.', { 'If the lock persists after all instances close, see JP-HELP.md.' })
  end

  local dictionary = require('jp.dictionary').status()
  h.ok(tostring(dictionary.starter_entries) .. ' built-in offline dictionary entries')
  if dictionary.exists then
    h.info('Optional dictionary: ' .. dictionary.path .. ' (' .. dictionary.state .. ')')
  elseif dictionary.configured then
    h.warn('Configured dictionary is missing: ' .. dictionary.path)
  else
    h.info('Optional dictionary TSV: ' .. dictionary.path)
  end
  if dictionary.error then h.warn(tostring(dictionary.error)) end
  local corpus = require('jp.corpus').status()
  if corpus.error then
    h.warn(corpus.error)
  elseif corpus.exists then
    h.ok('Local dictionary index file: ' .. corpus.path)
  else
    h.info('Optional JMdict/KANJIDIC2 corpus: import local XML using :JapaneseDictionaryImport.')
  end
  if corpus.building then h.info('Local dictionary indexing is in progress.') end
  local tokenizer = require('jp.tokenizer').status()
  h.info('Japanese text analysis: ' .. (tokenizer.backend or 'starter'))
  if tokenizer.warning then h.warn(tokenizer.warning) end

  if vim.g.jp_lazy_configured then
    h.ok('Optional Markdown plugin manager configured')
    local missing = {}
    for _, name in ipairs({ 'tree-sitter', 'curl', 'tar' }) do
      if vim.fn.executable(name) ~= 1 then missing[#missing + 1] = name end
    end
    if #missing > 0 then
      h.info('Markdown parser tools missing from PATH: ' .. table.concat(missing, ', ')
        .. '. See docs/MARKDOWN-OBSIDIAN.md before running :JPMarkdownParsers.')
    end
  elseif vim.fn.executable('git') == 1 then
    h.info('Run :JPMarkdownInstall to add optional Markdown plugins.')
  else
    h.info('Optional Markdown plugins need Git. Install Git and reopen your terminal before running :JPMarkdownInstall.')
  end
  if require('jp.settings').root() then
    h.ok('Optional Japanese notes directory available')
  else
    h.info('Optional notes: run :JapaneseWorkspace for a local folder or :JPSetup for an existing Obsidian vault.')
  end
  local settings = require('jp.settings').load()
  if settings.anki.enabled then
    if vim.fn.executable('curl') == 1 or vim.fn.executable('curl.exe') == 1 then
      h.info('AnkiConnect configured. Use :JapaneseAnkiCheck to verify the connection and mapped fields.')
    else
      h.warn('AnkiConnect needs curl on PATH.', { 'Make curl available on PATH, reopen your terminal, and run :JapaneseAnkiCheck.' })
    end
  else
    h.info('AnkiConnect is optional. Local cards work through :JapaneseFlashcards.')
  end
  local blink = vim.api.nvim_get_runtime_file('lua/blink/cmp/init.lua', false)
  local optional_blink = vim.fn.globpath(vim.o.packpath, 'pack/*/opt/blink.cmp/lua/blink/cmp/init.lua', false, true)
  if #blink > 0 or #optional_blink > 0 then
    h.ok('Optional Blink completion is available.')
  else
    h.info('Optional Blink completion requires a separate package. See :JPHelp.')
  end
  if vim.fn.has('win32') == 1 then
    h.info('For native Japanese input, select Microsoft Japanese IME in Windows. Test composition, conversion and commit in WezTerm.')
    h.info('Test local Japanese speech from the :JapaneseListening menu.')
  else
    h.info('For native Japanese input, use your desktop input method and terminal IME support.')
    if vim.fn.executable('aplay') == 1 then h.info('aplay is available for configured listening recordings.') end
  end
  h.info('Use :JapaneseTeacherCheck to check local AI CLI versions.')
end

return M
