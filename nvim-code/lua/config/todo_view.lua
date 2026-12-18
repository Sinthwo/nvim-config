local M = {}
local api = vim.api
local cards_ns = api.nvim_create_namespace("TodoBoardCards")
local selection_ns = api.nvim_create_namespace("TodoBoardSelection")

local headers = { "TO DO", "IN PROGRESS", "DONE" }
local accents = { "#9bb3ff", "#ffc777", "#8de0b5" }
local heading_bg = { "#27365a", "#44351e", "#1c3e36" }
local priorities = { high = "High priority", normal = "Normal priority", low = "Low priority" }

function M.highlights()
  local groups = {
    TodoBoardSurface = { bg = "#131722", fg = "#e2e7f3" },
    TodoBoardBorder = { bg = "#131722", fg = "#505d7d" },
    TodoBoardTitle = { bg = "#131722", fg = "#e2e7f3", bold = true },
    TodoBoardHint = { bg = "#131722", fg = "#aab5ce" },
    TodoBoardCard = { bg = "#202638", fg = "#e2e7f3" },
    TodoBoardMuted = { fg = "#aab5ce" },
    TodoBoardHigh = { fg = "#ffadad", bold = true },
    TodoBoardSelected = { bg = "#3b4b70", bold = true },
  }
  for index, accent in ipairs(accents) do
    groups["TodoBoardHeading" .. index] = { bg = heading_bg[index], fg = accent, bold = true }
    groups["TodoBoardAccent" .. index] = { fg = accent }
  end
  for name, attrs in pairs(groups) do
    api.nvim_set_hl(0, name, attrs)
  end
end

local function clip(text, width)
  text = text:gsub("%c", " ")
  if vim.fn.strdisplaywidth(text) <= width then return text end
  if width <= 0 then return "" end
  local length = width - 1
  local prefix = vim.fn.strcharpart(text, 0, length, true)
  while vim.fn.strdisplaywidth(prefix) >= width and length > 0 do
    length = length - 1
    prefix = vim.fn.strcharpart(text, 0, length, true)
  end
  return prefix .. "~"
end

local function pad(text, width)
  text = clip(text, width)
  return text .. string.rep(" ", width - vim.fn.strdisplaywidth(text))
end

function M.window_config(name)
  local width = math.min(128, vim.o.columns - 4)
  local height = math.min(30, vim.o.lines - 4)
  local hint = width >= 57 and " a Add   Tab Column   h/l Move   Enter Actions   q Close "
    or " a Add   Tab Col   h/l Move   q Close "
  return {
    relative = "editor", style = "minimal", border = "rounded",
    width = width, height = height,
    row = math.floor((vim.o.lines - height) / 2) - 1,
    col = math.floor((vim.o.columns - width) / 2),
    title = clip(" TODO / " .. name .. " ", width), title_pos = "center",
    footer = clip(hint, width), footer_pos = "center",
  }
end

function M.render(buf, columns, width)
  local cell = math.floor((width - 6) / 3)
  local lines, marks, card_lines = {}, {}, {}
  local function row()
    local line = " "
    local spans = {}
    local function column(text, group)
      if #spans > 0 then line = line .. "  " end
      local start = #line
      line = line .. pad(text, cell)
      spans[#spans + 1] = { start, #line }
      if group then marks[#marks + 1] = { #lines, start, #line, group, 100 } end
      return start, #line
    end
    local function finish()
      lines[#lines + 1] = line
      return spans
    end
    return column, finish
  end

  local column, finish = row()
  for index, header in ipairs(headers) do
    local count = tostring(#columns[index])
    local label_width = cell - #count - 3
    column(" " .. pad(header, math.max(0, label_width)) .. " " .. count, "TodoBoardHeading" .. index)
  end
  finish()
  lines[#lines + 1] = ""

  local rows = math.max(#columns[1], #columns[2], #columns[3], 1)
  for index = 1, rows do
    local first_line = #lines + 1
    for offset = 0, 1 do
      column, finish = row()
      for col, tasks in ipairs(columns) do
        local task = tasks[index]
        if task then
          local label = offset == 0 and ("| " .. task.title) or ("| " .. priorities[task.priority])
          local start, stop = column(label, "TodoBoardCard")
          marks[#marks + 1] = { #lines, start, start + 1, "TodoBoardAccent" .. col, 110 }
          if offset == 1 and stop > start + 2 then
            local group = task.priority == "high" and "TodoBoardHigh" or "TodoBoardMuted"
            marks[#marks + 1] = { #lines, start + 2, stop, group, 110 }
          end
        else
          local empty = index == 1 and offset == 0 and #tasks == 0
          column(empty and "  No cards" or "", empty and "TodoBoardMuted" or nil)
        end
      end
      card_lines[first_line + offset] = finish()
    end
    if index < rows then lines[#lines + 1] = "" end
  end

  vim.bo[buf].modifiable = true
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.bo[buf].modified = false
  api.nvim_buf_clear_namespace(buf, cards_ns, 0, -1)
  for _, mark in ipairs(marks) do
    api.nvim_buf_set_extmark(buf, cards_ns, mark[1], mark[2], {
      end_col = mark[3], hl_group = mark[4], priority = mark[5],
    })
  end
  return card_lines
end

function M.select(buf, spans, row, col)
  api.nvim_buf_clear_namespace(buf, selection_ns, 0, -1)
  local line = row * 3
  for offset = 0, 1 do
    local span = spans[line + offset][col]
    api.nvim_buf_set_extmark(buf, selection_ns, line + offset - 1, span[1], {
      end_col = span[2], hl_group = "TodoBoardSelected", priority = 105,
    })
  end
end

return M
