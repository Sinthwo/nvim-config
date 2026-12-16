local M = {}

local MAX_SESSIONS = 8

-- Track AI tabs so CodexEnd and ClaudeEnd can close their sessions.
local workspaces = {
  Codex = {},
  Claude = {},
}
local grid_numbers = { Codex = 0, Claude = 0 }

local function mark_scratch_buffer(buf)
  if not vim.api.nvim_buf_is_valid(buf) then
    return
  end

  if vim.bo[buf].buftype == "" and vim.api.nvim_buf_get_name(buf) == "" then
    vim.bo[buf].buflisted = false
    vim.bo[buf].bufhidden = "wipe"
  end
end

local function set_winbar(win, terminal, maximized)
  local name = terminal.name:gsub("%%", "%%%%")
  vim.wo[win].winbar = " " .. name .. (maximized and " (maximized) | :UC to restore " or " ")
end

local function start_terminal(workspace, index)
  local command, cwd, family = workspace.command, workspace.root, workspace.family
  -- Start the terminal in an unlisted scratch buffer so splits do not reuse
  -- a code buffer.
  vim.cmd("enew")

  local scratch = vim.api.nvim_get_current_buf()
  mark_scratch_buffer(scratch)

  vim.cmd("lcd " .. vim.fn.fnameescape(cwd))
  local tracking = require("config.ai_grid_usage").prepare(family, vim.fn.exepath(command))
  if tracking then
    local job = vim.fn.jobstart(tracking.argv, { term = true, cwd = cwd })
    if job <= 0 then
      vim.notify("Could not start " .. family .. " session.", vim.log.levels.ERROR)
    else
      require("config.ai_grid_usage").track(vim.api.nvim_get_current_buf(), tracking, index)
    end
  else
    vim.cmd("terminal " .. command)
  end

  local buf = vim.api.nvim_get_current_buf()

  vim.bo[buf].buflisted = false
  vim.bo[buf].bufhidden = "wipe"

  vim.b[buf].ai_workspace = true
  vim.b[buf].ai_project_root = cwd
  vim.b[buf].ai_family = family
  vim.b[buf].ai_session_index = index
  vim.b[buf].ai_session_total = workspace.count

  local terminal = {
    win = vim.api.nvim_get_current_win(),
    buf = buf,
    index = index,
    name = string.format("%s grid %d · %d/%d", family, workspace.number, index, workspace.count),
  }
  if vim.bo[buf].buftype == "terminal" then
    vim.api.nvim_create_autocmd("TermClose", {
      buffer = buf,
      once = true,
      callback = function()
        terminal.exit_status = vim.v.event.status == 0 and "exited" or "failed"
      end,
    })
  end

  vim.wo.number = false
  vim.wo.relativenumber = false
  vim.wo.signcolumn = "no"
  set_winbar(terminal.win, terminal)

  pcall(vim.cmd, "stopinsert")

  return terminal
end

local function remove_workspace_record(family, target)
  local entries = workspaces[family] or {}

  for i = #entries, 1, -1 do
    if entries[i] == target then
      table.remove(entries, i)
      return
    end
  end
end

local function cleanup_workspace(workspace)
  if not workspace or workspace.closing then
    return false
  end

  workspace.closing = true

  -- Closing the AI tab wipes its terminal buffers and ends their jobs.
  local tab = workspace.tab
  local origin_tab = workspace.origin_tab

  if tab and vim.api.nvim_tabpage_is_valid(tab) then
    local tabs = vim.api.nvim_list_tabpages()

    if #tabs > 1 then
      local ok, err = pcall(function()
        vim.api.nvim_set_current_tabpage(tab)
        vim.cmd("tabclose!")
      end)

      if not ok then
        workspace.closing = false
        vim.notify(
          "Could not close the " .. workspace.family .. " workspace:\n" .. tostring(err),
          vim.log.levels.WARN,
          { title = workspace.family }
        )
        return false
      end

      -- Return to the tab the user had open before starting the AI workspace.
      if origin_tab and vim.api.nvim_tabpage_is_valid(origin_tab) then
        pcall(vim.api.nvim_set_current_tabpage, origin_tab)
      end
    else
      vim.notify(
        "Cannot close the only remaining Neovim tab. Open another tab first.",
        vim.log.levels.WARN,
        { title = workspace.family }
      )
      workspace.closing = false
      return false
    end
  end

  remove_workspace_record(workspace.family, workspace)
  return true
end

local function end_family(family)
  local entries = workspaces[family] or {}

  if #entries == 0 then
    vim.notify(
      "No " .. family .. " workspace tabs are open.",
      vim.log.levels.INFO,
      { title = family }
    )
    return
  end

  -- Copy the list before closing tabs, since closing removes their records.
  local targets = {}

  for i, workspace in ipairs(entries) do
    targets[i] = workspace
  end

  local closed = 0
  for _, workspace in ipairs(targets) do
    if cleanup_workspace(workspace) then
      closed = closed + 1
    end
  end

  vim.cmd("redrawtabline")

  if closed > 0 then
    vim.notify(
      string.format("Closed %d %s workspace tab%s.", closed, family, closed == 1 and "" or "s"),
      vim.log.levels.INFO,
      { title = family }
    )
  end
end

local function create_workspace(command, display_name, count)
  count = tonumber(count)

  if not count or count < 1 or count > MAX_SESSIONS or count ~= math.floor(count) then
    vim.notify(
      display_name .. " session count must be a whole number between 1 and " .. MAX_SESSIONS .. ".",
      vim.log.levels.WARN
    )
    return
  end

  if vim.fn.executable(command) ~= 1 then
    vim.notify(
      command .. " was not found in PATH.",
      vim.log.levels.ERROR,
      { title = display_name }
    )
    return
  end

  local root = require("config.ai_project").root()
  local origin_tab = vim.api.nvim_get_current_tabpage()

  -- Create a dedicated tab for the terminal sessions.
  vim.cmd("tabnew")

  local workspace_tab = vim.api.nvim_get_current_tabpage()
  local initial_scratch = vim.api.nvim_get_current_buf()

  vim.t.ai_workspace = true
  vim.t.ai_family = display_name
  vim.t.ai_project_root = root

  mark_scratch_buffer(initial_scratch)

  grid_numbers[display_name] = grid_numbers[display_name] + 1
  local workspace = {
    family = display_name,
    command = command,
    tab = workspace_tab,
    origin_tab = origin_tab,
    root = root,
    count = count,
    number = grid_numbers[display_name],
    terminals = {},
  }

  table.insert(workspaces[display_name], workspace)

  -- Start the first session in the tab's initial window.
  local first = start_terminal(workspace, 1)

  table.insert(workspace.terminals, first)

  if count == 1 then
    pcall(vim.cmd, "stopinsert")
    vim.cmd("redrawtabline")
    return workspace
  end

  local first_column = { first.win }

  -- 2 sessions: one column with two rows.
  -- 3-8 sessions: two columns, balanced as evenly as possible.
  local use_two_columns = count >= 3
  local first_column_count = use_two_columns and math.ceil(count / 2) or count
  local current = first.win

  for i = 2, first_column_count do
    vim.api.nvim_set_current_win(current)
    vim.cmd("belowright split")

    local terminal = start_terminal(workspace, i)

    current = terminal.win
    table.insert(first_column, terminal.win)
    table.insert(workspace.terminals, terminal)
  end

  if use_two_columns then
    local remaining = count - first_column_count

    for i = 1, remaining do
      vim.api.nvim_set_current_win(first_column[i])
      vim.cmd("rightbelow vsplit")

      local session_index = first_column_count + i
      local terminal = start_terminal(workspace, session_index)

      table.insert(workspace.terminals, terminal)
    end
  end

  -- Give the terminal splits equal space.
  vim.cmd("wincmd =")

  if workspace.terminals[1] and vim.api.nvim_win_is_valid(workspace.terminals[1].win) then
    vim.api.nvim_set_current_win(workspace.terminals[1].win)
  end

  pcall(vim.cmd, "stopinsert")
  vim.cmd("redrawtabline")
  return workspace
end

local function complete_count()
  local values = {}

  for i = 1, MAX_SESSIONS do
    table.insert(values, tostring(i))
  end

  return values
end

local function create_command_alias(alias_name, actual_name)
  vim.cmd(string.format(
    [[cnoreabbrev <expr> %s getcmdtype() ==# ':' && getcmdline() ==# '%s' ? '%s' : '%s']],
    alias_name,
    alias_name,
    actual_name,
    alias_name
  ))
end

local function create_family(command, display_name, command_name)
  vim.api.nvim_create_user_command(command_name, function(opts)
    create_workspace(command, display_name, opts.args ~= "" and opts.args or 1)
  end, {
    nargs = "?",
    complete = complete_count,
    desc = "Open multiple " .. display_name .. " sessions",
  })

  for i = 1, MAX_SESSIONS do
    local session_count = i
    local actual_name = command_name .. session_count
    local alias_name = command_name .. "_" .. session_count

    vim.api.nvim_create_user_command(actual_name, function()
      create_workspace(command, display_name, session_count)
    end, {
      desc = string.format("Open %d %s sessions", session_count, display_name),
    })

    -- Use command-line abbreviations for aliases containing underscores.
    create_command_alias(alias_name, actual_name)
  end

  local end_command = command_name .. "End"
  local end_alias = command_name .. "_End"

  vim.api.nvim_create_user_command(end_command, function()
    end_family(display_name)
  end, {
    desc = "Close all " .. display_name .. " workspace tabs",
  })

  create_command_alias(end_alias, end_command)
end

-- ============================================================================
-- Focus and enlarge sessions that are already running.
-- ============================================================================

local function active_workspace(family)
  local entries = workspaces[family] or {}
  local here = vim.api.nvim_get_current_tabpage()
  for i = #entries, 1, -1 do
    local ws = entries[i]
    if ws.tab == here and vim.api.nvim_tabpage_is_valid(ws.tab) then
      return ws
    end
  end
  for i = #entries, 1, -1 do
    local ws = entries[i]
    if ws.tab and vim.api.nvim_tabpage_is_valid(ws.tab) and not ws.closing then
      return ws
    end
  end
  return nil
end

-- Show the same terminal in a floating window without changing the split grid.
local function zoom_config()
  local reserved = vim.o.cmdheight
    + ((vim.o.laststatus == 0) and 0 or 1)
    + ((vim.o.showtabline == 0) and 0 or 1)
  return {
    relative = "editor",
    row = 0,
    col = 0,
    width = math.max(1, vim.o.columns),
    height = math.max(1, vim.o.lines - reserved),
    style = "minimal",
    border = "none",
    focusable = true,
    zindex = 150,
  }
end

local function terminal_is_open(terminal)
  return terminal and vim.api.nvim_buf_is_valid(terminal.buf) and vim.bo[terminal.buf].buftype == "terminal"
end

local function terminal_window(terminal, excluded)
  local win = terminal.win
  if win ~= excluded and vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == terminal.buf then
    return win
  end
  for _, other in ipairs(vim.fn.win_findbuf(terminal.buf)) do
    if other ~= excluded and vim.api.nvim_win_is_valid(other) then return other end
  end
end

local function unzoom(ws)
  if not ws or not ws.zoom then
    return
  end
  local saved = ws.zoom
  local target = ws.terminals[saved.index]
  local win = terminal_is_open(target) and terminal_window(target, saved.float)
  if not win and vim.api.nvim_win_is_valid(saved.float) then return end
  ws.zoom = nil
  if not vim.api.nvim_tabpage_is_valid(ws.tab) then
    return
  end
  pcall(vim.api.nvim_set_current_tabpage, ws.tab)
  if saved.float and vim.api.nvim_win_is_valid(saved.float) then
    -- The grid still displays the terminal, so closing the float keeps it running.
    pcall(vim.api.nvim_win_close, saved.float, true)
  end
  if win then pcall(vim.api.nvim_set_current_win, win) end
  pcall(vim.cmd, "stopinsert")
end

local function focus_terminal(workspace, terminal)
  unzoom(workspace)
  local win = terminal_window(terminal)
  if not win then return nil, "The grid session has no open window." end
  local ok, err = pcall(vim.api.nvim_set_current_win, win)
  if not ok then return nil, tostring(err) end
  pcall(vim.cmd, "stopinsert")
  return true
end

local function find_terminal(id)
  for _, family in ipairs({ "Codex", "Claude" }) do
    for _, workspace in ipairs(workspaces[family]) do
      for _, terminal in ipairs(workspace.terminals) do
        if terminal.buf == id and not workspace.closing and terminal_is_open(terminal) then
          return workspace, terminal
        end
      end
    end
  end
end

function M.list()
  local sessions = {}
  local usage = require("config.ai_grid_usage")
  for _, family in ipairs({ "Codex", "Claude" }) do
    for _, workspace in ipairs(workspaces[family]) do
      if not workspace.closing then
        for _, terminal in ipairs(workspace.terminals) do
          if terminal_is_open(terminal) then
            local tokens, status = usage.get(terminal.buf)
            sessions[#sessions + 1] = {
              id = terminal.buf,
              family = family,
              root = workspace.root,
              name = terminal.name,
              kind = "grid",
              grid = workspace.number,
              index = terminal.index,
              status = terminal.exit_status or status or "running",
              usage_kind = family == "Codex" and "total" or nil,
              tokens = tokens,
            }
          end
        end
      end
    end
  end
  return sessions
end

function M.focus(id)
  local workspace, terminal = find_terminal(id)
  if not terminal then return nil, "The grid session is no longer open." end
  return focus_terminal(workspace, terminal)
end

function M.rename(id, name)
  local workspace, terminal = find_terminal(id)
  if not terminal then return nil, "The grid session is no longer open." end
  if type(name) ~= "string" or vim.trim(name) == "" or name:find("[%c]") then
    return nil, "Enter a session name on one line."
  end

  terminal.name = vim.trim(name)
  for _, win in ipairs(vim.fn.win_findbuf(terminal.buf)) do
    if vim.api.nvim_win_is_valid(win) then
      set_winbar(win, terminal, workspace.zoom and workspace.zoom.float == win)
    end
  end
  return true
end

function M.close(id)
  local workspace, terminal = find_terminal(id)
  if not terminal then return nil, "The grid session is no longer open." end
  -- Wiping the selected terminal stops its process and removes its views.
  local ok, err = pcall(vim.api.nvim_buf_delete, terminal.buf, { force = true })
  if not ok then return nil, tostring(err) end
  if workspace.zoom and workspace.zoom.index == terminal.index then workspace.zoom = nil end
  for _, other in ipairs(workspace.terminals) do
    if terminal_is_open(other) then return true end
  end
  if vim.api.nvim_tabpage_is_valid(workspace.tab) then
    local tab = vim.t[workspace.tab]
    tab.ai_workspace, tab.ai_family, tab.ai_project_root = nil, nil, nil
  end
  remove_workspace_record(workspace.family, workspace)
  vim.cmd("redrawtabline")
  return true
end

local function select_session(family, index, maximize)
  local ws = active_workspace(family)
  if not ws then
    vim.notify("Open " .. family .. " sessions first, for example with :" .. family .. " 8.", vim.log.levels.WARN)
    return
  end

  local target = ws.terminals[index]
  if not terminal_is_open(target) then
    vim.notify(family .. " session " .. index .. " is not open in that workspace.", vim.log.levels.WARN)
    return
  end

  local focused, err = focus_terminal(ws, target)
  if not focused then
    vim.notify(err, vim.log.levels.WARN)
    return
  end

  if maximize then
    if ws.zoom then
      vim.notify("The enlarged session has no grid window to return to.", vim.log.levels.WARN)
      return
    end
    local ok, float_or_error = pcall(vim.api.nvim_open_win, target.buf, true, zoom_config())
    if not ok then
      vim.notify("Could not maximize " .. family .. " session: " .. tostring(float_or_error), vim.log.levels.ERROR)
      return
    end
    local float = float_or_error
    ws.zoom = { float = float, index = index }
    vim.wo[float].number = false
    vim.wo[float].relativenumber = false
    vim.wo[float].signcolumn = "no"
    set_winbar(float, target, true)
  end

  -- Stay in normal mode for navigation commands; press i to enter terminal input.
  pcall(vim.cmd, "stopinsert")
end

local function restore_active_layout()
  local tab = vim.api.nvim_get_current_tabpage()
  for _, family in ipairs({ "Codex", "Claude" }) do
    for _, ws in ipairs(workspaces[family]) do
      if ws.tab == tab and ws.zoom then
        unzoom(ws)
        return
      end
    end
  end
  -- Allow :UC from the normal coding tab to restore the last zoomed AI tab.
  for _, family in ipairs({ "Codex", "Claude" }) do
    for i = #workspaces[family], 1, -1 do
      local ws = workspaces[family][i]
      if ws.zoom and vim.api.nvim_tabpage_is_valid(ws.tab) then
        unzoom(ws)
        return
      end
    end
  end
  vim.notify("No maximized AI session to restore.", vim.log.levels.INFO)
end

local function command_with_lowercase(name, callback, desc)
  vim.api.nvim_create_user_command(name, callback, { desc = desc })
  create_command_alias(name:lower(), name)
end

local function setup_agent_shortcuts()
  for i = 1, MAX_SESSIONS do
    local idx = i
    command_with_lowercase("CT" .. idx, function()
      select_session("Codex", idx, false)
    end, "Focus existing Codex session " .. i)

    command_with_lowercase("CCT" .. idx, function()
      select_session("Claude", idx, false)
    end, "Focus existing Claude session " .. i)

    command_with_lowercase("MC" .. idx, function()
      select_session("Codex", idx, true)
    end, "Maximize existing Codex session " .. i)

    command_with_lowercase("MCC" .. idx, function()
      select_session("Claude", idx, true)
    end, "Maximize existing Claude session " .. i)
  end
  command_with_lowercase("UC", restore_active_layout, "Restore the AI session grid")
end

local function explain_voice(family)
  if family == "Codex" then
    vim.notify(
      "Codex voice: focus the Codex terminal, enter terminal input mode (i), " ..
      "then press F8 if your Codex CLI version supports voice. " ..
      "Try /voice settings inside Codex. Update Codex if the feature is missing.",
      vim.log.levels.INFO, { title = "Codex voice" }
    )
  else
    vim.notify(
      "For Windows dictation, focus the Claude terminal, enter input mode (i), " ..
      "then press Win+H. Voice typing depends on Windows support and terminal focus.",
      vim.log.levels.INFO, { title = "Claude dictation" }
    )
  end
end

local function setup_voice_shortcuts()
  command_with_lowercase("CodexVoice", function()
    if create_workspace("codex", "Codex", 1) then
      vim.schedule(function() explain_voice("Codex") end)
    end
  end, "Open a Codex session with voice instructions")
  command_with_lowercase("ClaudeVoice", function()
    if create_workspace("claude", "Claude", 1) then
      vim.schedule(function() explain_voice("Claude") end)
    end
  end, "Open Claude Code session for Windows dictation")
  command_with_lowercase("VoiceHelp", function()
    explain_voice("Codex")
    explain_voice("Claude")
  end, "Voice instructions for Codex and Claude Code")
end

function M.setup()
  create_family("codex", "Codex", "Codex")
  create_family("claude", "Claude", "Claude")
  setup_agent_shortcuts()
  setup_voice_shortcuts()

  vim.api.nvim_create_autocmd("VimResized", {
    group = vim.api.nvim_create_augroup("UserAIWorkspaceZoom", { clear = true }),
    callback = function()
      for _, family in ipairs({ "Codex", "Claude" }) do
        for _, ws in ipairs(workspaces[family]) do
          local zoom = ws.zoom
          if zoom and zoom.float and vim.api.nvim_win_is_valid(zoom.float) then
            pcall(vim.api.nvim_win_set_config, zoom.float, zoom_config())
          end
        end
      end
    end,
  })
end

return M
