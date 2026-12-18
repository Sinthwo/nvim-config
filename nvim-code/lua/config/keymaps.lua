local map = vim.keymap.set

map("n", "<Esc>", "<cmd>nohlsearch<CR>", { desc = "Clear search highlight" })

map({ "n", "i" }, "<C-s>", function() require("config.file_workflow").save() end, { desc = "Save file" })
map("n", "<leader>fn", function() require("config.file_workflow").new() end, { desc = "New file" })
vim.api.nvim_create_user_command("NewFile", function() require("config.file_workflow").new() end, { desc = "Create a new file" })

map("n", "<C-h>", "<C-w>h", { desc = "Focus left window" })
map("n", "<C-j>", "<C-w>j", { desc = "Focus lower window" })
map("n", "<C-k>", "<C-w>k", { desc = "Focus upper window" })
map("n", "<C-l>", "<C-w>l", { desc = "Focus right window" })

map("n", "<leader>sv", "<cmd>vsplit<CR>", { desc = "Vertical split" })
map("n", "<leader>sh", "<cmd>split<CR>", { desc = "Horizontal split" })
map("n", "<leader>sc", "<cmd>close<CR>", { desc = "Close split" })

map("n", "<leader>bc", function()
  require("config.file_workflow").close()
end, { desc = "Close current file" })

map("n", "<leader>bo", function()
  local current = vim.api.nvim_get_current_buf()
  local retained = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if buf ~= current and vim.bo[buf].buflisted then
      local ok = not vim.bo[buf].modified and pcall(vim.api.nvim_buf_delete, buf, { force = false })
      if not ok then
        local name = vim.api.nvim_buf_get_name(buf)
        table.insert(retained, name ~= "" and vim.fn.fnamemodify(name, ":t") or "[No Name]")
      end
    end
  end
  if #retained > 0 then
    vim.notify("Could not close: " .. table.concat(retained, ", ") .. ". Check for unsaved changes or buffer errors.", vim.log.levels.WARN)
  end
end, { desc = "Close other files" })

map("t", "<Esc><Esc>", [[<C-\><C-n>]], { desc = "Terminal normal mode" })

vim.api.nvim_create_user_command("BackgroundPick", function()
  require("config.background").pick()
end, {})

vim.api.nvim_create_user_command("BackgroundFolder", function()
  require("config.background").open_folder()
end, {})

map("n", "<leader>ub", function()
  require("config.background").pick()
end, { desc = "Choose background" })

map("n", "<leader>uB", function()
  require("config.background").open_folder()
end, { desc = "Open background folder" })

-- =========================================================
-- Multi-session AI workspaces
-- =========================================================

require("config.ai_sessions").setup()

-- =========================================================
-- Azure terminal workflows
-- =========================================================

require("config.azure").setup()

-- =========================================================
-- Stable WezTerm image / PDF preview
-- =========================================================

require("config.image_preview").setup()

-- Snacks dashboard, Git pickers, terminal panels, notifier and float helpers
require("config.snacks_extras").setup()
