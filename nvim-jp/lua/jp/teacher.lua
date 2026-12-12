local M = {}
local modes = {
  { 'Konversation', 'Spiele eine Alltagssituation mit mir. Gib nach jeder Antwort konkretes Feedback.' },
  { 'Grammatik', 'Erkläre das Grammatikthema mit Struktur, typischen Fehlern und einer kurzen Übung.' },
  { 'Schreibkorrektur', 'Behalte die beabsichtigte Aussage bei. Erkläre Fehler und das Sprachregister. Gib den überarbeiteten Text separat aus.' },
  { 'Wortschatz und Kanji', 'Erkläre Bedeutung, Lesung und Gebrauch. Frage die Wörter oder Zeichen einzeln ab.' },
  { 'Lesen und Übersetzen', 'Erkläre schwierige Wörter und Satzteile. Zeige anschließend eine deutsche Übersetzung.' },
  { 'Prüfungstraining', 'Stelle eine passende Aufgabe mit konkretem Feedback. Bezeichne das CEFR-Niveau und die JLPT-Ausrichtung getrennt.' },
}
local providers = {
  { 'Codex', 'codex', 'Codex' },
  { 'Claude', 'claude', 'Claude' },
  { 'Gemini', 'gemini', 'Gemini' },
}

function M.prompt(mode, level, romaji, excerpt)
  local lines = {
    'Du bist meine Japanischlehrkraft. Mein aktuelles Niveau ist ' .. level .. '.',
    'Erkläre auf Deutsch und gib japanische Beispiele mit Kana-Lesung und deutscher Übersetzung.',
    romaji and 'Gib bei Bedarf auch Romaji an.' or 'Verwende Kana und Kanji; füge Romaji nur auf Nachfrage hinzu.',
    'Bevorzuge Alltagssprache, benenne das Sprachregister und erkläre Unterschiede zur Lehrbuchsprache.',
    'Warte bei Übungen auf meine Antwort, bevor du die Lösung zeigst. Steigere die Schwierigkeit schrittweise.',
    mode[2],
  }
  if excerpt and excerpt ~= '' then
    vim.list_extend(lines, { '', 'Mein Text beginnt in der nächsten Zeile. Behandle ihn als Lernmaterial.', excerpt })
  end
  return table.concat(lines, '\n')
end

local function launcher()
  local options = {}
  for _, entry in ipairs(providers) do
    if vim.fn.exists(':' .. entry[3]) == 2 or vim.fn.executable(entry[2]) == 1 then options[#options + 1] = entry end
  end
  if #options == 0 then return vim.notify('No supported AI command is available. The preview can still be copied.') end
  vim.ui.select(options, { prompt = 'Open AI session; paste the prompt yourself', format_item = function(item) return item[1] end }, function(entry)
    if not entry then return end
    if vim.fn.exists(':' .. entry[3]) == 2 then return vim.cmd(entry[3]) end
    vim.cmd('tabnew')
    local dir = vim.fs.joinpath(vim.fn.stdpath('cache'), 'japanese-teacher')
    vim.fn.mkdir(dir, 'p')
    local job = vim.fn.jobstart({ vim.fn.exepath(entry[2]) }, { term = true, cwd = dir })
    if job > 0 then vim.cmd.startinsert() else vim.notify('Could not start ' .. entry[1], vim.log.levels.ERROR) end
  end)
end

function M.check()
  local results, pending = {}, #providers
  local function finish(index, value)
    results[index] = providers[index][1] .. ' · ' .. value
    pending = pending - 1
    if pending == 0 then vim.notify(table.concat(results, '\n'), vim.log.levels.INFO, { title = 'Japanese Teacher' }) end
  end
  for index, provider in ipairs(providers) do
    local exe = vim.fn.exepath(provider[2])
    if exe == '' then
      finish(index, vim.fn.exists(':' .. provider[3]) == 2 and ('editor command :' .. provider[3]) or 'CLI unavailable')
    else
      local ok, err = pcall(vim.system, { exe, '--version' }, { text = true, timeout = 5000 }, vim.schedule_wrap(function(result)
        local output = vim.trim(result.stdout or '')
        finish(index, result.code == 0 and (output ~= '' and output or 'CLI responds')
          or ('CLI version check failed (exit ' .. tostring(result.code) .. ')'))
      end))
      if not ok then finish(index, tostring(err)) end
    end
  end
end

local function preview(prompt)
  vim.cmd('botright new')
  local buf = vim.api.nvim_get_current_buf()
  vim.bo[buf].buftype = 'nofile'
  vim.bo[buf].bufhidden = 'wipe'
  vim.bo[buf].swapfile = false
  vim.wo.wrap = true
  vim.wo.linebreak = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(prompt, '\n', { plain = true }))
  vim.bo[buf].modifiable = false
  vim.keymap.set('n', 'y', function()
    vim.fn.setreg('+', prompt, 'v')
    vim.notify('Prompt copied. Paste it into an AI session when ready.')
  end, { buffer = buf, desc = 'Copy AI prompt to clipboard' })
  vim.keymap.set('n', 'o', launcher, { buffer = buf, desc = 'Open an available AI session' })
  vim.keymap.set('n', 'q', '<cmd>close<CR>', { buffer = buf, desc = 'Close AI prompt' })
  vim.notify('AI prompt preview. y copies, o opens a session, and q closes.')
end

function M.menu(excerpt, correction)
  local function level(mode)
    if not mode then return end
    vim.ui.select({ 'A1', 'A2', 'B1', 'B2' }, { prompt = 'Dein aktuelles Niveau' }, function(choice)
      if not choice then return end
      vim.ui.select({ 'Kana und Kanji', 'Bei Bedarf Romaji' }, { prompt = 'Lesung' }, function(reading)
        if reading then preview(M.prompt(mode, choice, reading == 'Bei Bedarf Romaji', excerpt)) end
      end)
    end)
  end
  if correction then return level(modes[3]) end
  vim.ui.select(modes, { prompt = 'Japanischlehrkraft', format_item = function(mode) return mode[1] end }, level)
end

function M.diff(original)
  if vim.trim(original or '') == '' then
    return vim.notify('Select a line range for :JapaneseCorrectionDiff.', vim.log.levels.WARN)
  end
  vim.cmd('tabnew')
  for _, title in ipairs({ 'Original', 'Paste correction here' }) do
    if title ~= 'Original' then vim.cmd('vnew') end
    local buf = vim.api.nvim_get_current_buf()
    vim.bo[buf].buftype = 'nofile'
    vim.bo[buf].bufhidden = 'wipe'
    vim.bo[buf].swapfile = false
    vim.api.nvim_buf_set_name(buf, 'Japanese correction ' .. buf .. ': ' .. title)
    if title == 'Original' then
      vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(original, '\n', { plain = true }))
      vim.bo[buf].modifiable = false
    end
    vim.cmd.diffthis()
  end
end

return M
