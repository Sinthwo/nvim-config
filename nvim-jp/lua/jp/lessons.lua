-- Phase 1: German-first beginner curriculum, two-way Kana drill builder
-- (reusing jp.kana data), and deterministic grading/dialogue helpers.
-- Offline only; no external dependencies and no Obsidian vault required.
local M = {}
local kana = require('jp.kana')

M.phase = 1
M.title = 'Phase 1: Grundlagen für Einsteiger (Deutsch → Japanisch)'

local romaji_equivalents = {
  shi = { 'si' },
  chi = { 'ti' },
  tsu = { 'tu' },
  fu = { 'hu' },
  wo = { 'o' },
  n = { 'nn', "n'" },
  ji = { 'zi', 'di' },
  zu = { 'du' },
  sha = { 'sya' },
  shu = { 'syu' },
  sho = { 'syo' },
  cha = { 'tya' },
  chu = { 'tyu' },
  cho = { 'tyo' },
  ja = { 'jya', 'zya' },
  ju = { 'jyu', 'zyu' },
  jo = { 'jyo', 'zyo' },
}

local function trim(s)
  return tostring(s or ''):match('^%s*(.-)%s*$')
end

local function normalize_romaji(s)
  local out = trim(s):lower()
  out = out:gsub('[.!?,%-%s]+', ' ')
  for _, mark in ipairs({ '。', '！', '？', '、', '　' }) do out = out:gsub(mark, ' ') end
  out = trim(out)
  return out
end

local function compact_text(s)
  local out = trim(s):lower():gsub('[.!?,%s]+', '')
  for _, mark in ipairs({ '。', '！', '？', '、', '　' }) do out = out:gsub(mark, '') end
  return out
end

-- Pure deterministic LCG so tests can seed drills without touching math.random.
local function make_rng(seed)
  if seed == nil then
    return function(n)
      return math.random(n)
    end
  end
  local state = tonumber(seed) or 1
  if state <= 0 then state = 1 end
  return function(n)
    state = (state * 1103515245 + 12345) % 2147483648
    return (math.floor(state / 65536) % n) + 1
  end
end

local function shuffle(list, rng)
  local out = {}
  for i = 1, #list do out[i] = list[i] end
  for i = #out, 2, -1 do
    local j = rng(i)
    out[i], out[j] = out[j], out[i]
  end
  return out
end

local function kana_equivalents_for(pair)
  local base = pair[2]
  local alts = {}
  for _, a in ipairs(romaji_equivalents[base] or {}) do
    -- Restrict di/du to ぢ/づ while still accepting standard Hepburn ji/zu.
    if not ((a == 'di' and pair[1] ~= 'ぢ') or (a == 'du' and pair[1] ~= 'づ')) then
      alts[#alts + 1] = a
    end
  end
  return alts
end

--- Builds a Kana pool directly from jp.kana tables.
---@param opts? table { pool?: 'basic'|'voiced'|'combinations'|'basic_and_voiced'|'all', romaji_subset?: string[] }
---@return table[]
function M.kana_pool(opts)
  opts = opts or {}
  local mode = opts.pool or 'basic'
  local source = {}
  if mode == 'basic' or mode == 'basic_and_voiced' or mode == 'all' then
    for _, pair in ipairs(kana.data) do source[#source + 1] = pair end
  end
  if mode == 'voiced' or mode == 'basic_and_voiced' or mode == 'all' then
    for _, pair in ipairs(kana.voiced) do source[#source + 1] = pair end
  end
  if mode == 'combinations' or mode == 'all' then
    for _, pair in ipairs(kana.combinations) do source[#source + 1] = pair end
  end
  if type(opts.romaji_subset) == 'table' and #opts.romaji_subset > 0 then
    local wanted = {}
    for _, r in ipairs(opts.romaji_subset) do wanted[r] = true end
    local filtered = {}
    local seen = {}
    for _, pair in ipairs(source) do
      if wanted[pair[2]] and not seen[pair[1]] then
        filtered[#filtered + 1] = pair
        seen[pair[1]] = true
      end
    end
    return filtered
  end
  return source
end

local function pick_distractors(pool, target, script, count, rng)
  local candidates = {}
  local target_sym = script == 'katakana' and target[3] or target[1]
  for _, pair in ipairs(pool) do
    local sym = script == 'katakana' and pair[3] or pair[1]
    if sym ~= target_sym and pair[2] ~= target[2] then
      candidates[#candidates + 1] = pair
    end
  end
  local shuffled = shuffle(candidates, rng)
  local chosen = {}
  local seen_romaji = { [target[2]] = true }
  local seen_sym = { [target_sym] = true }
  for _, pair in ipairs(shuffled) do
    local sym = script == 'katakana' and pair[3] or pair[1]
    if not seen_romaji[pair[2]] and not seen_sym[sym] then
      chosen[#chosen + 1] = pair
      seen_romaji[pair[2]] = true
      seen_sym[sym] = true
      if #chosen >= count then break end
    end
  end
  return chosen
end

--- Generates a deterministic (if opts.seed given) or randomized two-way Kana drill.
---@param opts? table
---@return table[]
function M.build_kana_drill(opts)
  opts = opts or {}
  local rng = make_rng(opts.seed)
  local pool = M.kana_pool(opts)
  local distractor_pool = #pool >= 6 and pool or M.kana_pool({ pool = opts.pool or 'basic' })
  local script_mode = opts.script or 'hiragana'
  local direction_mode = opts.direction or 'both'
  local total = math.min(#pool, math.max(1, tonumber(opts.count) or 5))
  local choice_count = math.max(2, math.min(4, tonumber(opts.choices) or 4))
  local all_kana = M.kana_pool({ pool = 'all' })

  local picked = shuffle(pool, rng)
  if opts.mistakes then
    local totals, ranks = {}, {}
    for id, count in pairs(opts.mistakes) do
      local script, direction, reading = id:match('^kana:([^:]+):([^:]+):(.+)$')
      if reading and (script_mode == 'mixed' or script_mode == script)
        and (direction_mode == 'both' or direction_mode == direction) then
        totals[reading] = (totals[reading] or 0) + count
      end
    end
    for i, pair in ipairs(picked) do ranks[pair] = i end
    table.sort(picked, function(a, b)
      local aa, bb = totals[a[2]] or 0, totals[b[2]] or 0
      return aa == bb and ranks[a] < ranks[b] or aa > bb
    end)
  end
  local items = {}
  for i = 1, total do
    local pair = picked[i]
    local script = script_mode
    if script_mode == 'mixed' then
      script = (rng(2) == 1) and 'hiragana' or 'katakana'
    end
    local direction = direction_mode
    if direction_mode == 'both' then
      -- Alternate deterministically when seeded or balance both directions.
      if total >= 2 then
        direction = (i % 2 == 1) and 'kana_to_romaji' or 'romaji_to_kana'
      else
        direction = (rng(2) == 1) and 'kana_to_romaji' or 'romaji_to_kana'
      end
    end
    local symbol = script == 'katakana' and pair[3] or pair[1]
    local partner = script == 'katakana' and pair[1] or pair[3]
    local script_label = script == 'katakana' and 'Katakana' or 'Hiragana'
    local partner_label = script == 'katakana' and 'Hiragana' or 'Katakana'
    local alts = kana_equivalents_for(pair)
    -- Modern Japanese has two kana each for ji and zu. A romaji prompt
    -- alone cannot distinguish them, even if only one is offered in the menu.
    local equivalent_symbols = {}
    for _, candidate in ipairs(all_kana) do
      if candidate[2] == pair[2] then
        equivalent_symbols[#equivalent_symbols + 1] = script == 'katakana' and candidate[3] or candidate[1]
      end
    end
    local item = {
      id = string.format('kana:%s:%s:%s', script, direction, pair[2]),
      direction = direction,
      script = script,
      script_label = script_label,
      partner_label = partner_label,
      symbol = symbol,
      partner = partner,
      romaji = pair[2],
      equivalents = alts,
      equivalent_symbols = equivalent_symbols,
      prompt = direction == 'kana_to_romaji'
        and ('Wie lautet die Romaji-Lesung für dieses ' .. script_label .. '-Zeichen?')
        or ('Welches ' .. script_label .. '-Zeichen entspricht dieser Romaji-Silbe?'),
    }
    if direction == 'romaji_to_kana' then
      local distractors = pick_distractors(distractor_pool, pair, script, choice_count - 1, rng)
      local raw_options = {
        { value = symbol, label = symbol, romaji = pair[2], partner = partner, correct = true },
      }
      for _, d in ipairs(distractors) do
        local dsym = script == 'katakana' and d[3] or d[1]
        local dpart = script == 'katakana' and d[1] or d[3]
        raw_options[#raw_options + 1] = {
          value = dsym,
          label = dsym,
          romaji = d[2],
          partner = dpart,
          correct = false,
        }
      end
      item.options = shuffle(raw_options, rng)
    end
    items[#items + 1] = item
  end
  return items
end

--- Grades a single Kana drill item (both directions supported).
---@param item table
---@param answer string|number
---@return table
function M.grade_kana(item, answer)
  local alt_note = (#(item.equivalents or {}) > 0)
    and (' (auch gültig: ' .. table.concat(item.equivalents, ', ') .. ')')
    or ''
  local pair_note = string.format(
    '%s = %s  (%s-Partner: %s)',
    item.symbol, item.romaji, item.partner_label, item.partner
  )

  if item.direction == 'kana_to_romaji' then
    local submitted = trim(answer)
    local norm = compact_text(submitted)
    local ok = norm == item.romaji
    if not ok then
      for _, alt in ipairs(item.equivalents or {}) do
        if norm == alt then
          ok = true
          break
        end
      end
    end
    return {
      correct = ok,
      exercise_id = item.id,
      expected = item.romaji,
      submitted = submitted,
      feedback = ok
        and ('Richtig! ' .. pair_note)
        or ('Nicht ganz. Deine Eingabe war „' .. submitted .. '“. Richtig ist: ' .. pair_note .. alt_note),
      detail = pair_note .. alt_note,
    }
  end

  -- Direction: romaji_to_kana (accepts 1-based option number OR direct Kana via IME)
  local chosen_sym = nil
  local chosen_romaji = nil
  local idx = tonumber(answer)
  if idx and item.options and item.options[idx] then
    local opt = item.options[idx]
    chosen_sym = opt.value
    chosen_romaji = opt.romaji
  else
    chosen_sym = trim(answer)
  end

  local ok = (chosen_sym == item.symbol)
  if not ok then
    for _, alternative in ipairs(item.equivalent_symbols or {}) do
      if chosen_sym == alternative then ok = true; break end
    end
  end
  local ambiguity_note = #(item.equivalent_symbols or {}) > 1
    and (' Gleiche Lesung: ' .. table.concat(item.equivalent_symbols, ' / ') .. '; die Schreibweise hängt vom Wort ab.')
    or ''
  local extra_wrong = ''
  if not ok and chosen_sym ~= '' then
    if chosen_romaji then
      extra_wrong = string.format(' Du hast %s (%s) gewählt.', chosen_sym, chosen_romaji)
    elseif chosen_sym == item.partner then
      extra_wrong = string.format(
        ' %s ist das %s-Zeichen – gefragt war %s (%s).',
        chosen_sym, item.partner_label, item.script_label, item.symbol
      )
    else
      extra_wrong = ' Deine Eingabe war „' .. chosen_sym .. '“.'
    end
  end
  return {
    correct = ok,
    exercise_id = item.id,
    expected = item.symbol,
    submitted = chosen_sym or '',
    feedback = ok
      and ('Richtig! ' .. item.romaji .. ' → ' .. pair_note .. ambiguity_note)
      or ('Nicht ganz.' .. extra_wrong .. ' Gesucht war: ' .. item.romaji .. ' → ' .. pair_note .. ambiguity_note),
    detail = item.romaji .. ' → ' .. pair_note .. ambiguity_note,
  }
end

-- Keep content separate from grading, preserving lesson order and public API.
M.steps = {}
for _, module in ipairs({ 'jp.lessons_beginner', 'jp.lessons_dialogues', 'jp.lessons_summary' }) do
  for _, step in ipairs(require(module)) do M.steps[#M.steps + 1] = step end
end

local steps_by_id = {}
for idx, step in ipairs(M.steps) do
  steps_by_id[step.id] = idx
end

function M.count()
  return #M.steps
end

--- Looks up a Phase 1 step by 1-based index or string ID.
---@param key number|string
---@return table|nil step
---@return number|nil index
function M.get_step(key)
  if type(key) == 'number' then
    local idx = math.floor(key)
    if idx >= 1 and idx <= #M.steps then
      return M.steps[idx], idx
    end
    return nil, nil
  end
  if type(key) == 'string' then
    local idx = steps_by_id[key]
    if idx then return M.steps[idx], idx end
  end
  return nil, nil
end

--- Grades a static 'choice' or 'input' step deterministically.
---@param step table
---@param answer number|string
---@return table
function M.grade_step(step, answer)
  assert(type(step) == 'table', 'step must be a table')
  if step.type == 'choice' then
    local idx = tonumber(answer)
    local opt = idx and step.options and step.options[idx] or nil
    if not opt then
      return {
        correct = false,
        exercise_id = step.id,
        expected = step.solution_summary or '',
        submitted = tostring(answer or ''),
        feedback = 'Ungültige Auswahl. Bitte wähle eine der angezeigten Nummern.',
        detail = step.solution_summary or '',
      }
    end
    return {
      correct = opt.correct == true,
      exercise_id = step.id,
      expected = step.solution_summary or '',
      submitted = opt.label,
      feedback = opt.feedback,
      detail = step.solution_summary or '',
    }
  end

  if step.type == 'input' then
    local raw = trim(answer)
    local norm = compact_text(raw)
    local norm_spaced = normalize_romaji(raw)
    local ok = false
    for _, acc in ipairs(step.accepted or {}) do
      if norm == compact_text(acc) or norm_spaced == normalize_romaji(acc) then
        ok = true
        break
      end
    end
    local feedback
    if ok then
      feedback = step.success_feedback or 'Richtig!'
    else
      local specific = step.common_mistakes and (step.common_mistakes[norm] or step.common_mistakes[norm_spaced])
      feedback = specific or step.fail_feedback or ('Nicht ganz. Gesucht: ' .. (step.solution_summary or ''))
    end
    return {
      correct = ok,
      exercise_id = step.id,
      expected = step.solution_summary or (step.accepted and step.accepted[1] or ''),
      submitted = raw,
      feedback = feedback,
      detail = step.solution_summary or '',
    }
  end

  error('grade_step supports only choice/input steps, got: ' .. tostring(step.type))
end

--- Retrieves a node from a branching 'dialogue' step.
---@param step table
---@param node_id? string
---@return table|nil node
---@return string|nil resolved_id
function M.dialogue_node(step, node_id)
  if type(step) ~= 'table' or step.type ~= 'dialogue' or type(step.nodes) ~= 'table' then
    return nil, nil
  end
  local id = node_id or step.start_node
  local node = step.nodes[id]
  if not node then
    id = step.start_node
    node = step.nodes[id]
  end
  return node, id
end

--- Evaluates a submitted choice at a dialogue node.
---@param step table
---@param node_id string
---@param choice_index number
---@return table
function M.evaluate_dialogue(step, node_id, choice_index)
  local node, resolved_id = M.dialogue_node(step, node_id)
  assert(node, 'Invalid dialogue node: ' .. tostring(node_id))
  local idx = tonumber(choice_index)
  local opt = idx and node.options and node.options[idx] or nil
  local exercise_id = step.id .. ':' .. resolved_id
  if not opt then
    return {
      correct = false,
      exercise_id = exercise_id,
      feedback = 'Ungültige Auswahl. Bitte wähle eine der nummerierten Antworten.',
      next_node = resolved_id,
      done = false,
      can_retry = true,
    }
  end
  local next_node = opt.next_node
  local done = (next_node == nil) and (opt.correct == true)
  return {
    correct = opt.correct == true,
    exercise_id = exercise_id,
    choice = opt,
    feedback = opt.feedback,
    npc_reaction = opt.npc_reaction,
    next_node = next_node,
    branch = opt.branch,
    done = done,
    can_retry = opt.can_retry == true or opt.correct ~= true,
  }
end

--- Formats a readable German label for any stored mistake exercise ID.
---@param exercise_id string
---@return string
function M.label_for_exercise(exercise_id)
  local id = tostring(exercise_id or '')
  local script, direction, romaji = id:match('^kana:([^:]+):([^:]+):(.+)$')
  if script and direction and romaji then
    local s_label = script == 'katakana' and 'Katakana' or 'Hiragana'
    local d_label = direction == 'kana_to_romaji' and 'Kana → Romaji' or 'Romaji → Kana'
    local sym = romaji
    for _, list in ipairs({ kana.data, kana.voiced, kana.combinations }) do
      for _, pair in ipairs(list) do
        if pair[2] == romaji then
          sym = (script == 'katakana' and pair[3] or pair[1]) .. ' (' .. romaji .. ')'
          break
        end
      end
      if sym ~= romaji then break end
    end
    return string.format('Kana (%s, %s): %s', s_label, d_label, sym)
  end
  local step_id, node_id = id:match('^([^:]+):(.+)$')
  if step_id and node_id then
    local step = M.get_step(step_id)
    if step then
      return string.format('%s (Abschnitt: %s)', step.title, node_id)
    end
  end
  local step = M.get_step(id)
  if step then
    return step.title
  end
  return id
end

--- Formats elapsed seconds into compact human-readable duration.
---@param seconds number
---@return string
function M.format_duration(seconds)
  local total = math.max(0, math.floor(tonumber(seconds) or 0))
  local hours = math.floor(total / 3600)
  local mins = math.floor((total % 3600) / 60)
  local secs = total % 60
  if hours > 0 then
    return string.format('%dh %02dm', hours, mins)
  end
  if mins > 0 then
    return string.format('%dm %02ds', mins, secs)
  end
  return string.format('%ds', secs)
end

return M
