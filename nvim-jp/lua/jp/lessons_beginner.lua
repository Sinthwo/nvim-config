-- Beginner lesson content. Behaviour and grading live in jp.lessons.
local kana = require('jp.kana')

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

return {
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
    intro = 'Zeichen mit Dakuten (゛) oder Handakuten (゜), z. B. か→が (ka→ga), は→ぱ (ha→pa), gemischt in beide Richtungen.',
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
      '     ↳ です (desu) macht den Satz höflich; das „u“ ist oft kaum hörbar, je nach Sprecher/in und Sprechweise.',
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

}
