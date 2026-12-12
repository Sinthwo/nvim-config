local M = {}
local state = require('jp.study_state')
local practice = require('jp.practice')

-- Character, core meaning aliases, example word, its kana reading and German gloss.
local groups = {
  { 'Zeit und Kalender', {
    { '日', { 'Tag', 'Sonne' }, '日曜日', 'にちようび', 'Sonntag' },
    { '月', { 'Monat', 'Mond' }, '月曜日', 'げつようび', 'Montag' },
    { '年', { 'Jahr' }, '来年', 'らいねん', 'nächstes Jahr' },
    { '時', { 'Zeit', 'Stunde' }, '時間', 'じかん', 'Zeit' },
    { '分', { 'Minute', 'Teil', 'Anteil' }, '五分', 'ごふん', 'fünf Minuten' },
    { '週', { 'Woche' }, '今週', 'こんしゅう', 'diese Woche' },
  } },
  { 'Unterwegs', {
    { '駅', { 'Bahnhof', 'Station' }, '駅前', 'えきまえ', 'vor dem Bahnhof' },
    { '道', { 'Weg', 'Straße', 'Strasse' }, '山道', 'やまみち', 'Bergpfad' },
    { '車', { 'Auto', 'Wagen', 'Fahrzeug' }, '電車', 'でんしゃ', 'Zug' },
    { '東', { 'Osten', 'Ost' }, '東口', 'ひがしぐち', 'Ostausgang' },
    { '西', { 'Westen', 'West' }, '西口', 'にしぐち', 'Westausgang' },
    { '口', { 'Mund', 'Öffnung', 'Ausgang' }, '入口', 'いりぐち', 'Eingang' },
  } },
  { 'Essen und Einkaufen', {
    { '食', { 'essen', 'Essen', 'Nahrung' }, '食事', 'しょくじ', 'Mahlzeit' },
    { '飲', { 'trinken' }, '飲み物', 'のみもの', 'Getränk' },
    { '水', { 'Wasser' }, '水道', 'すいどう', 'Wasserleitung' },
    { '魚', { 'Fisch' }, '魚屋', 'さかなや', 'Fischgeschäft' },
    { '店', { 'Laden', 'Geschäft' }, '本店', 'ほんてん', 'Hauptgeschäft' },
    { '買', { 'kaufen', 'einkaufen', 'Kauf' }, '買い物', 'かいもの', 'Einkauf' },
  } },
  { 'Lernen und Arbeit', {
    { '学', { 'lernen', 'Studium', 'studieren', 'Lernen' }, '学校', 'がっこう', 'Schule' },
    { '書', { 'schreiben', 'Schrift' }, '書店', 'しょてん', 'Buchhandlung' },
    { '読', { 'lesen', 'Lesung', 'Lesen' }, '読書', 'どくしょ', 'Lesen als Beschäftigung' },
    { '話', { 'sprechen', 'Gespräch', 'reden', 'Geschichte' }, '電話', 'でんわ', 'Telefon' },
    { '会', { 'treffen', 'Treffen', 'Versammlung' }, '会議', 'かいぎ', 'Besprechung' },
    { '社', { 'Firma', 'Gesellschaft', 'Schrein', 'Unternehmen' }, '会社', 'かいしゃ', 'Firma' },
  } },
}

local function questions(entry)
  local kanji, meanings, word, reading, gloss = unpack(entry)
  local explanation = ('Beispiel: %s（%s）– %s. %s bedeutet unter anderem %s.'):format(
    word, reading, gloss, kanji, table.concat(meanings, ', '))
  return {
    { id = 'kanji/' .. kanji .. '/meaning', prompt = 'Nenne eine Grundbedeutung von ' .. kanji .. ' auf Deutsch.',
      answer = meanings[1], aliases = meanings, explanation = explanation },
    { id = 'kanji/' .. kanji .. '/reading', prompt = 'Wie liest du ' .. word .. ' („' .. gloss .. '“)? Kana oder Romaji.',
      answer = reading, reading = true, explanation = explanation },
  }
end

function M.questions()
  local all = {}
  for _, group in ipairs(groups) do
    for _, entry in ipairs(group[2]) do vim.list_extend(all, questions(entry)) end
  end
  return all
end

function M.open()
  vim.ui.select(groups, { prompt = 'Kanji · Thema wählen', format_item = function(group) return group[1] end }, function(group)
    if not group then return end
    vim.ui.select(group[2], { prompt = group[1], format_item = function(entry) return entry[1] end }, function(entry)
      if not entry then return end
      local drills = questions(entry)
      vim.ui.select({ 'Üben', 'Beispiel und Lesung', 'Wörterbuch', 'Strichfolge', 'Lernkarten hinzufügen' },
        { prompt = entry[1] }, function(action)
          if action == 'Üben' then
            local data = state.get()
            if data then practice.ask(practice.next(data, drills)) end
          elseif action == 'Beispiel und Lesung' then
            vim.notify(drills[1].explanation)
          elseif action == 'Wörterbuch' then
            require('jp.dictionary').lookup_kanji(entry[1], 'kanji')
          elseif action == 'Strichfolge' then
            require('jp.reading').stroke_order(entry[1])
          elseif action == 'Lernkarten hinzufügen' then
            require('jp.flashcards').add_many({
              { drills[1].prompt, table.concat(entry[2], ', '), 'Kanji' },
              { drills[2].prompt, entry[4] .. ' · ' .. entry[5], 'Kanji' },
            })
          end
        end)
    end)
  end)
end

return M
