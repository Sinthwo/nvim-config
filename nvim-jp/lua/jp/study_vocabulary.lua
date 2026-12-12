local M = {}
local practice = require('jp.practice')
local state = require('jp.study_state')

-- Spelling, reading, and German gloss for the study context.
local groups = {
  { 'A1 · Im Alltag', {
    { '友達', 'ともだち', 'Freundin, Freund' },
    { '朝ご飯', 'あさごはん', 'Frühstück' },
    { '明日', 'あした', 'morgen', { 'あす', 'みょうにち' } },
    { '駅', 'えき', 'Bahnhof' },
    { '店', 'みせ', 'Laden' },
    { '水', 'みず', 'Wasser' },
    { '家', 'いえ', 'Haus, Zuhause', { 'うち' } },
    { '六時半', 'ろくじはん', 'halb sieben' },
  } },
  { 'A2 · Unterwegs und im Restaurant', {
    { '片道', 'かたみち', 'einfache Fahrt' },
    { '往復', 'おうふく', 'Hin- und Rückfahrt' },
    { '乗り換え', 'のりかえ', 'Umsteigen' },
    { '交差点', 'こうさてん', 'Kreuzung' },
    { '右側', 'みぎがわ', 'rechte Seite' },
    { '予約', 'よやく', 'Reservierung' },
    { '注文', 'ちゅうもん', 'Bestellung' },
    { 'お会計', 'おかいけい', 'Rechnung, Bezahlen' },
  } },
  { 'B1 · Erklären und sich absprechen', {
    { '理由', 'りゆう', 'Grund' },
    { '経験', 'けいけん', 'Erfahrung' },
    { '予定', 'よてい', 'Plan, Termin' },
    { '確認', 'かくにん', 'Überprüfung, Bestätigung' },
    { '意見', 'いけん', 'Meinung' },
    { '提案', 'ていあん', 'Vorschlag' },
    { '中止', 'ちゅうし', 'Abbruch, Absage' },
    { '連絡', 'れんらく', 'Kontakt, Nachricht' },
  } },
  { 'B2 · Mitteilungen und Arbeit', {
    { '窓口', 'まどぐち', 'Schalter, Anlaufstelle' },
    { '受付時間', 'うけつけじかん', 'Öffnungszeiten der Annahmestelle' },
    { '短縮', 'たんしゅく', 'Verkürzung' },
    { '申請', 'しんせい', 'Antrag, Beantragung' },
    { '事前', 'じぜん', 'im Voraus' },
    { '延期', 'えんき', 'Verschiebung auf später' },
    { '資料', 'しりょう', 'Unterlagen, Material' },
    { '対応', 'たいおう', 'Reaktion, Bearbeitung' },
  } },
}

local function drills(entries)
  local questions = {}
  for _, entry in ipairs(entries) do
    questions[#questions + 1] = {
      id = 'vocabulary/' .. entry[1] .. '/reading',
      prompt = 'Wie liest du ' .. entry[1] .. ' („' .. entry[3] .. '“)? Kana oder Romaji.',
      answer = entry[2],
      aliases = entry[4],
      reading = true,
      explanation = entry[1] .. ' bedeutet „' .. entry[3] .. '“.'
    }
  end
  return questions
end

function M.questions()
  local questions = {}
  for _, group in ipairs(groups) do vim.list_extend(questions, drills(group[2])) end
  return questions
end

function M.open()
  vim.ui.select(groups, { prompt = 'Wortschatz · Thema wählen', format_item = function(group) return group[1] end }, function(group)
    if not group then return end
    vim.ui.select({ 'Wörter ansehen', 'Lesung üben', 'Lernkarten in beide Richtungen hinzufügen' },
      { prompt = group[1] }, function(action)
        if action == 'Wörter ansehen' then
          vim.ui.select(group[2], { prompt = group[1], format_item = function(entry)
            return ('%s（%s） · %s'):format(entry[1], entry[2], entry[3])
          end }, function() end)
        elseif action == 'Lesung üben' then
          local data = state.get()
          if data then practice.ask(practice.next(data, drills(group[2]))) end
        elseif action == 'Lernkarten in beide Richtungen hinzufügen' then
          local cards = {}
          for _, entry in ipairs(group[2]) do
            cards[#cards + 1] = { entry[1], entry[2] .. ' · ' .. entry[3], 'Vocabulary' }
            cards[#cards + 1] = { entry[3], entry[1] .. '（' .. entry[2] .. '）', 'Vocabulary' }
          end
          require('jp.flashcards').add_many(cards)
        end
      end)
  end)
end

return M
