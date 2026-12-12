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
      and ('Richtig! ' .. item.romaji .. ' → ' .. pair_note)
      or ('Nicht ganz.' .. extra_wrong .. ' Gesucht war: ' .. item.romaji .. ' → ' .. pair_note),
    detail = item.romaji .. ' → ' .. pair_note,
  }
end

-- Build vowel row dynamically from jp.kana.data so Kana reference stays in sync.
local function vowel_overview_lines()
  local rows = {}
  local tips = {
    a = 'a wie in „Vater“',
    i = 'i wie in „Igel“',
    u = 'u kurz, mit entspannten Lippen',
    e = 'e wie in „Ente“',
    o = 'o wie in „Ofen“',
  }
  for i = 1, math.min(5, #kana.data) do
    local p = kana.data[i]
    rows[#rows + 1] = string.format('  %s  /  %s   %-4s  —  %s', p[1], p[3], p[2], tips[p[2]] or p[2])
  end
  return rows
end

M.steps = {
  -- =========================================================================
  -- EINHEIT 1: Kana-Grundlagen (beide Richtungen, auf Basis von jp.kana)
  -- =========================================================================
  {
    id = 'p1_kana_intro',
    unit = 'Einheit 1: Kana-Grundlagen',
    title = 'Überblick: Hiragana & Katakana',
    type = 'guide',
    lines = (function()
      local out = {
        'Willkommen in Phase 1! Wir starten ohne Vorkenntnisse auf Deutsch.',
        '',
        'Im Japanischen gibt es zwei Silbenschriften (Kana):',
        '  • Hiragana (ひらがな) — japanische Wörter, Partikeln & Endungen',
        '  • Katakana (カタカナ) — Lehnwörter & fremde Namen (z. B. ドイツ = Deutschland)',
        '  • Romaji              — lateinische Umschrift als Einstiegshilfe',
        '',
        'Die fünf Grundvokale (Hiragana / Katakana / Romaji):',
      }
      for _, line in ipairs(vowel_overview_lines()) do
        out[#out + 1] = line
      end
      out[#out + 1] = ''
      out[#out + 1] = 'Tipp: Antworten bleiben in jeder Übung bis zu deiner Abgabe verborgen.'
      out[#out + 1] = 'Danach bekommst du direkt eine kurze Erklärung auf Deutsch.'
      return out
    end)(),
  },
  {
    id = 'p1_kana_hira_to_romaji',
    unit = 'Einheit 1: Kana-Grundlagen',
    title = 'Hiragana lesen (Kana → Romaji)',
    type = 'kana_drill',
    intro = 'Lies die Hiragana-Zeichen (Vokale, k- und s-Reihe) und gib die Romaji-Silbe ein.',
    drill = {
      pool = 'basic',
      script = 'hiragana',
      direction = 'kana_to_romaji',
      romaji_subset = { 'a', 'i', 'u', 'e', 'o', 'ka', 'ki', 'ku', 'ke', 'ko', 'sa', 'shi', 'su', 'se', 'so' },
      count = 5,
    },
  },
  {
    id = 'p1_kana_romaji_to_hira',
    unit = 'Einheit 1: Kana-Grundlagen',
    title = 'Hiragana zuordnen (Romaji → Kana)',
    type = 'kana_drill',
    intro = 'Jetzt umgekehrt: Ordne jeder Romaji-Silbe das passende Hiragana zu (1–4 oder direkt per IME tippen).',
    drill = {
      pool = 'basic',
      script = 'hiragana',
      direction = 'romaji_to_kana',
      romaji_subset = { 'a', 'i', 'u', 'e', 'o', 'ta', 'chi', 'tsu', 'te', 'to', 'na', 'ni', 'nu', 'ne', 'no' },
      count = 5,
      choices = 4,
    },
  },
  {
    id = 'p1_kana_kata_both',
    unit = 'Einheit 1: Kana-Grundlagen',
    title = 'Katakana in beide Richtungen (Kana ↔ Romaji)',
    type = 'kana_drill',
    intro = 'Katakana begegnen dir im Alltag ständig (z. B. コーヒー = Kaffee, ドイツ = Deutschland). Wir üben beide Richtungen.',
    drill = {
      pool = 'basic',
      script = 'katakana',
      direction = 'both',
      romaji_subset = { 'a', 'i', 'u', 'e', 'o', 'ka', 'ki', 'ko', 'sa', 'shi', 'su', 'ta', 'te', 'to', 'ha', 'hi', 'ma', 'ra', 'ri', 'ro' },
      count = 6,
      choices = 4,
    },
  },
  {
    id = 'p1_kana_mixed_drill',
    unit = 'Einheit 1: Kana-Grundlagen',
    title = 'Gemischter Zwei-Wege-Drill (Grund- & Stimmhaft-Kana)',
    type = 'kana_drill',
    intro = 'Stimmhafte Zeichen mit Dakuten (゛) und Handakuten (゜), z. B. か→が (ka→ga), は→ぱ (ha→pa), gemischt in beide Richtungen.',
    drill = {
      pool = 'basic_and_voiced',
      script = 'mixed',
      direction = 'both',
      romaji_subset = { 'ga', 'gi', 'gu', 'ge', 'go', 'za', 'ji', 'de', 'do', 'ba', 'bi', 'pa', 'pi', 'wa', 'wo', 'n' },
      count = 6,
      choices = 4,
    },
  },

  -- =========================================================================
  -- EINHEIT 2: Begrüßungen & Höflichkeit (Guided Greetings)
  -- =========================================================================
  {
    id = 'p1_greet_guide',
    unit = 'Einheit 2: Begrüßungen & Höflichkeit',
    title = 'Wichtige Begrüßungen mit Lesung & Deutsch',
    type = 'guide',
    lines = {
      'Im Japanischen richtet sich die Begrüßung nach Tageszeit und Höflichkeitsstufe:',
      '',
      '  おはようございます        [ohayou gozaimasu]    Guten Morgen (höflich)',
      '    ↳ kurz unter Freunden:  おはよう [ohayou]',
      '  こんにちは                [konnichiwa]          Guten Tag / Hallo',
      '    ↳ Achtung: das letzte は wird hier „wa“ ausgesprochen!',
      '  こんばんは                [konbanwa]            Guten Abend (は = „wa“)',
      '  おやすみなさい            [oyasuminasai]        Gute Nacht',
      '  ありがとうございます      [arigatou gozaimasu]  Vielen Dank (höflich)',
      '  すみません                [sumimasen]           Entschuldigung / Darf ich kurz…',
      '  さようなら / またね       [sayounara / mata ne] Auf Wiedersehen / Bis dann',
      '',
      'Merke: Mit „ございます“ (gozaimasu) klingt eine Begrüßung oder ein Dank',
      'gegenüber Fremden, Lehrenden oder im Geschäft direkt respektvoll.',
    },
  },
  {
    id = 'p1_greet_situation_morning',
    unit = 'Einheit 2: Begrüßungen & Höflichkeit',
    title = 'Übung: Morgens im Sprachkurs',
    type = 'choice',
    prompt = 'Es ist 8:30 Uhr morgens. Du betrittst deinen Japanischkurs und begrüßt deine Lehrerin höflich. Was sagst du?',
    options = {
      {
        label = 'おはようございます  (ohayou gozaimasu)',
        correct = true,
        feedback = 'Genau richtig! „おはようございます“ ist die höfliche Morgenbegrüßung – perfekt für Lehrende und Fremde.',
      },
      {
        label = 'おはよう  (ohayou)',
        correct = false,
        feedback = 'Das bedeutet zwar „Guten Morgen“, ist aber die lockere Form für Freunde oder Familie. Gegenüber einer Lehrerin sagst du höflich „おはようございます“.',
      },
      {
        label = 'こんばんは  (konbanwa)',
        correct = false,
        feedback = '„こんばんは“ benutzt man erst am Abend („Guten Abend“). Am Morgen sagst du höflich „おはようございます“.',
      },
      {
        label = 'おやすみなさい  (oyasuminasai)',
        correct = false,
        feedback = '„おやすみなさい“ bedeutet „Gute Nacht“ vor dem Schlafengehen. Morgens passt „おはようございます“.',
      },
    },
    solution_summary = 'おはようございます [ohayou gozaimasu] — Guten Morgen (höflich)',
  },
  {
    id = 'p1_greet_reading_wa',
    unit = 'Einheit 2: Begrüßungen & Höflichkeit',
    title = 'Übung: Aussprache von こんにちは',
    type = 'input',
    prompt = 'Wie lautet die richtige Romaji-Lesung für „こんにちは“ (Guten Tag)? Achte besonders auf das letzte Zeichen.',
    placeholder = 'Romaji eingeben...',
    accepted = { 'konnichiwa', "kon'nichiwa" },
    common_mistakes = {
      konnichiha = 'Fast! Das Zeichen は wird in „こんにちは“ als „wa“ gesprochen, nicht „ha“ → konnichiwa.',
      konichiwa = 'Fast richtig – achte auf das doppelte „n“ (ん + に) → konnichiwa.',
      konbanwa = '„konbanwa“ ist こんばんは (Guten Abend). Hier steht こんにちは (Guten Tag) → konnichiwa.',
    },
    success_feedback = 'Super! こんにちは wird „konnichiwa“ gesprochen – das auslautende は klingt wie „wa“.',
    fail_feedback = 'Nicht ganz. こんにちは (Guten Tag) wird „konnichiwa“ gesprochen (mit doppeltem n und は = wa).',
    solution_summary = 'こんにちは [konnichiwa] — Guten Tag / Hallo',
  },
  {
    id = 'p1_greet_polite_excuse',
    unit = 'Einheit 2: Begrüßungen & Höflichkeit',
    title = 'Übung: Jemanden höflich ansprechen',
    type = 'choice',
    prompt = 'In einem kleinen Laden in Tokio möchtest du die Verkäuferin höflich auf dich aufmerksam machen. Welcher Ausdruck passt am besten?',
    options = {
      {
        label = 'すみません  (sumimasen)',
        correct = true,
        feedback = 'Richtig! „すみません“ heißt nicht nur „Entschuldigung“, sondern ist die Standardformel, um Personal oder Passanten höflich anzusprechen.',
      },
      {
        label = 'さようなら  (sayounara)',
        correct = false,
        feedback = '„さようなら“ ist eine Verabschiedung („Auf Wiedersehen“), kein höfliches Ansprechen.',
      },
      {
        label = 'またね  (mata ne)',
        correct = false,
        feedback = '„またね“ heißt locker „Bis dann!“ unter Freunden. Im Laden passt „すみません“.',
      },
      {
        label = 'おやすみなさい  (oyasuminasai)',
        correct = false,
        feedback = '„おやすみなさい“ bedeutet „Gute Nacht“. Um jemanden anzusprechen, nutzt man „すみません“.',
      },
    },
    solution_summary = 'すみません [sumimasen] — Entschuldigung / Darf ich kurz stören?',
  },

  -- =========================================================================
  -- EINHEIT 3: Sich vorstellen (Guided Self-Introduction)
  -- =========================================================================
  {
    id = 'p1_intro_guide',
    unit = 'Einheit 3: Sich vorstellen',
    title = 'Die klassische Vorstellung (じこしょうかい)',
    type = 'guide',
    lines = {
      'Eine höfliche japanische Vorstellung folgt einem klaren, einfachen Muster:',
      '',
      '  1. はじめまして。',
      '     [hajimemashite.] — Sehr erfreut! (Nur beim allerersten Kennenlernen.)',
      '',
      '  2. わたしは [Name] です。   (mit Kanji: 私は [Name] です。)',
      '     [watashi wa [Name] desu.] — Ich bin [Name].',
      '     ↳ は (gesprochen „wa“) markiert das Thema („Was mich betrifft …“).',
      '     ↳ です (desu) macht den Satz höflich; das „u“ klingt am Ende sehr leise.',
      '',
      '  3. ドイツから きました。    (mit Kanji: ドイツから 来ました。)',
      '     [doitsu kara kimashita.] — Ich komme aus Deutschland.',
      '     ↳ Varianten: オーストリア [oosutoria] (Österreich), スイス [suisu] (Schweiz)',
      '',
      '  4. よろしく おねがいします。',
      '     [yoroshiku onegaishimasu.] — Freut mich / Auf gute Zusammenarbeit!',
      '',
      'Nützliche Vokabeln dazu:',
      '  がくせい (学生)   [gakusei]   — Student/in, Schüler/in',
      '  かいしゃいん (会社員) [kaishain] — Büroangestellte/r',
    },
  },
  {
    id = 'p1_intro_particle',
    unit = 'Einheit 3: Sich vorstellen',
    title = 'Übung: Die Themenpartikel im Satz',
    type = 'choice',
    prompt = 'Welches Zeichen gehört in die Lücke für „Ich bin Alex“?\n\n  わたし [ ___ ] アレックス です。',
    options = {
      {
        label = 'は  (als Partikel gesprochen: wa)',
        correct = true,
        feedback = 'Richtig! Die Themenpartikel wird immer mit dem Hiragana „は“ geschrieben, aber als „wa“ ausgesprochen: わたしは アレックス です。',
      },
      {
        label = 'わ  (wa)',
        correct = false,
        feedback = 'Häufige Falle! Man hört zwar „wa“, aber als Themenpartikel schreibt man im Japanischen immer „は“, niemals „わ“.',
      },
      {
        label = 'を  (wo / o)',
        correct = false,
        feedback = '„を“ markiert das direkte Objekt eines Verbs (z. B. コーヒーを ください), nicht das Satzthema.',
      },
      {
        label = 'の  (no)',
        correct = false,
        feedback = '„の“ verbindet zwei Nomen (Besitz/Zugehörigkeit, z. B. わたしの ほん = mein Buch). Für das Thema brauchst du „は“.',
      },
    },
    solution_summary = 'わたしは アレックス です。 [watashi wa arekkusu desu.] — Ich bin Alex.',
  },
  {
    id = 'p1_intro_build',
    unit = 'Einheit 3: Sich vorstellen',
    title = 'Übung: Erster Satz beim Kennenlernen',
    type = 'input',
    prompt = 'Wie sagst du ganz am Anfang einer ersten Begegnung „Sehr erfreut / Freut mich“? (Romaji oder Hiragana)',
    placeholder = 'z. B. Romaji oder Hiragana...',
    accepted = { 'hajimemashite', 'はじめまして', '初めまして' },
    common_mistakes = {
      yoroshiku = '„よろしく (おねがいします)“ kommt meistens am ENDE der Vorstellung. Am Anfang steht „はじめまして“ (hajimemashite).',
      yoroshikuonegaishimasu = '„よろしく おねがいします“ sagt man als Abschluss der Vorstellung. Ganz am Anfang sagt man „はじめまして“ (hajimemashite).',
      konnichiwa = '„こんにちは“ heißt allgemein „Guten Tag“. Die typische Kennenlern-Formel lautet „はじめまして“ (hajimemashite).',
    },
    success_feedback = 'Klasse! „はじめまして“ (hajimemashite) eröffnet fast jede erste Vorstellung auf Japanisch.',
    fail_feedback = 'Nicht ganz. Beim allerersten Treffen sagt man „はじめまして“ (hajimemashite — wörtlich: zum ersten Mal).',
    solution_summary = 'はじめまして。 [hajimemashite.] — Sehr erfreut (beim ersten Treffen).',
  },
  {
    id = 'p1_intro_origin',
    unit = 'Einheit 3: Sich vorstellen',
    title = 'Übung: Herkunft angeben',
    type = 'choice',
    prompt = 'Wie sagst du höflich: „Ich komme aus Deutschland.“?',
    options = {
      {
        label = 'ドイツから きました。  (doitsu kara kimashita.)',
        correct = true,
        feedback = 'Richtig! „から“ bedeutet „aus/von“ und „きました“ (来ました) heißt „bin gekommen“.',
      },
      {
        label = 'ドイツへ いきます。  (doitsu e ikimasu.)',
        correct = false,
        feedback = '„ドイツへ いきます“ bedeutet „Ich reise/gehe nach Deutschland“. Für die Herkunft brauchst du „から きました“.',
      },
      {
        label = 'ドイツの ほんです。  (doitsu no hon desu.)',
        correct = false,
        feedback = 'Das bedeutet „Das ist ein deutsches Buch“ (ほん = Buch). Für „Ich komme aus Deutschland“ sagst du „ドイツから きました“.',
      },
      {
        label = 'ドイツは ありがとう。  (doitsu wa arigatou.)',
        correct = false,
        feedback = 'Das bedeutet eher „Was Deutschland betrifft: Danke“ – nicht deine Herkunft. Richtig: „ドイツから きました“.',
      },
    },
    solution_summary = 'ドイツから きました。 [doitsu kara kimashita.] — Ich komme aus Deutschland.',
  },

  -- =========================================================================
  -- EINHEIT 4: Verzweigte Alltagsgespräche (Branching Everyday Conversation)
  -- =========================================================================
  {
    id = 'p1_conv_cafe_intro',
    unit = 'Einheit 4: Alltagsgespräche',
    title = 'Vorbereitung: Im Café in Tokio (カフェで)',
    type = 'guide',
    lines = {
      'Gleich führst du zwei verzweigte Alltagsgespräche auf Japanisch.',
      'Deine Wahl bestimmt, wie dein Gegenüber antwortet!',
      '',
      'Wichtige Wörter für das Café:',
      '  いらっしゃいませ          [irasshaimase]         Herzlich willkommen! (Personal)',
      '  ごちゅうもんは？          [gochuumon wa?]        Was möchten Sie bestellen?',
      '  コーヒー                  [koohii]               Kaffee',
      '  おちゃ                    [ocha]                 (grüner) Tee',
      '  ホット / アイス           [hotto / aisu]         heiß / eisgekühlt',
      '  あたたかい / つめたい     [atatakai / tsumetai]  warm / kalt (z. B. bei Tee)',
      '  〜を ください             [... o kudasai]        Bitte geben Sie mir …',
      '  〜を おねがいします       [... o onegaishimasu]  … bitte (sehr höflich)',
      '  いくらですか？            [ikura desu ka?]       Wie viel kostet es?',
      '  ごちそうさまでした        [gochisousama deshita] Vielen Dank für Speis & Trank',
    },
  },
  {
    id = 'p1_conv_cafe',
    unit = 'Einheit 4: Alltagsgespräche',
    title = 'Gespräch 1 (verzweigt): Bestellung im Café',
    type = 'dialogue',
    scenario = 'Du betrittst ein kleines Café in Tokio. Die Bedienung lächelt dich hinter dem Tresen an.',
    start_node = 'start',
    nodes = {
      start = {
        speaker = 'Bedienung (店員)',
        jp = 'いらっしゃいませ！ ごちゅうもんは？',
        romaji = 'irasshaimase! gochuumon wa?',
        de = 'Herzlich willkommen! Was möchten Sie bestellen?',
        goal = 'Bestelle höflich ein Getränk (Kaffee oder Tee). Dein Getränk verzweigt das weitere Gespräch!',
        options = {
          {
            label = 'コーヒーを ください。  (koohii o kudasai.)',
            de = 'Einen Kaffee, bitte.',
            correct = true,
            branch = 'coffee',
            next_node = 'temp_coffee',
            feedback = 'Sehr gut! „〜を ください“ ist eine klare, höfliche Bestellformel. Jetzt geht es auf dem Kaffee-Pfad weiter.',
            npc_reaction = {
              speaker = 'Bedienung (店員)',
              jp = 'かしこまりました、コーヒーですね！',
              romaji = 'kashikomarimashita, koohii desu ne!',
              de = 'Sehr gern, ein Kaffee!',
            },
          },
          {
            label = 'おちゃを おねがいします。  (ocha o onegaishimasu.)',
            de = 'Einen (grünen) Tee, bitte.',
            correct = true,
            branch = 'tea',
            next_node = 'temp_tea',
            feedback = 'Ausgezeichnet! „〜を おねがいします“ klingt besonders höflich und natürlich. Jetzt folgt der Tee-Pfad.',
            npc_reaction = {
              speaker = 'Bedienung (店員)',
              jp = 'かしこまりました、おちゃですね！',
              romaji = 'kashikomarimashita, ocha desu ne!',
              de = 'Sehr gern, ein grüner Tee!',
            },
          },
          {
            label = 'コーヒー。  (koohii.)',
            de = 'Kaffee.',
            correct = false,
            branch = 'coffee_blunt',
            next_node = 'temp_coffee',
            can_retry = true,
            feedback = 'Verstanden wird es zwar, aber ein einzelnes Nomen wirkt im Café recht schroff. Besser: „コーヒーを ください“ oder „コーヒーを おねがいします“. Du kannst es nochmal höflicher probieren (r) oder im Gespräch weitergehen.',
            npc_reaction = {
              speaker = 'Bedienung (店員)',
              jp = 'はい、コーヒーですね。',
              romaji = 'hai, koohii desu ne.',
              de = 'Jawohl, einen Kaffee.',
            },
          },
          {
            label = 'さようなら！  (sayounara!)',
            de = 'Auf Wiedersehen!',
            correct = false,
            next_node = 'start',
            can_retry = true,
            feedback = '„さようなら“ ist eine Verabschiedung – du bist aber gerade erst angekommen! Bestelle lieber mit „〜を ください“ oder „〜を おねがいします“.',
            npc_reaction = {
              speaker = 'Bedienung (店員)',
              jp = 'えっ、もう おかえりですか？',
              romaji = 'e, mou okaeri desu ka?',
              de = 'Oh, gehen Sie schon wieder?',
            },
          },
        },
      },
      temp_coffee = {
        speaker = 'Bedienung (店員)',
        jp = 'ホットと アイス、どちらに しますか？',
        romaji = 'hotto to aisu, dochira ni shimasu ka?',
        de = 'Heiß oder eisgekühlt, welches möchten Sie?',
        goal = 'Wähle höflich zwischen heißem (ホット) und eisgekühltem (アイス) Kaffee.',
        options = {
          {
            label = 'ホットを おねがいします。  (hotto o onegaishimasu.)',
            de = 'Heiß, bitte.',
            correct = true,
            branch = 'coffee_hot',
            next_node = 'price_check',
            feedback = 'Perfekt! „ホット“ (hotto) steht im japanischen Café für heißen Kaffee.',
            npc_reaction = {
              speaker = 'Bedienung (店員)',
              jp = 'ホットコーヒーですね。すこし おまちください。',
              romaji = 'hotto koohii desu ne. sukoshi omachi kudasai.',
              de = 'Ein heißer Kaffee. Bitte warten Sie einen Moment.',
            },
          },
          {
            label = 'アイスを ください。  (aisu o kudasai.)',
            de = 'Eisgekühlt, bitte.',
            correct = true,
            branch = 'coffee_iced',
            next_node = 'price_check',
            feedback = 'Sehr schön! „アイス“ (aisu) bedeutet bei Getränken „eisgekühlt“ (Eiskaffee).',
            npc_reaction = {
              speaker = 'Bedienung (店員)',
              jp = 'アイスコーヒーですね。すこし おまちください。',
              romaji = 'aisu koohii desu ne. sukoshi omachi kudasai.',
              de = 'Ein Eiskaffee. Bitte warten Sie einen Moment.',
            },
          },
          {
            label = 'おやすみなさい。  (oyasuminasai.)',
            de = 'Gute Nacht.',
            correct = false,
            next_node = 'temp_coffee',
            can_retry = true,
            feedback = '„おやすみなさい“ heißt „Gute Nacht“ und beantwortet nicht die Frage nach heiß (ホット) oder eisgekühlt (アイス).',
            npc_reaction = {
              speaker = 'Bedienung (店員)',
              jp = 'すみません、ホットですか？ アイスですか？',
              romaji = 'sumimasen, hotto desu ka? aisu desu ka?',
              de = 'Entschuldigung, möchten Sie heiß oder eisgekühlt?',
            },
          },
        },
      },
      temp_tea = {
        speaker = 'Bedienung (店員)',
        jp = 'あたたかい おちゃと つめたい おちゃ、どちらが いいですか？',
        romaji = 'atatakai ocha to tsumetai ocha, dochira ga ii desu ka?',
        de = 'Warmen Tee oder kalten Tee, was ist Ihnen lieber?',
        goal = 'Entscheide dich höflich für warmen (あたたかい) oder kalten (つめたい) Tee.',
        options = {
          {
            label = 'あたたかい おちゃを おねがいします。  (atatakai ocha o onegaishimasu.)',
            de = 'Warmen Tee, bitte.',
            correct = true,
            branch = 'tea_warm',
            next_node = 'price_check',
            feedback = 'Wunderbar! „あたたかい“ bedeutet „warm“ und passt besonders gut zu japanischem Grüntee.',
            npc_reaction = {
              speaker = 'Bedienung (店員)',
              jp = 'あたたかい おちゃですね。すぐ おもちします！',
              romaji = 'atatakai ocha desu ne. sugu omochi shimasu!',
              de = 'Ein warmer Tee. Ich bringe ihn sofort!',
            },
          },
          {
            label = 'つめたい おちゃを ください。  (tsumetai ocha o kudasai.)',
            de = 'Kalten Tee, bitte.',
            correct = true,
            branch = 'tea_cold',
            next_node = 'price_check',
            feedback = 'Klasse! „つめたい“ (tsumetai) beschreibt kalte Getränke oder Dinge beim Berühren.',
            npc_reaction = {
              speaker = 'Bedienung (店員)',
              jp = 'つめたい おちゃですね。すぐ おもちします！',
              romaji = 'tsumetai ocha desu ne. sugu omochi shimasu!',
              de = 'Ein kalter Tee. Ich bringe ihn sofort!',
            },
          },
          {
            label = 'はじめまして。  (hajimemashite.)',
            de = 'Sehr erfreut (beim ersten Treffen).',
            correct = false,
            next_node = 'temp_tea',
            can_retry = true,
            feedback = '„はじめまして“ nutzt man bei persönlichen Vorstellungen, nicht als Antwort auf warm (あたたかい) oder kalt (つめたい).',
            npc_reaction = {
              speaker = 'Bedienung (店員)',
              jp = 'あのう、あたたかい おちゃと つめたい おちゃ、どちらに しますか？',
              romaji = 'anou, atatakai ocha to tsumetai ocha, dochira ni shimasu ka?',
              de = 'Ähm, möchten Sie warmen oder kalten Tee?',
            },
          },
        },
      },
      price_check = {
        speaker = 'Bedienung (店員)',
        jp = 'おまたせしました！ どうぞ。',
        romaji = 'omatase shimashita! douzo.',
        de = 'Vielen Dank fürs Warten! Bitte sehr.',
        goal = 'Frage höflich nach dem Preis deines Getränks.',
        options = {
          {
            label = 'ありがとうございます。いくらですか？  (arigatou gozaimasu. ikura desu ka?)',
            de = 'Vielen Dank. Wie viel kostet es?',
            correct = true,
            next_node = 'pay_close',
            feedback = 'Sehr natürlich! Erst kurz bedanken („ありがとうございます“), dann nach dem Preis fragen („いくらですか？“).',
            npc_reaction = {
              speaker = 'Bedienung (店員)',
              jp = '450えんです。',
              romaji = '450-en desu.',
              de = 'Das macht 450 Yen.',
            },
          },
          {
            label = 'いくらですか？  (ikura desu ka?)',
            de = 'Wie viel kostet es?',
            correct = true,
            next_node = 'pay_close',
            feedback = 'Richtig! „いくらですか？“ ist die höfliche Standardfrage nach dem Preis.',
            npc_reaction = {
              speaker = 'Bedienung (店員)',
              jp = '450えんです。',
              romaji = '450-en desu.',
              de = 'Das macht 450 Yen.',
            },
          },
          {
            label = 'わたしは コーヒーです。  (watashi wa koohii desu.)',
            de = 'Ich bin Kaffee.',
            correct = false,
            next_node = 'price_check',
            can_retry = true,
            feedback = 'Wörtlich heißt das zwar „Ich bin Kaffee“ (in manchen Kontexten „Für mich Kaffee“), aber hier möchtest du nach dem Preis fragen: „いくらですか？“.',
            npc_reaction = {
              speaker = 'Bedienung (店員)',
              jp = 'おかいけいですか？',
              romaji = 'okaikei desu ka?',
              de = 'Möchten Sie bezahlen?',
            },
          },
        },
      },
      pay_close = {
        speaker = 'Bedienung (店員)',
        jp = '450えん ちょうど いただきます。ありがとうございました！',
        romaji = '450-en choudo itadakimasu. arigatou gozaimashita!',
        de = '450 Yen passend, vielen Dank!',
        goal = 'Bedanke dich höflich zum Abschluss.',
        options = {
          {
            label = 'ありがとうございます。  (arigatou gozaimasu.)',
            de = 'Vielen Dank.',
            correct = true,
            next_node = nil,
            feedback = 'Sehr gut! Ein freundliches „ありがとうございます“ passt immer beim Verabschieden im Café.',
          },
          {
            label = 'ごちそうさまでした。  (gochisousama deshita.)',
            de = 'Vielen Dank für Speis und Trank!',
            correct = true,
            next_node = nil,
            feedback = 'Fantastisch! „ごちそうさまでした“ ist die authentische japanische Formel nach dem Essen oder Trinken im Café/Restaurant.',
          },
          {
            label = 'すみません、いくらですか？  (sumimasen, ikura desu ka?)',
            de = 'Entschuldigung, wie viel kostet es?',
            correct = false,
            next_node = 'pay_close',
            can_retry = true,
            feedback = 'Du hast gerade schon 450 Yen bezahlt! Jetzt passt ein höfliches Dankeschön wie „ありがとうございます“ oder „ごちそうさまでした“.',
          },
        },
      },
    },
  },
  {
    id = 'p1_conv_meet',
    unit = 'Einheit 4: Alltagsgespräche',
    title = 'Gespräch 2 (verzweigt): Erstes Treffen mit Kenji',
    type = 'dialogue',
    scenario = 'Nach dem Café lernst du bei einem Sprachaustausch Kenji (けんじ) kennen.',
    start_node = 'greet',
    nodes = {
      greet = {
        speaker = 'Kenji (けんじ)',
        jp = 'こんにちは！ はじめまして。わたしは けんじです。',
        romaji = 'konnichiwa! hajimemashite. watashi wa kenji desu.',
        de = 'Hallo! Freut mich. Ich bin Kenji.',
        goal = 'Begrüße Kenji und stelle dich vor. Je nachdem, ob du deine Herkunft direkt nennst, fragt Kenji unterschiedlich nach.',
        options = {
          {
            label = 'はじめまして！ ドイツから きました。よろしく おねがいします。  (hajimemashite! doitsu kara kimashita. yoroshiku onegaishimasu.)',
            de = 'Freut mich! Ich komme aus Deutschland. Auf gute Zusammenarbeit!',
            correct = true,
            branch = 'direct_origin',
            next_node = 'compliment',
            feedback = 'Sehr schön! Weil du Deutschland direkt genannt hast, knüpft Kenji sofort daran an.',
          },
          {
            label = 'こんにちは！ はじめまして。よろしく おねがいします。  (konnichiwa! hajimemashite. yoroshiku onegaishimasu.)',
            de = 'Hallo! Sehr erfreut. Freut mich!',
            correct = true,
            branch = 'ask_origin',
            next_node = 'origin_q',
            feedback = 'Höflich und natürlich! Jetzt fragt Kenji dich neugierig nach deiner Herkunft.',
          },
          {
            label = 'おはようございます！ さようなら。  (ohayou gozaimasu! sayounara.)',
            de = 'Guten Morgen! Auf Wiedersehen.',
            correct = false,
            next_node = 'greet',
            can_retry = true,
            feedback = 'Kenji begrüßt dich tagsüber mit „こんにちは“ – und „さようなら“ würde das Gespräch sofort beenden!',
            npc_reaction = {
              speaker = 'Kenji (けんじ)',
              jp = 'えっ、もう いくんですか？',
              romaji = 'e, mou iku n desu ka?',
              de = 'Oh, gehst du etwa schon?',
            },
          },
        },
      },
      compliment = {
        speaker = 'Kenji (けんじ)',
        jp = 'ドイツですか！ にほんごが じょうずですね。',
        romaji = 'doitsu desu ka! nihongo ga jouzu desu ne.',
        de = 'Aus Deutschland! Ihr Japanisch ist aber gut.',
        goal = 'Reagiere höflich auf Kenjis Kompliment (im Japanischen reagiert man oft bescheiden).',
        options = {
          {
            label = 'いいえ、まだまだです。ありがとうございます！  (iie, madamada desu. arigatou gozaimasu!)',
            de = 'Nein, ich habe noch viel zu lernen. Vielen Dank!',
            correct = true,
            next_node = 'farewell',
            feedback = 'Typisch japanisch und sehr charmant! „まだまだです“ bedeutet wörtlich „noch längst nicht“ – eine klassische bescheidene Antwort.',
          },
          {
            label = 'ありがとうございます。すこし べんきょう しています。  (arigatou gozaimasu. sukoshi benkyou shite imasu.)',
            de = 'Vielen Dank. Ich lerne ein bisschen.',
            correct = true,
            next_node = 'farewell',
            feedback = 'Sehr gut! Freundlich bedanken und erwähnen, dass man lernt („べんきょう しています“), kommt immer sympathisch an.',
          },
          {
            label = 'いくらですか？  (ikura desu ka?)',
            de = 'Wie viel kostet es?',
            correct = false,
            next_node = 'compliment',
            can_retry = true,
            feedback = '„いくらですか？“ fragt nach einem Preis, nicht nach einer Reaktion auf ein Kompliment.',
          },
        },
      },
      origin_q = {
        speaker = 'Kenji (けんじ)',
        jp = 'どちらから きましたか？',
        romaji = 'dochira kara kimashita ka?',
        de = 'Woher kommen Sie?',
        goal = 'Nenne höflich deine Herkunft mit „〜から きました“.',
        options = {
          {
            label = 'ドイツから きました。  (doitsu kara kimashita.)',
            de = 'Ich komme aus Deutschland.',
            correct = true,
            next_node = 'farewell',
            feedback = 'Perfekt! „ドイツから きました“ beantwortet „どちらから きましたか？“ genau richtig.',
          },
          {
            label = 'オーストリアから きました。  (oosutoria kara kimashita.)',
            de = 'Ich komme aus Österreich.',
            correct = true,
            next_node = 'farewell',
            feedback = 'Perfekt! „オーストリア“ ist Österreich in Katakana, gefolgt von „から きました“.',
          },
          {
            label = 'スイスから きました。  (suisu kara kimashita.)',
            de = 'Ich komme aus der Schweiz.',
            correct = true,
            next_node = 'farewell',
            feedback = 'Perfekt! „スイス“ ist Schweiz in Katakana, gefolgt von „から きました“.',
          },
          {
            label = 'コーヒーを ください。  (koohii o kudasai.)',
            de = 'Einen Kaffee, bitte.',
            correct = false,
            next_node = 'origin_q',
            can_retry = true,
            feedback = 'Kenji fragt nach deiner Herkunft („どちらから きましたか？“), nicht nach einer Getränkebestellung.',
          },
        },
      },
      farewell = {
        speaker = 'Kenji (けんじ)',
        jp = 'また あいましょう！ きょうは ありがとうございました。',
        romaji = 'mata aimashou! kyou wa arigatou gozaimashita.',
        de = 'Sehen wir uns wieder! Vielen Dank für heute.',
        goal = 'Verabschiede dich freundlich von Kenji.',
        options = {
          {
            label = 'ありがとうございます。また あいましょう！  (arigatou gozaimasu. mata aimashou!)',
            de = 'Vielen Dank. Sehen wir uns wieder!',
            correct = true,
            next_node = nil,
            feedback = 'Hervorragend! Du hast dein erstes japanisches Gespräch souverän abgeschlossen.',
          },
          {
            label = 'はい、よろしく おねがいします！ またね。  (hai, yoroshiku onegaishimasu! mata ne.)',
            de = 'Ja, sehr gern! Bis bald.',
            correct = true,
            next_node = nil,
            feedback = 'Sympathischer, locker-freundlicher Abschied – sehr gut gemacht!',
          },
          {
            label = 'はじめまして。  (hajimemashite.)',
            de = 'Sehr erfreut (beim ersten Treffen).',
            correct = false,
            next_node = 'farewell',
            can_retry = true,
            feedback = '„はじめまして“ sagt man nur zur Begrüßung beim ersten Treffen, nicht beim Abschied.',
          },
        },
      },
    },
  },

  -- =========================================================================
  -- ABSCHLUSS PHASE 1
  -- =========================================================================
  {
    id = 'p1_summary',
    unit = 'Abschluss: Phase 1',
    title = 'Phase 1 abgeschlossen – Rückblick',
    type = 'summary',
    lines = {
      'Herzlichen Glückwunsch! Du hast alle Einheiten von Phase 1 durchgearbeitet:',
      '  • Hiragana & Katakana in beiden Richtungen (Kana ↔ Romaji)',
      '  • Höfliche Begrüßungen nach Tageszeit & Situation',
      '  • Selbstvorstellung mit Themenpartikel は und です',
      '  • Zwei verzweigte Alltagsgespräche (Café & Erstes Treffen)',
    },
  },
}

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
