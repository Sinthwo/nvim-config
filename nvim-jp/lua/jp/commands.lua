local M={}
local function cmd(name,fn,opts) vim.api.nvim_create_user_command(name,fn,opts or {}) end
local function call(module, method)
  return function() require('jp.' .. module)[method]() end
end
local function text_arg(o)
  if o.args ~= '' then return o.args end
  if o.range > 0 then
    return table.concat(vim.api.nvim_buf_get_lines(0,o.line1-1,o.line2,false),'\n')
  end
end
local function setup_vault()
  local settings = require('jp.settings')
  vim.ui.input({prompt="Absolute EXISTING Obsidian vault path: "},function(input)
    if not input or input=="" then return end
    local root=vim.fs.normalize(vim.fn.expand(input))
    if vim.fn.isdirectory(root)~=1 or vim.fn.isdirectory(root.."/.obsidian")~=1 then
      return vim.notify("Not a confirmed Obsidian vault (requires existing .obsidian directory). No files changed.",vim.log.levels.ERROR)
    end
    local candidates={}
    for _,relative in ipairs({"Japanese","Languages/Japanese","Learning/Japanese"}) do
      local f=root.."/"..relative
      if vim.fn.isdirectory(f)==1 then table.insert(candidates,f) end
    end
    local default=root.."/Japanese"
    if #candidates==0 then table.insert(candidates,default) end
    if #candidates>0 and vim.fn.index(candidates,default)<0 then table.insert(candidates,default) end
    vim.ui.select(candidates,{prompt="Select Japanese directory (missing directory created ONLY after confirmation)"},function(choice)
      if not choice then return end
      vim.ui.select({"Cancel","Confirm vault & Japanese folder"},{prompt=choice},function(answer)
        if answer~="Confirm vault & Japanese folder" then return end
        if vim.fn.isdirectory(choice)~=1 then vim.fn.mkdir(choice,"p") end
        local s=settings.load()
        s.vault=root;s.japanese_root=choice;s.notes_source="vault"
        if settings.save(s) then vim.notify("Configured Japanese notes: "..choice) end
      end)
    end)
  end)
end
local function setup_workspace()
  local settings = require('jp.settings')
  vim.ui.input({ prompt = 'Local Japanese Markdown folder: ',
    default = settings.load().local_root ~= '' and settings.load().local_root
      or vim.fs.joinpath(vim.fn.stdpath('data'), 'Japanese') }, function(input)
    if not input or vim.trim(input) == '' then return end
    local root = vim.fs.normalize(vim.fn.fnamemodify(input, ':p'))
    vim.ui.select({ 'Use this folder', 'Cancel' }, { prompt = root }, function(choice)
      if choice ~= 'Use this folder' then return end
      local ok, err = pcall(vim.fn.mkdir, root, 'p')
      if not ok or vim.fn.isdirectory(root) ~= 1 then
        return vim.notify('Could not open workspace: ' .. tostring(err or root), vim.log.levels.ERROR)
      end
      local data = settings.load()
      data.local_root, data.notes_source = root, 'local'
      if settings.save(data) then vim.notify('Japanese Markdown workspace: ' .. root) end
    end)
  end)
end
local function help()
  local file=vim.fn.stdpath("config").."/JP-HELP.md"
  vim.cmd("tabedit "..vim.fn.fnameescape(file))
end
function M.setup()
  cmd("JP",call('dashboard','show'))
  cmd("JPDashboard",call('dashboard','show'))
  cmd("JPSetup",setup_vault)
  cmd("JPToday",call('notes','journal'))
  cmd("JPWriting",call('notes','writing'))
  cmd("JPVocabulary",call('notes','vocabulary'))
  cmd("JPVocabAdd",call('vocabulary','add'))
  cmd("JPVocabDetails",call('vocabulary','details'))
  cmd("JPVocabLibrary",call('vocabulary','library'))
  cmd("JPVocabSearch",function(o) require('jp.vocabulary').search(o.args) end,{nargs="?"})
  cmd("JPVocabQuiz",call('vocabulary','quiz'))
  cmd("JPVocabMark",call('vocabulary','mark'))
  cmd("JPVocabStats",call('vocabulary','report'))
  cmd("JPVocabExport",call('vocabulary','export'))
  cmd("JPVocabImport",call('vocabulary','import'))
  cmd("JPKanaQuiz",call('kana','quiz'))
  cmd("JPKanaChart",call('reference','kana'))
  cmd("JPKanjiList",call('reference','kanji'))
  cmd("JPKanjiSearch",function(o) require("jp.reference").search(o.args) end,{nargs="?"})
  cmd("JPKanjiQuiz",call('reference','quiz'))
  cmd("JPDaily",call('study_plan','show'))
  cmd("JPGrammar",call('notes','grammar'))
  cmd("JPKanji",call('notes','kanji'))
  cmd("JPCorrection",call('notes','correction'))
  cmd("JPWeekly",call('notes','weekly'))
  cmd("JPFind",call('notes','find'))
  cmd("JPSearch",call('notes','grep'))
  cmd("JPObsidianOpen",call('notes','obsidian'))
  cmd("JPComplete",call('notes','complete'))
  cmd("JPExercises",call('exercises','menu'))
  cmd("JPNewExercise",function(o)
    local stage,kind=o.args:match("^(%d+)%s+(%w+)$")
    if not stage then return vim.notify("Usage: :JPNewExercise <stage 1-4> <translation|completion|vocabulary|grammar|free|kanji|recall>",vim.log.levels.WARN) end
    require('jp.exercises').create(stage,kind)
  end,{nargs="+"})
  cmd("JPRevealAnswer",function(o) require('jp.exercises').reveal(o.args) end,{nargs="?"})
  cmd("JPDictionary",function(o) require('jp.dictionary').lookup(o.args) end,{nargs="?"})
  cmd("JPDictionaryOnline",function(o) require('jp.dictionary').online(o.args) end,{nargs="?"})
  cmd("JPProgress",call('progress','show'))
  cmd("JPAnkiSetup",call('anki','setup'))
  cmd("JPAnki",call('anki','prepare'))
  cmd("JPAnkiStatus",call('anki','status'))
  cmd('JapaneseAnkiCheck',call('anki','check'))
  cmd('JapaneseAnkiCards',call('anki','from_cards'))
  cmd("JPFocus",require("jp.core").focus_toggle)
  -- Keep the traditional Japanese commands; add optional Obsidian navigation.
  cmd("JPMarkdownInstall",call('plugins','install'))
  cmd("JPMarkdownStatus",function() require("jp.plugins").status() end)
  cmd("JPMarkdownParsers",function() require("jp.plugins").setup_parsers() end)
  cmd("JPMarkdownToggle",function()
    local ok, render = pcall(require, "render-markdown")
    if not ok then return vim.notify("Markdown renderer unavailable. Run :JPMarkdownInstall, then open a Markdown note; use :JPMarkdownStatus for details.",vim.log.levels.WARN) end
    render.toggle()
  end)
  cmd("JPHelp",help)
  cmd('Japanese',call('dashboard','show'))
  cmd('JapaneseDashboard',call('dashboard','show'))
  cmd('JapaneseLearn',call('lesson','start'))
  cmd('JapaneseKana',call('lesson','kana_drill'))
  cmd('JapaneseKanaMistakes',function()
    require('jp.lesson').kana_drill({script='mixed',direction='both',pool='all',adaptive=true})
  end)
  cmd('JapaneseHiragana',function() require('jp.lesson').kana_drill({script='hiragana',pool='all'}) end)
  cmd('JapaneseKatakana',function() require('jp.lesson').kana_drill({script='katakana',pool='all'}) end)
  cmd('JapaneseKanji',call('kanji_practice','open'))
  cmd('JapaneseWriting',call('notes','writing'))
  cmd('JapaneseWorkspace',setup_workspace)
  cmd('JapaneseVocabulary',call('vocabulary','library'))
  cmd('JapaneseWordPacks',call('study_vocabulary','open'))
  cmd('JapaneseGrammar',function(o)
    require('jp.grammar').open(o.args ~= '' and o.args:upper() or nil)
  end,{nargs='?',complete=function(lead)
    return vim.tbl_filter(function(level) return vim.startswith(level, lead:upper()) end, require('jp.grammar').levels)
  end})
  cmd('JapaneseDictionary',function(o) require('jp.dictionary').lookup(o.args) end,{nargs='?'})
  cmd('JapaneseLookup',call('dictionary','lookup_cursor'))
  cmd('JapaneseDictionaryImport',call('dictionary','import_corpus'))
  cmd('JapaneseKanjiInfo',function(o) require('jp.dictionary').lookup_kanji(o.args,'kanji') end,{nargs='?'})
  cmd('JapaneseRadical',function(o) require('jp.dictionary').lookup_kanji(o.args,'radical') end,{nargs='?'})
  cmd('JapaneseConvert',function(o) require('jp.writing').convert('hiragana',o) end,{nargs='*',range=true})
  cmd('JapaneseConvertKatakana',function(o) require('jp.writing').convert('katakana',o) end,{nargs='*',range=true})
  cmd('JapaneseRomanize',function(o) require('jp.writing').convert('romaji',o) end,{nargs='*',range=true})
  cmd('JapaneseCompletion',call('completion','toggle'))
  cmd('JapaneseFlashcards',call('flashcards','menu'))
  cmd('JapaneseReview',function(o)
    local kind = o.args ~= '' and (o.args:sub(1,1):upper() .. o.args:sub(2):lower()) or nil
    require('jp.flashcards').review(kind)
  end,{nargs='?'})
  cmd('JapaneseDifficultCards',call('flashcards','browse_difficult'))
  cmd('JapaneseStudyQueue',call('study_queue','start'),{desc='Start a short Japanese review'})
  cmd('JapaneseDaily',call('daily','open'))
  cmd('JapaneseMistakes',function() require('jp.daily').review(true) end)
  cmd('JapaneseCardsImport',function(o) require('jp.flashcards').import_tsv(o.args) end,{nargs='?',complete='file'})
  cmd('JapaneseCardsExport',function(o) require('jp.flashcards').export_tsv(o.args) end,{nargs='?',complete='file'})
  cmd('JapaneseStudyBackup', function(o) require('jp.study_backup_ui').export(o.args) end,
    { nargs = '?', complete = 'file', desc = 'Export Japanese study progress and flashcards' })
  cmd('JapaneseStudyRestore', function(o) require('jp.study_backup_ui').restore(o.args) end,
    { nargs = '?', complete = 'file', desc = 'Preview and restore a Japanese study backup' })
  cmd('JapaneseListening',call('listening','menu'))
  cmd('JapaneseConversation',call('conversation','start'))
  cmd('JapaneseSpeak',function(o) require('jp.listening').speak(text_arg(o)) end,{nargs='*',range=true})
  cmd('JapaneseReading',function(o) require('jp.reading').inspect(text_arg(o)) end,{nargs='*',range=true})
  cmd('JapaneseFurigana',function(o) require('jp.reading').furigana(o.args) end,{nargs='?'})
  cmd('JapaneseNextWord',function() require('jp.writing').move_word(1) end)
  cmd('JapanesePrevWord',function() require('jp.writing').move_word(-1) end)
  cmd('JapaneseStrokeOrder',function(o) require('jp.reading').stroke_order(o.args) end,{nargs='?'})
  cmd('JapaneseTeacher',function(o) require('jp.teacher').menu(text_arg(o)) end,{nargs='*',range=true})
  cmd('JapaneseTeacherCheck',call('teacher','check'))
  cmd('JapaneseCorrect',function(o) require('jp.teacher').menu(text_arg(o),true) end,{nargs='*',range=true})
  cmd('JapaneseCorrectionDiff',function(o) require('jp.teacher').diff(text_arg(o)) end,{nargs='*',range=true})
  cmd('JapaneseProgress',call('dashboard','progress'))
  cmd('JapaneseHealth',function() vim.cmd('checkhealth japanese') end)
  cmd('JapaneseIME',function()
    local message = 'Compose in Insert mode with your operating system’s Japanese input method.'
    if vim.fn.has('win32') == 1 then
      message = 'In WezTerm, press Win+Space and select Microsoft Japanese IME. Switch to あ, enter Insert mode, type nihongo, press Space for candidates, and Enter to commit 日本語.'
    end
    vim.notify(message .. '\n:JapaneseConvert explicitly converts Romaji to Kana. :JPHelp includes IME troubleshooting.')
  end)
  local maps={
    d="<cmd>JPDashboard<CR>",j="<cmd>JPToday<CR>",w="<cmd>JPWriting<CR>",
    e="<cmd>JPExercises<CR>",r="<cmd>JPRevealAnswer<CR>",v="<cmd>JPVocabulary<CR>",
    g="<cmd>JPGrammar<CR>",k="<cmd>JPKanji<CR>",l="<cmd>JPDictionary<CR>",
    a="<cmd>JPAnki<CR>",c="<cmd>JPComplete<CR>",p="<cmd>JPProgress<CR>",
    f="<cmd>JPFocus<CR>",h="<cmd>JPHelp<CR>",o="<cmd>JPSetup<CR>",
    s="<cmd>JPSearch<CR>",n="<cmd>JPFind<CR>",
  }
  -- Extra JP shortcuts; the original ones remain unchanged.
  local extras={
    ["b"]="<cmd>JPVocabLibrary<CR>", ["i"]="<cmd>JPVocabAdd<CR>",
    ["q"]="<cmd>JPVocabQuiz<CR>", ["t"]="<cmd>JPDaily<CR>",
    ["x"]="<cmd>JPKanaQuiz<CR>", ["m"]="<cmd>JPVocabMark<CR>",
    ["z"]="<cmd>JPVocabStats<CR>",
    ["1"]="<cmd>JPKanaChart<CR>", ["2"]="<cmd>JPKanjiList<CR>",
    ["3"]="<cmd>JPKanjiQuiz<CR>", ["4"]="<cmd>JPVocabDetails<CR>",
    ["R"]="<cmd>JPMarkdownToggle<CR>",
  }
  for key,rhs in pairs(extras) do maps[key]=rhs end
  for key,rhs in pairs(maps) do vim.keymap.set("n","<leader>j"..key,rhs,{desc="Japanese: "..key,silent=true}) end
  vim.keymap.set("v","<leader>jl",function()
    local dictionary = require('jp.dictionary')
    dictionary.lookup(dictionary.selected())
  end,{desc="Dictionary selected text"})
  vim.keymap.set("v","<leader>ja",function()
    require('jp.anki').prepare(require('jp.dictionary').selected())
  end,{desc="Review selected text for Anki"})
  vim.keymap.set("x","<leader>jC",function()
    require('jp.writing').convert_selection('hiragana')
  end,{desc="Convert selection to Hiragana"})
  vim.keymap.set("x","<leader>jK",function()
    require('jp.writing').convert_selection('katakana')
  end,{desc="Convert selection to Katakana"})
  vim.api.nvim_create_autocmd("VimEnter",{once=true,callback=function()
    if vim.fn.argc()==0 and #vim.api.nvim_list_uis()>0 and vim.fn.has("gui_running")==0 then
      vim.schedule(function() if vim.fn.bufname("%") == "" then require("jp.dashboard").show() end end)
    end
  end})
end
return M
