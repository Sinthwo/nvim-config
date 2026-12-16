local M = {}

local api = vim.api
local uv = vim.uv
local windows = vim.fn.has("win32") == 1
local limits = { tabs = 64, nodes = 128, depth = 32, files = 2048 }

local function absolute_path(path)
  if type(path) ~= "string" or path:find("\0", 1, true) then return nil end
  if path:sub(1, 1) == "/"
    or (windows and (path:match("^%a:[/\\]") or path:sub(1, 2) == "\\\\")) then
    return vim.fs.normalize(path, { expand_env = false })
  end
end

local function path_key(path)
  return windows and vim.fn.tolower(path) or path
end

local function directory_prefix(path)
  return path_key(path):gsub("/+$", "") .. "/"
end

local function project_paths(root)
  local path = absolute_path(root)
  local real = path and uv.fs_realpath(path)
  return real and {
    given = directory_prefix(path),
    real = directory_prefix(vim.fs.normalize(real, { expand_env = false })),
  }
end

local function project_file(project, name)
  local path = absolute_path(name)
  if not path then return nil end
  local key = path_key(path)
  if not vim.startswith(key, project.given) and not vim.startswith(key, project.real) then return nil end
  local real = uv.fs_realpath(path)
  if not real then return nil end
  local stat = uv.fs_stat(real)
  if stat and stat.type == "file"
    and vim.startswith(path_key(vim.fs.normalize(real, { expand_env = false })), project.real) then
    return path
  end
end

function M.contains(root, path)
  local project = project_paths(root)
  return project ~= nil and project_file(project, path) ~= nil
end

local function buffer_file(project, buf)
  if vim.bo[buf].buftype == "" then
    return project_file(project, api.nvim_buf_get_name(buf))
  end
end

local function branch(kind, children)
  if #children == 1 then return children[1] end
  if #children > 1 then return { kind = kind, children = children } end
end

local function capture_node(node, context, depth)
  if context.remaining == 0 or depth > limits.depth then return nil end
  context.remaining = context.remaining - 1
  local kind = node[1]
  if kind == "leaf" then
    local win = node[2]
    local path = buffer_file(context.project, api.nvim_win_get_buf(win))
    if not path then return nil end
    context.leaves = context.leaves + 1
    if win == context.current then context.active = context.leaves end
    return { kind = kind, path = path, cursor = api.nvim_win_get_cursor(win) }
  end
  if kind ~= "row" and kind ~= "col" then return nil end
  local children = {}
  for _, child in ipairs(node[2]) do
    local saved = capture_node(child, context, depth + 1)
    if saved then children[#children + 1] = saved end
  end
  return branch(kind, children)
end

function M.capture(root, tabs, active_tab)
  local snapshot = { tabs = {}, files = {}, active = 1 }
  local project = project_paths(root)
  if not project then return snapshot end
  for _, tab in ipairs(tabs) do
    if #snapshot.tabs == limits.tabs then break end
    if api.nvim_tabpage_is_valid(tab) then
      local context = {
        project = project,
        current = api.nvim_tabpage_get_win(tab),
        remaining = limits.nodes,
        leaves = 0,
        active = 1,
      }
      local layout = capture_node(vim.fn.winlayout(api.nvim_tabpage_get_number(tab)), context, 1)
      if layout then
        snapshot.tabs[#snapshot.tabs + 1] = { layout = layout, active = context.active }
        if tab == active_tab then snapshot.active = #snapshot.tabs end
      end
    end
  end
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if #snapshot.files == limits.files then break end
    local path = vim.bo[buf].buflisted and buffer_file(project, buf)
    if path then snapshot.files[#snapshot.files + 1] = path end
  end
  return snapshot
end

local function normal_buffer(path)
  local buf = vim.fn.bufadd(path)
  if buf > 0 and vim.bo[buf].buftype == "" then
    vim.bo[buf].buflisted = true
    return buf
  end
end

local function read_node(node, context, depth)
  if type(node) ~= "table" or context.remaining == 0 or depth > limits.depth then return nil end
  context.remaining = context.remaining - 1
  if node.kind == "leaf" then
    context.leaves = context.leaves + 1
    local path = project_file(context.project, node.path)
    local buf = path and normal_buffer(path)
    if buf then
      return { kind = "leaf", buf = buf, cursor = node.cursor, index = context.leaves }
    end
    return nil
  end
  if (node.kind ~= "row" and node.kind ~= "col") or type(node.children) ~= "table" then return nil end
  local children = {}
  for i = 1, math.min(#node.children, limits.nodes) do
    local child = read_node(node.children[i], context, depth + 1)
    if child then children[#children + 1] = child end
    if context.remaining == 0 then break end
  end
  return branch(node.kind, children)
end

local function first_leaf(node)
  while node.kind ~= "leaf" do
    node = node.children[1]
  end
  return node
end

local function bounded_index(value, min, max)
  if type(value) ~= "number" or value ~= value then return min end
  return math.floor(math.min(max, math.max(min, value)))
end

local function open_node(node, win, wins)
  if node.kind == "leaf" then
    wins[node.index] = win
    if type(node.cursor) == "table" then
      local row = bounded_index(node.cursor[1], 1, api.nvim_buf_line_count(node.buf))
      local line = api.nvim_buf_get_lines(node.buf, row - 1, row, false)[1] or ""
      local col = bounded_index(node.cursor[2], 0, #line)
      api.nvim_win_set_cursor(win, { row, col })
    end
    return
  end
  local children = node.children
  local child_wins = { win }
  -- Allocate siblings before splitting them so nested rows and columns stay separate.
  for i = 2, #children do
    child_wins[i] = api.nvim_open_win(first_leaf(children[i]).buf, false, {
      win = child_wins[i - 1],
      split = node.kind == "row" and "right" or "below",
    })
  end
  for i, child in ipairs(children) do
    open_node(child, child_wins[i], wins)
  end
end

local function close_failed_tabs(tabs, original)
  for i = #tabs, 1, -1 do
    local tab = tabs[i]
    if api.nvim_tabpage_is_valid(tab) then
      local safe_to_close = true
      for _, win in ipairs(api.nvim_tabpage_list_wins(tab)) do
        local options = vim.bo[api.nvim_win_get_buf(win)]
        -- A buffer-local unload policy can override :hide.
        if options.modified and options.bufhidden ~= "" and options.bufhidden ~= "hide" then
          safe_to_close = false
          break
        end
      end
      if safe_to_close then
        pcall(api.nvim_cmd, { cmd = "tabclose", range = { api.nvim_tabpage_get_number(tab) }, mods = { hide = true } }, {})
      end
    end
  end
  if api.nvim_tabpage_is_valid(original) then pcall(api.nvim_set_current_tabpage, original) end
end

function M.restore(root, snapshot, on_tab)
  local tabs = {}
  local project = project_paths(root)
  if not project or type(snapshot) ~= "table" then return tabs end
  local original = api.nvim_get_current_tabpage()
  local active
  local ok, err = pcall(function()
    if type(snapshot.tabs) == "table" then
      for i = 1, math.min(#snapshot.tabs, limits.tabs) do
        local saved = snapshot.tabs[i]
        local context = { project = project, remaining = limits.nodes, leaves = 0 }
        local layout = type(saved) == "table" and read_node(saved.layout, context, 1)
        if layout then
          api.nvim_cmd({ cmd = "tabnew", range = { vim.fn.tabpagenr("$") } }, {})
          local tab = api.nvim_get_current_tabpage()
          tabs[#tabs + 1] = tab
          if on_tab then on_tab(tab) end
          if i == snapshot.active then active = tab end
          local win = api.nvim_get_current_win()
          api.nvim_win_set_buf(win, first_leaf(layout).buf)
          local wins = {}
          open_node(layout, win, wins)
          api.nvim_set_current_win(wins[saved.active] or win)
        end
      end
    end
    if type(snapshot.files) == "table" then
      for i = 1, math.min(#snapshot.files, limits.files) do
        local path = project_file(project, snapshot.files[i])
        if path then normal_buffer(path) end
      end
    end
    if #tabs > 0 then api.nvim_set_current_tabpage(active or tabs[1]) end
  end)
  if not ok then
    close_failed_tabs(tabs, original)
    return nil, err
  end
  return tabs
end

return M
