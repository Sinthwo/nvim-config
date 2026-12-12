-- nvim --headless -u NONE -i NONE -n -l tools/verify-ai-panel.lua
package.path = './nvim-code/lua/?.lua;' .. package.path
local original_stdpath, original_exepath, original_jobstart = vim.fn.stdpath, vim.fn.exepath, vim.fn.jobstart
local original_jobstop = vim.fn.jobstop
local config = vim.fs.joinpath(vim.fn.getcwd(), 'nvim-code')
local bridge = vim.fs.joinpath(config, 'scripts', 'ai-panel-event.js')
local signal = vim.fn.tempname()
local node = original_exepath('node')
assert(node ~= '', 'Node.js is required to verify the hook bridge')
local codex = vim.system({ node, bridge, 'codex', signal, '{"type":"agent-turn-complete"}' }, { text = true }):wait()
assert(codex.code == 0 and vim.fn.readfile(signal)[1]:find('complete', 1, true), 'Codex bridge records completion')
local claude = vim.system({ node, bridge, 'claude', signal }, { stdin = '{"hook_event_name":"PermissionRequest"}', text = true }):wait()
assert(claude.code == 0 and vim.fn.readfile(signal)[2]:find('attention', 1, true), 'Claude bridge records approval request')
vim.fn.delete(signal)
vim.fn.stdpath = function(kind) return kind == 'config' and config or original_stdpath(kind) end
vim.fn.exepath = function(name) return name == 'node' and original_exepath('node') or 'fake-' .. name end
local launched = {}
vim.fn.jobstart = function(argv, opts)
  launched[#launched + 1] = { argv = argv, opts = opts, buf = vim.api.nvim_get_current_buf() }
  return #launched
end
vim.fn.jobstop = function(id) launched[id].opts.on_exit(id, 0); return 1 end
package.loaded['config.project'] = { root = function() return vim.fn.getcwd() end }
local panel = require('config.ai_panel')
panel.setup()
vim.cmd('CodexPrompt')
assert(#launched == 1 and launched[1].argv[1] == 'fake-codex', 'Codex launches')
local codebuf = launched[1].buf
assert(vim.api.nvim_buf_is_valid(codebuf), 'Codex panel buffer exists')
vim.cmd('AIHide')
assert(#vim.fn.win_findbuf(codebuf) == 0 and vim.api.nvim_buf_is_valid(codebuf), 'Hidden panel survives')
vim.fn.writefile({ '{"event":"complete"}' }, launched[1].opts.env.NVIM_AI_PANEL_EVENT)
assert(vim.wait(2000, function() return #vim.fn.win_findbuf(codebuf) > 0 end, 20), 'Completion reopens the same buffer')
assert(panel.status():find('Codex finished', 1, true), 'Status reflects completion')
vim.api.nvim_set_current_win(vim.fn.win_findbuf(codebuf)[1])
vim.cmd('AIStop')
vim.wait(1000, function() return panel.status() == '' end, 10)
vim.cmd('ClaudePrompt')
assert(#launched == 2 and launched[2].argv[1] == 'fake-claude', 'Claude launches')
assert(launched[2].argv[2] == '--settings' and vim.fn.filereadable(launched[2].argv[3]) == 1, 'Claude uses temporary hook settings')
local settings = vim.json.decode(table.concat(vim.fn.readfile(launched[2].argv[3]), '\n'))
assert(settings.hooks.Stop and settings.hooks.PermissionRequest, 'Completion and permission hooks configured')
vim.cmd('AIHide')
vim.fn.writefile({ '{"event":"attention"}' }, launched[2].opts.env.NVIM_AI_PANEL_EVENT)
assert(vim.wait(2000, function() return #vim.fn.win_findbuf(launched[2].buf) > 0 end, 20), 'Permission event reopens Claude')
vim.api.nvim_set_current_win(vim.fn.win_findbuf(launched[2].buf)[1])
vim.cmd('AIStop')
vim.wait(1000, function() return vim.fn.filereadable(launched[2].argv[3]) == 0 end, 10)
vim.fn.stdpath, vim.fn.exepath, vim.fn.jobstart, vim.fn.jobstop = original_stdpath, original_exepath, original_jobstart, original_jobstop
print('PASS: AI panels preserve hidden sessions and reopen on completion or attention')
