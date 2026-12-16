local M = {}
local api = vim.api
local layout = require("config.workspace_layout")
local project = require("config.project")
local store = require("config.workspace_store")

local visited = {}
local last_tab = {}
local unreadable = {}
local restoring = false

local function warn(message)
  vim.notify(message, vim.log.levels.WARN, { title = "Project workspaces" })
end

local function tab_root(tab)
  if vim.t[tab].ai_workspace then return nil end
  if vim.t[tab].project_workspace_root then return vim.t[tab].project_workspace_root end

  local root
  local cwd = vim.fn.getcwd(-1, api.nvim_tabpage_get_number(tab))
  for _, win in ipairs(api.nvim_tabpage_list_wins(tab)) do
    local buf = api.nvim_win_get_buf(win)
    local path = api.nvim_buf_get_name(buf)
    if api.nvim_win_get_config(win).relative == "" and vim.bo[buf].buftype == "" and path ~= "" then
      local candidate = store.normalize(project.root(buf, cwd))
      if not candidate or not layout.contains(candidate, path)
        or (root and store.key(candidate) ~= store.key(root)) then
        return nil
      end
      root = root or candidate
    end
  end
  return root
end

local function project_tabs()
  local result = {}
  for _, tab in ipairs(api.nvim_list_tabpages()) do
    local root = tab_root(tab)
    if root then
      local key = store.key(root)
      local tabs = result[key] or {}
      tabs[#tabs + 1] = tab
      result[key] = tabs
    end
  end
  return result
end

local function save(root, tabs, active, options)
  options = options or {}
  local key = store.key(root)
  if not tabs or (unreadable[key] and not options.explicit) then return end
  local snapshot = layout.capture(root, tabs, active or last_tab[key])
  local ok, err = store.save(root, snapshot, options)
  if ok then
    unreadable[key] = nil
  else
    warn("Could not save " .. root .. ". " .. tostring(err))
  end
  return ok
end

local function bind_tab(tab, root)
  vim.t[tab].project_workspace_root = root
  local tabnr = api.nvim_tabpage_get_number(tab)
  local cwd = vim.fn.getcwd(-1, tabnr)
  if store.key(cwd) ~= store.key(root) or vim.fn.haslocaldir(-1, tabnr) == 0 then
    api.nvim_win_call(api.nvim_tabpage_get_win(tab), function()
      api.nvim_cmd({ cmd = "tcd", args = { root } }, {})
    end)
  end
end

local function create_tabs(root)
  local key = store.key(root)
  local snapshot, err = store.load(root)
  local tabs
  if snapshot then
    tabs, err = layout.restore(root, snapshot, function(tab) bind_tab(tab, root) end)
  end
  if err then
    unreadable[key] = true
    warn("Could not restore " .. root .. ". " .. tostring(err))
  end
  if not tabs or #tabs == 0 then
    vim.cmd.tabnew()
    local tab = api.nvim_get_current_tabpage()
    bind_tab(tab, root)
    tabs = { tab }
  end
  return tabs
end

local function open(path)
  local root = store.normalize(path)
  if not root then
    warn("Project folder does not exist. " .. path)
    return
  end

  local current = api.nvim_get_current_tabpage()
  local previous = tab_root(current)
  local key = store.key(root)
  local groups = project_tabs()
  if previous and store.key(previous) ~= key then
    local previous_key = store.key(previous)
    save(previous, groups[previous_key], current, { keep_recency = true })
  end

  local tabs = groups[key]
  if not tabs then
    restoring = true
    local ok, created = pcall(create_tabs, root)
    restoring = false
    if not ok then
      warn("Could not open " .. root .. ". " .. tostring(created))
      return
    end
    tabs = created
  else
    local tab = vim.tbl_contains(tabs, current) and current or last_tab[key]
    api.nvim_set_current_tabpage(vim.tbl_contains(tabs, tab) and tab or tabs[1])
    for _, existing in ipairs(tabs) do bind_tab(existing, root) end
  end

  current = api.nvim_get_current_tabpage()
  last_tab[key], visited[key] = current, root
  save(root, tabs, current)
end

local function pick()
  local items, err = store.recent()
  if err then warn("Could not list recent projects. " .. err) end
  local root = tab_root(api.nvim_get_current_tabpage())
  if root and not vim.iter(items):any(function(item) return store.key(item.root) == store.key(root) end) then
    table.insert(items, 1, { root = root })
  end
  items[#items + 1] = {}
  vim.ui.select(items, {
    prompt = "Project workspaces",
    format_item = function(item)
      return item.root and vim.fn.fnamemodify(item.root, ":~") or "Open a folder..."
    end,
  }, function(item)
    if not item then return end
    if item.root then
      open(item.root)
    else
      vim.ui.input({ prompt = "Project folder: ", completion = "dir" }, function(path)
        if path and path ~= "" then open(path) end
      end)
    end
  end)
end

function M.setup()
  api.nvim_create_user_command("Workspace", pick, { desc = "Pick a recent project workspace" })
  api.nvim_create_user_command("WorkspaceOpen", function(args) open(args.args) end,
    { nargs = 1, complete = "dir", desc = "Open a project workspace folder" })
  api.nvim_create_user_command("WorkspaceSave", function()
    local tab = api.nvim_get_current_tabpage()
    local root = tab_root(tab)
    if not root then
      warn("Open a project file or use :WorkspaceOpen to select a project folder.")
      return
    end
    local key = store.key(root)
    last_tab[key], visited[key] = tab, root
    if save(root, project_tabs()[key], tab, { explicit = true }) then
      vim.notify("Saved workspace " .. root, vim.log.levels.INFO, { title = "Project workspaces" })
    end
  end, { desc = "Save the current project workspace layout" })
  vim.keymap.set("n", "<leader>pw", pick, { desc = "Project workspaces" })

  local group = api.nvim_create_augroup("CodingProjectWorkspaces", { clear = true })
  api.nvim_create_autocmd({ "TabEnter", "TabLeave" }, {
    group = group,
    callback = function()
      if restoring then return end
      local tab = api.nvim_get_current_tabpage()
      local root = tab_root(tab)
      if root then
        local key = store.key(root)
        last_tab[key], visited[key] = tab, root
      end
    end,
  })
  api.nvim_create_autocmd("VimLeavePre", {
    group = group,
    callback = function()
      local tab = api.nvim_get_current_tabpage()
      local root = tab_root(tab)
      if root then
        local key = store.key(root)
        last_tab[key], visited[key] = tab, root
      end
      for key, tabs in pairs(project_tabs()) do
        if visited[key] then save(visited[key], tabs, last_tab[key], { keep_recency = true }) end
      end
    end,
  })
end

return M
