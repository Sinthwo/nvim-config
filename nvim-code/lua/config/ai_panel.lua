local M = {}
local panels = {}
local uv = vim.uv or vim.loop
local names = { Codex = 'codex', Claude = 'claude' }

local function redraw() vim.cmd('redrawstatus') end
local function root()
  local buf = vim.api.nvim_get_current_buf()
  if vim.bo[buf].buftype ~= '' then
    for _, candidate in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_valid(candidate) and vim.bo[candidate].buflisted and vim.bo[candidate].buftype == '' then
        buf = candidate
        break
      end
    end
  end
  return require('config.project').root(buf)
end
local function key(family, dir) return family .. '\n' .. dir end
local function active_window(panel)
  for _, win in ipairs(vim.fn.win_findbuf(panel.buf)) do
    if vim.api.nvim_win_is_valid(win) then return win end
  end
end
local function show(panel, focus)
  if not vim.api.nvim_buf_is_valid(panel.buf) then return end
  local existing = active_window(panel)
  if existing then
    if focus then vim.api.nvim_set_current_win(existing); vim.cmd('startinsert') end
    return
  end
  local tab = panel.tab
  if not vim.api.nvim_tabpage_is_valid(tab) or tab ~= vim.api.nvim_get_current_tabpage() then
    vim.notify(panel.family .. ' finished in ' .. panel.root .. '; use :' .. panel.family .. 'Prompt to open it.', vim.log.levels.INFO)
    return
  end
  local win = vim.api.nvim_open_win(panel.buf, focus, { split = 'below', win = 0, height = math.max(4, math.min(15, math.floor(vim.o.lines * 0.35))) })
  vim.wo[win].number, vim.wo[win].relativenumber, vim.wo[win].signcolumn = false, false, 'no'
  vim.wo[win].winbar = ' ' .. panel.family .. ' | :AIHide to hide | :AIStop to end '
  if focus then vim.cmd('startinsert') end
end
local function hide(panel)
  local win = active_window(panel)
  if win then
    if #vim.api.nvim_tabpage_list_wins(vim.api.nvim_win_get_tabpage(win)) <= 1 then
      vim.notify('Cannot hide the only window.', vim.log.levels.WARN)
      return
    end
    vim.api.nvim_win_close(win, true)
  end
end
local function consume(panel)
  if not panel.event_file then return end
  local fd = io.open(panel.event_file, 'rb')
  if not fd then return end
  fd:seek('set', panel.offset)
  local bytes = fd:read('*a') or ''
  fd:close()
  local complete = bytes:match('^.*()\n')
  if not complete then return end
  panel.offset = panel.offset + complete
  for line in bytes:sub(1, complete):gmatch('[^\n]+') do
    local ok, event = pcall(vim.json.decode, line)
    if ok and type(event) == 'table' then
      if event.event == 'working' then panel.status = 'working'
      elseif event.event == 'complete' then
        panel.status = 'finished'
        if event.clear_usage == true then panel.tokens = nil end
        show(panel, false)
      elseif event.event == 'attention' then panel.status = 'attention'; show(panel, false)
      elseif event.event == 'failed' then panel.status = 'failed'; show(panel, false)
      elseif event.event == 'usage' and type(event.tokens) == 'number' and event.tokens >= 0
        and ((panel.family == 'Codex' and event.kind == 'total') or (panel.family == 'Claude' and event.kind == 'context')) then
        panel.tokens = event.tokens
      elseif event.event == 'usage_unavailable' then panel.tokens = nil
      end
    end
  end
  redraw()
end
local function cleanup(panel)
  if panel.timer then panel.timer:stop(); panel.timer:close(); panel.timer = nil end
  if panel.event_file then pcall(uv.fs_unlink, panel.event_file) end
  if panel.settings_file then pcall(uv.fs_unlink, panel.settings_file) end
end
local function start(family, dir)
  local command = names[family]
  local exe = vim.fn.exepath(command)
  if exe == '' then vim.notify(command .. ' is not on PATH.', vim.log.levels.ERROR); return end
  local node = vim.fn.exepath('node')
  local script = vim.fs.joinpath(vim.fn.stdpath('config'), 'scripts', 'ai-panel-event.js')
  local panel = { family = family, root = dir, tab = vim.api.nvim_get_current_tabpage(), status = 'open', offset = 0 }
  local argv = { exe }
  if node ~= '' and vim.fn.filereadable(script) == 1 then
    panel.event_file = vim.fn.tempname()
    if family == 'Codex' then
      -- Per-process override: does not alter the user's global Codex configuration.
      vim.list_extend(argv, { '-c', 'notify=' .. vim.json.encode({ node, script, 'codex', panel.event_file }) })
    else
      local quoted = 'node "' .. script:gsub('\\', '/') .. '" claude "' .. panel.event_file:gsub('\\', '/') .. '"'
      local hook = { { hooks = { { type = 'command', command = quoted, timeout = 5 } } } }
      panel.settings_file = vim.fn.tempname() .. '.json'
      local status_command = 'node "' .. script:gsub('\\', '/') .. '" claude-status "' .. panel.event_file:gsub('\\', '/') .. '"'
      local settings = { hooks = { UserPromptSubmit = hook, Stop = hook, StopFailure = hook, PermissionRequest = hook, Notification = hook }, statusLine = { type = 'command', command = status_command } }
      local ok = pcall(vim.fn.writefile, { vim.json.encode(settings) }, panel.settings_file)
      if not ok then cleanup(panel); vim.notify('Could not create Claude hook settings.', vim.log.levels.ERROR); return end
      vim.list_extend(argv, { '--settings', panel.settings_file })
    end
  else
    vim.notify('Node.js or the panel event helper is unavailable; automatic reopening is disabled.', vim.log.levels.WARN)
  end
  panel.buf = vim.api.nvim_create_buf(false, true)
  vim.bo[panel.buf].bufhidden = 'hide'
  panels[key(family, dir)] = panel
  show(panel, true)
  local ok, job = pcall(vim.fn.jobstart, argv, {
    term = true, cwd = dir, env = panel.event_file and { NVIM_AI_PANEL_EVENT = panel.event_file } or {},
    on_exit = function(_, code)
      vim.schedule(function()
        panel.status = panel.stopped and 'stopped' or (code == 0 and 'closed' or 'failed')
        cleanup(panel)
        if panels[key(family, dir)] == panel then panels[key(family, dir)] = nil end
        redraw()
        if code ~= 0 and not panel.stopped then show(panel, false) end
      end)
    end,
  })
  if not ok or job <= 0 then
    cleanup(panel); panels[key(family, dir)] = nil
    vim.notify('Could not start ' .. family .. ': ' .. tostring(job), vim.log.levels.ERROR)
    return
  end
  panel.job = job
  if panel.event_file then
    panel.timer = uv.new_timer()
    panel.timer:start(500, 500, vim.schedule_wrap(function() consume(panel) end))
  end
  redraw()
end
function M.open(family)
  local dir = root()
  local panel = panels[key(family, dir)]
  if panel and vim.api.nvim_buf_is_valid(panel.buf) then panel.tab = vim.api.nvim_get_current_tabpage(); show(panel, true)
  else start(family, dir) end
end
local function current_panel()
  local buf = vim.api.nvim_get_current_buf()
  for _, panel in pairs(panels) do if panel.buf == buf then return panel end end
  return nil
end
function M.status()
  local dir = root()
  local parts = {}
  for _, family in ipairs({ 'Codex', 'Claude' }) do
    local panel = panels[key(family, dir)]
    if panel then
      local label = family == 'Codex' and 'total' or 'context'
      local amount = panel.tokens and tostring(panel.tokens) or '—'
      parts[#parts + 1] = family .. ' ' .. panel.status .. ' | ' .. label .. ' ' .. amount
    end
  end
  return table.concat(parts, '  ')
end
function M.setup()
  for _, family in ipairs({ 'Codex', 'Claude' }) do
    vim.api.nvim_create_user_command(family .. 'Prompt', function() M.open(family) end, { desc = 'Open ' .. family .. ' bottom panel' })
    vim.cmd(string.format([[cnoreabbrev <expr> %s_Prompt getcmdtype() ==# ':' && getcmdline() ==# '%s_Prompt' ? '%sPrompt' : '%s_Prompt']], family, family, family, family))
  end
  vim.api.nvim_create_user_command('AIHide', function()
    local panel = current_panel()
    if panel then hide(panel) else vim.notify('Focus an AI panel first.', vim.log.levels.INFO) end
  end, { desc = 'Hide AI panel without stopping it' })
  vim.api.nvim_create_user_command('AIStop', function()
    local panel = current_panel()
    if panel and panel.job then panel.stopped = true; vim.fn.jobstop(panel.job) else vim.notify('Focus a running AI panel first.', vim.log.levels.INFO) end
  end, { desc = 'Stop the focused AI panel' })
end
return M
