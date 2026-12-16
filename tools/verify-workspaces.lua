-- nvim --headless -u NONE -i NONE -n -l tools/verify-workspaces.lua
-- Two editor processes share only disposable projects and a disposable state directory.
local script = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p')
local repo = vim.fs.dirname(vim.fs.dirname(script))
package.path = vim.fs.joinpath(repo, 'nvim-code', 'lua', '?.lua') .. ';' .. package.path

local function check(value, message)
  assert(value, message)
end

local function eq(actual, expected, message)
  check(vim.deep_equal(actual, expected),
    message .. ': expected ' .. vim.inspect(expected) .. ', got ' .. vim.inspect(actual))
end

local function file(root, name)
  return vim.fs.joinpath(root, name)
end

local function normalized(path)
  local value = vim.fs.normalize(vim.uv.fs_realpath(path) or path)
  return vim.fn.has('win32') == 1 and value:lower() or value
end

local function projects(fixture)
  return file(fixture, "Alpha [client's tree]"), file(fixture, 'Beta project')
end

local function open(root)
  vim.cmd('WorkspaceOpen ' .. root)
end

local function edit(path)
  vim.cmd.edit(vim.fn.fnameescape(path))
end

local function split(command, path)
  vim.cmd[command](vim.fn.fnameescape(path))
end

local function select_workspace(root, new_folder)
  local select, input = vim.ui.select, vim.ui.input
  if new_folder then
    vim.ui.input = function(opts, callback)
      eq(opts.completion, 'dir', 'New project prompts for a directory')
      callback(root)
    end
  end
  local found = false
  vim.ui.select = function(items, _, callback)
    for index, item in ipairs(items) do
      local path = item.root
      if (new_folder and not path)
        or (type(path) == 'string' and normalized(path) == normalized(root))
      then
        found = true
        callback(item, index)
        return
      end
    end
    callback(nil)
  end
  local ok, err = pcall(vim.cmd, 'Workspace')
  vim.ui.select, vim.ui.input = select, input
  if not ok then error(err, 0) end
  check(found, new_folder and 'The picker offers a new folder' or 'The picker lists ' .. root)
end

local function build_workspaces(alpha, beta)
  select_workspace(alpha, true)
  local first = vim.api.nvim_get_current_tabpage()
  edit(file(alpha, 'main.lua'))
  local main = vim.api.nvim_get_current_buf()
  vim.cmd('WorkspaceSave')

  split('vsplit', file(alpha, 'side.lua'))
  split('split', file(alpha, 'lower.lua'))
  local lower = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_cursor(lower, { 3, 4 })
  vim.cmd('new')
  vim.bo.buftype = 'nofile'
  vim.api.nvim_buf_set_name(0, 'workspace-test-scratch')
  local scratch = vim.api.nvim_get_current_buf()
  vim.api.nvim_buf_set_lines(scratch, 0, -1, false, { 'unsaved scratch' })
  vim.api.nvim_set_current_win(lower)

  vim.cmd.tabnew(vim.fn.fnameescape(file(alpha, 'second tab.lua')))
  vim.cmd.tabnew(vim.fn.fnameescape(file(alpha, 'removed.lua')))
  vim.api.nvim_set_current_tabpage(first)

  local hidden = vim.fn.bufadd(file(alpha, 'listed.lua'))
  vim.bo[hidden].buflisted = true
  vim.api.nvim_buf_set_lines(main, 0, 1, false, { 'unsaved project edit' })

  local count = #vim.api.nvim_list_tabpages()
  open(beta)
  local beta_tab = vim.api.nvim_get_current_tabpage()
  check(beta_tab ~= first, 'The next workspace gets a separate tab')
  eq(#vim.api.nvim_list_tabpages(), count + 1, 'Opening a new project keeps the previous tabs')
  edit(file(beta, 'beta.lua'))
  eq(vim.api.nvim_win_get_cursor(lower), { 3, 4 }, 'Switching preserves live window cursors')
  eq(vim.api.nvim_buf_get_lines(main, 0, 1, false), { 'unsaved project edit' },
    'Switching preserves unsaved file edits')
  eq(vim.api.nvim_buf_get_lines(scratch, 0, 1, false), { 'unsaved scratch' },
    'Switching preserves unsaved scratch buffers')
  check(vim.bo[main].modified, 'The file remains modified')
  eq(vim.fn.readfile(file(alpha, 'main.lua'))[1], 'workspace fixture line 1',
    'The workspace command does not write file content')

  select_workspace(alpha)
  eq(vim.api.nvim_get_current_tabpage(), first, 'The picker focuses the most recent live project tab')
  eq(vim.api.nvim_get_current_win(), lower, 'The live project keeps its focused split')
  eq(#vim.api.nvim_list_tabpages(), count + 1, 'Reopening a live workspace does not duplicate it')
  open(vim.fn.fnameescape(beta))
  eq(vim.api.nvim_get_current_tabpage(), beta_tab, 'Opening the live project focuses its existing tab')
  eq(#vim.api.nvim_list_tabpages(), count + 1, 'Repeated workspace switches do not create tabs')
end

local function shape(node)
  if node[1] == 'leaf' then
    local buf = vim.api.nvim_win_get_buf(node[2])
    return vim.fs.basename(vim.api.nvim_buf_get_name(buf))
  end
  local children = {}
  for _, child in ipairs(node[2]) do
    children[#children + 1] = shape(child)
  end
  return { node[1], children }
end

local function assert_listed(path, expected)
  local found = false
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].buflisted and normalized(vim.api.nvim_buf_get_name(buf)) == normalized(path) then
      found = true
      break
    end
  end
  eq(found, expected, 'Listed buffer ' .. path)
end

local function verify_restoration(alpha, beta)
  local read_cwd = {}
  local event = vim.api.nvim_create_autocmd('BufReadPre', {
    callback = function(args)
      read_cwd[normalized(args.file)] = normalized(vim.fn.getcwd())
    end,
  })
  open(alpha)
  eq(vim.fs.basename(vim.api.nvim_buf_get_name(0)), 'lower.lua', 'A new editor restores the last active split')
  eq(vim.api.nvim_win_get_cursor(0), { 3, 4 }, 'A new editor restores the saved cursor')
  eq(shape(vim.fn.winlayout()), { 'row', { 'main.lua', { 'col', { 'side.lua', 'lower.lua' } } } },
    'Nested split orientation and order survive a restart')
  local second = 0
  for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
    if shape(vim.fn.winlayout(vim.api.nvim_tabpage_get_number(tab))) == 'second tab.lua' then
      second = second + 1
    end
  end
  eq(second, 1, 'An additional project tab survives a restart')
  assert_listed(file(alpha, 'listed.lua'), true)
  assert_listed(file(alpha, 'removed.lua'), false)
  assert_listed(file(beta, 'beta.lua'), false)
  eq(vim.fn.getbufinfo({ bufmodified = 1 }), {}, 'Workspace state contains no unsaved edits')

  select_workspace(beta)
  eq(vim.fs.basename(vim.api.nvim_buf_get_name(0)), 'beta.lua', 'The other project restores its own files')
  eq(normalized(vim.fn.getcwd()), normalized(beta), 'The opened project is the working directory')
  eq(read_cwd[normalized(file(alpha, 'lower.lua'))], normalized(alpha), 'Alpha sets the project directory before reading files')
  eq(read_cwd[normalized(file(beta, 'beta.lua'))], normalized(beta), 'Beta sets the project directory before reading files')
  vim.api.nvim_del_autocmd(event)
end

local function verify_recents(alpha, beta)
  local store = require('config.workspace_store')
  local alpha_snapshot = assert(store.load(alpha))
  local beta_snapshot = assert(store.load(beta))
  assert(store.save(alpha, alpha_snapshot))
  vim.uv.sleep(25)
  assert(store.save(beta, beta_snapshot))
  assert(store.save(alpha, alpha_snapshot, { keep_recency = true }))
  local recent = store.recent()
  eq(normalized(recent[1].root), normalized(beta), 'A background save preserves recent project order')
  eq(normalized(recent[2].root), normalized(alpha), 'The second project remains in recent history')

  local removed_root = file(vim.fs.dirname(alpha), 'Removed project')
  vim.fn.mkdir(removed_root)
  assert(store.save(removed_root, { tabs = {}, files = {}, active = 1 }))
  eq(vim.fn.delete(removed_root, 'd'), 0, 'Remove a project directory')

  local beta_key = vim.fn.sha256(store.key(assert(store.normalize(beta))))
  local beta_state = vim.fs.joinpath(vim.fn.stdpath('state'), 'workspaces', beta_key .. '.json')
  eq(vim.fn.writefile({ '{broken' }, beta_state), 0, 'Corrupt one project snapshot')
  recent = store.recent()
  eq(#recent, 1, 'Missing directories and malformed snapshots are skipped')
  eq(normalized(recent[1].root), normalized(alpha), 'Other saved projects remain available')
end

local phase = vim.env.NVIM_WORKSPACE_TEST_PHASE
if phase then
  vim.g.mapleader = ' '
  vim.o.hidden = false
  vim.o.splitbelow = true
  vim.o.splitright = true
  require('config.workspace').setup()
  check(vim.fn.exists(':Workspace') == 2 and vim.fn.exists(':WorkspaceOpen') == 2
    and vim.fn.exists(':WorkspaceSave') == 2, 'Workspace commands are registered')
  local mapping = vim.fn.maparg(' pw', 'n', false, true)
  check(type(mapping) == 'table' and next(mapping) ~= nil, 'The recent-project keymap is registered')
  local alpha, beta = projects(assert(vim.env.NVIM_WORKSPACE_TEST_ROOT))
  if phase == 'write' then
    build_workspaces(alpha, beta)
  else
    eq(phase, 'read', 'Workspace test subprocess phase')
    verify_restoration(alpha, beta)
    verify_recents(alpha, beta)
  end
  vim.cmd('qa!')
  return
end

local fixture = vim.fn.tempname()
local function write_fixtures(root, names)
  vim.fn.mkdir(file(root, '.git'), 'p')
  local lines = {}
  for n = 1, 4 do lines[n] = 'workspace fixture line ' .. n end
  for _, name in ipairs(names) do
    eq(vim.fn.writefile(lines, file(root, name)), 0, 'Write fixture ' .. name)
  end
end

local function run(phase_name)
  local result = vim.system({ vim.v.progpath, '--headless', '-u', 'NONE', '-i', 'NONE', '-n', '-l', script }, {
    cwd = fixture,
    env = {
      XDG_STATE_HOME = file(fixture, 'state'),
      NVIM_APPNAME = 'nvim-workspace-check',
      NVIM_WORKSPACE_TEST_ROOT = fixture,
      NVIM_WORKSPACE_TEST_PHASE = phase_name,
    },
    text = true,
  }):wait(15000)
  check(result.code == 0,
    'Workspace ' .. phase_name .. ' phase failed\n' .. (result.stdout or '') .. (result.stderr or ''))
end

local ok, err = xpcall(function()
  local alpha, beta = projects(fixture)
  write_fixtures(alpha, { 'main.lua', 'side.lua', 'lower.lua', 'second tab.lua', 'removed.lua', 'listed.lua' })
  write_fixtures(beta, { 'beta.lua' })
  run('write')
  eq(vim.fn.delete(file(alpha, 'removed.lua')), 0, 'Remove the file between editor processes')
  run('read')
end, debug.traceback)
vim.fn.delete(fixture, 'rf')
if not ok then error(err, 0) end
print('PASS: Project picker, switching with unsaved buffers, and independent restart restoration')
