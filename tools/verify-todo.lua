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
local old_input = vim.ui.input
vim.ui.input = function(_, cb) cb("Second task") end
local manager = require("config.todo")
local data, version = store.load(scope)
data.name, data.root = "Sample", vim.fs.normalize(root)
assert(store.save(scope, data, version))
assert(#store.list() == 1, "board should appear in collection")
vim.o.columns, vim.o.lines = 120, 40
manager.open(scope, "Sample")
local board = vim.api.nvim_get_current_buf()
local heading = vim.api.nvim_buf_get_lines(board, 0, 1, false)[1]
assert(heading:find("TO DO", 1, true) and heading:find("IN PROGRESS", 1, true) and heading:find("DONE", 1, true), "three board columns should appear")
vim.api.nvim_feedkeys("a", "xt", false)
assert(#assert(store.load(scope)).tasks == 2, "board should add a task")
vim.api.nvim_feedkeys("l", "xt", false)
assert(assert(store.load(scope)).tasks[2].status == "doing", "board should move task to in progress")
vim.api.nvim_feedkeys("q", "xt", false)
assert(not vim.api.nvim_buf_is_valid(board), "board should close")
vim.ui.input = old_input
local previous_dir = vim.fn.getcwd()
vim.api.nvim_set_current_dir(root)
local original_open, opened_scope = manager.open
manager.open = function(value) opened_scope = value end
manager.current()
assert(opened_scope == scope, "the current folder must select its board")
manager.open = original_open
vim.api.nvim_set_current_dir(previous_dir)
local original_create, creates = manager.create, 0
manager.create = function() creates = creates + 1 end
manager.setup()
vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(":C-Todo<CR>", true, false, true), "xt", false)
assert(creates == 1, ":C-Todo should invoke board creation")
manager.create = original_create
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
