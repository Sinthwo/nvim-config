local M = {}

local scenarios = {
  {
    id = 'directions',
    title = 'Weg zum Bahnhof · höflich',
    turns = {
      {
        cue = 'Du sprichst eine fremde Person an und fragst nach dem Bahnhof.',
        choices = { '駅はどこですか。', '駅は何時ですか。', '駅に行きました。' },
        answer = 1,
        explain = '駅はどこですか（えきはどこですか）heißt „Wo ist der Bahnhof?“. どこ fragt nach dem Ort.',
      },
      {
        cue = '相手：まっすぐ行って、次の角を右に曲がってください。\nBedanke dich für die Wegbeschreibung.',
        choices = { 'はじめまして。', 'ありがとうございます。', 'いらっしゃいませ。' },
        answer = 2,
        explain = 'ありがとうございます ist ein höfliches Danke. Die Person sagte: „Gehen Sie geradeaus und biegen Sie an der nächsten Ecke rechts ab.“',
      },
    },
  },
  {
    id = 'ticket',
    title = 'Fahrkarte kaufen · höflich',
    turns = {
      {
        cue = '駅員：どちらまでですか。\nBitte um eine einfache Fahrkarte nach Kyōto.',
        choices = { '京都から来ました。', '京都まで往復でお願いします。', '京都まで片道でお願いします。' },
        answer = 3,
        explain = '京都まで片道でお願いします（きょうとまでかたみちでおねがいします）。片道 bedeutet einfache Fahrt, 往復 Hin- und Rückfahrt.',
      },
      {
        cue = '駅員：片道ですね。\nFrage, was die Fahrkarte kostet.',
        choices = { 'いくらですか。', '何番線ですか。', 'どれですか。' },
        answer = 1,
        explain = 'いくらですか heißt „Wie viel kostet es?“. Mit 何番線ですか fragst du nach dem Gleis.',
      },
    },
  },
  {
    id = 'friends',
    title = 'Mit Freunden planen · locker',
    turns = {
      {
        cue = '友だち：土曜日、何か予定ある？\nSage, dass du Zeit hast, und schlage Kaffee vor.',
        choices = { '土曜日は無理です。', '空いてるよ。コーヒーでも飲まない？', '空きがございます。' },
        answer = 2,
        explain = '空いてるよ（あいてるよ）heißt „Ich habe Zeit“. コーヒーでも飲まない？ ist in diesem Kontext eine lockere Einladung.',
      },
      {
        cue = '友だち：いいね！何時ごろ？\nSchlage ungefähr drei Uhr vor.',
        choices = { '三時ごろはどう？', '三時まで何時？', '三日間です。' },
        answer = 1,
        explain = '三時ごろはどう？（さんじごろはどう）heißt „Wie wäre es gegen drei?“. ごろ markiert die ungefähre Uhrzeit.',
      },
    },
  },
  {
    id = 'it',
    title = 'IT-Arbeitsplatz · höflich',
    turns = {
      {
        cue = '同僚：テスト環境でも同じエラーが出ますか。\nBestätige, dass der Fehler auch in der Testumgebung auftritt.',
        choices = { 'テスト環境には入れません。', 'はい、テスト環境でも同じエラーが出ます。', 'いいえ、直りました。' },
        answer = 2,
        explain = 'テスト環境でも（テストかんきょうでも）heißt „auch in der Testumgebung“. 同じエラーが出ます heißt „derselbe Fehler tritt auf“.',
      },
      {
        cue = '同僚：原因は分かりましたか。\nSage, dass du die Logs noch prüfst.',
        choices = { 'ログを削除しました。', '対応は終わりました。', 'まだログを確認しています。' },
        answer = 3,
        explain = 'まだログを確認しています（まだログをかくにんしています）heißt „Ich prüfe die Logs noch“.',
      },
    },
  },
  {
    id = 'restaurant', title = 'Im Restaurant bestellen · höflich',
    turns = {
      { cue = '店員：ご注文はお決まりですか。\nBestelle das Tagesmenü.',
        choices = { '日替わり定食をお願いします。', 'お会計をお願いします。', '今日は休みます。' }, answer = 1,
        explain = '日替わり定食（ひがわりていしょく）ist das täglich wechselnde Menü.' },
      { cue = '店員：ほかに何かございますか。\nBitte zusätzlich um ein Glas Wasser.',
        choices = { '水はあります。', 'お水も一杯お願いします。', '水は結構です。' }, answer = 2,
        explain = 'お水も（おみずも）bedeutet „auch Wasser“. 一杯（いっぱい）zählt hier ein Glas.' },
      { cue = 'Du bist fertig und möchtest bezahlen.',
        choices = { 'もう一杯お願いします。', 'これでいいですか。', 'お会計をお願いします。' }, answer = 3,
        explain = 'お会計（おかいけい）bezeichnet hier die Rechnung.' },
    },
  },
  {
    id = 'hotel', title = 'Im Hotel einchecken oder Gepäck abgeben · höflich',
    turns = {
      { cue = 'スタッフ：いらっしゃいませ。\nDu hast reserviert. Bitte um den Check-in oder frage nach der Gepäckaufbewahrung.',
        choices = { '予約した田中です。チェックインをお願いします。', 'チェックインまで荷物を預かっていただけますか。',
          '予約を全部取り消してください。' }, answer = 1, also = { [2] = true }, next = { [2] = 3 },
        explain = 'チェックインをお願いします leitet den Check-in ein. 荷物を預かっていただけますか（にもつを あずかって いただけますか）fragt höflich nach der Gepäckaufbewahrung.' },
      { cue = 'スタッフ：パスポートをお願いします。\nReiche den Reisepass.',
        choices = { 'はい、こちらです。', 'パスポートは何時ですか。', 'いいえ、予約です。' }, answer = 1, finish = true,
        explain = 'はい、こちらです ist eine natürliche höfliche Antwort, wenn du den Pass überreichst.' },
      { cue = 'スタッフ：はい、お預かりします。\nFrage, wann der Check-in beginnt.',
        choices = { '荷物は重いですか。', 'チェックインは何時からですか。', '何泊しましたか。' }, answer = 2,
        explain = '何時から（なんじから）fragt, ab welcher Uhrzeit etwas beginnt.' },
    },
  },
  {
    id = 'shopping', title = 'Im Laden eine andere Größe finden · höflich',
    turns = {
      { cue = '店員：サイズはいかがですか。\nDas Kleidungsstück ist zu klein. Frage nach einer größeren Größe.',
        choices = { 'もっと小さいサイズはありますか。', 'もう少し大きいサイズはありますか。', '色は同じですか。' }, answer = 2,
        explain = 'もう少し大きい（もうすこし おおきい）bedeutet „ein wenig größer“.' },
      { cue = '店員：こちらはいかがですか。\nBitte darum, es anzuprobieren.',
        choices = { '試着してもいいですか。', '試着しないでください。', 'すぐに返します。' }, answer = 1,
        explain = '試着する（しちゃくする）heißt „anprobieren“. てもいいですか bittet um Erlaubnis.' },
    },
  },
  {
    id = 'appointment', title = 'Einen Termin verschieben · höflich',
    turns = {
      { cue = '受付：明日の三時にご予約ですね。\nBitte höflich um eine Terminänderung.',
        choices = { '明日の予約を変更できますか。', '予約を取りましたか。', '明日で大丈夫です。' }, answer = 1,
        explain = '予約を変更する（よやくを へんこうする）bedeutet, einen gebuchten Termin zu ändern.' },
      { cue = '受付：金曜日の午前十時はいかがですか。\nBestätige den vorgeschlagenen Termin.',
        choices = { '午前十時には行けません。', 'はい、金曜日の十時でお願いします。', '木曜日の十時ですね。' }, answer = 2,
        explain = '金曜日（きんようび）ist Freitag. 十時でお願いします bestätigt die vorgeschlagene Uhrzeit.' },
    },
  },
  {
    id = 'phone', title = 'Am Telefon eine Nachricht hinterlassen · geschäftlich',
    turns = {
      { cue = '受付：山田はただいま席を外しております。\nFrage, ob du eine Nachricht hinterlassen kannst.',
        choices = { '伝言をお願いできますか。', 'お電話を切らないでください。', '今すぐそちらに伺います。' }, answer = 1,
        explain = '伝言（でんごん）bezeichnet eine Nachricht, die jemand weitergibt.' },
      { cue = '受付：はい、承ります。\nBitte höflich um einen Rückruf.',
        choices = { 'こちらから折り返します。', '電話を切ってください。', 'お戻りになりましたら、折り返しお電話いただけますか。' }, answer = 3,
        explain = '折り返し（おりかえし）meint hier den Rückruf. お戻りになりましたら heißt „wenn die Person zurück ist“.' },
    },
  },
  {
    id = 'meeting', title = 'In einer Besprechung widersprechen · höflich',
    turns = {
      { cue = '同僚：この案で進めましょう。\nDu verstehst den Vorschlag, möchtest aber eine Alternative einbringen.',
        choices = { 'いいえ、それは絶対にだめです。', 'いいですね。それで決まりです。',
          'おっしゃることは分かりますが、別の案も検討してみませんか。' }, answer = 3,
        explain = '分かりますが leitet hier höflich einen Einwand ein. 検討する（けんとうする）bedeutet „prüfen, in Erwägung ziehen“.' },
      { cue = '同僚：では、来週までに資料をまとめましょう。\nSage, dass du die Unterlagen bis dahin vorbereitest.',
        choices = { '来週までに資料をまとめておきます。', '来週から資料を探しました。', '資料は提出済みです。' }, answer = 1,
        explain = 'までに markiert einen Zeitpunkt, bis zu dem etwas geschehen soll. ておく beschreibt hier eine Vorbereitung.' },
    },
  },
}

function M.start()
  local state = require('jp.study_state')
  local data = state.get()
  if not data then return end
  local previous = data.conversation and data.conversation.scenarios or {}
  vim.ui.select(scenarios, { prompt = 'Offline-Rollenspiel', format_item = function(item)
    local past = previous[item.id]
    return item.title .. (past and ('  [%d abgeschlossen]'):format(past.completed) or '')
  end }, function(scenario)
    if not scenario then return end
    local function turn(index)
      local item = scenario.turns[index]
      if not item then return vim.notify('Rollenspiel abgeschlossen.') end
      vim.ui.select(item.choices, { prompt = item.cue }, function(_, picked)
        if not picked then return end
        local correct = picked == item.answer or (item.also and item.also[picked]) == true
        local next_turn = item.next and item.next[picked] or index + 1
        local finished = item.finish or not scenario.turns[next_turn]
        local saved = state.update(function(data)
          data.conversation = data.conversation or { attempts = 0, correct = 0, completed = 0 }
          local progress = data.conversation
          progress.scenarios = progress.scenarios or {}
          local scenario_stats = progress.scenarios[scenario.id] or { attempts = 0, correct = 0, completed = 0 }
          progress.scenarios[scenario.id] = scenario_stats
          for _, record in ipairs({ progress, scenario_stats }) do
            record.attempts = (record.attempts or 0) + 1
            if correct then record.correct = (record.correct or 0) + 1 end
            if finished then record.completed = (record.completed or 0) + 1 end
          end
        end)
        if not saved then return end
        vim.ui.select({ 'Weiter', 'Beenden' }, { prompt = (correct and 'Richtig. ' or 'Beispielantwort. ') .. item.explain },
          function(choice)
            if choice == 'Weiter' then
              if finished then return vim.notify('Rollenspiel abgeschlossen.') end
              vim.schedule(function() turn(next_turn) end)
            end
          end)
      end)
    end
    turn(1)
  end)
end

return M
