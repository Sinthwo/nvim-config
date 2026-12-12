-- nvim --headless -u NONE -i NONE -n -l tools/verify-coding.lua
-- These checks do not load plugins or touch the user's profile.
package.path = './nvim-code/lua/?.lua;' .. package.path
local function check(value, message) assert(value, message) end
local previous = vim.env.NVIM_CODE_AUTO_INSTALL
vim.env.NVIM_CODE_AUTO_INSTALL = '0'
local specs = dofile('nvim-code/lua/plugins/lsp.lua')
local found_tool, found_lsp = false, false
for _, spec in ipairs(specs) do
  if spec[1] == 'WhoIsSethDaniel/mason-tool-installer.nvim' then
    found_tool = true
    check(spec.opts.run_on_start == false, 'Automatic tool installation must be disabled')
  elseif spec[1] == 'mason-org/mason-lspconfig.nvim' then
    found_lsp = true
    check(#spec.opts.ensure_installed == 0, 'Automatic LSP installation must be disabled')
  end
end
check(found_tool and found_lsp, 'Both installation specs must be checked')
local parser_spec = dofile('nvim-code/lua/plugins/treesitter.lua')[1]
check(parser_spec.build == nil, 'Plugin installation must not automatically update parsers')
local old_schedule, old_treesitter = vim.schedule, package.loaded['nvim-treesitter']
local parser_installs = 0
vim.schedule = function(fn) fn() end
package.loaded['nvim-treesitter'] = { setup = function() end, install = function() parser_installs = parser_installs + 1 end }
parser_spec.config()
vim.api.nvim_exec_autocmds('User', { pattern = 'MasonToolsUpdateCompleted' })
check(parser_installs == 0, 'Startup and Mason events must not install parsers when disabled')
vim.schedule, package.loaded['nvim-treesitter'] = old_schedule, old_treesitter
vim.env.NVIM_CODE_AUTO_INSTALL = previous

-- Avoid loading optional integrations while testing the real save mapping.
vim.g.mapleader = ' '
for _, module in ipairs({ 'ai_sessions', 'azure', 'image_preview', 'snacks_extras' }) do
  package.loaded['config.' .. module] = { setup = function() end }
end
dofile('nvim-code/lua/config/keymaps.lua')
local file = vim.fn.tempname()
local ok, err = xpcall(function()
  vim.fn.writefile({ 'ab' }, file)
  vim.cmd.edit(vim.fn.fnameescape(file))
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  local keys = vim.api.nvim_replace_termcodes('i<C-s>X<Esc>', true, false, true)
  vim.api.nvim_feedkeys(keys, 'xt', false)
  check(vim.api.nvim_get_current_line() == 'Xab', 'Insert-mode save must preserve the insertion position')
  check(vim.fn.readfile(file)[1] == 'ab', 'Save should write the content present when invoked')
  local other = vim.api.nvim_create_buf(true, false)
  vim.api.nvim_buf_set_lines(other, 0, -1, false, { 'unsaved' })
  local notifications = {}
  local old_notify = vim.notify
  vim.notify = function(message) notifications[#notifications + 1] = message end
  vim.api.nvim_feedkeys(' bo', 'xt', false)
  vim.notify = old_notify
  check(vim.api.nvim_buf_is_valid(other), 'Close others must retain modified buffers')
  check(#notifications == 1 and notifications[1]:find('Could not close', 1, true), 'Retained buffers must be reported')
  vim.api.nvim_buf_delete(other, { force = true })
end, debug.traceback)
vim.bo.modified = false
vim.fn.delete(file)
if not ok then error(err, 0) end
print('PASS: Coding auto-install opt-out, save position, and unsaved buffer protection')
