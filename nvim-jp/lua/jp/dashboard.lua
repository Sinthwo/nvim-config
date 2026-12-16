local M={}
local state=require('jp.study_state')
local cards=require('jp.flashcards')

local function local_noon()
  local date = os.date('*t')
  date.hour, date.min, date.sec, date.isdst = 12, 0, 0, nil
  return date
end

local function current_streak(data)
  local active = vim.deepcopy(data.lesson_days or {})
  for date, totals in pairs(data.daily or {}) do
    if (totals.practice_answers or 0) > 0 then active[date] = true end
  end
  for _, review in ipairs(data.reviews) do active[os.date('%Y-%m-%d', review.at)] = true end
  local date = local_noon()
  local streak = 0
  for i = 0, vim.tbl_count(active) + 1 do
    local key = os.date('%Y-%m-%d', os.time(date))
    if active[key] then streak = streak + 1 elseif i > 0 then break end
    date.day = date.day - 1
  end
  return streak
end

local function period_totals(data, days)
  local date = local_noon()
  local minimum = os.date('%Y-%m-%d', os.time(vim.tbl_extend('force', date, { day = date.day - days + 1 })))
  local today = os.date('%Y-%m-%d')
  local seconds, answers, reviews = 0, 0, 0
  for key, totals in pairs(data.daily or {}) do
    if key >= minimum and key <= today then
      seconds = seconds + (totals.seconds or 0)
      answers = answers + (totals.answers or 0) + (totals.practice_answers or 0)
    end
  end
  for _, entry in ipairs(data.reviews) do
    local key = os.date('%Y-%m-%d', entry.at)
    if key >= minimum and key <= today then reviews = reviews + 1 end
  end
  return ('%dm %02ds practice  ·  %d answers  ·  %d reviews'):format(math.floor(seconds / 60), seconds % 60, answers, reviews)
end

local function summary(data)
  if not data then return { 'Study data unavailable. Run :checkhealth japanese.' } end
  local lesson = data.lesson
  local review = cards.summary(data, os.time())
  local lesson_text = 'Step ' .. lesson.step
  if lesson.completed then lesson_text = 'Completed' end
  if lesson.step == 1 and not lesson.last_activity and not lesson.completed then lesson_text = 'Ready to start' end
  return {
    ('Beginner lesson  %s  ·  Practice %dm %02ds  ·  Streak %d days'):format(lesson_text,
      math.floor((lesson.seconds or 0) / 60), (lesson.seconds or 0) % 60, current_streak(data)),
    ('Flashcards  %d due  ·  %d in library  ·  %d retained'):format(review.due, review.total, review.retained),
  }
end

function M.progress()
  local data = state.get()
  if not data then return end
  local today = state.legacy_today()
  local lesson = data.lesson
  local description = require('jp.lesson').describe(lesson)
  local review = cards.summary(data, os.time())
  local lines = { '日本語  |  Study progress', '' }
  vim.list_extend(lines, summary(data))
  vim.list_extend(lines, {
    'Beginner course: ' .. description.title,
    ('Beginner lesson answers  %d correct / %d submitted'):format(lesson.correct or 0, lesson.attempts or 0),
    ('Flashcard recall ratings  %d successful / %d total'):format(review.successes, review.reviews),
    'Today: ' .. period_totals(data, 1),
    'Last 7 days: ' .. period_totals(data, 7),
    'Last 30 days: ' .. period_totals(data, 30),
    ('Standalone quizzes today  Kana %d/%d  ·  Vocabulary %d/%d  ·  Kanji %d/%d'):format(
      today.kana_correct or 0, today.kana_seen or 0, today.vocab_recalled or 0, today.vocab_seen or 0,
      today.kanji_recalled or 0, today.kanji_seen or 0),
    'Writing and vocabulary notes  :JPProgress  ·  :JPVocabStats',
  })
  if data.listening then
    lines[#lines + 1] = ('Dictation  %d correct / %d submitted'):format(data.listening.correct or 0, data.listening.attempts or 0)
    lines[#lines + 1] = ('Listening comprehension  %d/%d  ·  Shadowing  %d completed'):format(
      data.listening.comprehension_correct or 0, data.listening.comprehension_attempts or 0, data.listening.shadowed or 0)
  end
  if data.conversation then
    lines[#lines + 1] = ('Roleplay  %d completed  ·  %d/%d correct'):format(
      data.conversation.completed or 0, data.conversation.correct or 0, data.conversation.attempts or 0)
  end
  local grammar = require('jp.grammar')
  local practice = require('jp.practice')
  lines[#lines + 1] = ''
  for _, level in ipairs(grammar.levels) do
    local stats = practice.summary(data, grammar.questions(level))
    lines[#lines + 1] = ('%s grammar  %d/%d solved  ·  %d mastered'):format(level, stats.passed, stats.total, stats.mastered)
  end
  local drill = practice.summary(data, require('jp.kanji_practice').questions())
  lines[#lines + 1] = ('Kanji exercises  %d/%d solved  ·  %d mastered'):format(drill.passed, drill.total, drill.mastered)
  local words = practice.summary(data, require('jp.study_vocabulary').questions())
  lines[#lines + 1] = ('Vocabulary readings  %d/%d solved  ·  %d mastered'):format(words.passed, words.total, words.mastered)
  lines[#lines + 1] = ('Difficult flashcards  %d with a recorded lapse'):format(#cards.difficult(data))
  local mistakes = {}
  for id, count in pairs(lesson.mistakes or {}) do mistakes[#mistakes + 1] = { id, count } end
  table.sort(mistakes, function(a, b) return a[2] == b[2] and a[1] < b[1] or a[2] > b[2] end)
  if #mistakes > 0 then
    local lessons = require('jp.lessons')
    lines[#lines + 1] = ''
    lines[#lines + 1] = 'Most frequent mistakes'
    for i = 1, math.min(5, #mistakes) do
      lines[#lines + 1] = ('%d  %s'):format(mistakes[i][2], lessons.label_for_exercise(mistakes[i][1]))
    end
  end
  vim.cmd('botright new')
  local buf = vim.api.nvim_get_current_buf()
  vim.bo[buf].buftype = 'nofile'
  vim.bo[buf].bufhidden = 'wipe'
  vim.bo[buf].swapfile = false
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.keymap.set('n', 'q', '<cmd>close<CR>', { buffer = buf, silent = true })
end

function M.show()
  if vim.bo.modified then
    return vim.notify('Save or discard unsaved changes before showing dashboard',vim.log.levels.WARN)
  end
  local data = state.get()
  local stats = summary(data)
  local queue = data and require('jp.study_queue').plan(data)
  local next_action
  if not data then
    next_action = 'Study data needs attention: press H for health checks.'
  elseif queue.due_cards > 0 or queue.due_mistakes > 0 then
    next_action = ('Press S for a short review (%d due cards, %d due mistakes).'):format(queue.due_cards, queue.due_mistakes)
  elseif not data.lesson.completed then
    next_action = data.lesson.last_activity and 'Next: press Enter to continue your lesson.'
      or 'Next: press Enter to start your first lesson.'
  else
    next_action = 'Next: press T for today\'s practice.'
  end
  local workspace = require('jp.settings').root()
  local items={
    '',
    '   日本語  |  Japanese study',
    '',
  }
  for _, line in ipairs(stats) do items[#items + 1] = '   ' .. line end
  vim.list_extend(items, {
    '',
    '   ' .. next_action,
    workspace and ('   Notes workspace: ' .. workspace) or '   Notes are optional: press u for a local folder or o for an Obsidian vault.',
    '   Beginner lessons and some practice are in German; writing tools work offline.',
    '',
    '   Enter  Continue beginner lesson  F  Flashcards',
    '   r      Review due cards          P  Study progress',
    '   L      Listening                 A  AI teacher prompt',
    '   C      Conversation              G  Grammar',
    '   T      Daily study                K  Kanji trainer',
    '   S      Short study queue          V  Vocabulary packs',
    '',
    '   DAILY WRITING                   STUDY & PRACTICE',
    '   j  Today\'s journal             t  Daily study plan',
    '   w  Independent writing         x  Kana recognition quiz',
    '   e  Exercises                   z  Vocabulary recall quiz',
    '',
    '   VOCABULARY DATABASE           OTHER',
    '   v  Add verified vocabulary     f  Find notes',
    '   l  Browse vocabulary           s  Search note contents',
    '   /  Search vocabulary           d  Dictionary lookup',
    '   m  Mark vocabulary status      p  Writing progress',
    '   b  Vocabulary statistics       a  Prepare one Anki card',
    '   g  Grammar note                k  Kanji note',
    '   u  Local notes folder          o  Configure vault',
    '   h  Help                        I  Japanese input help',
    '   R  Markdown appearance        H  Health check',
    '   q  Close dashboard',
    '',
    '   i = Insert | Esc = Normal | :w = Save | :q = Quit',
    '   Japanese input: Win+Space, then IME Hiragana (あ)',
    '',
  })
  if vim.bo.filetype ~= 'jp_dashboard' then vim.cmd('enew') end
  local buf=vim.api.nvim_get_current_buf()
  vim.bo[buf].buftype='nofile'; vim.bo[buf].bufhidden='wipe';vim.bo[buf].swapfile=false
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf,0,-1,false,items)
  vim.bo[buf].modifiable=false;vim.bo[buf].filetype='jp_dashboard'
  vim.wo.number = false
  vim.wo.relativenumber = false
  local map=function(k,command) vim.keymap.set('n',k,'<cmd>'..command..'<CR>',{buffer=buf,nowait=true,silent=true}) end
  map('<CR>','JapaneseLearn');map('F','JapaneseFlashcards');map('r','JapaneseReview');map('P','JapaneseProgress');map('H','JapaneseHealth')
  map('L','JapaneseListening');map('A','JapaneseTeacher')
  map('C','JapaneseConversation')
  map('G','JapaneseGrammar')
  map('T','JapaneseDaily');map('K','JapaneseKanji')
  map('S','JapaneseStudyQueue');map('V','JapaneseWordPacks')
  map('j','JPToday');map('w','JPWriting');map('e','JPExercises')
  map('t','JPDaily');map('x','JPKanaQuiz');map('z','JPVocabQuiz')
  map('1','JPKanaChart');map('2','JPKanjiList');map('3','JPKanjiQuiz');map('4','JPVocabDetails')
  map('v','JPVocabAdd');map('l','JPVocabLibrary');map('/','JPVocabSearch');map('m','JPVocabMark')
  map('b','JPVocabStats');map('g','JPGrammar');map('k','JPKanji')
  map('f','JPFind');map('s','JPSearch');map('d','JPDictionary');map('p','JPProgress')
  map('a','JPAnki');map('u','JapaneseWorkspace');map('o','JPSetup');map('h','JPHelp');map('I','JapaneseIME');map('R','JPMarkdownToggle');map('q','bd!')
  vim.api.nvim_set_hl(0,'JPHeader',{link='Title',default=true})
  local highlights = vim.api.nvim_create_namespace('JapaneseDashboard')
  vim.api.nvim_buf_clear_namespace(buf, highlights, 0, -1)
  vim.api.nvim_buf_add_highlight(buf,highlights,'JPHeader',1,0,-1)
end
return M
