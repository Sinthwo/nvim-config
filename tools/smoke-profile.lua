-- Executed by verify-startup.ps1 inside an isolated Neovim process.
local ok, err = pcall(function()
  assert(vim.v.errmsg == '', 'Startup reported: ' .. vim.v.errmsg)
  local app = vim.env.NVIM_APPNAME
  assert(vim.fn.stdpath('config'):find(app, 1, true), 'Wrong config directory')
  if app == 'nvim-code' then
    assert(vim.fn.exists(':BackgroundPick') == 2, 'Coding commands missing')
    assert(vim.fn.exists(':Japanese') == 0, 'Japanese commands leaked into coding')
    assert(package.loaded['config.options'], 'Coding configuration did not load')
  elseif app == 'nvim-jp' then
    assert(vim.fn.exists(':Japanese') == 2, 'Japanese commands missing')
    assert(vim.fn.exists(':BackgroundPick') == 0, 'Coding commands leaked into Japanese')
    vim.cmd('Japanese')
    assert(vim.bo.filetype == 'jp_dashboard', 'Japanese dashboard did not open')
    assert(not package.loaded.lazy, 'Japanese profile unexpectedly loaded plugins')
  else
    error('Unexpected profile: ' .. tostring(app))
  end
end)
if not ok then
  io.stderr:write(tostring(err) .. '\n')
  vim.cmd('cquit 1')
else
  io.write('PASS: isolated startup ' .. vim.env.NVIM_APPNAME .. '\n')
  vim.cmd('qa!')
end
