-- nvim --headless -u NONE -i NONE -n -l tools/verify-ai-controls.lua
-- Real terminal buffers and simulated process jobs stand in for both AI CLIs.
package.path = './nvim-code/lua/?.lua;' .. package.path

local api = vim.api
local config = vim.fs.joinpath(vim.fn.getcwd(), 'nvim-code')
vim.opt.runtimepath:prepend(config)
local fixture = vim.fn.tempname()
local root_a = vim.fs.joinpath(fixture, 'Alpha project [fixture]')
local root_b = vim.fs.joinpath(fixture, "Beta project's folder")
local original = {
  stdpath = vim.fn.stdpath,
  exepath = vim.fn.exepath,
  executable = vim.fn.executable,
  jobstart = vim.fn.jobstart,
  jobstop = vim.fn.jobstop,
  jobwait = vim.fn.jobwait,
  select = vim.ui.select,
  input = vim.ui.input,
  notify = vim.notify,
}
local launched = {}
local notices = {}

local function path_key(path)
  local normalized = vim.fs.normalize(vim.uv.fs_realpath(path) or path, { expand_env = false })
  return vim.fn.has('win32') == 1 and vim.fn.tolower(normalized) or normalized
end

local function session_for(provider, id)
  for _, entry in ipairs(provider.list()) do
    if entry.id == id then return entry end
  end
end

local function launched_in(root)
  local result = {}
  for _, item in ipairs(launched) do
    if path_key(item.cwd) == path_key(root) then result[#result + 1] = item end
  end
  return result
end

local function choose(id, kind)
  return function(items)
    for _, item in ipairs(items) do
      if type(item) == 'table' and item.id == id and item.kind == kind then return item end
    end
    error('Missing ' .. kind .. ' picker row for buffer ' .. id)
  end
end

local function pick(steps, input)
  local index = 0
  vim.ui.select = function(items, opts, callback)
    index = index + 1
    local item = steps[index]
    assert(item ~= nil, 'Unexpected picker prompt')
    if type(item) == 'function' then item = item(items, opts) end
    if not item then
      callback(nil)
      return
    end
    for selected, value in ipairs(items) do
      if value == item then callback(item, selected); return end
    end
    error('Missing picker option ' .. vim.inspect(item))
  end
  vim.ui.input = function(_, callback)
    assert(input ~= nil, 'Unexpected rename prompt')
    callback(input or nil)
  end
  local ok, err = pcall(vim.cmd, 'AISessions')
  vim.ui.select, vim.ui.input = original.select, original.input
  assert(ok, err)
  assert(index == #steps, 'Picker stopped before handling all selected actions')
end

local function write_event(item, event)
  assert(item.event_file, 'Missing event file for simulated CLI notification')
  assert(vim.fn.writefile({ vim.json.encode(event) }, item.event_file, 'a') == 0)
end

local function setup_jobs()
  vim.fn.stdpath = function(kind)
    if kind == 'config' then return config end
    if kind == 'state' then return vim.fs.joinpath(fixture, 'state') end
    return original.stdpath(kind)
  end
  vim.fn.exepath = function(name)
    if name == 'codex' or name == 'claude' or name == 'node' then return 'fixture-' .. name end
    return original.exepath(name)
  end
  vim.fn.executable = function(name)
    if name == 'codex' or name == 'claude' or name:match('^fixture%-') then return 1 end
    return original.executable(name)
  end
  local function stop(job)
    local item = launched[job]
    if not item or not item.active then return 0 end
    item.active = false
    if item.opts.on_exit then item.opts.on_exit(job, 0, 'exit') end
    return 1
  end
  vim.fn.jobstart = function(argv, opts)
    assert((type(argv) == 'table' and argv[1]:match('^fixture%-')) or argv == 'claude',
      'Unexpected launch in AI controls fixture')
    assert(opts.term, 'AI sessions launch into real terminal buffers')
    local event_file = opts.env and opts.env.NVIM_AI_PANEL_EVENT
    if not event_file and type(argv) == 'table' then
      for _, arg in ipairs(argv) do
        local notification = arg:match('^notify=(.*)$')
        if notification then event_file = vim.json.decode(notification)[4] end
      end
    end
    local buf = api.nvim_get_current_buf()
    api.nvim_open_term(buf, {})
    local job = #launched + 1
    vim.b[buf].terminal_job_id = job
    launched[job] = {
      job = job, id = buf, cwd = opts.cwd or vim.fn.getcwd(),
      event_file = event_file, active = true, opts = opts,
    }
    api.nvim_create_autocmd('BufWipeout', {
      buffer = buf,
      once = true,
      callback = function() stop(job) end,
    })
    return job
  end
  vim.fn.jobstop = stop
  vim.fn.jobwait = function(jobs)
    local results = {}
    for index, job in ipairs(jobs) do
      local item = launched[job]
      results[index] = item and (item.active and -1 or 0) or -3
    end
    return results
  end
  vim.notify = function(message) notices[#notices + 1] = message end
end

local function start_project(root)
  vim.cmd('WorkspaceOpen ' .. vim.fn.fnameescape(root))
  local tab = api.nvim_get_current_tabpage()
  vim.cmd('CodexPrompt')
  vim.cmd('AIHide')
  vim.cmd('ClaudePrompt')
  vim.cmd('AIHide')
  vim.cmd('Codex 2')
  vim.cmd('Claude 1')
  assert(#launched_in(root) == 5, 'Every panel and grid session launches in its project')
  return tab
end

local function verify()
  vim.g.mapleader = ' '
  vim.o.lines, vim.o.columns = 42, 120
  vim.fn.mkdir(root_a, 'p')
  vim.fn.mkdir(root_b, 'p')
  setup_jobs()
  require('config.workspace').setup()
  local panels = require('config.ai_panel')
  local grids = require('config.ai_sessions')
  panels.setup()
  grids.setup()
  require('config.ai_controls').setup()
  assert(vim.fn.exists(':AISessions') == 2, 'Session picker command is available')

  local tab_a = start_project(root_a)
  local tab_b = start_project(root_b)
  local project_a = launched_in(root_a)
  local project_b = launched_in(root_b)
  assert(#panels.list() == 4 and #grids.list() == 6, 'Two projects provide ten distinct session choices')
  local claude_a, grid_a, sibling_a = project_a[2].id, project_a[3].id, project_a[4].id
  local codex_b, grid_b = project_b[1].id, project_b[3].id
  assert(session_for(panels, claude_a).family == 'Claude', 'Claude panel has its provider identity')
  assert(session_for(grids, grid_b).family == 'Codex', 'Codex grid has its provider identity')
  local claude_grid = session_for(grids, project_a[5].id)
  assert(claude_grid.family == 'Claude' and claude_grid.status == 'running',
    'An untracked Claude grid has its provider identity and process status')

  write_event(project_a[2], { event = 'attention' })
  write_event(project_a[2], { event = 'usage', kind = 'context', tokens = 71 })
  write_event(project_b[3], { event = 'complete' })
  write_event(project_b[3], { event = 'usage', kind = 'total', tokens = 312 })
  assert(vim.wait(3000, function()
    return session_for(panels, claude_a).tokens == 71 and session_for(grids, grid_b).tokens == 312
  end, 20), 'Both providers receive their own simulated usage')
  assert(session_for(panels, claude_a).status == 'attention', 'Provider status updates after an event')
  assert(#vim.fn.win_findbuf(claude_a) == 0, 'Attention in another project leaves its panel hidden')

  pick({
    function(items, opts)
      local claude = choose(claude_a, 'panel')(items)
      local codex = choose(grid_b, 'grid')(items)
      local claude_text = opts.format_item(claude):lower()
      local codex_text = opts.format_item(codex):lower()
      assert(claude_text:find('alpha project', 1, true) and claude_text:find('attention', 1, true),
        'The picker identifies project and status')
      assert(claude_text:find('input context', 1, true) and claude_text:find('71', 1, true),
        'The Claude picker row identifies input context tokens')
      assert(codex_text:find('session total', 1, true) and codex_text:find('312', 1, true),
        'The Codex picker row identifies session total tokens')
      return claude
    end,
    'Focus',
  })
  assert(api.nvim_get_current_tabpage() == tab_a and api.nvim_get_current_buf() == claude_a,
    'Focus opens the exact hidden panel in its project tab')
  assert(#launched == 10, 'Focusing a session keeps the original job')

  pick({ choose(claude_a, 'panel'), 'Rename' }, 'Clarify 100% [notes]')
  assert(session_for(panels, claude_a).name == 'Clarify 100% [notes]', 'Rename updates the selected panel')
  pick({ function(items, opts)
    local panel = choose(claude_a, 'panel')(items)
    assert(opts.format_item(panel):find('Clarify 100% [notes]', 1, true), 'The picker shows the new name')
  end })
  pick({ choose(claude_a, 'panel'), 'Rename' }, false)
  assert(session_for(panels, claude_a).name == 'Clarify 100% [notes]', 'Canceling rename preserves the name')
  pick({ choose(grid_a, 'grid'), 'Rename' }, 'Review Alpha')
  assert(session_for(grids, grid_a).name == 'Review Alpha', 'Rename updates exactly the selected grid session')
  assert(session_for(grids, sibling_a).name ~= 'Review Alpha', 'Rename leaves the adjacent grid session alone')

  pick({ choose(grid_a, 'grid'), 'Focus' })
  assert(api.nvim_get_current_buf() == grid_a, 'Picker focus resolves the selected grid instead of the newest grid')
  vim.cmd('new')
  local unsaved = api.nvim_get_current_buf()
  api.nvim_buf_set_lines(unsaved, 0, -1, false, { 'unsaved project note' })
  api.nvim_set_current_tabpage(tab_b)
  pick({ choose(grid_a, 'grid'), 'Close', 'Keep session' })
  assert(session_for(grids, grid_a), 'Canceling close preserves the original job')
  pick({ choose(grid_a, 'grid'), 'Close', 'Close session' })
  assert(vim.wait(3000, function() return session_for(grids, grid_a) == nil end, 20), 'Close removes the chosen grid session')
  assert(session_for(grids, sibling_a) and session_for(grids, grid_b), 'Close preserves both the sibling and other project')
  assert(not project_a[3].active and project_a[4].active and project_b[3].active, 'Close stops only the chosen grid job')
  assert(vim.bo[unsaved].modified and api.nvim_buf_get_lines(unsaved, 0, 1, false)[1] == 'unsaved project note',
    'Closing a grid session preserves unsaved editor buffers in that tab')

  local previous_notices = #notices
  pick({
    choose(claude_a, 'panel'),
    'Close',
    function()
      assert(panels.close(claude_a))
      assert(vim.wait(3000, function() return session_for(panels, claude_a) == nil end, 20))
      return 'Close session'
    end,
  })
  assert(session_for(panels, codex_b) and #panels.list() == 3, 'A stale picker row cannot close another panel')
  assert(not project_a[2].active and project_b[1].active, 'The other project panel keeps its original job')
  assert(#notices > previous_notices, 'The picker reports when the selected session has already closed')
  assert(#launched == 10, 'Session actions never create another CLI job')
end

local ok, err = xpcall(verify, debug.traceback)
for _, item in ipairs(launched) do pcall(vim.fn.jobstop, item.job) end
local drained = false
vim.schedule(function() drained = true end)
vim.wait(500, function() return drained end, 20)
pcall(api.nvim_del_augroup_by_name, 'CodingProjectWorkspaces')
vim.fn.stdpath, vim.fn.exepath = original.stdpath, original.exepath
vim.fn.executable, vim.fn.jobstart, vim.notify = original.executable, original.jobstart, original.notify
vim.fn.jobstop, vim.fn.jobwait = original.jobstop, original.jobwait
vim.fn.delete(fixture, 'rf')
if not ok then error(err, 0) end
print('PASS: AI picker targets panel and grid jobs by project, with rename, usage, and safe close')
vim.cmd('qa!')
