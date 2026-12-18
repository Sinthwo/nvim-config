local M = {}
local store = require("config.todo_store")

local function notify(message, level)
  vim.notify(message, level or vim.log.levels.WARN, { title = "TODO" })
end

local function edit(scope, operation)
  local record, token, err = store.load(scope)
  if not record then notify(err); return false end
  local changed, message = operation(record.tasks)
  if not changed then if message then notify(message) end; return false end
  local ok, save_err = store.save(scope, record, token)
  if not ok then notify(save_err); return false end
  return true
end

local function text_prompt(prompt, default, callback)
  vim.ui.input({ prompt = prompt, default = default }, function(value)
    if value == nil then return end
    value = vim.trim(value)
    if value == "" or value:find("[\r\n]") then notify("Enter a single-line task title."); return end
    callback(value)
  end)
end

local function find(tasks, id)
  for index, task in ipairs(tasks) do if task.id == id then return task, index end end
end

function M.project()
  local root = require("config.project").root()
  root = require("config.workspace_store").normalize(root) or vim.fs.normalize(root)
  M.open("project:" .. require("config.workspace_store").key(root), vim.fs.basename(root))
end

function M.setup()
  vim.api.nvim_create_user_command("TodoList", function() M.project() end, { desc = "Open project TODO list" })
  vim.keymap.set("n", "<leader>td", M.project, { desc = "Project TODO list" })
end

function M.open(scope, label)
  local record, _, err = store.load(scope)
  if not record then notify(err); return end
  local rows = { { text = "Add a new task", kind = "add", idx = 1 } }
  local tasks = vim.deepcopy(record.tasks)
  local order = { high = 1, normal = 2, low = 3 }
  table.sort(tasks, function(a, b)
    if a.done ~= b.done then return not a.done end
    if a.priority ~= b.priority then return order[a.priority] < order[b.priority] end
    return a.created < b.created
  end)
  for _, task in ipairs(tasks) do
    rows[#rows + 1] = { text = task.title .. " " .. task.priority, task = task, idx = #rows + 1 }
  end
  local function refresh() M.open(scope, label) end
  local function choose(row)
    if not row then return end
    if row.kind == "add" then
      text_prompt("New task: ", "", function(title)
        edit(scope, function(list)
          list[#list + 1] = { id = vim.fn.sha256(title .. tostring(vim.uv.hrtime()) .. tostring(math.random())),
            title = title, done = false, priority = "normal", created = os.time() }
          return true
        end)
        refresh()
      end)
      return
    end
    local id = row.task.id
    vim.ui.select({ row.task.done and "Mark open" or "Mark done", "Edit title", "Set priority", "Delete", "Cancel" },
      { prompt = row.task.title }, function(action)
        if not action or action == "Cancel" then refresh(); return end
        local function update(fn)
          edit(scope, function(list)
            local task, index = find(list, id)
            if not task then return false, "Task no longer exists." end
            fn(task, list, index)
            return true
          end)
          refresh()
        end
        if action == "Mark open" or action == "Mark done" then
          update(function(task) task.done = action == "Mark done" end)
        elseif action == "Edit title" then
          text_prompt("Task title: ", row.task.title, function(title) update(function(task) task.title = title end) end)
        elseif action == "Set priority" then
          vim.ui.select({ "high", "normal", "low" }, { prompt = "Priority" }, function(priority)
            if priority then update(function(task) task.priority = priority end) else refresh() end
          end)
        elseif action == "Delete" then
          vim.ui.select({ "Cancel", "Delete task" }, { prompt = "Delete: " .. row.task.title .. "?" }, function(answer)
            if answer == "Delete task" then update(function(_, list, index) table.remove(list, index) end) else refresh() end
          end)
        end
      end)
  end
  local ok, snacks = pcall(require, "snacks")
  if not ok or not snacks.picker then notify("The TODO manager requires Snacks picker."); return end
  snacks.picker.pick({
    source = "todo_manager", title = "TODO · " .. label, items = rows, focus = "input", show_empty = true,
    layout = { preview = false, layout = { box = "vertical", width = 0.65, height = 0.65, border = "rounded",
      title = "{title}", title_pos = "center", { win = "input", height = 1, border = "bottom" }, { win = "list" } } },
    matcher = { sort_empty = false }, sort = { fields = { "score:desc", "idx" } },
    format = function(row)
      if row.kind == "add" then return { { "  +  Add a new task", "Special" } } end
      local task = row.task
      return { { task.done and "  [x] " or "  [ ] ", task.done and "Comment" or "Special" },
        { task.title, task.done and "Comment" or "Normal" }, { "  " .. task.priority, "Comment" } }
    end,
    confirm = function(picker, row) picker:close(); vim.schedule(function() choose(row) end) end,
  })
end

return M
