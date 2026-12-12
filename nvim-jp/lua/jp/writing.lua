local M = {}
local romaji = require('jp.romaji')
local converters = {
  hiragana = romaji.to_hiragana,
  katakana = romaji.to_katakana,
  romaji = romaji.convert,
}

local function region()
  local mode = vim.fn.mode()
  if mode == 'v' or mode == 'V' or mode == '\22' then
    return vim.fn.getpos('v'), vim.fn.getpos('.'), {type = mode}
  end
  return vim.fn.getpos("'<"), vim.fn.getpos("'>"), {type = vim.fn.visualmode() ~= '' and vim.fn.visualmode() or 'v'}
end

function M.selected()
  local start, finish, opts = region()
  if start[2] == 0 or finish[2] == 0 then return nil end
  local lines = vim.fn.getregion(start, finish, opts)
  if #lines > 0 then return table.concat(lines, '\n') end
end

local function word_kind(codepoint)
  if (codepoint >= 0x3041 and codepoint <= 0x309f)
    or (codepoint >= 0x30a1 and codepoint <= 0x30ff and codepoint ~= 0x30fb)
    or (codepoint >= 0x31f0 and codepoint <= 0x31ff)
    or (codepoint >= 0xff66 and codepoint <= 0xff9f)
    or (codepoint >= 0x3400 and codepoint <= 0x4dbf)
    or (codepoint >= 0x4e00 and codepoint <= 0x9fff)
    or (codepoint >= 0xf900 and codepoint <= 0xfaff)
    or (codepoint >= 0x20000 and codepoint <= 0x323af)
    or codepoint == 0x3005 or codepoint == 0x3006 or codepoint == 0x3007 then
    return 'japanese'
  end
  if codepoint == 39 or (codepoint >= 48 and codepoint <= 57)
    or (codepoint >= 65 and codepoint <= 90) or (codepoint >= 97 and codepoint <= 122)
    or (codepoint >= 0x100 and codepoint <= 0x17f) then
    return 'latin'
  end
end

function M.cursor_word()
  local cursor_byte = vim.api.nvim_win_get_cursor(0)[2] + 1
  local line = vim.api.nvim_get_current_line()
  local start, current_kind
  for i, character in line:gmatch('()([%z\1-\127\194-\244][\128-\191]*)') do
    local kind = word_kind(vim.fn.char2nr(character))
    if kind ~= current_kind then
      if start and cursor_byte >= start and cursor_byte < i then return line:sub(start, i - 1) end
      start, current_kind = kind and i or nil, kind
    end
  end
  if start and cursor_byte >= start and cursor_byte <= #line then return line:sub(start) end
end

function M.move_word(direction)
  local win, buf = vim.api.nvim_get_current_win(), vim.api.nvim_get_current_buf()
  local position = vim.api.nvim_win_get_cursor(win)
  local revision = vim.api.nvim_buf_get_changedtick(buf)
  local tokenizer = require('jp.tokenizer')
  tokenizer.analyze(vim.api.nvim_get_current_line(), function(tokens)
    if vim.api.nvim_get_current_win() ~= win or vim.api.nvim_win_get_buf(win) ~= buf
      or vim.api.nvim_buf_get_changedtick(buf) ~= revision
      or not vim.deep_equal(vim.api.nvim_win_get_cursor(win), position) then return end
    local destination
    for _, token in ipairs(tokens or {}) do
      if word_kind(vim.fn.char2nr(token.surface)) then
        if direction > 0 and token.start_byte > position[2] then
          destination = token.start_byte
          break
        elseif direction < 0 and token.start_byte < position[2] then
          destination = token.start_byte
        end
      end
    end
    if destination then vim.api.nvim_win_set_cursor(win, { position[1], destination }) end
  end)
end

local function replace(buf, start, finish, converter)
  local first_row, first_col = start[1], start[2]
  local last_row, last_col = finish[1], finish[2]
  local original = vim.api.nvim_buf_get_text(buf, first_row, first_col, last_row, last_col, {})
  local converted = {}
  local changed = false
  for index, line in ipairs(original) do
    converted[index] = converter(line)
    changed = changed or converted[index] ~= line
  end
  if changed then
    vim.api.nvim_buf_set_text(buf, first_row, first_col, last_row, last_col, converted)
  end
  return changed
end

-- Count bytes after the final character, even when its mark uses a byte
-- column at the start or inside a multibyte character.
local function end_byte(line, col)
  if col <= 0 then return 0 end
  if col > #line then return #line end
  return col + vim.str_utf_end(line, col)
end

function M.convert_selection(script)
  local converter = assert(converters[script], 'Unknown writing script: ' .. tostring(script))
  local start, finish, opts = region()
  if start[2] == 0 or finish[2] == 0 then return end
  local buffer = vim.api.nvim_get_current_buf()
  opts.eol = true
  local segments = vim.fn.getregionpos(start, finish, opts)
  if #segments == 0 then return end
  local function byte_range(pair)
    local first, last = pair[1], pair[2]
    local row = first[2] - 1
    local line = vim.api.nvim_buf_get_lines(buffer, row, row + 1, true)[1]
    local first_byte = math.max(0, math.min(first[3] - 1, #line))
    local last_byte = end_byte(line, last[3])
    if opts.type == 'V' then return {row, 0}, {row, #line} end
    if first[4] > 0 then first_byte = end_byte(line, first[3]) end
    if last[4] > 0 then last_byte = math.max(0, math.min(last[3] - 1, #line)) end
    return {row, first_byte}, {row, math.max(first_byte, last_byte)}
  end
  local first = byte_range(segments[1])
  local _, last = byte_range(segments[#segments])
  if opts.type ~= '\22' then
    -- Leave Visual mode synchronously so its marks don't move with the edit.
    if vim.fn.mode():match('^[vV]') then vim.cmd('normal! \27') end
    return replace(buffer, first, last, converter)
  end
  if vim.fn.mode() == '\22' then vim.cmd('normal! \27') end
  local changed = false
  for _, segment in ipairs(segments) do
    local from, to = byte_range(segment)
    local text = vim.api.nvim_buf_get_text(buffer, from[1], from[2], to[1], to[2], {})[1]
    if text ~= converter(text) then
      if changed then vim.cmd('undojoin') end
      changed = replace(buffer, from, to, converter) or changed
    end
  end
  return changed
end

function M.convert(script, opts)
  local converter = assert(converters[script], 'Unknown writing script: ' .. tostring(script))
  opts = opts or {}
  if opts.args and opts.args ~= '' then
    return vim.notify(converter(opts.args), vim.log.levels.INFO, {title = 'Japanese Writing'})
  end
  if opts.range == 0 or not opts.line1 or not opts.line2 then
    return vim.ui.input({prompt = 'Text for ' .. script .. ': '}, function(text)
      if text and text ~= '' then
        vim.notify(converter(text), vim.log.levels.INFO, {title = 'Japanese Writing'})
      end
    end)
  end
  local buffer = vim.api.nvim_get_current_buf()
  local last = vim.api.nvim_buf_get_lines(buffer, opts.line2 - 1, opts.line2, true)[1]
  return replace(buffer, {opts.line1 - 1, 0}, {opts.line2 - 1, #last}, converter)
end

return M
