-- Run from the repository root with nvim --headless -u NONE -i NONE -n -l tools/verify-japanese.lua
-- Real editor buffers and an isolated fixture vault; no plugin or network access.
local checks = 0
local function check(value, message) assert(value, message); checks = checks + 1 end
local function eq(actual, expected, message)
  check(actual == expected, message .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
-- Process IDs can be reused while previous fixtures still exist.
local root = vim.fs.joinpath(vim.fn.getcwd(), ".validation", "japanese-" .. vim.fn.getpid() .. '-' .. tostring(vim.uv.hrtime()))
local config, vault = root .. "/config", root .. "/Vault O'Example"
vim.fn.mkdir(config .. "/templates", "p")
vim.fn.mkdir(vault .. "/.obsidian", "p")
for _, file in ipairs(vim.fn.glob("nvim-jp/templates/*.md", false, true)) do
  vim.fn.writefile(vim.fn.readfile(file), config .. "/templates/" .. vim.fs.basename(file))
end
package.path = "./nvim-jp/lua/?.lua;" .. package.path
vim.opt.runtimepath:prepend(vim.fs.joinpath(vim.fn.getcwd(), "nvim-jp"))
local original_stdpath, original_system, original_fn_system = vim.fn.stdpath, vim.system, vim.fn.system
local original_input, original_select = vim.ui.input, vim.ui.select
local notifications, requests = {}, 0
vim.fn.stdpath = function(kind)
  if kind == "config" then return config end
  if kind == "data" then return root .. "/data" end
  if kind == "cache" then return root .. "/cache" end
  if kind == "state" then return root .. "/state" end
  return original_stdpath(kind)
end
vim.system = function() requests = requests + 1; error("Unexpected external process in Japanese writing checks") end
vim.fn.system = function() requests = requests + 1; error("Unexpected shell process in Japanese writing checks") end
local original_notify = vim.notify
vim.notify = function(message) notifications[#notifications + 1] = message end
dofile("nvim-jp/init.lua")
vim.o.undofile, vim.o.swapfile = false, false
eq(package.loaded.lazy, nil, "Clean startup leaves optional plugins uninstalled")
eq(package.loaded["jp.lesson"], nil, "Clean startup leaves lessons lazy-loaded")
vim.cmd("Japanese")
eq(vim.bo.filetype, "jp_dashboard", "Offline dashboard opens without a vault")
check(not vim.uv.fs_stat(root .. "/state"), "Opening dashboard does not create study state")
local dashboard_text = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), '\n')
check(dashboard_text:find('start your first lesson', 1, true), 'Dashboard suggests a first lesson')
check(dashboard_text:find('Notes are optional', 1, true), 'Dashboard explains optional notes setup')
check(dashboard_text:find('in German', 1, true), 'Dashboard identifies lesson language')
eq(vim.fn.maparg('u', 'n'):lower(), '<cmd>japaneseworkspace<cr>', 'Dashboard opens local workspace setup')
vim.cmd('JPMarkdownToggle')
check(notifications[#notifications]:find(':JPMarkdownInstall', 1, true), 'Missing Markdown renderer gives actionable install guidance')
vim.cmd('JPMarkdownStatus')
check(notifications[#notifications]:find('optional; run :JPMarkdownInstall', 1, true), 'Markdown status explains optional installation')
local dashboard_state = require('jp.study_state')
local real_get = dashboard_state.get
dashboard_state.get = function()
  return { lesson = { step = 2, completed = false }, cards = { sample = { due = 0 } }, reviews = {} }
end
vim.cmd('Japanese')
dashboard_text = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), '\n')
check(dashboard_text:find('Press S for a short review', 1, true), 'Dashboard recommends the short queue when reviews are due')
dashboard_state.get = real_get
vim.cmd("bwipeout")
local settings = require("jp.settings")
local paths = require("jp.paths")
local initial = settings.load()
eq(initial.vault, "", "Fresh profile has no personal vault")
eq(initial.anki.enabled, false, "Anki starts disabled")
eq(settings.root(), nil, "Fresh profile requires vault setup")
for _, name in ipairs({ "CON", "con.txt", "PRN", "AUX", "NUL", "COM1.md", "LPT9", "..", "../escape", "..\\escape" }) do
  eq(paths.safe_filename(name), nil, "Reject Windows reserved/traversal filename " .. name)
end
eq(paths.safe_filename("食べる"), "食べる", "Japanese filenames remain intact")
eq(paths.safe_filename(".notes"), ".notes", "Ordinary dot-prefixed filenames work")
check(paths.inside(vault .. "/Japanese/a.md", vault), "Note is inside vault")
check(not paths.inside(vault .. "-other/a.md", vault), "Sibling prefix is outside vault")

local selected = { vault .. "/Japanese", "Confirm vault & Japanese folder" }
vim.ui.input = function(_, callback) callback(vault) end
vim.ui.select = function(items, _, callback)
  local choice = table.remove(selected, 1)
  check(vim.tbl_contains(items, choice), "Setup presents the expected choice")
  callback(choice)
end
vim.cmd("JPSetup")
eq(settings.root(), vault .. "/Japanese", "Setup confirms and creates Japanese folder")
eq(vim.fn.filereadable(config .. "/jp-settings.json"), 1, "Settings stay in isolated config directory")
local templates = require("jp.templates")
for kind, file in pairs(templates.list()) do
  local expanded = templates.expand(kind, { DATE = "2026-11-02", TITLE = "Test", WORD = "食べる" })
  check(expanded and not expanded:find("{{", 1, true), "Template expands: " .. file)
end

vim.cmd("JPToday")
local journal = vim.api.nvim_buf_get_name(0)
check(paths.inside(journal, vault .. "/Japanese/Journal"), "Journal is created inside the configured vault: " .. journal .. " | " .. table.concat(notifications, "; "))
local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
local inserted = false
for index, line in ipairs(lines) do
  if line:find("<!-- JP:WRITING:BEGIN -->", 1, true) then
    table.insert(lines, index + 1, "今日は日本語を書きます。")
    inserted = true
    break
  end
end
check(inserted, "Journal has a tracked writing block")
vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
local saved_before = table.concat(vim.fn.readfile(journal), "\n")
vim.cmd("JPComplete")
check(vim.bo.modified, "Completion leaves reviewable unsaved changes")
eq(table.concat(vim.fn.readfile(journal), "\n"), saved_before, "Completion does not write the note")
vim.cmd("write")
local saved = table.concat(vim.fn.readfile(journal), "\n")
check(saved:find("status: completed", 1, true), "Completion can be saved explicitly")
vim.cmd("JPToday")
eq(table.concat(vim.fn.readfile(journal), "\n"), saved, "Reopening journal never overwrites an existing note")
vim.api.nvim_buf_set_lines(0, -1, -1, false, { "unsaved text" })
vim.ui.input = function(_, callback) callback("Another note") end
vim.cmd("JPWriting")
eq(vim.api.nvim_buf_get_name(0), journal, "Unsaved writing blocks navigation to a new note")
eq(#vim.fn.globpath(vault .. "/Japanese", "Writing/*.md", false, true), 0, "Blocked navigation creates no new file")
vim.cmd("edit!")
require("jp.anki").prepare()
eq(requests, 0, "Writing, setup, and disabled Anki make no external requests")

-- Drive the new lesson through the callback of each real buffer-local key.
local lesson, lessons = require("jp.lesson"), require("jp.lessons")
local state = require("jp.study_state")
local tick = 0
local session
lesson._clock = function() return tick end
local function press(key)
  for _, map in ipairs(vim.api.nvim_buf_get_keymap(0, "n")) do
    if map.lhs == key then
      tick = tick + 2
      if map.callback then return map.callback() end
      return vim.api.nvim_feedkeys(vim.keycode(key), "mx", false)
    end
  end
  error("Lesson mapping is missing: " .. key)
end
local function answer(options)
  for index, choice in ipairs(options) do
    if choice.correct then
      press(tostring(index))
      eq(session.feedback, nil, "Answer is held until submission")
      return press("<CR>")
    end
  end
  error("Lesson has no correct option")
end
session = lesson.start({ seed = 17 })
local resumed_drill, resumed_dialogue = false, false
local mistake_recorded = false
for _ = 1, 100 do
  local step = lessons.get_step(session.step)
  if step.type == "summary" then break end
  if step.type == "guide" then
    press("<CR>")
  elseif step.type == "choice" then
    if not mistake_recorded then
      for index, option in ipairs(step.options) do
        if not option.correct then
          press(tostring(index))
          eq(session.feedback, nil, "Selecting an option keeps the answer hidden")
          press("<CR>")
          eq(state.get().lesson.mistakes[step.id], 1, "Submitted mistakes are persisted")
          press("r")
          mistake_recorded = true
          break
        end
      end
    end
    answer(step.options)
    press("<CR>")
  elseif step.type == "input" then
    vim.ui.input = function(_, callback) callback(step.accepted[1]) end
    press("i")
    press("<CR>")
  elseif step.type == "kana_drill" then
    local item = session.drill.items[session.drill.index]
    if item.options then
      answer(item.options)
    else
      vim.ui.input = function(_, callback) callback(item.romaji) end
      press("i")
    end
    press("<CR>")
    if not resumed_drill and session.drill and session.drill.index == 2 then
      local id = session.drill.items[2].id
      press("q")
      session = lesson.start()
      eq(session.drill.index, 2, "Resumes inside a Kana drill")
      eq(session.drill.items[2].id, id, "Resumes the same randomized drill question")
      resumed_drill = true
    end
  elseif step.type == "dialogue" then
    local node = lessons.dialogue_node(step, session.dialogue.node_id)
    answer(node.options)
    press("<CR>")
    if not resumed_dialogue and session.dialogue and state.get().lesson.dialogue_state then
      local id = session.dialogue.node_id
      press("q")
      session = lesson.start()
      eq(session.dialogue.node_id, id, "Resumes the branching conversation")
      resumed_dialogue = true
    end
  end
end
local study = state.get()
check(resumed_drill and resumed_dialogue and study.lesson.completed, "Full beginner course can be completed")
check(study.lesson.seconds > 0 and study.lesson.attempts > study.lesson.correct, "Real lesson activity is stored")
check(study.lesson_days[os.date("%Y-%m-%d")], "Streak uses a recorded lesson day")
eq(study.daily[os.date("%Y-%m-%d")].answers, study.lesson.attempts, "Daily answer counts use real submissions")
press("q")
check(vim.uv.fs_stat(state.path() .. ".bak"), "Study state keeps a prior snapshot")
session = lesson.start({ step = 1 })
state.update(function(data)
  data.lesson.step = 3
  data.lesson.revision = data.lesson.revision + 1
end)
press("<CR>")
eq(state.get().lesson.step, 3, "A stale lesson cannot overwrite the resume position")
press("q")
local adaptive = lessons.build_kana_drill({
  script = "hiragana", direction = "kana_to_romaji", count = 1,
  mistakes = { ["kana:hiragana:kana_to_romaji:shi"] = 3 },
})
eq(adaptive[1].symbol, "し", "Mistake drill prioritizes missed Kana")

local romaji = require("jp.romaji")
eq(romaji.to_hiragana("konnichiwa, watashi"), "こんにちは, わたし", "Explicit Kana conversion")
eq(romaji.to_katakana("ko-hi-"), "コーヒー", "Katakana conversion handles long vowels")
local dictionary = require("jp.dictionary")
eq(dictionary.search("taberu")[1].word, "食べる", "Starter dictionary works offline by Romaji")
eq(dictionary.search("Wörterbuch")[1].word, "辞書", "Starter dictionary works offline by German meaning")
local dictionary_path = root .. "/dictionary.tsv"
vim.fn.writefile({"Word\tReading\tMeaning\tSource","狐\tきつね\tFuchs\tFixture"}, dictionary_path)
vim.g.jp_dictionary_tsv = dictionary_path
eq(dictionary.search("fuchs")[1].word, "狐", "Search uses a local UTF-8 TSV")
vim.g.jp_dictionary_tsv = nil
vim.cmd("JapaneseHealth")
-- Neovim can populate the health buffer asynchronously.
check(vim.wait(5000, function()
  local report = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
  return report:find("built-in offline dictionary", 1, true) ~= nil
end), "Health discovers the Japanese runtime")

local tokenizer = require("jp.tokenizer")
local analyzed, analysis
local excerpt = "A 私は食べました。\nパンを飲まない。"
tokenizer.analyze(excerpt, function(tokens, info) analyzed, analysis = tokens, info end)
check(vim.wait(1000, function() return analysis ~= nil end), "Text analysis finishes offline")
eq(analysis.backend, "starter", "Starter tokenizer is the default")
local first = assert(excerpt:find("食べました", 1, true)) - 1
local inflected = tokenizer.token_at(analyzed, first + 3)
eq(inflected.lemma, "食べる", "Starter tokenizer deconjugates a supported verb")
eq(excerpt:sub(inflected.start_byte + 1, inflected.end_byte), "食べました", "Offsets cover original UTF-8 text")
eq(vim.fn.strdisplaywidth("A日本ｶ"), 6, "Mixed Japanese display width counts half-width Kana correctly")

vim.cmd("bwipeout")
vim.cmd("tabnew")
local source_buf = vim.api.nvim_get_current_buf()
vim.api.nvim_buf_set_lines(source_buf, 0, -1, false, { "私は食べました。", "パンを買ってきた。" })
local source_lines = vim.api.nvim_buf_get_lines(source_buf, 0, -1, false)
vim.cmd("%JapaneseReading")
local reading = vim.api.nvim_get_current_buf()
local ns = vim.api.nvim_get_namespaces().jp_reading
local function marks() return vim.api.nvim_buf_get_extmarks(reading, ns, 0, -1, { details = true }) end
check(vim.wait(1000, function() return #marks() > 0 end), "Reading mode marks Japanese tokens")
press("f")
local has_furigana = vim.iter(marks()):any(function(mark)
  return mark[4].virt_text and mark[4].virt_text[1][1]:find("たべました", 1, true)
end)
check(has_furigana, "Furigana uses the inflected surface reading")
press("f")
check(not vim.iter(marks()):any(function(mark) return mark[4].virt_text ~= nil end), "Furigana can be toggled off")
press("q")
eq(vim.api.nvim_get_current_buf(), source_buf, "Closing reading mode returns to the source")
check(vim.deep_equal(vim.api.nvim_buf_get_lines(source_buf, 0, -1, false), source_lines), "Reading mode preserves source text")

vim.api.nvim_win_set_cursor(0, {1, 6})
vim.ui.select = function(items, _, callback) callback(items[1], 1) end
vim.cmd("JapaneseLookup")
check(vim.wait(1000, function() return vim.api.nvim_win_get_config(0).relative == "editor" end), "Cursor lookup opens a dictionary result")
eq(vim.api.nvim_buf_get_lines(0, 0, 1, false)[1], "食べる", "Cursor lookup uses a lemma from the sentence")
press("q")
vim.cmd("JapaneseDictionary 食べました")
check(vim.wait(1000, function() return vim.api.nvim_win_get_config(0).relative == "editor" end), "Explicit lookup can deconjugate")
eq(vim.api.nvim_buf_get_lines(0, 0, 1, false)[1], "食べる", "Explicit lookup retrieves the base form")
press("q")

local fixture_exepath, fixture_system = vim.fn.exepath, vim.system
vim.g.jp_mecab_command = "fixture-mecab"
vim.fn.exepath = function(name)
  return name == "fixture-mecab" and "fixture-mecab" or fixture_exepath(name)
end
vim.system = function(args, options, callback)
  if args[#args] == "--dictionary-info" then
    callback({ code = 1, stdout = "filename: fixture\ncharset: UTF-8\n" })
  else
    eq(options.stdin, "食べました\n", "MeCab receives only the requested UTF-8 text")
    callback({ code = 0, stdout = table.concat({
      "0\t6\t食べ\t食べる\tタベ\t動詞",
      "6\t12\tまし\tます\tマシ\t助動詞",
      "12\t15\tた\tた\tタ\t助動詞",
      "EOS",
    }, "\n") })
  end
  return {}
end
vim.cmd("JapaneseDictionary 食べました")
check(vim.wait(1000, function() return vim.api.nvim_win_get_config(0).relative == "editor" end), "Whole-word lookup accepts MeCab verb plus auxiliaries")
eq(vim.api.nvim_buf_get_lines(0, 0, 1, false)[1], "食べる", "MeCab auxiliaries resolve to the lexical verb")
press("q")
vim.g.jp_mecab_command, vim.fn.exepath, vim.system = nil, fixture_exepath, fixture_system

vim.api.nvim_win_set_cursor(0, {1, 0})
vim.cmd("JapaneseNextWord")
check(vim.wait(1000, function() return vim.api.nvim_win_get_cursor(0)[2] > 0 end), "Japanese word motion follows analyzed byte boundaries")
vim.cmd("bwipeout!")

local cards = require("jp.flashcards")
cards.add('#やあ "友達"', "Hallo", "Vocabulary", true)
eq(cards.summary(state.get(), os.time()).due, 2, "Both directions are due separately")
local id, card = next(state.get().cards)
local now = os.time()
eq(cards.schedule(card, 3, now).due, now + 86400, "First Good review is due after one day")
eq(cards.schedule(card, 1, now).due, now + 600, "Again uses the ten-minute delay")
check(cards.rate(id, 3, now, 0), "Review rating persists")
eq(cards.rate(id, 3, now, 0), nil, "A stale review callback cannot rate the card twice")
local exported = root .. "/cards.tsv"
cards.export_tsv(exported)
local exported_lines = vim.fn.readfile(exported)
check(table.concat(exported_lines, "\n"):find('"#やあ ""友達"""', 1, true), "Anki TSV preserves quotes and leading #")
vim.ui.select = function(items, _, callback) callback(items[1], 1) end
cards.import_tsv(exported)
eq(cards.summary(state.get(), now).total, 2, "Importing an exported TSV is idempotent")
eq(cards.summary(state.get(), now).reviews, 1, "Text import preserves scheduled data for existing cards")
eq(requests, 0, "Core lesson, dictionary, health and flashcards use no external process")

local workspace = root .. "/Plain Japanese"
vim.ui.input = function(_, callback) callback(workspace) end
vim.cmd("JapaneseWorkspace")
eq(settings.root(), workspace, "Markdown workspace works without an Obsidian directory")
vim.cmd("JPToday")
check(paths.inside(vim.api.nvim_buf_get_name(0), workspace .. "/Journal"), "Journal can use a local Markdown workspace")

local grammar, practice = require("jp.grammar"), require("jp.practice")
local topic = grammar.questions("A1")[1]
local day_one = os.time({year = 2025, month = 2, day = 3, hour = 12})
state.update(function(data)
  data.grammar = { [topic.legacy_title] = { attempts = 2, correct = 1 } }
end)
eq(practice.history(state.get(), topic).attempts, 2, "Legacy grammar attempts are read")
eq(practice.history(state.get(), topic).consecutive_days, 0, "Legacy scores do not imply dated mastery")
for _, level in ipairs(grammar.levels) do eq(#grammar.questions(level), 8, level .. " has a complete set of exercises") end
vim.ui.select = function(items, _, callback)
  for i, item in ipairs(items) do if item == "wa" then return callback(item, i) end end
  callback(items[1], 1)
end
vim.cmd("JapaneseGrammar A1")
press("e")
local migrated = practice.history(state.get(), topic)
eq(migrated.correct, 2, "Grammar exercises preserve and extend existing scores")
eq(migrated.consecutive_days, 1, "Successful submission starts dated practice")
press("f")
local count_after_cards = vim.tbl_count(state.get().cards)
press("f")
eq(vim.tbl_count(state.get().cards), count_after_cards, "Adding a unit twice does not duplicate flashcards")
press("q")

local exercise = grammar.questions("A2")[1]
practice.record(exercise, false, day_one)
eq(practice.queue(state.get(), {exercise}, true, day_one)[1], exercise, "An incorrect answer enters the mistake queue")
practice.record(exercise, true, day_one)
practice.record(exercise, true, day_one)
eq(practice.history(state.get(), exercise).consecutive_days, 1, "Same-day attempts count as one practice date")
eq(#practice.queue(state.get(), {exercise}, true, day_one), 0, "Corrected mistakes return on a later date")
practice.record(exercise, true, day_one + 86400)
practice.record(exercise, true, day_one + 4 * 86400)
eq(practice.summary(state.get(), {exercise}).mastered, 1, "Three distinct correct dates meet the mastery threshold")
practice.record(exercise, false, day_one + 11 * 86400)
eq(practice.summary(state.get(), {exercise}).mastered, 0, "A later mistake resets mastery")

local kanji = require("jp.kanji_practice").questions()
eq(#kanji, 48, "Kanji trainer covers meaning and reading for 24 characters")
vim.ui.select = function(items, _, callback) callback(items[1], 1) end
vim.ui.input = function(_, callback) callback("Sonne") end
vim.cmd("JapaneseKanji")
eq(practice.history(state.get(), kanji[1]).correct, 1, "Kanji meaning accepts a German alias")
vim.ui.input = function(_, callback) callback("ニチヨウビ") end
vim.cmd("JapaneseKanji")
eq(practice.history(state.get(), kanji[2]).correct, 1, "Kanji reading accepts Katakana")
vim.ui.input = function(_, callback) callback("gofun") end
practice.ask(kanji[10])
eq(practice.history(state.get(), kanji[10]).correct, 1, "Kanji reading accepts Romaji")
local vocabulary = require("jp.study_vocabulary").questions()
eq(#vocabulary, 32, "Vocabulary packs cover the four study stages")
vim.ui.input = function(_, callback) callback("asu") end
practice.ask(vocabulary[3])
eq(practice.history(state.get(), vocabulary[3]).correct, 1, "Vocabulary drills accept an alternate reading in Romaji")
vim.ui.select = function(items, _, callback) callback(items[#items], #items) end
local before_words = vim.tbl_count(state.get().cards)
vim.cmd("JapaneseWordPacks")
eq(vim.tbl_count(state.get().cards), before_words + 16, "Vocabulary packs add cards in both directions")

local lapse_card = state.get().cards[id]
check(cards.rate(id, 1, now + 86400, lapse_card.review_count), "A failed flashcard recall is recorded")
eq(cards.difficult(state.get())[1].id, id, "Flashcard lapse appears in the difficult list")
local category_prompt
vim.ui.select = function(_, opts) category_prompt = opts.prompt end
vim.cmd("JapaneseReview Grammar")
check(category_prompt:find(topic.prompt, 1, true)
  or category_prompt:find(grammar.questions("A1")[2].prompt, 1, true), "Category review presents a grammar card")
local daily_labels
vim.ui.select = function(items, opts)
  daily_labels = vim.tbl_map(opts.format_item, items)
end
vim.cmd("JapaneseDaily")
check(daily_labels[2]:find("Grammatik, Kanji und Wortschatz", 1, true), "Daily queue includes all graded exercise types")
check(daily_labels[4]:find("A1", 1, true), "Daily queue suggests the first unfinished stage")
check(state.update(function(data) data.conversation = { scenarios = {} } end), 'Older conversation state without counters can be loaded')
vim.ui.select = function(items, opts, callback)
  local answer_index = opts.prompt:find("Bedanke", 1, true) and 2 or 1
  callback(items[answer_index], answer_index)
end
vim.cmd("JapaneseConversation")
check(vim.wait(1000, function()
  local progress = state.get().conversation
  return progress and progress.completed == 1
end), "Offline conversation records a completed scenario")
eq(state.get().conversation.correct, 2, "Conversation grades both answers")
vim.ui.select = function(items, opts, callback)
  if opts.prompt == "Offline-Rollenspiel" then
    for _, item in ipairs(items) do if item.id == "hotel" then return callback(item) end end
  end
  if opts.prompt:find("スタッフ：", 1, true) then
    return callback(items[2], 2)
  end
  check(not opts.prompt:find("パスポート", 1, true), "Baggage branch skips check-in")
  callback(items[1], 1)
end
vim.cmd("JapaneseConversation")
check(vim.wait(1000, function()
  local item = state.get().conversation.scenarios.hotel
  return item and item.completed == 1
end), "A valid hotel choice takes its branch and completes")
eq(state.get().conversation.scenarios.hotel.correct, 2, "Both replies in the selected branch are graded")

local listening = require("jp.listening")
check(state.update(function(data)
  data.listening = { items = {} }
  for _, item in ipairs(require('jp.listening_material')) do data.listening.items['dictation/' .. item.id] = {} end
end), 'Older listening state without counters can be loaded')
local real_play, spoken = listening.play, nil
listening.play = function(text, rate, callback)
  eq(rate, -4, "Slow speech is passed to the selected voice")
  spoken = assert(vim.iter(require("jp.listening_material")):find(function(item) return item.jp == text end))
  callback(true)
end
vim.ui.select = function(items, opts, callback)
  if opts.prompt == "Hörübung · Niveau" then return callback("B2", 4) end
  if opts.prompt == "Synthetische Stimme" then
    check(spoken ~= nil and not opts.prompt:find(spoken.jp, 1, true), "The audio prompt keeps the transcript hidden")
  end
  if spoken and opts.prompt == spoken.question then return callback(spoken.choices[1]) end
  callback(items[1], 1)
end
vim.ui.input = function(_, callback) callback(spoken.kana .. "。") end
listening.start("dictation")
eq(state.get().listening.correct, 1, "Dictation accepts the Kana transcript with punctuation")
listening.start("comprehension")
eq(state.get().listening.comprehension_correct, 1, "Comprehension progress is recorded separately")
listening.start("shadow")
eq(state.get().listening.shadowed, 1, "Shadowing records the learner's confirmation")
listening.play = real_play

vim.ui.select = function(items, _, callback) callback(items[1], 1) end
vim.cmd("JapaneseCorrect 日本語の練習です。")
local preview = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
check(preview:find("日本語の練習です。", 1, true), "The AI preview contains the explicit excerpt")
check(preview:find("Behalte die beabsichtigte Aussage bei.", 1, true), "Writing corrections preserve meaning")
eq(requests, 0, "An AI preview launches no process")
press("q")
vim.cmd("JapaneseProgress")
check(table.concat(vim.api.nvim_buf_get_lines(0,0,-1,false), "\n"):find("Last 30 days:", 1, true),
  "Progress renders period summaries")
press("q")

local existing = settings.load()
existing.anki = { enabled = true, deck = "JP", model = "Basic", front_field = "Front", back_field = "Back" }
check(settings.save(existing), "Save isolated Anki configuration")
local anki_calls, anki_payloads = {}, {}
local original_exepath = vim.fn.exepath
vim.fn.exepath = function(name) return name == "curl.exe" and "fixture-curl" or original_exepath(name) end
vim.system = function(command, opts, callback)
  local payload = vim.json.decode(opts.stdin)
  local action = payload.action
  anki_calls[#anki_calls + 1] = action
  anki_payloads[#anki_payloads + 1] = payload
  check(command[#command]:find("http://127.0.0.1:", 1, true), "Anki request uses local HTTP")
  local values = {
    deckNames = { "JP" }, modelNames = { "Basic" }, modelFieldNames = { "Front", "Back" },
    canAddNotes = { true }, addNote = 12345, version = 6,
  }
  callback({ code = 0, stdout = vim.json.encode({ result = values[action] }) })
  return {}
end
local approve = false
vim.ui.select = function(items, _, callback)
  if items[1] == "Cancel - create nothing" then return callback(approve and items[2] or items[1]) end
  callback(items[1], 1)
end
vim.ui.input = function(opts, callback)
  callback(opts.prompt:find("optional", 1, true) and "" or "Fixture")
end
local function count_anki(expected)
  return vim.wait(1000, function() return #anki_calls >= expected end)
end
vim.cmd("JPAnki")
check(count_anki(3), "Anki validates existing deck and fields asynchronously")
vim.wait(50, function() return #anki_calls > 3 end)
eq(#anki_calls, 3, "Anki sends no card content when preview is cancelled")
approve = true
vim.cmd("JPAnki")
check(count_anki(8), "Anki sends one confirmed card")
eq(anki_calls[7], "canAddNotes", "Anki validates duplicates after confirmation")
eq(anki_calls[8], "addNote", "Anki submits the confirmed card")
vim.cmd("JapaneseAnkiCheck")
check(count_anki(12), "Anki check confirms protocol and field mapping")
eq(anki_calls[9], "version", "Anki check starts with the installed protocol version")
local selected_card
vim.ui.select = function(items, _, callback)
  if type(items[1]) == "table" then
    selected_card = items[1]
    return callback(selected_card)
  end
  return callback(items[2])
end
vim.cmd("JapaneseAnkiCards")
check(count_anki(17), "Transferring an existing card uses the same confirmation and duplicate precheck")
local note = anki_payloads[17].params.note
eq(note.fields.Front, require("jp.anki")._escape(selected_card.front), "Anki transfer sends the selected card front")
eq(note.fields.Back, require("jp.anki")._escape(selected_card.back), "Anki transfer sends the selected card back")
vim.fn.exepath = original_exepath
vim.system = function() requests = requests + 1; error("Unexpected external process") end

local invalid = "{bad-json"
vim.fn.writefile({ invalid }, state.path())
eq(state.get(), nil, "Unrecognized study JSON is surfaced")
eq(state.update(function(data) data.lesson.step = 1 end), nil, "Invalid study data fails closed")
eq(vim.fn.readfile(state.path())[1], invalid, "Failed update preserves damaged data for recovery")
for _, field in ipairs({
  '"daily":{"2026-01-01":{"answers":"bad"}}',
  '"lesson_days":{"2026-01-01":"yes"}',
  '"listening":{"attempts":"bad"}',
  '"conversation":{"correct":"bad"}',
  '"listening":{"items":"bad"}',
  '"listening":{"items":{"dictation/a":{"attempts":"bad"}}}',
  '"listening":{"items":{"dictation/a":{"last_correct":"yes"}}}',
  '"conversation":{"scenarios":"bad"}',
  '"conversation":{"scenarios":{"a":{"attempts":"bad"}}}',
}) do
  local damaged = '{"schema":1,"lesson":{"step":1,"completed":false},"cards":{},"reviews":[],' .. field .. '}'
  vim.fn.writefile({ damaged }, state.path())
  eq(state.get(), nil, 'Malformed optional study statistics are rejected')
  eq(state.update(function() end), nil, 'Malformed statistics cannot be overwritten')
  eq(vim.fn.readfile(state.path())[1], damaged, 'Malformed statistics are preserved for recovery')
end
local partial = '{"schema":1,"lesson":{"step":1,"completed":false},"cards":{},"reviews":[],"listening":{"items":{"a":{}}},"conversation":{"scenarios":{"a":{}}}}'
vim.fn.writefile({ partial }, state.path())
check(state.get() ~= nil, 'Older optional histories with missing counters remain readable')

if vim.fn.has('win32') == 1 then
  local rename = vim.uv.fs_rename
  local state_path = state.path()
  local blocked = false
  vim.uv.fs_rename = function(from, to)
    if to == state_path .. '.bak' and not blocked then
      blocked = true
      return nil, 'Simulated Windows sharing conflict', 'EPERM'
    end
    return rename(from, to)
  end
  local ok, updated = pcall(state.update, function(data) data.lesson.step = 2 end)
  vim.uv.fs_rename = rename
  check(ok and blocked and updated, 'Study publication retries a transient Windows rename failure')
  eq(state.get().lesson.step, 2, 'The update is published after the sharing conflict')
  local backup = vim.json.decode(table.concat(vim.fn.readfile(state_path .. '.bak'), '\n'))
  eq(backup.lesson.step, 1, 'The backup preserves the prior study state')
end

-- Inspect the real optional plugin specifications without invoking lazy or Git.
local specs, lazy_opts
package.loaded["jp.plugins"] = nil
package.loaded.lazy = { setup = function(value, opts) specs, lazy_opts = value, opts end }
vim.fn.mkdir(root .. "/data/lazy/lazy.nvim", "p")
require("jp.plugins").setup()
eq(lazy_opts.root, root .. "/data/lazy", "Japanese plugin packages use isolated data")
eq(lazy_opts.lockfile, config .. "/lazy-lock.json", "Japanese profile uses its own lockfile")
for _, spec in ipairs(specs) do
  if spec[1] == "obsidian-nvim/obsidian.nvim" then
    check(spec.cond(), "Verified vault enables optional Obsidian")
    local opts = spec.opts()
    eq(opts.frontmatter.enabled, false, "Obsidian preserves template frontmatter")
    eq(opts.daily_notes.enabled, false, "Japanese journal remains in control")
    eq(opts.workspaces[1].path, vim.fs.normalize(vault), "Obsidian uses the verified vault")
  end
end
eq(requests, 0, "Specification checks never download plugins")

-- The corpus backend is optional. Exercise its real process boundary when
-- the test caller requests it and has installed Python.
if vim.env.JP_VERIFY_CORPUS == "1" then
  vim.system = original_system
  local corpus = require("jp.corpus")
  local jm = root .. "/JMdict test.xml"
  local kd = root .. "/KANJIDIC2 test.xml"
  local function xml(path, content) vim.fn.writefile(vim.split(content, "\n", { plain = true }), path) end
  xml(jm, [[<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE JMdict [<!ENTITY n "noun">]>
<JMdict>
<entry><ent_seq>1000001</ent_seq><k_ele><keb>図書館</keb></k_ele><r_ele><reb>としょかん</reb></r_ele>
<sense><pos>&n;</pos><gloss>library</gloss><gloss xml:lang="ger">Bibliothek</gloss></sense></entry>
<entry><ent_seq>1000002</ent_seq><k_ele><keb>天気</keb></k_ele><r_ele><reb>てんき</reb></r_ele>
<sense><pos>&n;</pos><gloss>weather</gloss></sense></entry>
</JMdict>]])
  xml(kd, [[<?xml version="1.0" encoding="UTF-8"?>
<kanjidic2><header><file_version>4</file_version><database_version>2000-001</database_version>
<date_of_creation>2026-01-01</date_of_creation></header>
<character><literal>学</literal><radical><rad_value rad_type="classical">39</rad_value></radical>
<misc><grade>1</grade><stroke_count>8</stroke_count><stroke_count>9</stroke_count><freq>63</freq></misc>
<reading_meaning><rmgroup><reading r_type="ja_on">ガク</reading><reading r_type="ja_kun">まな.ぶ</reading>
<meaning>study</meaning><meaning m_lang="de">lernen</meaning></rmgroup></reading_meaning></character></kanjidic2>]])
  local inputs = { jm, kd }
  vim.ui.input = function(_, callback) callback(table.remove(inputs, 1)) end
  vim.cmd("JapaneseDictionaryImport")
  check(vim.wait(15000, function() return vim.uv.fs_stat(corpus.path()) ~= nil end), "Import publishes a real SQLite corpus")
  local function indexed(query, opts)
    local matches, problem, done
    dictionary.find(query, opts or {}, function(items, err) matches, problem, done = items, err, true end)
    check(vim.wait(5000, function() return done end), "Indexed query completes asynchronously")
    check(not problem, tostring(problem))
    return matches
  end
  eq(indexed("Bibliothek")[1].word, "図書館", "Indexed German gloss lookup")
  local library = indexed("図書館", { exact = true })[1]
  eq(library.meaning_de, "Bibliothek", "Indexed German gloss stays distinct")
  eq(library.meaning_en, "library", "Indexed English gloss stays distinct")
  eq(indexed("toshokan")[1].word, "図書館", "Indexed Romaji lookup")
  eq(indexed("トショカン")[1].word, "図書館", "Indexed Kana lookup normalizes script")
  local kanji = indexed("39", { kind = "radical" })[1]
  eq(kanji.word, "学", "Classical radical index returns matching Kanji")
  eq(tonumber(kanji.frequency), 63, "Kanji source frequency rank is retained")
  eq(tonumber(kanji.strokes), 8, "Kanji lookup retains the preferred source stroke count")
  eq(indexed("子", { kind = "radical" })[1].word, "学", "Classical radical glyph lookup uses the index")

  local completion = require("jp.completion").new()
  local streamed = false
  completion:get_completions({ bufnr = vim.api.nvim_get_current_buf(), trigger = { kind = "manual" },
    get_keyword = function() return "toshokan" end }, function(response)
    for _, item in ipairs(response.items) do
      if item.label == "図書館" then streamed = true end
    end
  end)
  check(vim.wait(5000, function() return streamed end), "Explicit Blink request streams indexed dictionary matches")

  xml(jm, "<not-JMdict/>")
  local failed, finished
  corpus.build(jm, kd, function(_, err) failed, finished = err, true end)
  check(vim.wait(15000, function() return finished end) and failed, "A malformed rebuild fails")
  eq(indexed("図書館")[1].word, "図書館", "A failed rebuild preserves the prior corpus")
end

vim.fn.stdpath, vim.system, vim.fn.system = original_stdpath, original_system, original_fn_system
vim.ui.input, vim.ui.select, vim.notify = original_input, original_select, original_notify
print(string.format("PASS: %d Japanese profile checks (offline lessons, reviews, storage, notes, dictionary and optional integrations)", checks))
