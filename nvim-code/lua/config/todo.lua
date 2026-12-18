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
  local width = math.min(120, vim.o.columns - 4)
  local height = math.min(28, vim.o.lines - 4)
  if width < 48 or height < 8 then notify("Enlarge the terminal to open the Kanban board."); return end
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  local win = vim.api.nvim_open_win(buf, true, { relative = "editor", style = "minimal", border = "rounded",
    width = width, height = height, row = math.floor((vim.o.lines - height) / 2) - 1,
    col = math.floor((vim.o.columns - width) / 2), title = " TODO · " .. name .. " ", title_pos = "center" })
  local cell = math.floor((width - 4) / 3)
  local columns = {}
  local function pad(text)
    local out = ""
    for _, ch in ipairs(vim.fn.split(text, '\\zs')) do
      if vim.fn.strdisplaywidth(out .. ch) > cell - 1 then break end
      out = out .. ch
    end
    return out .. string.rep(" ", math.max(0, cell - vim.fn.strdisplaywidth(out)))
  end
  local function redraw()
    if not vim.api.nvim_win_is_valid(win) then return end
    local updated, _, load_err = store.load(scope)
    if not updated then notify(load_err); return end
    record = updated
    columns = { {}, {}, {} }
    for _, task in ipairs(record.tasks) do
      local status = task.status or (task.done and "done" or "todo")
      for i, state in ipairs(states) do if status == state then table.insert(columns[i], task) end end
    end
    local lines = { pad("TO DO") .. "│" .. pad("IN PROGRESS") .. "│" .. pad("DONE"), string.rep("─", width - 2) }
    local count = math.max(#columns[1], #columns[2], #columns[3], 1)
    for row = 1, count do
      local cells = {}
      for col = 1, 3 do
        local task = columns[col][row]
        cells[col] = pad(task and ((task.priority == "high" and "! " or "• ") .. task.title) or "")
      end
      lines[#lines + 1] = table.concat(cells, "│")
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "a add · Tab column · Enter actions · h/l move · q close"
    vim.bo[buf].modifiable = true
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].modifiable = false
    vim.bo[buf].modified = false
  end
  local function selected()
    local pos = vim.api.nvim_win_get_cursor(win)
    local line = vim.api.nvim_buf_get_lines(buf, pos[1] - 1, pos[1], false)[1] or ""
    local screen_col = vim.fn.strdisplaywidth(line:sub(1, pos[2]))
    local col = math.min(3, math.floor(screen_col / (cell + 1)) + 1)
    return columns[col] and columns[col][pos[1] - 2], col
  end
  local function update(id, fn)
    local data, token, e = store.load(scope)
    if not data then notify(e); return end
    for i, task in ipairs(data.tasks) do
      if task.id == id then
        fn(task, data.tasks, i)
        local ok, save_err = store.save(scope, data, token)
        if not ok then notify(save_err) end
        redraw(); return
      end
    end
    notify("Task no longer exists."); redraw()
  end
  local function map(key, fn) vim.keymap.set("n", key, fn, { buffer = buf, silent = true }) end
  map("q", function() if vim.api.nvim_win_is_valid(win) then vim.api.nvim_win_close(win, true) end end)
  map("a", function() title_prompt("New task: ", "", function(title)
    local data, token, e = store.load(scope)
    if not data then notify(e); return end
    data.tasks[#data.tasks + 1] = { id = vim.fn.sha256(title .. tostring(vim.uv.hrtime()) .. tostring(math.random())),
      title = title, done = false, status = "todo", priority = "normal", created = os.time() }
    local ok, save_err = store.save(scope, data, token)
    if not ok then notify(save_err) end
    redraw()
  end) end)
  local function move(delta)
    local task, col = selected()
    if not task then return end
    local target = math.max(1, math.min(3, col + delta))
    update(task.id, function(item) item.status = states[target]; item.done = target == 3 end)
  end
  map("h", function() move(-1) end)
  map("l", function() move(1) end)
  local function change_column(delta)
    local pos = vim.api.nvim_win_get_cursor(win)
    local _, col = selected()
    local target = ((col - 1 + delta) % 3) + 1
    local bytecol = vim.fn.virtcol2col(win, pos[1], (target - 1) * (cell + 1) + 1)
    vim.api.nvim_win_set_cursor(win, { pos[1], math.max(0, bytecol - 1) })
  end
  map("<Tab>", function() change_column(1) end)
  map("<S-Tab>", function() change_column(-1) end)
  map("<CR>", function()
    local task = selected()
    if not task then return end
    vim.ui.select({ "Move to To do", "Move to In progress", "Move to Done", "Edit title", "Set priority", "Delete", "Cancel" }, { prompt = task.title }, function(choice)
      local dest = ({ ["Move to To do"] = "todo", ["Move to In progress"] = "doing", ["Move to Done"] = "done" })[choice]
      if dest then update(task.id, function(item) item.status = dest; item.done = dest == "done" end)
      elseif choice == "Edit title" then title_prompt("Task title: ", task.title, function(value) update(task.id, function(item) item.title = value end) end)
      elseif choice == "Set priority" then vim.ui.select({ "high", "normal", "low" }, { prompt = "Priority" }, function(value) if value then update(task.id, function(item) item.priority = value end) end end)
      elseif choice == "Delete" then vim.ui.select({ "Cancel", "Delete task" }, { prompt = "Delete " .. task.title .. "?" }, function(value) if value == "Delete task" then update(task.id, function(_, list, index) table.remove(list, index) end) end end) end
    end)
  end)
  redraw()
  vim.api.nvim_win_set_cursor(win, { 3, 0 })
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
