vim.opt.runtimepath:prepend(vim.fn.getcwd() .. "/nvim-code")
local workflow = require("config.file_workflow")
local original_input, original_select = vim.ui.input, vim.ui.select
local answers = {}
local input_count = 0
vim.ui.input = function(_, callback)
  input_count = input_count + 1
  callback(table.remove(answers, 1))
end
vim.ui.select = function(items, _, callback)
  local answer = table.remove(answers, 1)
  if type(answer) == "function" then answer = answer(items) end
  callback(answer)
end
local function language(name)
  return function(items)
    for _, item in ipairs(items) do
      if type(item) == "table" and item[1] == name then return item end
    end
    error("Missing language " .. name)
  end
end

local path = vim.fn.tempname() .. ".md"
vim.opt.cpoptions:remove("F")
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "saved text" })
answers = { path, "Detect from filename" }
workflow.save()
assert(vim.fn.readfile(path)[1] == "saved text", "unnamed save failed")
assert(vim.bo.filetype == "markdown", "filetype not detected")
assert(vim.api.nvim_buf_get_name(0) == path, "first save must keep the chosen filename")
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "saved again" })
local prompts = input_count
workflow.save()
assert(input_count == prompts, "named buffer asked for a filename again")
assert(vim.fn.readfile(path)[1] == "saved again", "repeat save did not update the file")

vim.cmd.enew()
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "keep me" })
workflow.save() -- Cancel the path prompt.
assert(vim.bo.modified and vim.api.nvim_buf_get_name(0) == "", "cancel changed buffer")
answers = { "Cancel" }
workflow.close()
assert(vim.api.nvim_buf_get_lines(0, 0, -1, false)[1] == "keep me", "close cancel lost text")
answers = { path, "Detect from filename" }
workflow.save()
assert(vim.fn.readfile(path)[1] == "saved again", "existing file was overwritten")
assert(vim.bo.modified, "failed save lost changes")
assert(vim.api.nvim_buf_get_name(0) == "", "failed save bound the buffer to an existing file")

vim.cmd.enew({ bang = true })
local newpath = vim.fn.tempname() .. " {draft [100%] #1.py"
answers = { newpath, "Detect from filename" }
workflow.new()
assert(vim.api.nvim_buf_get_name(0) == newpath, "new buffer name incorrect")
assert(vim.bo.filetype == "python", "new buffer type incorrect")
assert(vim.fn.filereadable(newpath) == 0, "new file created before save")
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "print('hello')" })
workflow.save()
assert(vim.fn.readfile(newpath)[1] == "print('hello')", "new file save failed")

vim.cmd.enew()
local selected = vim.fn.tempname()
answers = { selected, "Choose language", "python", language("Python") }
workflow.new()
assert(vim.api.nvim_buf_get_name(0) == selected .. ".py", "selected extension not added")
assert(vim.bo.filetype == "python", "selected language not applied")
assert(vim.fn.filereadable(selected .. ".py") == 0, "selected file created early")

vim.cmd.enew()
local conflict = vim.fn.tempname() .. ".md"
answers = { conflict, "Choose language", "python", language("Python"), "Use filename type" }
workflow.new()
assert(vim.bo.filetype == "markdown", "filename type not selected on conflict")

vim.cmd.enew()
local closepath = vim.fn.tempname() .. " {draft [100%] #1.txt"
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "close save" })
local closing = vim.api.nvim_get_current_buf()
answers = { "Save", closepath, "Detect from filename" }
workflow.close()
assert(vim.fn.readfile(closepath)[1] == "close save", "close did not save")
assert(not vim.api.nvim_buf_is_valid(closing), "saved buffer was not closed")

vim.fn.delete(path)
vim.fn.delete(newpath)
vim.fn.delete(closepath)
vim.ui.input, vim.ui.select = original_input, original_select
print("File workflow checks passed")
