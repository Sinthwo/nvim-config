local function question(id, prompt, answer, distractors, explanation)
  return { id = id, prompt = prompt, answer = answer, distractors = distractors, explanation = explanation }
end

local function unit(id, title, notes, questions, legacy)
  if legacy then questions[1].legacy_title = title end
  for _, q in ipairs(questions) do q.id = 'grammar/' .. id .. '/' .. q.id end
  return { id = id, level = title:sub(1, 2), title = title, notes = notes, questions = questions }
end

return {
  unit('topic', 'A1 · Ein Thema mit は einführen', {
    'Das Thema steht vor は. Als Partikel wird は wie わ ausgesprochen.',
    '私は学生です。  わたしは がくせいです。  Ich bin Student/in.',
    '今日は休みです。  きょうは やすみです。  Heute habe ich frei.',
    'Wenn aus dem Gespräch klar ist, wer gemeint ist, kannst du 私は weglassen.',
  }, {
    question('reading', 'Wie liest man は in 今日は休みです?', 'wa', { 'ha', 'ba' },
      'Als Themenpartikel liest man は als wa. Im Wort はな (Blume) liest man ha.'),
    question('topic', 'Welches Wort ist das Thema in 今日は休みです?', '今日', { '休み', 'です' },
      'は markiert 今日, also das, worüber der Satz etwas sagt.'),
  }, true),
  unit('destination', 'A1 · Ziele, Orte und Tätigkeiten', {
    'Ziel + に + 行きます. Ort einer Tätigkeit + で + Verb. Objekt + を + Verb.',
    '駅に行きます。  えきに いきます。  Ich gehe zum Bahnhof.',
    '駅で本を読みます。  えきで ほんを よみます。  Am Bahnhof lese ich ein Buch.',
  }, {
    question('goal', 'Ergänze: 学校（　）行きます。', 'に', { 'で', 'を' },
      '学校 ist hier das Ziel der Bewegung. に markiert dieses Ziel.'),
    question('action', 'Ergänze: 家（　）ご飯を食べます。', 'で', { 'へ', 'を' },
      '家 ist der Ort, an dem du isst. Die Handlung selbst betrifft ご飯, markiert mit を.'),
  }),
  unit('time', 'A1 · Uhrzeit und Verabredungen', {
    'Ein genauer Zeitpunkt steht häufig mit に. Wörter wie 今日 oder 明日 stehen normalerweise ohne に.',
    '六時半に会います。  ろくじはんに あいます。  Wir treffen uns um halb sieben.',
    '明日会います。  あした あいます。  Wir treffen uns morgen.',
  }, {
    question('time', 'Welche Uhrzeit ist 四時半（よじはん）?', '4:30 Uhr', { '4:15 Uhr', '5:30 Uhr' },
      '半 bedeutet hier eine halbe Stunde nach der genannten vollen Stunde.'),
    question('tomorrow', 'Wie sagst du „Ich arbeite morgen“?', '明日働きます。',
      { '明日に働きます。', '昨日働きます。' }, '明日 braucht hier kein に. 昨日 heißt gestern.'),
  }),
  unit('polite-negative', 'A1 · Höflich verneinen', {
    'Bei Verben wird aus ます die Verneinung ません. Bei Nomen kommt z. B. じゃありません nach dem Nomen.',
    '肉は食べません。  にくは たべません。  Ich esse kein Fleisch.',
    '今日は休みじゃありません。  きょうは やすみじゃ ありません。  Heute habe ich nicht frei.',
  }, {
    question('verb', 'Wie sagst du „Ich trinke keinen Kaffee“?', 'コーヒーは飲みません。',
      { 'コーヒーは飲みます。', 'コーヒーは飲むじゃありません。' }, '飲みません ist die höfliche Verneinung von 飲みます.'),
    question('noun', 'Wie verneinst du höflich 学生です?', '学生じゃありません。',
      { '学生ません。', '学生でした。' }, '学生 ist ein Nomen. ません gehört an den Verbstamm.'),
  }),
  unit('te-request', 'A2 · Mit der て-Form um eine Handlung bitten', {
    'Verb in der て-Form + ください ist eine höfliche Bitte um eine konkrete Handlung.',
    '少し待ってください。  すこし まってください。  Bitte warten Sie kurz.',
    'ここに名前を書いてください。  ここに なまえを かいてください。  Bitte schreiben Sie hier Ihren Namen.',
    'Bei Wörterbuchformen auf く lautet die て-Form oft いて. 行く ist eine Ausnahme und wird zu 行って.',
  }, {
    question('door', 'Wie bittest du jemanden höflich, die Tür zu schließen?', 'ドアを閉めてください。',
      { 'ドアを閉めるください。', 'ドアを閉まってください。' }, '閉める bedeutet „etwas schließen“, 閉まる „zugehen“.'),
    question('go', 'Ergänze „Bitte gehen Sie nach rechts“: 右に（　）ください。', '行って',
      { '行いて', '行きて' }, '行く bildet die unregelmäßige て-Form 行って.'),
  }, true),
  unit('ordering', 'A2 · Bestellen und Mengen angeben', {
    'Bestellung: Wort + を + Menge + ください. 一つ und 二つ sind allgemeine Zählformen.',
    'おにぎりを二つください。  おにぎりを ふたつ ください。  Zwei Reisbällchen, bitte.',
    '水を二杯ください。  みずを にはい ください。  Zwei Gläser Wasser, bitte.',
  }, {
    question('two', 'Wie bestellst du zwei Reisbällchen?', 'おにぎりを二つください。',
      { 'おにぎりを三つください。', 'おにぎりを一つください。' }, '二つ（ふたつ）ist die allgemeine Zählform für zwei Stück.'),
    question('drinks', 'Welche Zähleinheit passt zu Gläsern oder Tassen eines Getränks?', '杯', { '枚', '台' },
      '杯 zählt gefüllte Tassen oder Gläser. 枚 zählt u. a. flache Gegenstände.'),
  }),
  unit('casual-past', 'A2 · Über Vergangenes sprechen', {
    'Höfliche Formen: 食べました und 食べませんでした. Lockere Formen: 食べた und 食べなかった.',
    '昨日は何を食べた？  きのうは なにを たべた？  Was hast du gestern gegessen?',
    '朝は何も食べませんでした。  あさは なにも たべませんでした。  Morgens habe ich nichts gegessen.',
  }, {
    question('negative', 'Welche lockere Form bedeutet „habe nicht gegessen“?', '食べなかった',
      { '食べない', '食べた' }, 'なかった drückt die verneinte Vergangenheit aus.'),
    question('polite', 'Welche Variante passt höflich zu 昨日、何を…?', '食べましたか。',
      { '食べますか。', '食べた？' }, 'ました steht in der höflichen Vergangenheit.'),
  }),
  unit('direction', 'A2 · Wege und Verkehrsmittel', {
    'Verkehrsmittel + で + 行く. 駅を出る verwendet を für den Ort, den du verlässt.',
    'バスで美術館に行きます。  バスで びじゅつかんに いきます。  Ich fahre mit dem Bus zum Kunstmuseum.',
    '駅を出て、左に曲がってください。  えきを でて、ひだりに まがってください。  Verlassen Sie den Bahnhof und biegen Sie links ab.',
  }, {
    question('bus', 'Wie sagst du „Ich fahre mit dem Bus“?', 'バスで行きます。',
      { 'バスに行きます。', 'バスを行きます。' }, 'で markiert hier das Mittel, mit dem du dich fortbewegst.'),
    question('exit', 'Ergänze: 駅（　）出て、右に曲がります。', 'を', { 'で', 'へ' },
      '駅 ist der Ort, den du verlässt. Bei 出る kann を diesen Ausgangspunkt markieren.'),
  }),
  unit('opinion', 'B1 · Eine Meinung vorsichtig formulieren', {
    'Die Aussage vor と思います steht in der einfachen Form. Bei Nomen und な-Adjektiven kommt im bejahten Präsens だ hinzu.',
    'この案は便利だと思います。  この あんは べんりだと おもいます。  Ich finde diesen Vorschlag praktisch.',
    '明日は雨が降ると思う。  あしたは あめが ふると おもう。  Ich glaube, dass es morgen regnet.',
  }, {
    question('i-adjective', 'Wie sagst du im Team höflich „Ich finde, diese Methode ist besser“?', 'この方法がいいと思います。',
      { 'この方法がいいですと思います。', 'この方法がいいだと思います。' }, 'いい bleibt vor と in der einfachen Form.'),
    question('na-adjective', 'Ergänze: この町は静か（　）と思います。', 'だ', { 'な', 'です' },
      '静か ist ein な-Adjektiv. Vor der Wiedergabe mit と steht hier 静かだ.'),
  }, true),
  unit('experience', 'B1 · Erfahrungen und Veränderungen', {
    'Vergangenheitsform auf た + ことがある beschreibt eine Erfahrung. Wörterbuchform + ようになる beschreibt eine Veränderung.',
    '富士山に登ったことがあります。  ふじさんに のぼった ことが あります。  Ich bin schon einmal auf den Fuji gestiegen.',
    '一人で電話できるようになりました。  ひとりで でんわできる ように なりました。  Ich kann inzwischen selbstständig telefonieren.',
  }, {
    question('trip', 'Welche Form beschreibt die Erfahrung, schon einmal in Kyōto gewesen zu sein?', '京都に行ったことがあります。',
      { '京都に行くことがあります。', '京都に行くつもりです。' }, '行ったことがある blickt auf eine gemachte Erfahrung zurück.'),
    question('change', 'Welche Form passt zu „Ich kann inzwischen Kanji lesen“?', '漢字が読めるようになりました。',
      { '漢字が読めたことがあります。', '漢字を読んでください。' }, '読める ist die Möglichkeitsform zu 読む. ようになった markiert die Veränderung.'),
  }),
  unit('conditions', 'B1 · Gründe und Bedingungen unterscheiden', {
    'ので führt einen Grund ein. たら führt eine Bedingung oder einen Zeitpunkt nach einem Ereignis ein.',
    '雨が降っているので、試合は中止です。  あめが ふっているので、しあいは ちゅうしです。  Wegen des Regens fällt das Spiel aus.',
    '雨がやんだら、出かけましょう。  あめが やんだら、でかけましょう。  Wenn der Regen aufhört, gehen wir los.',
  }, {
    question('condition', 'Ergänze „Wenn du angekommen bist, melde dich“: 着い（　）、連絡してください。', 'たら',
      { 'たので', 'ても' }, '着いたら setzt das Ankommen als Bedingung für die folgende Handlung.'),
    question('reason', 'Welche Fortsetzung nennt ausdrücklich einen Grund: 電車が遅れた（　）、会議に間に合いませんでした。', 'ので',
      { 'ら', 'のに' }, '遅れたので nennt die Verspätung als Grund. のに würde einen Gegensatz ausdrücken.'),
  }),
  unit('passive', 'B1 · Aus Sicht der betroffenen Person erzählen', {
    'Beim Passiv kann に die handelnde Person markieren. 聞く wird im Passiv 聞かれる.',
    '駅で観光客に道を聞かれました。  えきで かんこうきゃくに みちを きかれました。  Am Bahnhof fragte mich ein Tourist nach dem Weg.',
    'この本は多くの人に読まれています。  この ほんは おおくの ひとに よまれています。  Dieses Buch wird von vielen Menschen gelesen.',
  }, {
    question('who', 'Wer fragte in 観光客に道を聞かれました nach dem Weg?', 'Ein Tourist', { 'Die erzählende Person', 'Die Bahnhofsdurchsage' },
      '観光客に nennt hier die handelnde Person im Passivsatz.'),
    question('passive', 'Wähle die Passivform von 読む.', '読まれる', { '読める', '読ませる' },
      '読まれる ist Passiv. 読める drückt Können aus und 読ませる ist Kausativ.'),
  }),
  unit('keigo', 'B2 · Höflich über eigenes und fremdes Handeln sprechen', {
    '尊敬語 hebt die Handlung anderer hervor. 謙譲語 stellt eigene Handlungen im Verhältnis zum Gegenüber bescheiden dar.',
    '先生はもういらっしゃいましたか。  せんせいは もう いらっしゃいましたか。  Ist die Lehrkraft schon angekommen?',
    '明日そちらに伺います。  あした そちらに うかがいます。  Ich komme morgen bei Ihnen vorbei.',
    'Gegenüber Kundschaft spielt die Unterscheidung zwischen eigener und fremder Gruppe eine Rolle.',
  }, {
    question('own-visit', 'Du kündigst einer Kundin deinen eigenen Besuch an. Welche Form passt?', '明日そちらに伺います。',
      { '明日そちらにいらっしゃいます。', '明日そちらにお越しになります。' }, '伺います setzt den eigenen Besuch in ein höfliches Verhältnis zum Gegenüber.'),
    question('guest', 'Ein Gast kommt zu Besuch. Wie schilderst du die Ankunft respektvoll?', 'お客様がいらっしゃいました。',
      { 'お客様が参りました。', 'お客様が伺いました。' }, 'いらっしゃいました ist hier die respektvolle Form für den Gast.'),
  }, true),
  unit('reported', 'B2 · Meldungen mit Quelle zusammenfassen', {
    'によると nennt die Informationsquelle. Mit そうです kannst du Gehörtes oder Gelesenes wiedergeben.',
    '市の発表によると、来週から工事が始まるそうです。  しの はっぴょうに よると、らいしゅうから こうじが はじまる そうです。',
    'Laut Mitteilung der Stadt sollen die Bauarbeiten nächste Woche beginnen.',
    '降るそうだ berichtet, dass es regnen soll. 降りそうだ beschreibt den Eindruck, dass Regen bevorsteht.',
  }, {
    question('source', 'Wie gibst du die Information aus dem Wetterbericht wieder?', '天気予報によると、夜は雨が降るそうです。',
      { '空を見たら、雨が降りそうです。', '雨が降るように祈ります。' }, 'によると benennt den Wetterbericht als Quelle.'),
    question('appearance', 'Welche Form passt, wenn du nur dunkle Wolken siehst?', '雨が降りそうです。',
      { '雨が降るそうです。', '雨が降ったそうです。' }, '降りそう beschreibt einen Eindruck. Die beiden anderen Formen geben eine Information wieder.'),
  }),
  unit('causative-passive', 'B2 · Erlaubnis, Zwang und Perspektive', {
    'Kausativformen können je nach Situation „lassen“ oder „veranlassen“ ausdrücken. Das Kausativpassiv beschreibt das aus Sicht der betroffenen Person.',
    '子供を外で遊ばせました。  こどもを そとで あそばせました。  Ich habe das Kind draußen spielen lassen.',
    '夜遅くまで待たされました。  よる おそくまで またされました。  Ich musste bis spät abends warten.',
  }, {
    question('permission', 'Wer spielte in 子供を外で遊ばせました draußen?', 'Das Kind', { 'Die erzählende Person', 'Es wird niemand genannt' },
      '子供 ist die Person, die tatsächlich spielt.'),
    question('forced', 'Welche Form passt zu „Jemand ließ mich warten“?', '待たされました。',
      { '待たせました。', '待てました。' }, '待たされる rückt die betroffene Person in den Vordergrund.'),
  }),
  unit('reading', 'B2 · Begründungen in einer Ankündigung lesen', {
    '連絡文  ·  Mitteilung',
    '来月から窓口の受付時間を短縮します。ただし、オンラインでの申請はこれまでどおり可能です。窓口を利用する方は、事前に予約していただけると助かります。',
    'らいげつから まどぐちの うけつけじかんを たんしゅくします。ただし、オンラインでの しんせいは これまでどおり かのうです。まどぐちを りようする かたは、じぜんに よやくして いただけると たすかります。',
    'Ab nächsten Monat gelten kürzere Öffnungszeiten am Schalter. Online-Anträge bleiben wie bisher möglich. Wer den Schalter nutzt, wird höflich um vorherige Terminvereinbarung gebeten.',
  }, {
    question('exception', 'Was bleibt laut Mitteilung wie bisher möglich?', 'Online-Anträge stellen',
      { 'Ohne Änderung zu den alten Öffnungszeiten kommen', 'Den Schalter erst abends benutzen' }, 'ただし leitet hier die Einschränkung zur Aussage über die kürzeren Öffnungszeiten ein.'),
    question('request', 'Welche Formulierung macht aus der Terminvereinbarung eine höfliche Bitte?', '予約していただけると助かります',
      { '受付時間を短縮します', 'これまでどおり可能です' }, 'していただけると助かります drückt die Bitte indirekt aus, indem es die erbetene Handlung als hilfreich beschreibt.'),
  }),
}
