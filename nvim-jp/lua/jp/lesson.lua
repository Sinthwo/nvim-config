-- Interactive offline Phase 1 session engine (German-first).
-- Persists resume position, elapsed seconds, attempts, accuracy and mistakes
-- through require('jp.study_state'). No external dependencies or vault needed.
local M = {}
local lessons = require('jp.lessons')

M.lessons = lessons

local NS = vim.api.nvim_create_namespace('jp_lesson')
local MAX_TICK_SECONDS = 900 -- cap single idle delta at 15 min
local active_session = nil

local function study_state()
  return require('jp.study_state')
end

local function today()
  return os.date('%Y-%m-%d')
end

local function now_sec()
  if type(M._clock) == 'function' then
    return M._clock()
  end
  if vim.uv and vim.uv.hrtime then
    return vim.uv.hrtime() / 1e9
  end
  return os.time()
end

local function clamp(n, lo, hi)
  if n < lo then return lo end
  if n > hi then return hi end
  return n
end

local function clone_map(tbl)
  local out = {}
  if type(tbl) == 'table' then
    for k, v in pairs(tbl) do
      out[k] = v
    end
  end
  return out
end

local function normalize_lesson(raw)
  raw = type(raw) == 'table' and raw or {}
  local total = lessons.count()
  local step = clamp(math.floor(tonumber(raw.step) or 1), 1, total)
  local completed = raw.completed == true
  local seconds = math.max(0, math.floor(tonumber(raw.seconds) or 0))
  local attempts = math.max(0, math.floor(tonumber(raw.attempts) or 0))
  local correct = math.max(0, math.floor(tonumber(raw.correct) or 0))
  local mistakes = {}
  if type(raw.mistakes) == 'table' then
    for k, v in pairs(raw.mistakes) do
      local count = math.floor(tonumber(v) or 0)
      if type(k) == 'string' and count > 0 then
        mistakes[k] = count
      end
    end
  end
  local completed_steps = {}
  if type(raw.completed_steps) == 'table' then
    for k, v in pairs(raw.completed_steps) do
      if type(k) == 'string' and v == true then
        completed_steps[k] = true
      end
    end
  end
  local dialogue_state = nil
  if type(raw.dialogue_state) == 'table' and type(raw.dialogue_state.step_id) == 'string' then
    dialogue_state = {
      step_id = raw.dialogue_state.step_id,
      node_id = type(raw.dialogue_state.node_id) == 'string' and raw.dialogue_state.node_id or nil,
      branch = type(raw.dialogue_state.branch) == 'string' and raw.dialogue_state.branch or nil,
      history = type(raw.dialogue_state.history) == 'table' and raw.dialogue_state.history or {},
    }
  end
  return {
    phase = lessons.phase,
    step = step,
    total_steps = total,
    completed = completed,
    seconds = seconds,
    attempts = attempts,
    correct = correct,
    mistakes = mistakes,
    last_activity = type(raw.last_activity) == 'string' and raw.last_activity or nil,
    last_exercise_id = type(raw.last_exercise_id) == 'string' and raw.last_exercise_id or nil,
    completed_steps = completed_steps,
    dialogue_state = dialogue_state,
    drill_state = type(raw.drill_state) == 'table' and raw.drill_state or nil,
    revision = tonumber(raw.revision) or 0,
  }
end

local function ensure_lesson_table(data)
  if type(data.lesson) ~= 'table' then
    data.lesson = {}
  end
  local l = data.lesson
  local total = lessons.count()
  l.phase = lessons.phase
  l.total_steps = total
  l.step = clamp(math.floor(tonumber(l.step) or 1), 1, total)
  l.completed = l.completed == true
  l.seconds = math.max(0, math.floor(tonumber(l.seconds) or 0))
  l.attempts = math.max(0, math.floor(tonumber(l.attempts) or 0))
  l.correct = math.max(0, math.floor(tonumber(l.correct) or 0))
  if type(l.mistakes) ~= 'table' then l.mistakes = {} end
  if type(l.completed_steps) ~= 'table' then l.completed_steps = {} end
  return l
end

--- Summarizes persisted lesson state for dashboards and status displays.
--- Accepts data.lesson (or nil). Supports both field access and tostring()/concat.
---@param lesson_state? table
---@return table
function M.describe(lesson_state)
  local src = lesson_state
  if type(src) == 'table' and type(src.lesson) == 'table' and src.step == nil then
    src = src.lesson
  end
  local l = normalize_lesson(src)
  local step_obj = lessons.get_step(l.step) or lessons.steps[1]
  local mistake_count = 0
  local unique_mistakes = 0
  for _, c in pairs(l.mistakes) do
    if c > 0 then
      mistake_count = mistake_count + c
      unique_mistakes = unique_mistakes + 1
    end
  end
  local started = l.completed or l.step > 1 or l.attempts > 0 or l.seconds > 0
    or (next(l.completed_steps) ~= nil)
  local status = l.completed and 'completed' or (started and 'in_progress' or 'not_started')
  local status_label = l.completed and 'Abgeschlossen'
    or (started and 'In Bearbeitung' or 'Noch nicht gestartet')
  local accuracy = l.attempts > 0 and math.floor((l.correct * 100) / l.attempts + 0.5) or nil
  local duration = lessons.format_duration(l.seconds)

  local parts = {}
  if l.completed then
    parts[#parts + 1] = string.format('Phase %d abgeschlossen (%d/%d)', l.phase, l.total_steps, l.total_steps)
  elseif started then
    parts[#parts + 1] = string.format('Phase %d: Schritt %d/%d · %s', l.phase, l.step, l.total_steps, step_obj.title)
  else
    parts[#parts + 1] = string.format('Phase %d: Bereit (Schritt 1/%d · %s)', l.phase, l.total_steps, step_obj.title)
  end
  if l.seconds > 0 then
    parts[#parts + 1] = duration
  end
  if l.attempts > 0 then
    parts[#parts + 1] = string.format('%d/%d richtig (%d%%)', l.correct, l.attempts, accuracy)
  end

  local action_label = l.completed and 'Phase 1 ansehen / wiederholen'
    or (started and string.format('Phase 1 fortsetzen (Schritt %d/%d)', l.step, l.total_steps)
      or 'Phase 1 starten (Einstieg Deutsch → Japanisch)')

  local info = {
    phase = l.phase,
    step = l.step,
    total_steps = l.total_steps,
    completed = l.completed,
    started = started,
    status = status,
    status_label = status_label,
    step_id = step_obj.id,
    title = step_obj.title,
    unit = step_obj.unit,
    seconds = l.seconds,
    duration = duration,
    attempts = l.attempts,
    correct = l.correct,
    accuracy = accuracy,
    mistake_count = mistake_count,
    unique_mistakes = unique_mistakes,
    last_activity = l.last_activity,
    summary = table.concat(parts, ' · '),
    action_label = action_label,
  }
  return setmetatable(info, {
    __tostring = function(t) return t.summary end,
    __concat = function(a, b) return tostring(a) .. tostring(b) end,
  })
end

--- Deterministic persistence helper for recording one graded attempt + elapsed seconds.
---@param result table { correct: boolean, exercise_id: string }
---@param elapsed_seconds? number
---@param extra? table { step?: number, completed?: boolean, complete_step_id?: string, dialogue_state?: table|false }
---@return table|nil
function M.record_attempt(result, elapsed_seconds, extra)
  extra = extra or {}
  local add_sec = math.max(0, math.floor(tonumber(elapsed_seconds) or 0))
  return study_state().update(function(data)
    local l = ensure_lesson_table(data)
    l.seconds = l.seconds + add_sec
    l.last_activity = today()
    if type(result) == 'table' then
      l.attempts = l.attempts + 1
      if result.correct then
        l.correct = l.correct + 1
      elseif type(result.exercise_id) == 'string' and result.exercise_id ~= '' then
        l.mistakes[result.exercise_id] = (tonumber(l.mistakes[result.exercise_id]) or 0) + 1
      end
      if type(result.exercise_id) == 'string' and result.exercise_id ~= '' then
        l.last_exercise_id = result.exercise_id
      end
    end
    if type(extra.complete_step_id) == 'string' then
      l.completed_steps[extra.complete_step_id] = true
    end
    if extra.step ~= nil then
      l.step = clamp(math.floor(tonumber(extra.step) or l.step), 1, lessons.count())
    end
    if extra.completed ~= nil then
      l.completed = extra.completed == true
    end
    if extra.dialogue_state == false then
      l.dialogue_state = nil
    elseif type(extra.dialogue_state) == 'table' then
      l.dialogue_state = extra.dialogue_state
    end
  end)
end

--- Resets Phase 1 resume position to step 1 (optionally clearing cumulative stats).
---@param opts? table { clear_stats?: boolean }
---@return table|nil
function M.reset(opts)
  opts = opts or {}
  return study_state().update(function(data)
    local l = ensure_lesson_table(data)
    l.step = 1
    l.revision = (tonumber(l.revision) or 0) + 1
    l.completed = false
    l.completed_steps = {}
    l.dialogue_state = nil
    l.drill_state = nil
    l.last_exercise_id = nil
    l.last_activity = today()
    if opts.clear_stats then
      l.seconds = 0
      l.attempts = 0
      l.correct = 0
      l.mistakes = {}
    end
  end)
end

-- ============================================================================
-- Native Buffer Interactive UI
-- ============================================================================

local function setup_highlights()
  for name, link in pairs({
    Header = 'Title', Section = 'Statement', Ok = 'DiagnosticOk', Err = 'DiagnosticError',
    Muted = 'Comment', Selected = 'Special', Speaker = 'Identifier',
  }) do
    vim.api.nvim_set_hl(0, 'JPLesson' .. name, { link = link, default = true })
  end
end

local function checkpoint_drill(session, lesson)
  local drill = session.drill
  if session.mode == 'course' and drill then
    lesson.drill_state = { step_id = drill.step_id, seed = drill.seed, index = drill.index, score = drill.score }
  end
end

local function flush_session(session, mutator)
  if not session or session.closed then return nil end
  local now = now_sec()
  local dt = math.min(MAX_TICK_SECONDS, math.max(0, now - (session.last_tick or now)))
  local accum = (session.pending_seconds or 0) + dt
  local whole = math.floor(accum)
  local updated = study_state().update(function(data)
    local l = ensure_lesson_table(data)
    local revision = tonumber(l.revision) or 0
    if session.mode == 'course' then
      if revision ~= session.saved.revision then
        return false, 'The lesson changed in another session. Reopen :JapaneseLearn to continue.'
      end
      if mutator then l.revision = revision + 1 end
    end
    if whole > 0 then
      l.seconds = l.seconds + whole
      l.last_activity = today()
    end
    if type(mutator) == 'function' then
      mutator(l)
    end
  end)
  if updated and type(updated) == 'table' then
    session.last_tick = now
    session.pending_seconds = accum - whole
    session.saved = normalize_lesson(updated.lesson)
    return updated
  end
  return nil
end

local function current_step(session)
  if session.mode == 'standalone_kana' then
    return session.standalone_step
  end
  return lessons.get_step(session.step) or lessons.steps[1]
end

local function prepare_step_state(session)
  local step = current_step(session)
  session.selected = nil
  session.feedback = nil
  session.pending_dialogue_result = nil

  if step.type == 'kana_drill' then
    if not session.drill or session.drill.step_id ~= step.id or session.drill.done then
      local cfg = clone_map(step.drill)
      local saved = session.mode == 'course' and session.saved.drill_state
      if not saved or saved.step_id ~= step.id then saved = {} end
      cfg.seed = saved.seed or session.drill_seed or math.random(1, 1000000000)
      local items = lessons.build_kana_drill(cfg)
      session.drill = {
        step_id = step.id,
        items = items,
        seed = cfg.seed,
        index = clamp(tonumber(saved.index) or 1, 1, #items),
        score = tonumber(saved.score) or 0,
        done = false,
      }
      if session.mode == 'course' and not saved.step_id then
        flush_session(session, function(l) checkpoint_drill(session, l) end)
      end
    end
  else
    session.drill = nil
  end

  if step.type == 'dialogue' then
    local saved_dlg = session.saved and session.saved.dialogue_state
    if saved_dlg and saved_dlg.step_id == step.id then
      local _, resolved = lessons.dialogue_node(step, saved_dlg.node_id)
      session.dialogue = {
        step_id = step.id,
        node_id = resolved,
        branch = saved_dlg.branch,
        history = vim.deepcopy(saved_dlg.history or {}),
      }
    else
      session.dialogue = {
        step_id = step.id,
        node_id = step.start_node,
        branch = nil,
        history = {},
      }
    end
  else
    session.dialogue = nil
  end

  if step.type == 'summary' and session.mode == 'course' and not (session.saved and session.saved.completed) then
    flush_session(session, function(l)
      l.step = session.step
      l.completed = true
      l.completed_steps[step.id] = true
      l.dialogue_state = nil
      l.last_activity = today()
    end)
  end
end

local function current_options(session)
  local step = current_step(session)
  if step.type == 'choice' then
    return step.options
  end
  if step.type == 'kana_drill' and session.drill then
    local item = session.drill.items[session.drill.index]
    if item and item.direction == 'romaji_to_kana' then
      return item.options
    end
  end
  if step.type == 'dialogue' and session.dialogue then
    local node = lessons.dialogue_node(step, session.dialogue.node_id)
    return node and node.options or nil
  end
  return nil
end

local function is_text_input_prompt(session)
  local step = current_step(session)
  if step.type == 'input' then return true end
  if step.type == 'kana_drill' and session.drill then
    local item = session.drill.items[session.drill.index]
    return item ~= nil
  end
  return false
end

local function sorted_mistakes(mistakes_map)
  local list = {}
  for id, count in pairs(mistakes_map or {}) do
    if count > 0 then
      list[#list + 1] = { id = id, count = count, label = lessons.label_for_exercise(id) }
    end
  end
  table.sort(list, function(a, b)
    if a.count ~= b.count then return a.count > b.count end
    return a.id < b.id
  end)
  return list
end

local function add_multiline(lines, hl_marks, text, hl, prefix)
  prefix = prefix or '  '
  for raw in (tostring(text or '') .. '\n'):gmatch('(.-)\n') do
    lines[#lines + 1] = prefix .. raw
    if hl then
      hl_marks[#hl_marks + 1] = { line = #lines - 1, hl = hl }
    end
  end
end

local function render(session)
  if not session or not session.buf or not vim.api.nvim_buf_is_valid(session.buf) then
    return
  end
  local step = current_step(session)
  local saved = session.saved or normalize_lesson(nil)
  local live_seconds = saved.seconds + math.floor(
    (session.pending_seconds or 0) + math.min(MAX_TICK_SECONDS, math.max(0, now_sec() - (session.last_tick or now_sec())))
  )
  local lines = {}
  local hl_marks = {}
  local function push(text, hl)
    lines[#lines + 1] = text
    if hl then
      hl_marks[#hl_marks + 1] = { line = #lines - 1, hl = hl }
    end
  end

  push('', nil)
  if session.mode == 'standalone_kana' then
    push('  日本語  |  ZWEI-WEGE-KANA-DRILL (OFFLINE)', 'JPLessonHeader')
  else
    push(string.format('  日本語  |  PHASE 1 — SCHRITT %d / %d', session.step, lessons.count()), 'JPLessonHeader')
  end
  push('  ' .. string.rep('─', 64), 'JPLessonMuted')
  push(string.format('  %s  ·  %s', step.unit or 'Kana-Drill', step.title), 'JPLessonSection')

  local acc_text = saved.attempts > 0
    and string.format('%d/%d richtig (%d%%)', saved.correct, saved.attempts, math.floor((saved.correct * 100) / saved.attempts + 0.5))
    or 'noch keine Abgaben'
  push(string.format('  Übungszeit: %s  |  Treffer: %s', lessons.format_duration(live_seconds), acc_text), 'JPLessonMuted')
  push('', nil)

  -- Body by step type
  if step.type == 'guide' then
    for _, line in ipairs(step.lines or {}) do
      push('  ' .. line, nil)
    end
    push('', nil)
    push('  ' .. string.rep('─', 64), 'JPLessonMuted')
    push('  [Enter / n] Weiter   [p] Zurück   [k] Kana-Drill   [q] Speichern & Pause', 'JPLessonMuted')

  elseif step.type == 'choice' then
    add_multiline(lines, hl_marks, step.prompt, nil, '  ')
    push('', nil)
    for i, opt in ipairs(step.options or {}) do
      local mark = (session.selected == i) and '[x]' or '[ ]'
      local hl = (session.selected == i) and 'JPLessonSelected' or nil
      push(string.format('  %s %d. %s', mark, i, opt.label), hl)
    end
    push('', nil)
    if session.feedback then
      local ok = session.feedback.correct
      push(ok and '  ✓ Richtig!' or '  ✗ Nicht ganz.', ok and 'JPLessonOk' or 'JPLessonErr')
      add_multiline(lines, hl_marks, session.feedback.feedback, nil, '  ')
      if session.feedback.detail and session.feedback.detail ~= '' then
        push('  Merksatz: ' .. session.feedback.detail, 'JPLessonSection')
      end
      push('', nil)
      push('  ' .. string.rep('─', 64), 'JPLessonMuted')
      if ok then
        push('  [Enter / n] Weiter   [r] Nochmal   [p] Zurück   [q] Pause', 'JPLessonMuted')
      else
        push('  [r] Nochmal versuchen   [Enter / n] Trotzdem weiter   [p] Zurück   [q] Pause', 'JPLessonMuted')
      end
    else
      if session.selected then
        push(string.format('  Gewählt: [%d] — Drücke <Enter> zum Absenden (Lösung bis zur Abgabe verborgen).', session.selected), 'JPLessonSelected')
      else
        push('  Antwort bleibt bis zur Abgabe verborgen. Wähle 1–' .. #(step.options or {}) .. ' (oder Tab / a) und drücke <Enter>.', 'JPLessonMuted')
      end
      push('', nil)
      push('  ' .. string.rep('─', 64), 'JPLessonMuted')
      push('  [1-' .. #(step.options or {}) .. ' / Tab] Auswählen   [Enter] Absenden   [a] Auswahlmenü   [p] Zurück   [q] Pause', 'JPLessonMuted')
    end

  elseif step.type == 'input' then
    add_multiline(lines, hl_marks, step.prompt, nil, '  ')
    push('', nil)
    if session.feedback then
      local ok = session.feedback.correct
      push('  Deine Abgabe: ' .. tostring(session.feedback.submitted or ''), 'JPLessonMuted')
      push(ok and '  ✓ Richtig!' or '  ✗ Nicht ganz.', ok and 'JPLessonOk' or 'JPLessonErr')
      add_multiline(lines, hl_marks, session.feedback.feedback, nil, '  ')
      if session.feedback.detail and session.feedback.detail ~= '' then
        push('  Lösung: ' .. session.feedback.detail, 'JPLessonSection')
      end
      push('', nil)
      push('  ' .. string.rep('─', 64), 'JPLessonMuted')
      if ok then
        push('  [Enter / n] Weiter   [r] Nochmal   [p] Zurück   [q] Pause', 'JPLessonMuted')
      else
        push('  [r] Nochmal versuchen   [Enter / n] Weiter   [p] Zurück   [q] Pause', 'JPLessonMuted')
      end
    else
      push('  Antwort bleibt bis zur Abgabe verborgen.', 'JPLessonMuted')
      push('  Drücke <Enter> oder i, um deine Antwort einzugeben und abzusenden.', 'JPLessonSelected')
      push('', nil)
      push('  ' .. string.rep('─', 64), 'JPLessonMuted')
      push('  [Enter / i] Antwort eingeben   [p] Zurück   [k] Kana-Drill   [q] Pause', 'JPLessonMuted')
    end

  elseif step.type == 'kana_drill' and session.drill then
    local drill = session.drill
    local item = drill.items[drill.index]
    if step.intro then
      add_multiline(lines, hl_marks, step.intro, 'JPLessonMuted', '  ')
      push('', nil)
    end
    local dir_label = item.direction == 'kana_to_romaji'
      and (item.script_label .. ' → Romaji')
      or ('Romaji → ' .. item.script_label)
    push(string.format('  Aufgabe %d / %d  ·  Richtung: %s  ·  Runde: %d richtig', drill.index, #drill.items, dir_label, drill.score), 'JPLessonSection')
    push('  ' .. item.prompt, nil)
    push('', nil)

    if item.direction == 'kana_to_romaji' then
      push('      [  ' .. item.symbol .. '  ]', 'JPLessonHeader')
      push('', nil)
      if session.feedback then
        local ok = session.feedback.correct
        push(ok and '  ✓ Richtig!' or '  ✗ Nicht ganz.', ok and 'JPLessonOk' or 'JPLessonErr')
        add_multiline(lines, hl_marks, session.feedback.feedback, nil, '  ')
      else
        push('  Lösung bleibt bis zur Abgabe verborgen. Drücke <Enter> oder i für die Romaji-Eingabe.', 'JPLessonSelected')
      end
    else
      push('      [  ' .. item.romaji .. '  ]', 'JPLessonHeader')
      push('', nil)
      for i, opt in ipairs(item.options or {}) do
        local mark = (session.selected == i) and '[x]' or '[ ]'
        local hl = (session.selected == i) and 'JPLessonSelected' or nil
        push(string.format('  %s %d.  %s', mark, i, opt.label), hl)
      end
      push('', nil)
      if session.feedback then
        local ok = session.feedback.correct
        push(ok and '  ✓ Richtig!' or '  ✗ Nicht ganz.', ok and 'JPLessonOk' or 'JPLessonErr')
        add_multiline(lines, hl_marks, session.feedback.feedback, nil, '  ')
      elseif session.selected then
        push(string.format('  Gewählt: [%d] — Drücke <Enter> zum Absenden (Lösung verborgen).', session.selected), 'JPLessonSelected')
      else
        push('  Lösung bleibt bis zur Abgabe verborgen. Wähle 1–' .. #(item.options or {}) .. ' + <Enter> oder drücke i für IME-Eingabe.', 'JPLessonMuted')
      end
    end

    push('', nil)
    push('  ' .. string.rep('─', 64), 'JPLessonMuted')
    if session.feedback then
      local next_label = (drill.index < #drill.items) and 'Nächstes Zeichen'
        or (session.mode == 'standalone_kana' and 'Neue Drill-Runde' or 'Nächster Schritt')
      push('  [Enter / n] ' .. next_label .. '   [r] Nochmal   [q] Pause', 'JPLessonMuted')
    elseif item.direction == 'kana_to_romaji' then
      push('  [Enter / i] Romaji eingeben   [p] Zurück   [q] Pause', 'JPLessonMuted')
    else
      push('  [1-' .. #(item.options or {}) .. ' / Tab] Auswählen   [Enter] Absenden   [i] Per IME tippen   [a] Menü   [q] Pause', 'JPLessonMuted')
    end

  elseif step.type == 'dialogue' and session.dialogue then
    local dlg = session.dialogue
    local node = lessons.dialogue_node(step, dlg.node_id)
    if step.scenario then
      push('  Situation: ' .. step.scenario, 'JPLessonMuted')
    end
    if dlg.branch then
      push('  Aktueller Gesprächspfad: ' .. dlg.branch, 'JPLessonMuted')
    end
    push('', nil)

    if #dlg.history > 0 then
      push('  Bisheriger Verlauf:', 'JPLessonSection')
      local start_idx = math.max(1, #dlg.history - 3)
      for i = start_idx, #dlg.history do
        local h = dlg.history[i]
        push(string.format('    %s: %s  [%s]', h.speaker, h.jp, h.romaji), 'JPLessonMuted')
        if h.de then
          push('      → ' .. h.de, 'JPLessonMuted')
        end
      end
      push('', nil)
    end

    push('  ' .. node.speaker .. ':', 'JPLessonSpeaker')
    push('    ' .. node.jp, 'JPLessonHeader')
    push('    [' .. node.romaji .. ']', 'JPLessonMuted')
    push('    Deutsch: „' .. node.de .. '“', nil)
    push('', nil)
    push('  Aufgabe: ' .. node.goal, 'JPLessonSection')
    push('', nil)

    for i, opt in ipairs(node.options or {}) do
      local mark = (session.selected == i) and '[x]' or '[ ]'
      local hl = (session.selected == i) and 'JPLessonSelected' or nil
      push(string.format('  %s %d. %s', mark, i, opt.label), hl)
    end
    push('', nil)

    if session.feedback then
      local res = session.pending_dialogue_result
      local ok = res.correct
      push(ok and '  ✓ Passende Antwort!' or '  ✗ Nicht optimal.', ok and 'JPLessonOk' or 'JPLessonErr')
      if res.choice and res.choice.de then
        push('  Bedeutung deiner Antwort: „' .. res.choice.de .. '“', 'JPLessonMuted')
      end
      add_multiline(lines, hl_marks, res.feedback, nil, '  ')
      if res.npc_reaction then
        push('', nil)
        push('  Reaktion — ' .. res.npc_reaction.speaker .. ':', 'JPLessonSpeaker')
        push('    ' .. res.npc_reaction.jp .. '  [' .. res.npc_reaction.romaji .. ']', nil)
        push('    Deutsch: „' .. res.npc_reaction.de .. '“', 'JPLessonMuted')
      end
      push('', nil)
      push('  ' .. string.rep('─', 64), 'JPLessonMuted')
      if res.done then
        push('  Gespräch abgeschlossen!  [Enter / n] Weiter   [r] Letzte Stelle wiederholen   [q] Pause', 'JPLessonOk')
      elseif res.next_node == dlg.node_id then
        push('  [Enter / r] Nochmal antworten   [p] Schritt zurück   [q] Pause', 'JPLessonMuted')
      elseif res.can_retry then
        push('  [r] Höflicher versuchen   [Enter / n] Im Gespräch weitergehen   [q] Pause', 'JPLessonMuted')
      else
        push('  [Enter / n] Gespräch fortsetzen   [q] Pause', 'JPLessonMuted')
      end
    else
      if session.selected then
        push(string.format('  Gewählt: [%d] — Drücke <Enter> zum Absenden (Bedeutung & Feedback erst nach Abgabe).', session.selected), 'JPLessonSelected')
      else
        push('  Bedeutung & Feedback bleiben bis zur Abgabe verborgen. Wähle 1–' .. #(node.options or {}) .. ' und drücke <Enter>.', 'JPLessonMuted')
      end
      push('', nil)
      push('  ' .. string.rep('─', 64), 'JPLessonMuted')
      push('  [1-' .. #(node.options or {}) .. ' / Tab] Auswählen   [Enter] Absenden   [a] Menü   [p] Zurück   [q] Pause', 'JPLessonMuted')
    end

  elseif step.type == 'summary' then
    for _, line in ipairs(step.lines or {}) do
      push('  ' .. line, nil)
    end
    push('', nil)
    push('  DEINE STATISTIK (LOKAL GESPEICHERT)', 'JPLessonSection')
    push('    Gesamte Übungszeit:   ' .. lessons.format_duration(live_seconds), nil)
    push(string.format('    Abgegebene Antworten: %d (davon %d richtig)', saved.attempts, saved.correct), nil)
    if saved.attempts > 0 then
      local pct = math.floor((saved.correct * 100) / saved.attempts + 0.5)
      push(string.format('    Trefferquote:         %d%%', pct), 'JPLessonOk')
    end
    if saved.last_activity then
      push('    Letzte Aktivität:     ' .. saved.last_activity, 'JPLessonMuted')
    end
    push('', nil)
    local mlist = sorted_mistakes(saved.mistakes)
    if #mlist == 0 then
      push('  Offene Fehlerpunkte: Keine – starker Start!', 'JPLessonOk')
    else
      push('  Zum gezielten Wiederholen (häufigste Fehler):', 'JPLessonSection')
      for i = 1, math.min(6, #mlist) do
        push(string.format('    • %s — %d×', mlist[i].label, mlist[i].count), nil)
      end
    end
    push('', nil)
    push('  ' .. string.rep('─', 64), 'JPLessonMuted')
    push('  [k] Zufälliger Zwei-Wege-Kana-Drill   [R] Phase 1 neu starten   [p] Zurück   [q] Schließen', 'JPLessonMuted')
  end

  push('', nil)

  vim.bo[session.buf].modifiable = true
  vim.api.nvim_buf_set_lines(session.buf, 0, -1, false, lines)
  vim.bo[session.buf].modifiable = false
  vim.api.nvim_buf_clear_namespace(session.buf, NS, 0, -1)
  for _, m in ipairs(hl_marks) do
    vim.api.nvim_buf_set_extmark(session.buf, NS, m.line, 0, {
      end_row = m.line,
      end_col = #lines[m.line + 1],
      hl_group = m.hl,
    })
  end
end

local function submit_answer(session, answer)
  local step = current_step(session)
  local res
  if step.type == 'choice' or step.type == 'input' then
    res = lessons.grade_step(step, answer)
  elseif step.type == 'kana_drill' and session.drill then
    local item = session.drill.items[session.drill.index]
    res = lessons.grade_kana(item, answer)
  elseif step.type == 'dialogue' and session.dialogue then
    res = lessons.evaluate_dialogue(step, session.dialogue.node_id, answer)
  end
  if not res then return end
  local saved = flush_session(session, function(l)
    l.attempts = l.attempts + 1
    if res.correct then
      l.correct = l.correct + 1
      if step.type == 'input' or step.type == 'choice' then
        l.completed_steps[step.id] = true
      end
    else
      l.mistakes[res.exercise_id] = (tonumber(l.mistakes[res.exercise_id]) or 0) + 1
    end
    l.last_exercise_id = res.exercise_id
    l.last_activity = today()
    if res.done then
      l.completed_steps[step.id] = true
    end
    if session.mode == 'course' then l.step = session.step end
  end)
  if not saved then return end
  session.feedback = res
  if step.type == 'dialogue' then
    session.pending_dialogue_result = res
  elseif session.drill and res.correct and not session.drill.scored_current then
    session.drill.score = session.drill.score + 1
    session.drill.scored_current = true
  end
  render(session)
end

local function open_input_prompt(session)
  local step = current_step(session)
  if session.feedback then return end
  local prompt = 'Antwort (Enter zum Absenden, Esc zum Abbrechen): '
  if step.type == 'kana_drill' and session.drill then
    local item = session.drill.items[session.drill.index]
    if item.direction == 'kana_to_romaji' then
      prompt = 'Romaji für ' .. item.symbol .. ' (Enter = Absenden, Esc = Abbrechen): '
    else
      prompt = item.script_label .. ' für „' .. item.romaji .. '“ via IME eingeben (Esc = Abbrechen): '
    end
  end
  vim.ui.input({ prompt = prompt }, function(typed)
    if typed == nil then return end
    local trimmed = tostring(typed):match('^%s*(.-)%s*$')
    if trimmed == '' then
      vim.notify('Keine Antwort abgegeben – Lösung bleibt verborgen.', vim.log.levels.INFO)
      return
    end
    submit_answer(session, trimmed)
  end)
end

local function open_select_prompt(session)
  if session.feedback then return end
  local opts = current_options(session)
  if not opts or #opts == 0 then return end
  local items = {}
  for i, o in ipairs(opts) do
    items[i] = { index = i, label = o.label }
  end
  vim.ui.select(items, {
    prompt = 'Antwort auswählen & absenden:',
    format_item = function(x) return x.index .. '. ' .. x.label end,
  }, function(choice)
    if not choice then return end
    session.selected = choice.index
    submit_answer(session, choice.index)
  end)
end

local function goto_step(session, target_step)
  if session.mode ~= 'course' then return end
  local clamped = clamp(target_step, 1, lessons.count())
  local saved = flush_session(session, function(l)
    l.step = clamped
    l.last_activity = today()
    if l.dialogue_state and l.dialogue_state.step_id ~= (lessons.get_step(clamped) or {}).id then
      l.dialogue_state = nil
    end
    if l.drill_state and l.drill_state.step_id ~= (lessons.get_step(clamped) or {}).id then
      l.drill_state = nil
    end
  end)
  if not saved then return end
  session.step = clamped
  prepare_step_state(session)
  render(session)
end

local function advance(session)
  local step = current_step(session)

  if step.type == 'guide' then
    local saved = flush_session(session, function(l)
      l.completed_steps[step.id] = true
      l.step = clamp(session.step + 1, 1, lessons.count())
      l.last_activity = today()
    end)
    if not saved then return end
    session.step = clamp(session.step + 1, 1, lessons.count())
    prepare_step_state(session)
    render(session)
    return
  end

  if step.type == 'summary' then
    return
  end

  -- Before submission: Enter submits selection or opens input prompt.
  if not session.feedback then
    local opts = current_options(session)
    if opts then
      if session.selected then
        submit_answer(session, session.selected)
      else
        vim.notify('Bitte wähle erst eine Antwort (1–' .. #opts .. ' oder a), bevor du absendest.', vim.log.levels.INFO)
      end
    elseif is_text_input_prompt(session) then
      open_input_prompt(session)
    end
    return
  end

  -- After submission: move forward depending on step type.
  if step.type == 'choice' or step.type == 'input' then
    goto_step(session, session.step + 1)
    return
  end

  if step.type == 'kana_drill' and session.drill then
    local drill = session.drill
    if drill.index < #drill.items then
      drill.index = drill.index + 1
      if session.mode == 'course' and not flush_session(session, function(l) checkpoint_drill(session, l) end) then
        drill.index = drill.index - 1
        return
      end
      drill.scored_current = false
      session.selected = nil
      session.feedback = nil
      render(session)
      return
    end
    drill.done = true
    if session.mode == 'standalone_kana' then
      -- Start a fresh randomized round cleanly.
      prepare_step_state(session)
      render(session)
      return
    end
    local saved = flush_session(session, function(l)
      l.completed_steps[step.id] = true
      l.step = clamp(session.step + 1, 1, lessons.count())
      l.drill_state = nil
      l.last_activity = today()
    end)
    if not saved then return end
    session.step = clamp(session.step + 1, 1, lessons.count())
    prepare_step_state(session)
    render(session)
    return
  end

  if step.type == 'dialogue' and session.dialogue then
    local dlg = session.dialogue
    local res = session.pending_dialogue_result
    if not res then return end
    if res.done then
      goto_step(session, session.step + 1)
      return
    end
    if res.next_node == dlg.node_id then
      -- Stay on current node and retry.
      session.selected = nil
      session.feedback = nil
      session.pending_dialogue_result = nil
      render(session)
      return
    end
    -- Advance to next branching node and persist mid-dialogue resume state.
    local prev_node = lessons.dialogue_node(step, dlg.node_id)
    local history = vim.deepcopy(dlg.history)
    history[#history + 1] = {
      speaker = prev_node.speaker,
      jp = prev_node.jp,
      romaji = prev_node.romaji,
      de = prev_node.de,
    }
    if res.choice then
      history[#history + 1] = {
        speaker = 'Du',
        jp = res.choice.label:gsub('%s+%([^%)]+%)$', ''),
        romaji = res.choice.label:match('%(([^%)]+)%)$') or '',
        de = res.choice.de,
      }
    end
    if res.npc_reaction then
      history[#history + 1] = {
        speaker = res.npc_reaction.speaker,
        jp = res.npc_reaction.jp,
        romaji = res.npc_reaction.romaji,
        de = res.npc_reaction.de,
      }
    end
    local progress = { step_id = step.id, node_id = res.next_node, branch = res.branch or dlg.branch, history = history }
    local saved = flush_session(session, function(l)
      l.step = session.step
      l.dialogue_state = progress
      l.last_activity = today()
    end)
    if not saved then return end
    session.dialogue = progress
    session.selected = nil
    session.feedback = nil
    session.pending_dialogue_result = nil
    render(session)
  end
end

local function retry_current(session)
  if not session.feedback then return end
  session.selected = nil
  session.feedback = nil
  session.pending_dialogue_result = nil
  render(session)
end

local function select_option(session, idx)
  if session.feedback then return end
  local opts = current_options(session)
  if not opts or idx < 1 or idx > #opts then return end
  session.selected = idx
  render(session)
end

local function cycle_option(session, delta)
  if session.feedback then return end
  local opts = current_options(session)
  if not opts or #opts == 0 then return end
  if not session.selected then
    session.selected = delta > 0 and 1 or #opts
  else
    session.selected = ((session.selected - 1 + delta) % #opts) + 1
  end
  render(session)
end

local function close_session(session)
  if not session or session.closed then return end
  flush_session(session)
  session.closed = true
  if active_session == session then
    active_session = nil
  end
  local buf = session.buf
  if buf and vim.api.nvim_buf_is_valid(buf) then
    pcall(vim.api.nvim_buf_delete, buf, { force = true })
  end
end

local function open_buffer(session)
  setup_highlights()
  if vim.bo.modified or vim.bo.buftype ~= '' or vim.api.nvim_buf_get_name(0) ~= '' then
    vim.cmd('tabnew')
  else
    vim.cmd('enew')
  end
  local buf = vim.api.nvim_get_current_buf()
  session.buf = buf
  vim.bo[buf].buftype = 'nofile'
  vim.bo[buf].bufhidden = 'wipe'
  vim.bo[buf].swapfile = false
  vim.bo[buf].filetype = 'jp_lesson'
  vim.wo.wrap = true
  vim.wo.linebreak = true
  vim.wo.breakindent = true
  vim.wo.number = false
  vim.wo.relativenumber = false
  vim.wo.signcolumn = 'no'

  local map = function(lhs, fn)
    vim.keymap.set('n', lhs, fn, { buffer = buf, nowait = true, silent = true })
  end

  map('<CR>', function() advance(session) end)
  map('n', function() advance(session) end)
  map('<Space>', function()
    if current_step(session).type == 'guide' then advance(session) end
  end)
  for d = 1, 4 do
    map(tostring(d), function() select_option(session, d) end)
  end
  map('<Tab>', function() cycle_option(session, 1) end)
  map('<S-Tab>', function() cycle_option(session, -1) end)
  map('i', function()
    if is_text_input_prompt(session) then open_input_prompt(session) end
  end)
  map('a', function() open_select_prompt(session) end)
  map('r', function() retry_current(session) end)
  map('p', function()
    if session.mode == 'course' and session.step > 1 then
      goto_step(session, session.step - 1)
    end
  end)
  map('k', function()
    flush_session(session)
    M.kana_drill()
  end)
  map('R', function()
    if session.mode ~= 'course' then return end
    vim.ui.select(
      { 'Abbrechen', 'Phase 1 auf Schritt 1 zurücksetzen (Statistik behalten)', 'Komplett zurücksetzen (inkl. Statistik)' },
      { prompt = 'Phase 1 zurücksetzen?' },
      function(choice)
        if not choice or choice == 'Abbrechen' then return end
        local clear = choice:find('Komplett', 1, true) ~= nil
        local updated = M.reset({ clear_stats = clear })
        if updated then
          session.saved = normalize_lesson(updated.lesson)
          session.step = 1
          session.last_tick = now_sec()
          session.pending_seconds = 0
          prepare_step_state(session)
          render(session)
          vim.notify('Phase 1 wurde auf Schritt 1 zurückgesetzt.')
        end
      end
    )
  end)
  map('q', function() close_session(session) end)

  vim.api.nvim_create_autocmd({ 'BufWipeout', 'BufUnload' }, {
    buffer = buf,
    once = true,
    callback = function()
      if not session.closed then
        flush_session(session)
        session.closed = true
        if active_session == session then
          active_session = nil
        end
      end
    end,
  })
end

--- Launches or resumes the interactive offline Phase 1 beginner session.
---@param opts? table { step?: number, seed?: number }
---@return table|nil session
function M.start(opts)
  opts = opts or {}
  local data = study_state().get()
  if type(data) ~= 'table' then
    return nil
  end
  local saved = normalize_lesson(data.lesson)

  local start_step = opts.step and clamp(math.floor(tonumber(opts.step) or saved.step), 1, lessons.count())
    or saved.step

  -- Reuse already open course buffer if present.
  if active_session and active_session.mode == 'course'
    and active_session.buf and vim.api.nvim_buf_is_valid(active_session.buf)
  then
    for _, win in ipairs(vim.api.nvim_list_wins()) do
      if vim.api.nvim_win_get_buf(win) == active_session.buf then
        vim.api.nvim_set_current_win(win)
        local changed = active_session.saved.revision ~= saved.revision
        active_session.saved = saved
        if changed or active_session.step ~= start_step then
          active_session.step = start_step
          active_session.drill = nil
          prepare_step_state(active_session)
        end
        render(active_session)
        return active_session
      end
    end
  end

  local session = {
    mode = 'course',
    step = start_step,
    saved = saved,
    last_tick = now_sec(),
    pending_seconds = 0,
    drill_seed = opts.seed,
    closed = false,
  }
  active_session = session
  open_buffer(session)
  prepare_step_state(session)
  render(session)
  return session
end

local function launch_kana_drill(cfg)
  local data = study_state().get()
  if type(data) ~= 'table' then
    return nil
  end
  local saved = normalize_lesson(data.lesson)
  local session = {
    mode = 'standalone_kana',
    step = saved.step,
    saved = saved,
    last_tick = now_sec(),
    pending_seconds = 0,
    drill_seed = cfg.seed,
    closed = false,
    standalone_step = {
      id = 'standalone_kana_drill',
      unit = 'Freier Kana-Drill (beide Richtungen)',
      title = string.format('%s · %s', cfg.script_title or cfg.script or 'mixed', cfg.dir_title or cfg.direction or 'both'),
      type = 'kana_drill',
      intro = 'Freier Zwei-Wege-Drill auf Basis von jp.kana. Dein Phase-1-Fortschritt bleibt unverändert.',
      drill = {
        pool = cfg.pool or 'basic',
        script = cfg.script or 'mixed',
        direction = cfg.direction or 'both',
        count = cfg.count or 10,
        choices = cfg.choices or 4,
        mistakes = cfg.adaptive and saved.mistakes or nil,
      },
    },
  }
  open_buffer(session)
  prepare_step_state(session)
  render(session)
  return session
end

--- Starts a standalone randomized two-way Kana drill (does not alter Phase 1 step).
---@param opts? table { script?: string, direction?: string, pool?: string, count?: number, seed?: number }
function M.kana_drill(opts)
  if type(opts) == 'table' and (opts.script or opts.direction or opts.pool) then
    return launch_kana_drill(opts)
  end
  vim.ui.select(
    {
      { id = 'both', label = 'Beide Richtungen (Kana ↔ Romaji)' },
      { id = 'kana_to_romaji', label = 'Kana → Romaji (Lesen)' },
      { id = 'romaji_to_kana', label = 'Romaji → Kana (Zuordnen / IME)' },
    },
    { prompt = 'Kana-Drill Richtung', format_item = function(x) return x.label end },
    function(dir_choice)
      if not dir_choice then return end
      vim.ui.select(
        {
          { id = 'mixed', label = 'Gemischt (Hiragana & Katakana)' },
          { id = 'hiragana', label = 'Hiragana (ひらがな)' },
          { id = 'katakana', label = 'Katakana (カタカナ)' },
        },
        { prompt = 'Schrift wählen', format_item = function(x) return x.label end },
        function(script_choice)
          if not script_choice then return end
          vim.ui.select(
            {
              { id = 'basic', label = '46 Grund-Kana' },
              { id = 'voiced', label = '25 Stimmhafte Kana (が, じ, ぱ…)' },
              { id = 'combinations', label = '33 Kombilaute (きゃ, しゃ, ちゃ…)' },
              { id = 'all', label = 'Alle 104 Einsteiger-Laute' },
            },
            { prompt = 'Zeichenumfang wählen', format_item = function(x) return x.label end },
            function(pool_choice)
              if not pool_choice then return end
              launch_kana_drill({
                direction = dir_choice.id,
                dir_title = dir_choice.label,
                script = script_choice.id,
                script_title = script_choice.label,
                pool = pool_choice.id,
                count = 10,
              })
            end
          )
        end
      )
    end
  )
end

return M
