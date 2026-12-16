local M = {}
local api = vim.api
local project = require("config.project")
local store = require("config.workspace_store")

function M.key(path)
  return store.key(path)
end

function M.root(tab)
  local current = api.nvim_get_current_tabpage()
  tab = tab or current
  local scope = vim.t[tab]
  local bound = scope.ai_project_root or scope.project_workspace_root
  if bound then return bound end

  local win = api.nvim_tabpage_get_win(tab)
  local buf = api.nvim_win_get_buf(win)
  local directory = vim.b[buf].ai_project_root
  if directory then return directory end

  local cwd = tab == current and vim.fn.getcwd() or vim.fn.getcwd(-1, api.nvim_tabpage_get_number(tab))
  if vim.bo[buf].buftype ~= "" or api.nvim_buf_get_name(buf) == "" then
    -- Other projects' buffers can stay listed when switching workspaces.
    for _, candidate in ipairs(api.nvim_tabpage_list_wins(tab)) do
      local other = api.nvim_win_get_buf(candidate)
      if vim.bo[other].buftype == "" and api.nvim_buf_get_name(other) ~= "" then
        buf = other
        break
      end
    end
  end
  local root = vim.bo[buf].buftype == "" and project.root(buf, cwd) or cwd
  return store.normalize(root) or root
end

return M
