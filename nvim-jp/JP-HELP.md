# Japanese writing profile — Help / はじめに

Use this profile for Japanese writing and study with a local folder or Obsidian vault. It runs
in a separate Neovim process from the coding profile, with its own plugins,
settings, and study history.

On Windows, install and launch this profile using the
[profile guide](../NeovimProfiles/README.md). Use Neovim 0.12+ with the bundled
plugin lockfile. Vault paths and Anki settings are configured locally with
`:JPSetup` and `:JPAnkiSetup`; no personal settings are bundled.

## Contents

- [First session](#first-session)
- [A complete practice example](#a-complete-practice-example)
- [Commands](#commands)
  - [Writing and review](#writing-and-review)
  - [Vocabulary and references](#vocabulary-and-references)
  - [Navigation and help](#navigation-and-help)
  - [Anki](#anki)
- [Shortcuts](#shortcuts)
- [Limits](#limits)
- [Vocabulary and privacy](#vocabulary-and-privacy)
- [Romaji and translated sentences](#romaji-and-translated-sentences)
- [Obsidian Markdown display](#obsidian-markdown-display)

## First session

Run `nvim-jp`, enter `:Japanese` if the dashboard is closed, then press Enter
to start or resume the German-language beginner course. Kana drills,
conversation, grammar samples, dictionary lookup and local reviews work with
the base editor. Use `:JapaneseWorkspace` for a plain Markdown folder or follow
the steps below for Obsidian.

The dashboard suggests a next action: review due cards first, continue the
beginner lesson, or open daily practice after completing it. These suggestions
do not prevent you from choosing another activity. Lessons, reviews and most
practice do not require a notes folder, plugins, an account, or a network.

1. Run `nvim-jp` in PowerShell after installing and loading the launcher.
2. To write notes, press `u` and choose a local folder. Alternatively, press
   `o` or run `:JPSetup`, select an existing Obsidian vault containing
   `.obsidian`, and confirm the Japanese folder. Restart the profile to enable
   the optional Obsidian integration.
3. Press `j` to start or reopen today's journal. Type `i` to enter Insert mode.
4. Use `Win+Space` to select the Japanese IME, then select Hiragana mode (あ)
   from its taskbar menu. With Romaji input enabled, type `watashi` to enter わたし,
   press `Space` to convert it to 私, then `Enter` to confirm. See
   [Microsoft’s IME instructions](https://support.microsoft.com/en-us/windows/hardware/input-devices/advanced-input-methods-for-east-asian-languages).
5. Return to English input, then `Esc` for Normal mode, `:w` to save, `:q` to quit.

## A complete practice example

Exercises are templates for your own prompts. `:JPExercises` lets you choose
a stage and type; `:JPNewExercise 1 translation` creates one directly. Enter
a topic such as “First sentences” when asked, then fill in **Prompt** yourself.
The four stages organize practice; they do not provide a complete course or
automatically select matching questions and answers.

For a first exercise, use “I am a student.” as the prompt. Your saved note
might contain the following sections after you have written an answer and
compared it with a reference:

```markdown
## Prompt
I am a student.

## My answer
<!-- JP:ANSWER:BEGIN -->
わたしはがくせいです。
<!-- JP:ANSWER:END -->

## Mistakes
No difference from this reference example; grammar has not been independently reviewed.

## Review notes
The topic particle は is pronounced wa. Next time, write a new sentence about myself.

## Reference
Stage 1: わたしはがくせいです。 (one acceptable answer)
```

Write your answer before running `:JPRevealAnswer 1`. The command opens the
stage's reference sheet in a separate split. It does not match or grade your
prompt; stages 1–3 have a few examples, and stage 4 offers writing topics.
If your prompt differs, consult an appropriate reference or reviewer. Close
the reference split with `:close`, return to your exercise, use `:JPComplete`,
then `:w`. `:JPProgress` counts Japanese characters inside the saved answer
markers; it does not measure correctness or proficiency. In your own practice,
write an original answer instead of copying the demonstration above.

## Commands

### Writing and review

| Command | Action |
| --- | --- |
| `:JP` / `:JPDashboard` | Japanese start dashboard |
| `:JPSetup` | Confirm existing Obsidian vault and Japanese directory |
| `:JPToday` | Today's journal; reuses existing entry |
| `:JPWriting` | New independent writing note |
| `:JPExercises` / `:JPNewExercise 1 translation` | Create an exercise template; supply your own prompt |
| `:JPRevealAnswer 1` | Separate reference examples; never alters answer |
| `:JPVocabulary` / `:JPGrammar` / `:JPKanji` | Create a vocabulary, grammar, or Kanji note from a template |
| `:JPDaily` | Optional 20-minute plan + daily practice counts |
| `:JPCorrection` / `:JPWeekly` | Review templates |
| `:JPProgress` | Statistics from saved answer/writing blocks |
| `:JPComplete` | Mark answer as completed **in current buffer**; `:w` to save |

### Vocabulary and references

| Command | Action |
| --- | --- |
| `:JPVocabAdd` | Create a word with Romaji and optional example translation/reading |
| `:JPVocabDetails` | Add missing pronunciation and translation fields to an old note; save with `:w` |
| `:JPVocabLibrary` / `:JPVocabSearch` | Browse/search Japanese, reading, meaning and status |
| `:JPVocabQuiz` | Self-rated meaning, Japanese and reading recall |
| `:JPVocabMark` | Change status in buffer; `:w` to save |
| `:JPVocabStats` / `:JPVocabExport` | Statistics and confirmed TSV export |
| `:JPVocabImport` | Confirm import of new vocabulary from a UTF-8 TSV file |
| `:JPKanaQuiz` | Choose basic, voiced or combined Kana recognition |
| `:JPKanaChart` | Full beginner Hiragana/Katakana chart |
| `:JPKanjiList` | Reference of 80 first-grade Kanji |
| `:JPKanjiSearch` | Search the Grade 1 Kanji, readings or English meaning |
| `:JPKanjiQuiz` | Self-rated recall quiz for 80 first-grade Kanji |

### Navigation and help

| Command | Action |
| --- | --- |
| `:JPFind` / `:JPSearch` | Find note by filename / text |
| `:JPDictionary` | Search the offline dictionary |
| `:JPDictionaryOnline` | Open a query in Jisho |
| `:JPFocus` | Toggle distraction-free interface |
| `:JPObsidianOpen` | Open currently saved vault note in Obsidian |
| `:JPHelp` | This reference |

### Anki

| Command | Action |
| --- | --- |
| `:JPAnkiSetup` / `:JPAnki` | Choose existing Anki fields; reviewed single-card creation |
| `:JPAnkiStatus` | Show whether Anki is configured |
| `:JapaneseAnkiCheck` | Check the running connector and selected mapping |
| `:JapaneseAnkiCards` | Preview one selected local flashcard for transfer |

## Shortcuts

Press the keys in sequence in Normal mode. For example, `Space j j` opens
today's journal. Uppercase letters matter.

| Keys | Action |
| --- | --- |
| `Space j d` / `Space j o` | Dashboard / vault setup |
| `Space j j` / `Space j w` | Today's journal / independent writing |
| `Space j e` / `Space j r` | Exercise / reveal reference examples |
| `Space j v` / `Space j g` / `Space j k` | Vocabulary / grammar / Kanji template |
| `Space j i` / `Space j b` | Add vocabulary / browse vocabulary |
| `Space j q` / `Space j m` / `Space j z` | Vocabulary quiz / mark status / statistics |
| `Space j x` / `Space j t` | Kana quiz / daily plan |
| `Space j 1` / `Space j 2` | Kana chart / Kanji reference |
| `Space j 3` / `Space j 4` | Kanji quiz / existing-word pronunciation and translation |
| `Space j l` / `Space j a` | Dictionary lookup / prepare an Anki card |
| `Space j c` / `Space j p` | Mark complete / writing progress |
| `Space j s` / `Space j n` | Search text / find a note |
| `Space j f` / `Space j h` | Focus mode / help |
| `Space j R` | Toggle Markdown decoration |

On the dashboard, `1` through `4` also open the corresponding references and
vocabulary tools. In Visual mode, `Space j l` looks up the selection and
`Space j a` prepares a card using the selected text.

## Limits

- No automatic grammatical corrections, Kanji handwriting assessment, AI requests, or Anki synchronization.
- References are examples, not grades or certified corrections.
- Only manually-entered Japanese inside `<!-- JP:ANSWER:BEGIN/END -->` and `<!-- JP:WRITING:BEGIN/END -->` counts toward statistics.
- Writing is always the same Markdown file Obsidian sees; the editor does not rewrite existing notes.
- A new Neovim process is necessary to change profiles. Use `:qa`, then `nvim-code` or `nvim-jp`.

## Vocabulary and privacy

Vocabulary entries are Markdown files in the configured Obsidian vault.
Existing vocabulary notes from earlier profile versions are included. The
optional local study log stays in the Japanese profile's data directory.

Dictionary queries stay local unless you use `:JPDictionaryOnline`. Quizzes do
not create cards. Optional Anki commands need Anki, AnkiConnect at
`127.0.0.1:8765`, and `curl`; review each card before confirming it.

## Romaji and translated sentences

To add pronunciation and a translation to a word such as 食べる (たべる):

1. Run `:JPVocabDetails` and choose 食べる.
2. Enter the example reading `まいにち ごはん を たべます。` and meaning
   `I eat rice every day.`
3. Review the suggested Romaji, `mainichi gohan o tabemasu.`, before confirming.
4. Use `:w` to save the note.

Keep English translations in **Meaning of my sentence**, below the
`JP:WRITING` markers, so they do not count as Japanese writing.

Kana charts are comprehensive for normal beginner syllabary use, including 46 base + 25 voiced + 33 combined forms. Kanji are not an alphabet: the supplied 80 first-grade Kanji are a starting point, not every Kanji in Japanese.

Automatic Romaji in vocabulary notes uses the Kana reading you enter.
Reading mode can suggest individual word readings from the local analyzer.

## Obsidian Markdown display

| Command | Action |
| --- | --- |
| `:JPMarkdownToggle` / `Space j R` | Toggle decorated Markdown |
| `:JPMarkdownStatus` | Check the renderer, parsers, and verified vault |
| `:JPMarkdownInstall` | Install optional Markdown plugins from the lockfile |
| `:JPMarkdownParsers` | Install Markdown, inline Markdown, YAML, and HTML parsers |
| `:Lazy` | Inspect this profile's plugin installations |
| `:Obsidian quick_switch` / `:Obsidian search` | Find a vault note / search vault text |
| `:Obsidian backlinks` / `:Obsidian toc` | Show backlinks / headings |
| `:Obsidian follow_link` | Follow the wikilink under the cursor |

The renderer decorates headings, callouts, checkboxes, links, and tables inside
Neovim. Decoration appears in Normal and Command modes; Insert mode shows the
Markdown source. The renderer leaves the underlying file untouched. Mermaid
diagrams and embedded graphics remain as source text.

Decoration works in Markdown files outside the vault. Obsidian navigation
requires the configured vault, and text search requires ripgrep (`rg`). Restart
`nvim-jp` after configuring a vault. Plugins and parsers are installed separately
from the coding profile.

See [Markdown and Obsidian setup](docs/MARKDOWN-OBSIDIAN.md) for installation
requirements and troubleshooting.

## Offline study workspace

| Command or keys | Action |
| --- | --- |
| `:Japanese` / `:JapaneseLearn` | Open the dashboard or resume the 16-step beginner course |
| `:JapaneseKana` / `:JapaneseKanaMistakes` | Practise both directions or start with Kana you missed |
| `:JapaneseHiragana` / `:JapaneseKatakana` | Practise one script |
| `:JapaneseGrammar B1` | Open German-language grammar units at the selected stage |
| `:JapaneseConversation` | Practise standalone everyday roleplay |
| `:JapaneseKanji` / `:JapaneseWordPacks` | Practise themed Kanji and vocabulary |
| `:JapaneseStudyQueue` / dashboard `S` | Start a short review and then resume the beginner lesson |
| `:JapaneseDaily` / `:JapaneseMistakes` | Browse daily practice or revisit due exercises from earlier mistakes |
| `:JapaneseFlashcards` / `:JapaneseReview Kanji` | Add cards or review cards due. Omit the category to review all cards |
| `:JapaneseDifficultCards` | Browse cards rated Again and review them when due |
| `:JapaneseProgress` | See recorded time, answers and card reviews for today, seven days and 30 days |
| `:JapaneseStudyBackup` | Export lessons, practice records, and flashcards to a JSON file |
| `:JapaneseStudyRestore` | Preview a JSON backup and confirm replacing the profile's study records |
| `:JapaneseWorkspace` | Choose a local Markdown folder |
| `:JapaneseDictionary 食べる` | Search local terms and add a result to vocabulary or flashcards |
| `:JapaneseLookup` | Look up the base form of the word at the cursor |
| `:JapaneseDictionaryImport` | Build the SQLite index from local JMdict and KANJIDIC2 files |
| `:JapaneseKanjiInfo 学` / `:JapaneseRadical 39` | Search Kanji details or list Kanji by classical radical number or glyph |
| `:JPDictionaryOnline 食べる` | Send that query to Jisho in your browser |
| `:JapaneseConvert watashi` / `:JapaneseConvertKatakana ko-hi-` | Preview Kana for Romaji |
| Visual `Space j C` / `Space j K` | Convert just the selection to Hiragana or Katakana |
| `:JapaneseRomanize` | Convert Kana to Romaji |
| `:JapaneseReading` / `:JapaneseFurigana 食べる` | Inspect a selection or show readings for a word |
| `:JapaneseNextWord` / `:JapanesePrevWord` | Move between analyzed words on the current line |
| `:JapaneseSpeak こんにちは` | Play Japanese text with a Windows desktop voice |
| `:JapaneseListening` | Practise dictation, comprehension, or shadowing |
| `:JapaneseTeacher` / `:JapaneseCorrect` | Preview a German teaching or writing-correction prompt |
| `:JapaneseTeacherCheck` | Check local AI command availability and CLI versions |
| `:JapaneseCorrectionDiff` | Open a diff tab for a line range and paste the revision into the editable pane |
| `:checkhealth japanese` | Diagnose study data, optional dictionary and Markdown setup |

In a lesson, choose an answer with `1`–`4`, submit and continue with Enter,
press `i` for typed answers when offered, and press `q` to save and exit.
Feedback appears after submission. The course saves your current step and the
question or conversation node reached within a step. The beginner course focuses
on first conversations and Kana.

### Curriculum and daily practice

Press **S** on the Japanese dashboard or run `:JapaneseStudyQueue` for a
short offline review. It includes up to three due flashcards and two due
exercises from earlier mistakes. Each rating or answer saves as you go.
Press Escape to end the review early. After the recap, choose **Continue
lesson** to resume your saved place in the beginner course, or **Finish**
to end the session. When reviews are clear, the queue can take you straight
to the lesson.

Open `:JapaneseDaily` or press **T** on the dashboard. The menu shows how many
flashcards, graded exercises, and earlier mistakes are due, and suggests the
first unfinished grammar stage. Use `:JapaneseGrammar` to browse all 16
German-language units or give a stage such as `:JapaneseGrammar B2`. The
stage labels organize the material. Progress records answers to these
exercises and has no JLPT equivalence.

In a grammar unit, press `e` for the next exercise, `n` to choose one, or
`f` to add the unit's questions as flashcards. `:JapaneseKanji` covers
meaning and contextual readings for 24 characters. `:JapaneseWordPacks`
contains 32 words with Kana readings and German glosses. Each pack can add
flashcards in both directions. A configured vault is optional for these exercises.

The first correct answer marks an exercise as solved. Three consecutive
correct practice dates mark it as mastered. A wrong answer resets that
streak and makes the item due immediately. Correct answers schedule the
next practice in one, three, or seven days. Repeating a question on the same
day counts once toward mastery. Existing grammar scores count toward solved
exercises and dated practice starts with your next recorded answer.

`:JapaneseProgress` shows stage-by-stage grammar results, Kanji and vocabulary
practice, and flashcard lapses. Flashcards retain their separate SM-2 schedule
and can be reviewed by category. The difficult-card list is ordered by recorded
lapses. Browse a future card there without changing its schedule.

The Japanese examples are original. The Japan Foundation's beginner material,
Tokyo University of Foreign Studies' grammar reference, and Japan's Agency
for Cultural Affairs provide further explanations.
[Irodori Starter](https://www.irodori.jpf.go.jp/en/starter/pdf.html) ·
[TUFS Japanese grammar](https://www.coelang.tufs.ac.jp/mt/ja/gmod/contents/explanation/053.html) ·
[Agency for Cultural Affairs on honorific language](https://www.bunka.go.jp/seisaku/kokugo_nihongo/kokugo_shisaku/keigo/chapter2/detail.html)

### Optional dictionary and editing tools

The bundled German–English entries are available offline from the first
launch. To add the full local corpus, install Python 3 with its standard
SQLite module and obtain
the multilingual JMdict and KANJIDIC2 files from EDRDG. Then run
`:JapaneseDictionaryImport` and enter the two file paths. The command accepts
both uncompressed XML and gzip archives. While it builds the index you can
continue editing. The database goes under `stdpath('data') .. '/japanese'`.
You can rebuild it by running the same command with newer source files.
On Windows, the profile checks `py -3` first. On Linux or WSL it checks
`python3`. To choose an interpreter explicitly, set `vim.g.jp_python` to
its executable path or an argument list such as `{ 'py', '-3.12' }`.
[Python downloads](https://www.python.org/downloads/) ·
[JMdict project and data](https://www.edrdg.org/jmdict/j_jmdict.html) ·
[KANJIDIC2 project and data](https://www.edrdg.org/kanjidic/kanjd2index_legacy.html)

Try `:JapaneseDictionary taberu`, `:JapaneseDictionary 食べました`, or
`:JapaneseKanjiInfo 学`. The result window shows the source and available
glosses. Use `v` to review a vocabulary note, `f` to prepare a flashcard, or
`q` to close it. In a Kanji result, `s` opens the optional stroke order
viewer. Frequency and school grades are labeled as KANJIDIC2 fields.
Dictionary frequency and school grades use different scales from current JLPT levels.

Select one or more lines and run `:JapaneseReading` to open a read-only
analysis of the excerpt. Use Enter on a word to look up its base form and
`f` to toggle inline furigana. Highlights use the **Known** status of your
saved vocabulary notes. The built-in analyzer recognizes words from the
starter dictionary and handles common polite, negative, past and て forms
for supported verbs. Ambiguous starter readings can be blank. Excerpts are
limited to 32 KiB per analysis.

- MeCab is optional for broader segmentation and reading. Install it with a
  UTF-8 IPADIC or UniDic 3.x dictionary and set `vim.g.jp_mecab_command`
  to the executable name or absolute path. Set `vim.g.jp_mecab_schema` to
  `'unidic'` for UniDic, with `'ipadic'` as the default. If the
  installation has multiple dictionaries, set `vim.g.jp_mecab_dict` to
  the intended directory. An optional `vim.g.jp_mecab_rc` sets the MeCab
  configuration file. Use `:checkhealth japanese` to check the configuration
  and `:JapaneseReading` to see which analyzer returned the result.
  [MeCab](https://taku910.github.io/mecab/) · [UniDic](https://clrd.ninjal.ac.jp/unidic/en/)
- Put a UTF-8 TSV at `stdpath('data') .. '/japanese/dictionary.tsv'`, or set
  `vim.g.jp_dictionary_tsv` to an absolute path. The limit is 8 MiB. The header
  requires `Word`, `Reading`, and `Meaning`, with optional `Word type` and
  `Source` columns. Keep third-party attribution in `Source`. The bundled
  dictionary has 99 original beginner entries with German and English glosses.
- With separately obtained KanjiVG files, set `vim.g.jp_kanjivg_dir` to the
  folder containing the SVGs and run `:JapaneseStrokeOrder 学` to open the
  diagram in your default viewer. KanjiVG is by Ulrich Apel under CC BY-SA 3.0.
  [KanjiVG project and downloads](https://kanjivg.tagaini.net/)
- Install Blink v1.10.2 as an optional Neovim package under
  `stdpath('data') .. '/site/pack/japanese/opt/blink.cmp'`. For example, from
  PowerShell run `git clone --branch v1.10.2 https://github.com/saghen/blink.cmp.git <that-directory>`.
  Use `:JapaneseCompletion` in a writing buffer and press Ctrl+Space to see
  suggestions from the bundled dictionary and your vocabulary notes. When a
  corpus index is present, an explicit completion request also searches it.
  Ctrl+N and Ctrl+P select an item, Ctrl+Y accepts, and Ctrl+E closes the menu.
  [Blink source documentation](https://cmp.saghen.dev/development/source-boilerplate)
- Windows IME composition is handled by WezTerm. Choose Microsoft Japanese
  IME through Win+Space, switch to あ, enter Insert mode, type `nihongo`,
  use Space to cycle candidates, and press Enter to commit. For explicit
  in-buffer conversion, `:JapaneseConvert` operates independently of the IME.
  WezTerm enables IME support on Windows. If the composing text is clipped
  at the terminal edge, try setting `config.ime_preedit_rendering = 'System'`
  in your local WezTerm config and restart the terminal.
  [WezTerm IME support](https://wezterm.org/config/lua/config/use_ime.html) ·
  [Preedit rendering](https://wezterm.org/config/lua/config/ime_preedit_rendering.html)
- WezTerm resolved common Japanese characters to Yu Gothic in the Windows
  check. If a rare character displays as a placeholder, verify which installed
  fonts cover it using `wezterm ls-fonts --codepoints <hex-codepoint>`. Noto
  Sans CJK JP is an optional fallback. Test the specific character after
  installing a font. [Noto CJK releases](https://github.com/notofonts/noto-cjk)

The bundled entries are original. JMdict and KANJIDIC2 come from the Electronic
Dictionary Research and Development Group. Their published attribution and
share-alike terms apply to the supplied data and derived index. The EDRDG
statement describes additional rights for non-English JMdict glosses and
some KANJIDIC2 codes. Keep corpus data and its index in your local data
directory. [EDRDG licence](https://www.edrdg.org/edrdg/licence.html)

### Local reviews and optional providers

- Reviews use adapted SM-2. Hard, Good, and Easy feed the ease calculation.
  Again restarts the sequence and makes the card due after ten minutes.
  The retained count requires three consecutive successful reviews and an
  interval of at least seven days. [SM-2 description](https://www.super-memory.com/english/ol/sm2.htm)
  FSRS models difficulty, stability and recall probability and can fit
  parameters to review history. SM-2 keeps this first local scheduler small
  and dependency-free. [FSRS algorithm](https://github.com/open-spaced-repetition/fsrs4anki/wiki/The-Algorithm)
- `:JapaneseCardsExport` creates a UTF-8 TSV that Anki can import.
  `:JapaneseCardsImport` reads single-line UTF-8 front/back fields separated by
  tabs and asks before adding them. Text transfer moves card content. Review
  schedules stay in the local study store. With Anki Desktop and AnkiConnect
  running, use `:JapaneseAnkiCheck`, then `:JPAnkiSetup` to choose an existing
  deck and fields. Use `:JapaneseAnkiCards` for an existing local card or
  `:JPAnki` to draft one. After you confirm the preview, AnkiConnect checks
  for duplicates before adding the note. Set `vim.g.jp_anki_port` only if your connector uses a
  different local port from 8765.
  [Anki text-file format](https://docs.ankiweb.net/manual/importing/text-files) ·
  [AnkiConnect API 6](https://github.com/FooSoft/anki-connect/blob/master/API_LEGACY.md)
- For AI teaching, preview the selected text first. In the preview, `y` copies
  it and `o` opens a configured Codex, Claude or Gemini workflow. Paste the
  preview into the session yourself. No lesson history is added to the prompt.
  `:JapaneseTeacherCheck` starts each available CLI with `--version` to check
  local launch and installation. The fallback terminal starts in a dedicated
  cache folder.
  Use a line range when correcting an excerpt, then paste the proposed
  correction into `:JapaneseCorrectionDiff` and review it before editing your note.

### Listening and roleplay

`:JapaneseListening` contains 16 A1–B2 excerpts. Dictation accepts the Japanese
sentence or its Kana reading and ignores spacing and common punctuation.
Comprehension asks a German question after playback. Both show the transcript
after an answer and prioritize excerpts missed in the selected mode.
Shadowing counts repetitions you confirm after speaking.

On Windows, audio defaults to a local Japanese System.Speech desktop voice.
Choose **Stimme prüfen** to test synthesis. Exercises offer three synthetic
speech speeds. Set `vim.g.jp_speech_rate` from −10 to 10 for
`:JapaneseSpeak`. To use your own recordings, set `vim.g.jp_recordings_dir` to
a local directory and name each PCM WAV file after its exercise ID, for
example `a1-morning.wav`. See the [listening items](lua/jp/listening_material.lua)
for the transcript and ID of each excerpt. The exercise labels playback as
synthetic speech or a local recording. Recordings play at their original
speed and can use `aplay` on Linux when an audio device is available.
[Microsoft System.Speech](https://learn.microsoft.com/en-us/dotnet/api/system.speech.synthesis.speechsynthesizer) ·
[VOICEVOX Engine](https://github.com/VOICEVOX/voicevox_engine)

`:JapaneseConversation` offers 10 offline roleplays, including a hotel
scenario with separate check-in and luggage-storage paths. Feedback explains
the response and register. The menu shows completed runs per scenario.

### Backup and recovery

Study progress lives at `stdpath('state') .. '/japanese/study.json'`. Writing
and vocabulary notes remain in your Markdown workspace. Existing quiz counters
are read from the original `stdpath('data') .. '/jp-study-log.json'` and shown
alongside the new statistics.

Run `:JapaneseStudyBackup` and choose a new JSON file. The export includes your
lesson checkpoint, graded practice, listening and conversation progress,
flashcards, and review history. Keep a separate copy of `jp-study-log.json`,
`jp-settings.json`, and your Markdown workspace for a full profile migration.

Run `:JapaneseStudyRestore` and select the exported JSON file. You can also
pass the file path directly to either command. The restore preview shows the
incoming lesson checkpoint and how cards, practice records, and history will
change. Choose **Restore study data** to apply it or **Cancel** to exit.
Restore can populate a fresh Japanese profile. If the destination changes
while the preview is open, reopen the preview to see the latest records.

When replacing existing study data, restore prints the location of the
recovery copy. If the current study file is damaged, restore saves its
original bytes in a separate recovery file. For manual recovery with the
profile closed, copy the damaged file aside before copying the adjacent
`study.json.bak` to `study.json`. Remove a surviving `study.json.lock` directory
only after every Neovim instance using that study store has closed.

### Verification

From the repository root, run
`nvim --headless -u NONE -i NONE -n -l tools/verify-japanese.lua`.
Run `nvim --headless -u NONE -i NONE -n -l tools/verify-japanese-backup.lua`
to check the backup and restore commands with disposable profiles.
The verifier uses a private fixture and rejects external process calls during
the core workflow. Set `JP_VERIFY_CORPUS=1` to also test SQLite import, lookup,
and recovery against a local synthetic XML fixture. That test uses Python.
On Windows, indexing a gzip fixture with 200,000 synthetic entries took
6.0 seconds and produced an 86.8 MiB database. Seven exact lookups through
the command-line backend had a median of 286 ms including Python startup.
The indexer also passed an import and Romaji lookup in Ubuntu WSL.

On Windows with Neovim 0.12.5, seven fresh profile launches
using `--headless -i NONE -n --startuptime <log> -c "qa!"` had a median of
89 ms and a range of 81–106 ms. The measurement covers editor startup without
optional plugins and excludes terminal launch and interactive dashboard drawing.
