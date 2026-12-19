-- nvim --headless -u NONE -i NONE -n -l tools/verify-todo.lua
-- Pass the path to snacks.nvim to also exercise the dashboard mappings.
vim.opt.runtimepath:prepend(vim.fn.getcwd() .. "/nvim-code")
local store = require("config.todo_store")
local scope = "project:sample"
local test_url = "https://docs.python.org/3/tutorial/?from=todo&ref=card"
if arg[1] == "--verify-restart" then
  local card = assert(store.load(scope)).tasks[2]
  assert(card.status == "done" and card.steps[1].title == "Run validation")
  assert(card.steps[1].date == "2001-03-04" and not card.steps[1].done)
  assert(card.steps[2].date == "2000-02-29" and card.steps[2].done)
  assert(#card.links == 1 and card.links[1].url == test_url, "the website should stay with the card after restart")
  return
end
local root = vim.fn.tempname()
assert(vim.fn.mkdir(root, "p") == 1)
vim.env.XDG_STATE_HOME = root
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
local long_title = "日本語のタスク " .. string.rep("wide title ", 11) .. "wide title"
vim.ui.input = function(_, cb) cb(long_title) end
local manager = require("config.todo")
local data, version = store.load(scope)
data.name, data.root = "Sample", vim.fs.normalize(root)
assert(store.save(scope, data, version))
local state = vim.fn.stdpath("state")
assert(vim.fs.normalize(state):find(vim.fs.normalize(root), 1, true) == 1, "test state must stay in temp directory")
local dir = store.directory()
local hash = vim.fn.sha256(scope)
local file = vim.fs.joinpath(dir, "Sample--" .. hash:sub(1, 16) .. ".json")
assert(vim.uv.fs_stat(file), "saving a legacy board should give it a readable filename")
assert(not vim.uv.fs_stat(vim.fs.joinpath(dir, hash .. ".json")), "the rename should keep exactly one board file")
assert(#store.list() == 1, "board should appear in collection")
local other_scope = "project:other"
local same_name, other_version = store.load(other_scope)
same_name.name, same_name.root = data.name, data.root
assert(store.save(other_scope, same_name, other_version))
assert(#store.list() == 2, "boards with the same display name should have separate files")
assert(#assert(store.load(other_scope)).tasks == 0 and #assert(store.load(scope)).tasks == 1,
  "a readable filename must not change which project owns a board")
assert(vim.uv.fs_unlink(vim.fs.joinpath(dir, "Sample--" .. vim.fn.sha256(other_scope):sub(1, 16) .. ".json")))
vim.o.columns, vim.o.lines = 120, 40
manager.open(scope, "Sample")
local board = vim.api.nvim_get_current_buf()
local heading = vim.api.nvim_buf_get_lines(board, 0, 1, false)[1]
assert(heading:match("TO DO%s+0") and heading:match("IN PROGRESS%s+0") and heading:match("DONE%s+1"),
  "three board columns should show their counts")
vim.api.nvim_feedkeys("a", "xt", false)
assert(#assert(store.load(scope)).tasks == 2, "board should add a task")
local function keys(sequence)
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(sequence, true, false, true), "xt", false)
end
keys("<CR>")
local checklist = vim.api.nvim_get_current_buf()
assert(checklist ~= board and vim.api.nvim_get_current_line():find("No steps", 1, true),
  "opening an existing card should show an empty checklist")
local function input(value, key)
  vim.ui.input = function(_, cb) cb(value) end
  keys(key)
end
input("Write configuration", "a")
input("2000-02-29", "d")
keys("<Space>")
input("Validate", "a")
input("2001-03-04", "d")
local old_notify = vim.notify
vim.notify = function() end
input("2100-02-29", "d") -- Must keep the previously saved date.
vim.notify = old_notify
assert(vim.api.nvim_get_current_line():find("2001-03-04 overdue", 1, true),
  "invalid leap date must preserve the overdue date")
local old_select = vim.ui.select
vim.ui.select = function(_, _, cb) cb("Move up") end
keys("<CR>")
assert(vim.api.nvim_get_current_line():match("^01 %[%s%]"), "moving a step should update its number")
vim.ui.select = function(_, _, cb) cb("Edit title") end
input("Run validation", "<CR>")
input("", "d")
assert(not vim.api.nvim_get_current_line():find("2001-03-04", 1, true), "empty date input must clear a date")
input("2001-03-04", "d")
input("Temporary step", "a")
vim.ui.select = function(_, _, cb) cb("Cancel") end
keys("<Del>")
assert(#assert(store.load(scope)).tasks[2].steps == 3, "canceling deletion must keep the step")
vim.ui.select = function(_, _, cb) cb("Delete step") end
keys("<Del>")
assert(#assert(store.load(scope)).tasks[2].steps == 2, "confirmed deletion should remove the step")
vim.ui.select = function(items, _, cb) cb(items[#items]) end
vim.ui.input = function(opts, cb)
  cb(opts.prompt == "Website URL " and test_url or "Python tutorial")
end
keys("w")
assert(assert(store.load(scope)).tasks[2].links[1].url == test_url, "added websites should be saved with the card")
local old_open, old_system, opened = vim.ui.open, vim.system
vim.ui.open = function(value) opened = value end
vim.system = function(args, opts)
  assert(args[1]:lower() == "powershell.exe" and not args[#args]:find(test_url, 1, true),
    "Windows must pass the URL as data rather than embedding it in a command")
  opened = opts.env.NVIM_TODO_WEBSITE_URL
end
vim.ui.select = function(items, _, cb) cb(items[1]) end
keys("w")
vim.ui.open, vim.system = old_open, old_system
assert(opened == test_url, "the website picker must open the exact selected URL")
vim.ui.select = old_select
keys("q")
assert(not vim.api.nvim_buf_is_valid(checklist) and vim.api.nvim_get_current_buf() == board,
  "closing the checklist should return to the board")
local summary = vim.api.nvim_buf_get_lines(board, 3, 4, false)[1]
assert(summary:find("1/2 !2001-03-04", 1, true),
  "the board should show progress and the nearest unfinished date")
vim.api.nvim_feedkeys("l", "xt", false)
assert(assert(store.load(scope)).tasks[2].status == "doing", "board should move task to in progress")
local win = vim.api.nvim_get_current_win()
vim.o.columns = 54
vim.api.nvim_exec_autocmds("VimResized", {})
assert(vim.api.nvim_win_get_width(win) == 50, "board should fit a narrower terminal")
for _, line in ipairs(vim.api.nvim_buf_get_lines(board, 0, -1, false)) do
  assert(vim.fn.strdisplaywidth(line) <= 50, "wide characters must fit inside their card")
end
assert(vim.api.nvim_buf_get_lines(board, 3, 4, false)[1]:find("1/2 !03-04", 1, true),
  "progress and date should remain visible in a narrow column")
vim.api.nvim_feedkeys("l", "xt", false)
local moved = assert(store.load(scope)).tasks[2]
assert(moved.status == "done" and moved.title == long_title,
  "selection should follow the card across moves and resizing: " .. vim.inspect(moved))
local selection = vim.api.nvim_get_namespaces().TodoBoardSelection
local marks = vim.api.nvim_buf_get_extmarks(board, selection, 0, -1, {})
local cursor = vim.api.nvim_win_get_cursor(win)
assert(#marks == 2 and marks[1][2] == cursor[1] - 1 and marks[1][3] == cursor[2],
  "the highlight should cover both lines of the focused card")
vim.api.nvim_feedkeys("k", "xt", false)
vim.api.nvim_feedkeys("h", "xt", false)
assert(assert(store.load(scope)).tasks[1].status == "doing", "row navigation should select a different card")
input("Temporary card", "a")
vim.ui.select = function(_, _, cb) cb("Cancel") end
keys("<Del>")
assert(#assert(store.load(scope)).tasks == 3, "canceling card deletion must preserve it")
vim.ui.select = function(_, _, cb) cb("Delete task") end
keys("<Del>")
vim.ui.select = old_select
assert(#assert(store.load(scope)).tasks == 2, "confirmed card deletion should remove the selected card")
vim.api.nvim_feedkeys("q", "xt", false)
assert(not vim.api.nvim_buf_is_valid(board), "board should close")
vim.ui.input = old_input
local reopened = vim.system({
  vim.v.progpath, "--headless", "-u", "NONE", "-i", "NONE", "-n",
  "-l", "tools/verify-todo.lua", "--verify-restart",
}, { text = true }):wait(5000)
assert(reopened.code == 0, reopened.stderr)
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
if arg[1] then
  vim.opt.runtimepath:prepend(arg[1])
  local snacks = require("snacks")
  local dashboard_opts = dofile("nvim-code/lua/plugins/snacks.lua")[1].opts.dashboard
  dashboard_opts.sections = vim.tbl_filter(function(section) return section.section ~= "startup" end, dashboard_opts.sections)
  snacks.setup({ dashboard = dashboard_opts })
  vim.o.columns, vim.o.lines = 120, 40
  local dashboard = snacks.dashboard.open({ win = 0 })
  local text = table.concat(vim.api.nvim_buf_get_lines(dashboard.buf, 0, -1, false), "\n")
  assert(text:match("d%s+TODO boards"), "the dashboard should label the lowercase TODO shortcut")
  assert(text:match("Q%s+Quit Neovim"), "the quit shortcut should be distinctly uppercase")

  vim.ui.select = function(items, _, cb) cb(items[2]) end
  keys("d")
  vim.ui.select = old_select
  local opened_board = vim.api.nvim_get_current_buf()
  assert(opened_board ~= dashboard.buf, "the displayed TODO key should open the board")
  keys("<Tab><CR>")
  assert(vim.api.nvim_get_current_buf() ~= opened_board, "Enter should open the checklist")
  keys("q")
  assert(vim.api.nvim_get_current_buf() == opened_board, "lowercase q should go back to the board")
  keys("q")
  assert(vim.api.nvim_get_current_buf() == dashboard.buf, "lowercase q should return to the dashboard")
  keys("q")
  assert(vim.api.nvim_get_current_buf() ~= dashboard.buf, "lowercase q should dismiss the dashboard")
  print("PASS: dashboard labels and lowercase q through checklist, board, and dashboard")
end
vim.fn.writefile({ "invalid" }, file)
local invalid, _, load_error = store.load(scope)
assert(not invalid and load_error and vim.fn.readfile(file)[1] == "invalid", "invalid data must be preserved")
assert(vim.uv.fs_unlink(file))
assert(vim.uv.fs_rmdir(dir))
assert(vim.uv.fs_rmdir(state))
assert(vim.uv.fs_rmdir(root))
print("PASS: TODO board navigation, checklist dates and restart, isolation, stale writes, and invalid data")
