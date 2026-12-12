local M = {}

local script = [[
$ErrorActionPreference = 'Stop'
$reader = [IO.StreamReader]::new([Console]::OpenStandardInput(), [Text.Encoding]::UTF8)
$request = $reader.ReadToEnd() | ConvertFrom-Json
if ($request.action -eq 'recording') {
  $player = [System.Media.SoundPlayer]::new($request.path)
  try { $player.Load(); $player.PlaySync() } finally { $player.Dispose() }
  return
}
Add-Type -AssemblyName System.Speech
$synth = New-Object System.Speech.Synthesis.SpeechSynthesizer
try {
  $voice = $synth.GetInstalledVoices() | Where-Object { $_.Enabled -and $_.VoiceInfo.Culture.Name -eq 'ja-JP' } | Select-Object -First 1
  if (-not $voice) { throw 'No Japanese desktop speech voice is installed (ja-JP).' }
  $synth.SelectVoice($voice.VoiceInfo.Name)
  if ($request.action -eq 'probe') {
    $wav = [IO.MemoryStream]::new()
    try {
      $synth.SetOutputToWaveStream($wav)
      $synth.Speak($request.text)
      if ($wav.Length -le 44) { throw 'Speech synthesis did not produce audio.' }
    } finally {
      $synth.SetOutputToNull()
      $wav.Dispose()
    }
    [Console]::WriteLine($voice.VoiceInfo.Name)
    return
  }
  $synth.Rate = $request.rate
  $synth.Speak($request.text)
} finally { $synth.Dispose() }
]]

local function run(command, stdin, callback)
  local ok, process = pcall(vim.system, command, { text = true, stdin = stdin, timeout = 45000 },
    vim.schedule_wrap(function(result)
      callback(result.code == 0, vim.trim((result.code == 0 and result.stdout or result.stderr) or ''))
    end))
  if not ok then callback(false, tostring(process)) end
end

local function request(payload, callback)
  local powershell = vim.fn.exepath('powershell.exe')
  if vim.fn.has('win32') == 0 or powershell == '' then
    return callback(false, 'Synthetic speech requires Windows PowerShell and a Japanese desktop voice.')
  end
  run({ powershell, '-NoProfile', '-NonInteractive', '-Command', script }, vim.json.encode(payload), callback)
end

function M.probe(callback)
  request({ action = 'probe', text = '日本語。' }, callback)
end

function M.play(text, rate, callback)
  request({ action = 'play', text = text, rate = rate }, callback)
end

local function recording(item)
  local directory = vim.g.jp_recordings_dir
  if type(directory) ~= 'string' or vim.trim(directory) == '' then return end
  local path = vim.fs.joinpath(vim.fn.fnamemodify(directory, ':p'), item.id .. '.wav')
  if vim.fn.filereadable(path) == 1 then return path end
end

local function play_recording(path, callback)
  if vim.fn.has('win32') == 1 then return request({ action = 'recording', path = path }, callback) end
  local player = vim.fn.exepath('aplay')
  if player == '' then return callback(false, 'Local recordings on Linux require aplay and an audio output device.') end
  run({ player, '-q', path }, nil, callback)
end

local function notify_error(message)
  vim.notify(message ~= '' and message or 'Japanese speech playback failed.', vim.log.levels.ERROR)
end

function M.speak(text)
  if not text or vim.trim(text) == '' then
    return vim.ui.input({ prompt = 'Japanese text to speak: ' }, function(input)
      if input and vim.trim(input) ~= '' then M.speak(input) end
    end)
  end
  local rate = math.floor(tonumber(vim.g.jp_speech_rate) or -2)
  M.play(text, math.max(-10, math.min(10, rate)), function(ok, message)
    if not ok then notify_error(message) end
  end)
end

local function normalize(text)
  text = text:gsub('[%s.,?!]', '')
  for _, mark in ipairs({ '。', '、', '？', '！', '　' }) do text = text:gsub(mark, '') end
  return (text:gsub('\227[\130\131][\128-\191]', function(character)
    local code = vim.fn.char2nr(character)
    return code >= 0x30a1 and code <= 0x30f6 and vim.fn.nr2char(code - 0x60) or character
  end))
end

local function record(mode, item, correct)
  return require('jp.study_state').update(function(data)
    local stats = data.listening or { attempts = 0, correct = 0 }
    data.listening = stats
    stats.items = stats.items or {}
    local key = mode .. '/' .. item.id
    local history = stats.items[key] or { attempts = 0 }
    history.attempts = (history.attempts or 0) + 1
    history.last_correct = correct
    stats.items[key] = history
    if mode == 'shadow' then
      stats.shadowed = (stats.shadowed or 0) + 1
    elseif mode == 'comprehension' then
      stats.comprehension_attempts = (stats.comprehension_attempts or 0) + 1
      if correct then stats.comprehension_correct = (stats.comprehension_correct or 0) + 1 end
    else
      stats.attempts = (stats.attempts or 0) + 1
      if correct then stats.correct = (stats.correct or 0) + 1 end
    end
  end)
end

local function choose_item(level, mode, data)
  local best, priority = {}, -math.huge
  local previous = data.listening and data.listening.items or {}
  for _, item in ipairs(require('jp.listening_material')) do
    if item.level == level then
      local history = previous[mode .. '/' .. item.id]
      local score = not history and 1 or (history.last_correct == false and 2 or 0)
      if score > priority then best, priority = {}, score end
      if score == priority then best[#best + 1] = item end
    end
  end
  return best[math.random(#best)]
end

local function exercise(item, mode, path, rate)
  local source = path and 'Lokale WAV-Aufnahme' or 'Synthetische Stimme'
  local function feedback(correct)
    if record(mode, item, correct) then
      vim.notify((correct and 'Richtig. ' or 'Lösung: ') .. item.jp .. '  ·  ' .. item.de)
    end
  end
  local function replay()
    vim.schedule(function() exercise(item, mode, path, rate) end)
  end
  local function after_play(ok, message)
    if not ok then return notify_error(message) end
    if mode == 'shadow' then
      return vim.ui.select({ 'Nachgesprochen', 'Noch einmal', 'Beenden' }, {
        prompt = item.jp .. '  ·  ' .. item.de .. '  ·  ' .. source,
      }, function(choice)
        if choice == 'Nachgesprochen' then record(mode, item) end
        if choice == 'Noch einmal' then replay() end
      end)
    end
    vim.ui.select({ 'Antwort eingeben', 'Noch einmal', 'Beenden' }, { prompt = source }, function(choice)
      if choice == 'Noch einmal' then return replay() end
      if choice ~= 'Antwort eingeben' then return end
      if mode == 'comprehension' then
        local choices = vim.list_slice(item.choices, 2)
        table.insert(choices, math.random(#choices + 1), item.choices[1])
        return vim.ui.select(choices, { prompt = item.question }, function(answer)
          if answer then feedback(answer == item.choices[1]) end
        end)
      end
      vim.ui.input({ prompt = 'Was hast du gehört? Kana oder Japanisch: ' }, function(answer)
        if not answer or vim.trim(answer) == '' then return end
        local given = normalize(answer)
        feedback(given == normalize(item.jp) or given == item.kana)
      end)
    end)
  end
  vim.notify(source .. ' wird abgespielt.')
  if path then play_recording(path, after_play) else M.play(item.jp, rate, after_play) end
end

function M.start(mode)
  vim.ui.select({ 'A1', 'A2', 'B1', 'B2' }, { prompt = 'Hörübung · Niveau' }, function(level)
    if not level then return end
    local data = require('jp.study_state').get()
    if not data then return end
    local item = choose_item(level, mode, data)
    local path = recording(item)
    if path then return exercise(item, mode, path) end
    vim.ui.select({ 'Langsam', 'Normal', 'Schnell' }, { prompt = 'Sprechtempo (synthetische Stimme)' }, function(_, index)
      if index then exercise(item, mode, nil, ({ -4, 0, 3 })[index]) end
    end)
  end)
end

function M.menu()
  vim.ui.select({ 'Diktat', 'Hörverstehen', 'Shadowing', 'Stimme prüfen' }, { prompt = 'Japanisch hören' }, function(choice)
    if choice == 'Diktat' then M.start('dictation') end
    if choice == 'Hörverstehen' then M.start('comprehension') end
    if choice == 'Shadowing' then M.start('shadow') end
    if choice == 'Stimme prüfen' then
      M.probe(function(ok, result)
        if ok then vim.notify('Japanese desktop voice: ' .. result) else notify_error(result) end
      end)
    end
  end)
end

return M
