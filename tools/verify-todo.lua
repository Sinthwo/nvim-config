-- nvim --headless -u NONE -i NONE -n -l tools/verify-todo.lua
local root = vim.fn.tempname()
assert(vim.fn.mkdir(root, "p") == 1)
vim.env.XDG_STATE_HOME = root
vim.opt.runtimepath:prepend(vim.fn.getcwd() .. "/nvim-code")
local store = require("config.todo_store")
local scope = "project:sample"
local list, token, err = store.load(scope)
assert(list and token == "" and not err)
list.tasks[1] = { id = "a", title = "First", done = false, priority = "high", created = 1 }
assert(store.save(scope, list, token))
local saved, saved_token = store.load(scope)
assert(saved.tasks[1].title == "First" and saved.tasks[1].priority == "high")
local other = assert(store.load("project:other"))
assert(#other.tasks == 0, "projects must have separate lists")
saved.tasks[1].done = true
assert(store.save(scope, saved, saved_token))
local ok, message = store.save(scope, list, saved_token)
assert(not ok and message:find("changed elsewhere", 1, true), "stale write must be rejected")
local picker_config
local old_schedule, old_input, old_select = vim.schedule, vim.ui.input, vim.ui.select
vim.schedule = function(fn) fn() end
package.loaded.snacks = { picker = { pick = function(opts) picker_config = opts end } }
vim.ui.input = function(_, cb) cb("Second task") end
local manager = require("config.todo")
manager.open(scope, "Sample")
picker_config.confirm({ close = function() end }, picker_config.items[1])
assert(#assert(store.load(scope)).tasks == 2, "picker should add a task")
vim.ui.select = function(_, _, cb) cb("Mark done") end
local row
for _, item in ipairs(picker_config.items) do if item.task and item.task.title == "Second task" then row = item end end
assert(row, "new task must appear in picker")
picker_config.confirm({ close = function() end }, row)
assert(assert(store.load(scope)).tasks[2].done, "picker should mark task done")
vim.schedule, vim.ui.input, vim.ui.select = old_schedule, old_input, old_select
local state = vim.fn.stdpath("state")
assert(vim.fs.normalize(state):find(vim.fs.normalize(root), 1, true) == 1, "test state must stay in temp directory")
local dir = vim.fs.joinpath(state, "todo")
local file = vim.fs.joinpath(dir, vim.fn.sha256(scope) .. ".json")
vim.fn.writefile({ "invalid" }, file)
local invalid, _, load_error = store.load(scope)
assert(not invalid and load_error and vim.fn.readfile(file)[1] == "invalid", "invalid data must be preserved")
assert(vim.uv.fs_unlink(file))
assert(vim.uv.fs_rmdir(dir))
assert(vim.uv.fs_rmdir(state))
assert(vim.uv.fs_rmdir(root))
print("PASS: TODO persistence, isolation, stale writes, and invalid data")
