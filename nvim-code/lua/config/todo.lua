local M = {}
local store = require("config.todo_store")
local paths = require("config.workspace_store")
local states = { "todo", "doing", "done" }

local function notify(message) vim.notify(tostring(message), vim.log.levels.WARN, { title = "TODO" }) end
local function scope_for(root) return "project:" .. paths.key(root) end
local function title_prompt(prompt, default, cb)
  vim.ui.input({ prompt = prompt, default = default }, function(value)
    if not value then return end
    value = vim.trim(value)
    if value == "" or value:find("[\r\n]") then notify("Enter a single-line name."); return end
    cb(value)
  end)
end

local function current_dir()
  local buf = vim.api.nvim_get_current_buf()
  local name = vim.api.nvim_buf_get_name(buf)
  if vim.bo[buf].buftype == "" and name ~= "" then
    return paths.normalize(vim.fs.dirname(name)) or paths.normalize(vim.fn.getcwd())
  end
  return paths.normalize(vim.fn.getcwd())
end

local function matches(root, dir)
  root, dir = paths.key(root):gsub("/$", ""), paths.key(dir)
  return dir == root or dir:sub(1, #root + 1) == root .. "/"
end

function M.current()
  local dir = current_dir()
  if not dir then notify("Current project folder is not available."); return end
  local boards, err = store.list()
  if err then notify(err); return end
  local best
  for _, board in ipairs(boards) do
    if matches(board.root, dir) and (not best or #board.root > #best.root) then best = board end
  end
  if best then M.open(best.scope, best.name) else M.boards() end
end

function M.create()
  local root = current_dir()
  if not root then notify("Current project folder is not available."); return end
  -- Prefer the detected project root when invoked from a nested source file.
  root = paths.normalize(require("config.project").root()) or root
  local scope = scope_for(root)
  local record, token, err = store.load(scope)
  if not record then notify(err); return end
  if record.name then notify("A board already exists for this project. Use :ToDo to open it."); return end
  title_prompt("Project name: ", vim.fs.basename(root), function(name)
    record.name, record.root = name, root
    local ok, save_err = store.save(scope, record, token)
    if not ok then notify(save_err); return end
    M.open(scope, name)
  end)
end

function M.boards()
  local boards, err = store.list()
  if err then notify(err); return end
  local items = { { name = "Create board for current project", create = true } }
  for _, board in ipairs(boards) do items[#items + 1] = board end
  vim.ui.select(items, { prompt = "TODO boards · " .. store.directory(), format_item = function(item)
    return item.create and item.name or (item.name .. "  —  " .. item.root)
  end }, function(item)
    if not item then return end
    if item.create then M.create() else M.open(item.scope, item.name) end
  end)
end

function M.open(scope, name)
  local record, _, err = store.load(scope)
  if not record then notify(err); return end
  local view = require("config.todo_view")
  local config = view.window_config(name)
  if config.width < 48 or config.height < 8 then
    notify("Enlarge the terminal to open the Kanban board.")
    return
  end

  local api = vim.api
  view.highlights()
  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  local win = api.nvim_open_win(buf, true, config)
  vim.wo[win].wrap = false
  view.style(win)

  local columns, spans
  local row, col = 1, 1
  local function selected() return columns[col][row] end

  local function focus(next_row, next_col)
    col = next_col
    row = math.max(1, math.min(next_row, #columns[col]))
    local line = row * 3
    api.nvim_win_set_cursor(win, { line, spans[line][col][1] })
    view.select(buf, spans, row, col)
  end

  local function redraw(data, selected_id)
    if not api.nvim_win_is_valid(win) then return end
    columns = { {}, {}, {} }
    local target_row, target_col = row, col
    for _, task in ipairs(data.tasks) do
      local status = task.status or (task.done and "done" or "todo")
      local index = status == "done" and 3 or (status == "doing" and 2 or 1)
      table.insert(columns[index], task)
      if task.id == selected_id then target_row, target_col = #columns[index], index end
    end
    spans = view.render(buf, columns, config.width)
    focus(target_row, target_col)
  end
  local function update(id, fn)
    local data, token, e = store.load(scope)
    if not data then notify(e); return end
    for i, task in ipairs(data.tasks) do
      if task.id == id then
        if fn(task, data.tasks, i) ~= false then
          local ok, save_err = store.save(scope, data, token)
          if not ok then notify(save_err); return end
        end
        record = data
        redraw(record, id)
        return task
      end
    end
    notify("Task no longer exists.")
    record = data
    redraw(record)
  end
  local function map(key, fn) vim.keymap.set("n", key, fn, { buffer = buf, nowait = true, silent = true }) end
  local function close()
    if api.nvim_win_is_valid(win) then api.nvim_win_close(win, true) end
  end
  map("q", close)
  map("<Esc>", close)
  map("a", function() title_prompt("New task: ", "", function(title)
    local data, token, e = store.load(scope)
    if not data then notify(e); return end
    local id = vim.fn.sha256(title .. tostring(vim.uv.hrtime()) .. tostring(math.random()))
    data.tasks[#data.tasks + 1] = { id = id,
      title = title, done = false, status = "todo", priority = "normal", created = os.time() }
    local ok, save_err = store.save(scope, data, token)
    if not ok then notify(save_err); return end
    record = data
    redraw(record, id)
  end) end)
  local function move(delta)
    local task = selected()
    if not task then return end
    local target = math.max(1, math.min(3, col + delta))
    update(task.id, function(item) item.status = states[target]; item.done = target == 3 end)
  end
  map("h", function() move(-1) end)
  map("l", function() move(1) end)
  local function change_column(delta)
    focus(row, ((col - 1 + delta) % 3) + 1)
  end
  map("<Tab>", function() change_column(1) end)
  map("<S-Tab>", function() change_column(-1) end)
  map("j", function() focus(row + vim.v.count1, col) end)
  map("k", function() focus(row - vim.v.count1, col) end)
  map("<Down>", function() focus(row + vim.v.count1, col) end)
  map("<Up>", function() focus(row - vim.v.count1, col) end)
  map("<CR>", function()
    local task = selected()
    if task then
      require("config.todo_detail").open(task, function(action) return update(task.id, action) end, title_prompt)
    end
  end)
  local function delete_card(task)
    vim.ui.select({ "Cancel", "Delete task" }, { prompt = "Delete " .. task.title .. " and its checklist?" }, function(answer)
      if answer == "Delete task" then
        update(task.id, function(_, list, index) table.remove(list, index) end)
      end
    end)
  end
  map("<Del>", function()
    local task = selected()
    if task then delete_card(task) end
  end)
  map("m", function()
    local task = selected()
    if not task then return end
    vim.ui.select({ "Move to To do", "Move to In progress", "Move to Done", "Edit title", "Set priority", "Delete", "Cancel" }, { prompt = task.title }, function(choice)
      local dest = ({ ["Move to To do"] = "todo", ["Move to In progress"] = "doing", ["Move to Done"] = "done" })[choice]
      if dest then update(task.id, function(item) item.status = dest; item.done = dest == "done" end)
      elseif choice == "Edit title" then title_prompt("Task title: ", task.title, function(value) update(task.id, function(item) item.title = value end) end)
      elseif choice == "Set priority" then vim.ui.select({ "high", "normal", "low" }, { prompt = "Priority" }, function(value) if value then update(task.id, function(item) item.priority = value end) end end)
      elseif choice == "Delete" then delete_card(task) end
    end)
  end)
  redraw(record)
  api.nvim_create_autocmd("CursorMoved", {
    buffer = buf,
    callback = function()
      local cursor = api.nvim_win_get_cursor(win)
      local ranges = spans[cursor[1]]
      if not ranges then return end
      for index, range in ipairs(ranges) do
        if cursor[2] >= range[1] and cursor[2] < range[2] then
          local next_row = math.floor(cursor[1] / 3)
          if next_row ~= row or index ~= col then focus(next_row, index) end
          return
        end
      end
    end,
  })
  local resize = api.nvim_create_autocmd("VimResized", {
    callback = function()
      if not api.nvim_win_is_valid(win) then return end
      local next_config = view.window_config(name)
      if next_config.width < 48 or next_config.height < 8 then return end
      config = next_config
      api.nvim_win_set_config(win, config)
      local task = selected()
      redraw(record, task and task.id)
    end,
  })
  api.nvim_create_autocmd("BufWipeout", {
    buffer = buf, once = true,
    callback = function() api.nvim_del_autocmd(resize) end,
  })
end

function M.setup()
  vim.api.nvim_create_user_command("ToDo", M.current, { desc = "Open current project TODO board" })
  vim.api.nvim_create_user_command("TodoList", M.current, { desc = "Open current project TODO board" })
  vim.api.nvim_create_user_command("TodoBoards", M.boards, { desc = "Browse TODO boards" })
  vim.api.nvim_create_user_command("CTodo", M.create, { desc = "Create project TODO board" })
  vim.cmd([[cnoreabbrev <expr> Todo getcmdtype() == ':' && getcmdline() ==# 'C-Todo' ? "\<C-U>CTodo" : 'Todo']])
  vim.cmd([[cnoreabbrev <expr> todo getcmdtype() == ':' && getcmdline() ==# 'todo' ? 'ToDo' : 'todo']])
  vim.keymap.set("n", "<leader>td", M.current, { desc = "Project TODO board" })
end

return M
