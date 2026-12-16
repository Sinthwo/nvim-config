local M = {}
local panels = {}
local api = vim.api
local uv = vim.uv or vim.loop
local names = { Codex = 'codex', Claude = 'claude' }
local project = require('config.ai_project')

local function redraw() vim.cmd('redrawstatus') end
local function key(family, dir)
  return family .. '\n' .. project.key(dir)
end

local function active_window(panel)
  for _, win in ipairs(vim.fn.win_findbuf(panel.buf)) do
    if api.nvim_win_is_valid(win) then return win end
  end
end

local function set_winbar(panel, win)
  local label = panel.name:gsub('%%', '%%%%')
  vim.wo[win].winbar = ' ' .. label .. ' | :AIHide to hide | :AIStop to end '
end

local function project_tab(panel, tab)
  return api.nvim_tabpage_is_valid(tab)
    and not vim.t[tab].ai_workspace
    and project.key(project.root(tab)) == project.key(panel.root)
end

local function focus_tab(panel)
  if project_tab(panel, panel.tab) then return panel.tab end
  local current = api.nvim_get_current_tabpage()
  if project_tab(panel, current) then return current end
  for _, tab in ipairs(api.nvim_list_tabpages()) do
    if project_tab(panel, tab) then return tab end
  end

  vim.cmd('tabnew')
  local tab = api.nvim_get_current_tabpage()
  vim.t[tab].ai_project_root = panel.root
  if vim.fn.isdirectory(panel.root) == 1 then
    api.nvim_cmd({ cmd = 'tcd', args = { panel.root } }, {})
  end
  return tab
end

local function show(panel, focus)
  if not api.nvim_buf_is_valid(panel.buf) then return nil, 'This AI panel is closed.' end
  local existing = active_window(panel)
  if existing then
    if focus then
      api.nvim_set_current_win(existing)
      vim.cmd('startinsert')
    end
    return true
  end
  if not focus and (panel.tab ~= api.nvim_get_current_tabpage() or not project_tab(panel, panel.tab)) then
    vim.notify(panel.name .. ' (' .. panel.status .. ') in ' .. panel.root .. '. Use :AISessions to focus it.', vim.log.levels.INFO)
    return
  end

  local ok, win = pcall(function()
    if focus then
      panel.tab = focus_tab(panel)
      api.nvim_set_current_tabpage(panel.tab)
    end
    local base = api.nvim_get_current_win()
    if api.nvim_win_get_config(base).relative ~= '' then
      for _, candidate in ipairs(api.nvim_tabpage_list_wins(panel.tab)) do
        if api.nvim_win_get_config(candidate).relative == '' then
          base = candidate
          break
        end
      end
    end
    return api.nvim_open_win(panel.buf, focus, {
      split = 'below',
      win = base,
      height = math.max(4, math.min(15, math.floor(vim.o.lines * 0.35))),
    })
  end)
  if not ok then return nil, 'Could not open the AI panel. ' .. tostring(win) end

  vim.wo[win].number, vim.wo[win].relativenumber, vim.wo[win].signcolumn = false, false, 'no'
  set_winbar(panel, win)
  if focus then vim.cmd('startinsert') end
  return true
end

local function hide(panel)
  local win = active_window(panel)
  if win then
    if #api.nvim_tabpage_list_wins(api.nvim_win_get_tabpage(win)) <= 1 then
      vim.notify('Cannot hide the only window.', vim.log.levels.WARN)
      return
    end
    api.nvim_win_close(win, true)
  end
end
local function consume(panel)
  if not panel.event_file or panel.stopped or not api.nvim_buf_is_valid(panel.buf) then return end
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
local function stop_timer(panel)
  if panel.timer then
    panel.timer:stop()
    panel.timer:close()
    panel.timer = nil
  end
end

local function cleanup(panel)
  stop_timer(panel)
  if panel.event_file then pcall(uv.fs_unlink, panel.event_file); panel.event_file = nil end
  if panel.settings_file then pcall(uv.fs_unlink, panel.settings_file); panel.settings_file = nil end
end

local function forget(panel)
  local panel_key = key(panel.family, panel.root)
  if panels[panel_key] == panel then panels[panel_key] = nil end
end

local function discard(panel)
  if not api.nvim_buf_is_valid(panel.buf) then return end
  for _, win in ipairs(vim.fn.win_findbuf(panel.buf)) do
    if api.nvim_win_is_valid(win)
      and #api.nvim_tabpage_list_wins(api.nvim_win_get_tabpage(win)) > 1 then
      pcall(api.nvim_win_close, win, true)
    end
  end
  pcall(api.nvim_buf_delete, panel.buf, { force = true })
end

local function start(family, dir)
  local command = names[family]
  local exe = vim.fn.exepath(command)
  if exe == '' then vim.notify(command .. ' is not on PATH.', vim.log.levels.ERROR); return end
  local node = vim.fn.exepath('node')
  local script = vim.fs.joinpath(vim.fn.stdpath('config'), 'scripts', 'ai-panel-event.js')
  local panel = { family = family, root = dir, name = family, tab = api.nvim_get_current_tabpage(), status = 'open', offset = 0 }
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
      local ok, written = pcall(vim.fn.writefile, { vim.json.encode(settings) }, panel.settings_file)
      if not ok or written ~= 0 then
        cleanup(panel)
        vim.notify('Could not create Claude hook settings.', vim.log.levels.ERROR)
        return
      end
      vim.list_extend(argv, { '--settings', panel.settings_file })
    end
  else
    vim.notify('Node.js or the panel event helper is unavailable; automatic reopening is disabled.', vim.log.levels.WARN)
  end
  panel.buf = api.nvim_create_buf(false, true)
  vim.bo[panel.buf].bufhidden = 'hide'
  vim.b[panel.buf].ai_project_root = dir
  panels[key(family, dir)] = panel
  api.nvim_create_autocmd('BufWipeout', {
    buffer = panel.buf,
    once = true,
    callback = function()
      forget(panel)
      stop_timer(panel)
    end,
  })
  local shown, show_err = show(panel, true)
  if not shown then
    forget(panel)
    cleanup(panel)
    discard(panel)
    vim.notify(show_err, vim.log.levels.ERROR)
    return
  end
  local ok, job = pcall(vim.fn.jobstart, argv, {
    term = true, cwd = dir, env = panel.event_file and { NVIM_AI_PANEL_EVENT = panel.event_file } or nil,
    on_exit = function(_, code)
      vim.schedule(function()
        panel.status = panel.stopped and 'stopped' or (code == 0 and 'closed' or 'failed')
        forget(panel)
        cleanup(panel)
        redraw()
        if code ~= 0 and not panel.stopped then show(panel, false) end
      end)
    end,
  })
  if not ok or job <= 0 then
    forget(panel)
    cleanup(panel)
    discard(panel)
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
  local dir = project.root()
  local panel = panels[key(family, dir)]
  if panel and api.nvim_buf_is_valid(panel.buf) and not panel.stopped then
    panel.tab = api.nvim_get_current_tabpage()
    local ok, err = show(panel, true)
    if not ok then vim.notify(err, vim.log.levels.WARN) end
  else
    start(family, dir)
  end
end

local function live(panel)
  return panel.job and not panel.stopped and api.nvim_buf_is_valid(panel.buf)
end

local function find(id)
  for _, panel in pairs(panels) do
    if panel.buf == id and live(panel) then return panel end
  end
end

local function usage_kind(panel)
  return panel.family == 'Codex' and 'total' or 'context'
end

function M.list()
  local result = {}
  for _, panel in pairs(panels) do
    if live(panel) then
      result[#result + 1] = {
        id = panel.buf, family = panel.family, root = panel.root, name = panel.name,
        kind = 'panel', status = panel.status, usage_kind = usage_kind(panel), tokens = panel.tokens,
      }
    end
  end
  return result
end

function M.focus(id)
  local panel = find(id)
  if not panel then return nil, 'This AI panel is closed.' end
  return show(panel, true)
end

function M.rename(id, name)
  local panel = find(id)
  if not panel then return nil, 'This AI panel is closed.' end
  if type(name) ~= 'string' or vim.trim(name) == '' or name:find('%c') then
    return nil, 'Enter a single-line session name.'
  end
  panel.name = vim.trim(name)
  for _, win in ipairs(vim.fn.win_findbuf(panel.buf)) do
    if api.nvim_win_is_valid(win) then set_winbar(panel, win) end
  end
  redraw()
  return true
end

local function stop(panel)
  panel.stopped = true
  local ok, result = pcall(vim.fn.jobstop, panel.job)
  if not ok or result ~= 1 then
    panel.stopped = false
    return nil, 'Could not stop this AI panel.'
  end
  redraw()
  return true
end

function M.close(id)
  local panel = find(id)
  if not panel then return nil, 'This AI panel is closed.' end
  local ok, err = stop(panel)
  if not ok then return nil, err end
  discard(panel)
  return true
end

function M.status()
  if next(panels) == nil then return '' end
  local dir = project.root()
  local parts = {}
  for _, family in ipairs({ 'Codex', 'Claude' }) do
    local panel = panels[key(family, dir)]
    if panel and live(panel) then
      local label = family == 'Codex' and 'session total' or 'input context'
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
    local panel = find(api.nvim_get_current_buf())
    if panel then hide(panel) else vim.notify('Focus an AI panel first.', vim.log.levels.INFO) end
  end, { desc = 'Hide AI panel without stopping it' })
  vim.api.nvim_create_user_command('AIStop', function()
    local panel = find(api.nvim_get_current_buf())
    if not panel then
      vim.notify('Focus a running AI panel first.', vim.log.levels.INFO)
      return
    end
    local ok, err = stop(panel)
    if not ok then vim.notify(err, vim.log.levels.WARN) end
  end, { desc = 'Stop the focused AI panel' })
end
return M
