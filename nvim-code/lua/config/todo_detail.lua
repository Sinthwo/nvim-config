local M = {}
local api = vim.api
local view = require("config.todo_view")
local steps = require("config.todo_steps")
local websites = require("config.todo_links")
local ns = api.nvim_create_namespace("TodoChecklist")

function M.open(task, update, prompt_title)
  local config = view.window_config("Checklist", true)
  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  local win = api.nvim_open_win(buf, true, config)
  view.style(win)
  vim.wo[win].wrap = true
  vim.wo[win].linebreak = true
  vim.wo[win].cursorline = true

  local items, links
  local first_step = 4

  local function render(card, focus_id, fallback)
    if not api.nvim_win_is_valid(win) then return end
    items = card.steps or {}
    links = card.links or {}
    local done = steps.progress(items)
    local today = os.date("%Y-%m-%d")
    local summary = ("%d/%d steps done · %s priority · %d websites [w]"):format(done, #items, card.priority, #links)
    local lines = { card.title, summary, "" }
    local colors = { [1] = "TodoBoardTitle", [2] = "TodoBoardHint" }
    local focus = math.max(1, math.min(fallback or 1, #items))
    for index, step in ipairs(items) do
      local overdue = step.date and step.date < today and not step.done
      local date = step.date and ("  " .. step.date .. (overdue and " overdue" or "")) or ""
      lines[#lines + 1] = ("%02d %s%s  %s"):format(index, step.done and "[x]" or "[ ]", date, step.title)
      if step.done or overdue then
        colors[#lines] = overdue and "TodoBoardOverdue" or "TodoBoardMuted"
      end
      if step.id == focus_id then focus = index end
    end
    if #items == 0 then
      lines[#lines + 1] = "No steps yet. Press a to add one."
      colors[#lines] = "TodoBoardHint"
    end

    vim.bo[buf].modifiable = true
    api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].modifiable = false
    vim.bo[buf].modified = false
    api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    for line, group in pairs(colors) do
      api.nvim_buf_set_extmark(buf, ns, line - 1, 0, { end_col = #lines[line], hl_group = group })
    end
    api.nvim_win_set_cursor(win, { first_step + focus - 1, 0 })
  end

  local function change(step_id, action)
    local fallback = api.nvim_win_is_valid(win) and api.nvim_win_get_cursor(win)[1] - first_step + 1
    local data = update(function(card)
      if not card.steps then card.steps = {} end
      if not step_id then return action(card.steps) end
      for index, step in ipairs(card.steps) do
        if step.id == step_id then return action(card.steps, index) end
      end
      vim.notify("That checklist step was removed.", vim.log.levels.WARN, { title = "TODO" })
      return false
    end)
    if data then render(data, step_id, fallback) end
  end

  local function selected()
    return items[api.nvim_win_get_cursor(win)[1] - first_step + 1]
  end

  local function edit_date(step)
    vim.ui.input({ prompt = "Target date (YYYY-MM-DD, blank to clear) ", default = step.date or "" }, function(value)
      if value == nil then return end
      local date = vim.trim(value)
      if date ~= "" and not steps.valid_date(date) then
        vim.notify("Enter a valid date in YYYY-MM-DD format.", vim.log.levels.WARN, { title = "TODO" })
        return
      end
      change(step.id, function(list, index) list[index].date = date ~= "" and date or nil end)
    end)
  end

  local function delete_step(step)
    vim.ui.select({ "Cancel", "Delete step" }, { prompt = "Delete " .. step.title .. "?" }, function(answer)
      if answer == "Delete step" then
        change(step.id, function(list, index) table.remove(list, index) end)
      end
    end)
  end

  local function map(key, action)
    vim.keymap.set("n", key, action, { buffer = buf, nowait = true, silent = true })
  end
  local function close() api.nvim_win_close(win, true) end
  map("q", close)
  map("<Esc>", close)
  map("a", function()
    prompt_title("New step ", "", function(title)
      local id = vim.fn.sha256(title .. tostring(vim.uv.hrtime()) .. tostring(vim.fn.getpid()))
      local data = update(function(card)
        if not card.steps then card.steps = {} end
        table.insert(card.steps, { id = id, title = title, done = false })
      end)
      if data then render(data, id) end
    end)
  end)
  map("<Space>", function()
    local step = selected()
    if step then
      change(step.id, function(list, index) list[index].done = not list[index].done end)
    end
  end)
  map("d", function()
    local step = selected()
    if step then edit_date(step) end
  end)
  map("<Del>", function()
    local step = selected()
    if step then delete_step(step) end
  end)
  map("w", function()
    local step = selected()
    websites.pick(links, function(action)
      local data = update(function(card)
        if not card.links then card.links = {} end
        return action(card.links)
      end)
      if data then render(data, step and step.id) end
    end, prompt_title)
  end)
  map("<CR>", function()
    local step = selected()
    if not step then return end
    vim.ui.select({ "Edit title", "Set or clear date", "Move up", "Move down", "Delete step" },
      { prompt = step.title }, function(choice)
        if choice == "Edit title" then
          prompt_title("Step title ", step.title, function(title)
            change(step.id, function(list, index) list[index].title = title end)
          end)
        elseif choice == "Set or clear date" then
          edit_date(step)
        elseif choice == "Move up" or choice == "Move down" then
          local delta = choice == "Move up" and -1 or 1
          change(step.id, function(list, index)
            local target = index + delta
            if not list[target] then return false end
            list[index], list[target] = list[target], list[index]
          end)
        elseif choice == "Delete step" then
          delete_step(step)
        end
      end)
  end)

  render(task)
  local resize = api.nvim_create_autocmd("VimResized", {
    callback = function()
      if not api.nvim_win_is_valid(win) then return end
      local resized = view.window_config("Checklist", true)
      if resized.width >= 30 and resized.height >= 6 then api.nvim_win_set_config(win, resized) end
    end,
  })
  api.nvim_create_autocmd("BufWipeout", {
    buffer = buf, once = true,
    callback = function() api.nvim_del_autocmd(resize) end,
  })
end

return M
