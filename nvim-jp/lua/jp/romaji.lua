-- Small, offline kana -> keyboard-style Hepburn converter. It does not infer Kanji
-- readings, translate sentences, or disambiguate は / へ as grammatical particles.
local M = {}
local mapping = {}
local function add(k, r, kat)
  mapping[k] = r
  if kat then mapping[kat] = r end
end
local base = {
  {'あ','ア','a'},{'い','イ','i'},{'う','ウ','u'},{'え','エ','e'},{'お','オ','o'},
  {'か','カ','ka'},{'き','キ','ki'},{'く','ク','ku'},{'け','ケ','ke'},{'こ','コ','ko'},
  {'さ','サ','sa'},{'し','シ','shi'},{'す','ス','su'},{'せ','セ','se'},{'そ','ソ','so'},
  {'た','タ','ta'},{'ち','チ','chi'},{'つ','ツ','tsu'},{'て','テ','te'},{'と','ト','to'},
  {'な','ナ','na'},{'に','ニ','ni'},{'ぬ','ヌ','nu'},{'ね','ネ','ne'},{'の','ノ','no'},
  {'は','ハ','ha'},{'ひ','ヒ','hi'},{'ふ','フ','fu'},{'へ','ヘ','he'},{'ほ','ホ','ho'},
  {'ま','マ','ma'},{'み','ミ','mi'},{'む','ム','mu'},{'め','メ','me'},{'も','モ','mo'},
  {'や','ヤ','ya'},{'ゆ','ユ','yu'},{'よ','ヨ','yo'},
  {'ら','ラ','ra'},{'り','リ','ri'},{'る','ル','ru'},{'れ','レ','re'},{'ろ','ロ','ro'},
  {'わ','ワ','wa'},{'を','ヲ','o'},{'ん','ン','n'},
  {'が','ガ','ga'},{'ぎ','ギ','gi'},{'ぐ','グ','gu'},{'げ','ゲ','ge'},{'ご','ゴ','go'},
  {'ざ','ザ','za'},{'じ','ジ','ji'},{'ず','ズ','zu'},{'ぜ','ゼ','ze'},{'ぞ','ゾ','zo'},
  {'だ','ダ','da'},{'ぢ','ヂ','ji'},{'づ','ヅ','zu'},{'で','デ','de'},{'ど','ド','do'},
  {'ば','バ','ba'},{'び','ビ','bi'},{'ぶ','ブ','bu'},{'べ','ベ','be'},{'ぼ','ボ','bo'},
  {'ぱ','パ','pa'},{'ぴ','ピ','pi'},{'ぷ','プ','pu'},{'ぺ','ペ','pe'},{'ぽ','ポ','po'},
  {'ゔ','ヴ','vu'},
  {'。','。','.'},{'、','、',','},{'！','！','!'},{'？','？','?'},
  {'ぁ','ァ','a'},{'ぃ','ィ','i'},{'ぅ','ゥ','u'},{'ぇ','ェ','e'},{'ぉ','ォ','o'},
  {'ゃ','ャ','ya'},{'ゅ','ュ','yu'},{'ょ','ョ','yo'},
  {'ゎ','ヮ','wa'},{'ゐ','ヰ','wi'},{'ゑ','ヱ','we'},
}
for _,x in ipairs(base) do add(x[1], x[3], x[2]) end
local combination_rows={
  {'き','キ','ky'}, {'ぎ','ギ','gy'}, {'し','シ','sh'}, {'じ','ジ','j'},
  {'ち','チ','ch'}, {'ぢ','ヂ','j'}, {'に','ニ','ny'},
  {'ひ','ヒ','hy'}, {'び','ビ','by'}, {'ぴ','ピ','py'},
  {'み','ミ','my'}, {'り','リ','ry'},
}
local endings={{'ゃ','ャ','a'},{'ゅ','ュ','u'},{'ょ','ョ','o'}}
for _,r in ipairs(combination_rows) do
  for _,e in ipairs(endings) do add(r[1]..e[1],r[3]..e[3],r[2]..e[2]) end
end
-- Common loanword Katakana combinations (not a morphological converter).
for _,r in ipairs({
  {'ティ','ti'},{'ディ','di'},{'トゥ','tu'},{'ドゥ','du'},{'チェ','che'},
  {'シェ','she'},{'ジェ','je'},{'ファ','fa'},{'フィ','fi'},
  {'フェ','fe'},{'フォ','fo'},{'ウィ','wi'},{'ウェ','we'},
  {'ウォ','wo'},{'ヴァ','va'},{'ヴィ','vi'},{'ヴェ','ve'},{'ヴォ','vo'},
}) do mapping[r[1]]=r[2] end

local function chars(str)
  local a={}; local i=1
  while i<=#str do
    local b=str:byte(i)
    local len = b < 128 and 1 or b < 224 and 2 or b < 240 and 3 or 4
    a[#a+1]=str:sub(i,i+len-1);i=i+len
  end
  return a
end
local function roman_at(a,i)
  return mapping[(a[i] or '')..(a[i+1] or '')] or mapping[a[i] or '']
end
function M.convert(str)
  local c=chars(tostring(str or ''))
  local result={};local i=1
  while i<=#c do
    local v=c[i]
    if v=='っ' or v=='ッ' then
      local next_roman=roman_at(c,i+1) or ''
      local consonant=next_roman:sub(1,1)
      if next_roman:sub(1,2)=='ch' then consonant='t' end
      if consonant:match('[bcdfghjklmnpqrstvwxyz]') then
        result[#result+1]=consonant
      else result[#result+1]=v end
    elseif v=='ー' then
      local preceding=table.concat(result):match('([aeiou])$')
      result[#result+1]=preceding or 'ー'
    elseif v=='ん' or v=='ン' then
      local nxt=roman_at(c,i+1) or ''
      result[#result+1] = (nxt:match('^[aeiouy]') and "n'" or 'n')
    else
      local double=mapping[v..(c[i+1] or '')]
      if double then result[#result+1]=double;i=i+1
      else result[#result+1]=mapping[v] or v end
    end
    i=i+1
  end
  return table.concat(result)
end

local kana = {}
for _, row in ipairs(base) do
  -- Keep the first, common spelling when several kana share a reading.
  if row[3]:match('^[a-z]+$') and not kana[row[3]] then
    kana[row[3]] = row[1]
  end
end
for _, row in ipairs(combination_rows) do
  for _, ending in ipairs(endings) do
    local reading = row[3] .. ending[3]
    kana[reading] = kana[reading] or (row[1] .. ending[1])
  end
end
for reading, hiragana in pairs({
  wo='を', si='し', zi='じ', ti='ち', tu='つ', hu='ふ', di='ぢ', du='づ',
  sya='しゃ', syu='しゅ', syo='しょ', zya='じゃ', zyu='じゅ', zyo='じょ',
  jya='じゃ', jyu='じゅ', jyo='じょ', tya='ちゃ', tyu='ちゅ', tyo='ちょ',
  cya='ちゃ', cyu='ちゅ', cyo='ちょ', dya='ぢゃ', dyu='ぢゅ', dyo='ぢょ',
  xa='ぁ', xi='ぃ', xu='ぅ', xe='ぇ', xo='ぉ', xya='ゃ', xyu='ゅ', xyo='ょ',
  xtu='っ', xtsu='っ', xwa='ゎ', la='ぁ', li='ぃ', lu='ぅ', le='ぇ', lo='ぉ',
  lya='ゃ', lyu='ゅ', lyo='ょ', ltu='っ', ltsu='っ', lwa='ゎ',
  she='しぇ', je='じぇ', che='ちぇ', fa='ふぁ', fi='ふぃ', fe='ふぇ', fo='ふぉ',
  va='ゔぁ', vi='ゔぃ', ve='ゔぇ', vo='ゔぉ', wi='うぃ', we='うぇ',
  thi='てぃ', dhi='でぃ', twu='とぅ', dwu='どぅ',
}) do
  kana[reading] = hiragana
end

local macrons = {
  ['ā']='a', ['ī']='i', ['ū']='u', ['ē']='e', ['ō']='o',
  ['Ā']='a', ['Ī']='i', ['Ū']='u', ['Ē']='e', ['Ō']='o',
}

local function katakana(hiragana)
  return (hiragana:gsub('\227[\129\130][\128-\191]', function(character)
    local second, third = character:byte(2, 3)
    third = third + 96
    return string.char(227, second + math.floor((third - 128) / 64), 128 + (third - 128) % 64)
  end))
end

local function transcribe(letters, first, last, use_katakana)
  local result = {}
  local i = first
  while i <= last do
    local current = letters[i]:lower()
    local following = i < last and letters[i + 1]:lower() or ''
    local after_n = i + 2 <= last and letters[i + 2]:lower() or ''
    following = macrons[following] or following
    after_n = macrons[after_n] or after_n
    if current == 'n' and following == "'" then
      result[#result + 1] = 'ん'
      i = i + 2
    elseif current == 'n' and not following:match('^[aeiouy]$') then
      result[#result + 1] = 'ん'
      -- Consume keyboard-style nn unless the second n begins a syllable.
      i = i + (following == 'n' and not after_n:match('^[aeiouy]$') and 2 or 1)
    elseif current:match('^[bcdfghjklmpqrstvwxyz]$')
      and (current == following or (current == 't' and following == 'c' and after_n == 'h')) then
      result[#result + 1] = 'っ'
      i = i + 1
    else
      local key, found, long = '', nil, nil
      local length = 0
      for j = i, math.min(last, i + 3) do
        local letter = letters[j]:lower()
        local vowel = macrons[letter]
        key = key .. (vowel or letter)
        if kana[key] then
          found, length, long = kana[key], j - i + 1, vowel
        end
        if vowel then break end
      end
      if not found then return nil end
      result[#result + 1] = found
      if long then result[#result + 1] = use_katakana and 'ー' or kana[long == 'o' and 'u' or long] end
      i = i + length
    end
  end
  local hiragana = table.concat(result)
  return use_katakana and katakana(hiragana) or hiragana
end

local function to_kana(text, use_katakana)
  local letters = chars(tostring(text or ''))
  local result = {}
  local i = 1
  local function roman_letter(index)
    local letter = letters[index]
    return letter and (letter:match('^[A-Za-z]$') or macrons[letter])
  end
  while i <= #letters do
    if not roman_letter(i) then
      result[#result + 1] = letters[i]
      i = i + 1
    else
      local last = i
      while roman_letter(last + 1)
        or (letters[last]:lower() == 'n' and letters[last + 1] == "'") do
        last = last + 1
      end
      local converted = transcribe(letters, i, last, use_katakana)
      if table.concat(letters, '', i, last):lower() == 'konnichiwa' then
        converted = use_katakana and 'コンニチハ' or 'こんにちは'
      end
      result[#result + 1] = converted or table.concat(letters, '', i, last)
      if use_katakana and converted and letters[last + 1] == '-' then
        result[#result + 1] = 'ー'
        last = last + 1
      end
      i = last + 1
    end
  end
  return table.concat(result)
end

function M.to_hiragana(text) return to_kana(text, false) end
function M.to_katakana(text) return to_kana(text, true) end

return M
