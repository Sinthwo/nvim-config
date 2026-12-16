-- nvim --headless -u NONE -i NONE -n -l tools/verify-ai-panel.lua
vim.opt.runtimepath:prepend(vim.fs.joinpath(vim.fn.getcwd(), 'nvim-code'))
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
local home = vim.fn.tempname()
local session_dir = vim.fs.joinpath(home, 'sessions', '2026', '12', '12')
vim.fn.mkdir(session_dir, 'p')
local id = '12345678-1234-1234-1234-123456789abc'
local session = vim.fs.joinpath(session_dir, 'rollout-test-' .. id .. '.jsonl')
local decoy = vim.fs.joinpath(session_dir, 'rollout-test-aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa.jsonl')
vim.fn.writefile({ '{"type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":99999}}}}' }, decoy)
vim.fn.writefile({ '{"type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":12345}}}}' }, session)
local notification = vim.json.encode({ type = 'agent-turn-complete', ['thread-id'] = id })
local tracked = vim.system({ node, bridge, 'codex', signal, notification }, { env = { CODEX_HOME = home }, text = true }):wait()
assert(tracked.code == 0 and vim.fn.readfile(signal)[4]:find('12345', 1, true), 'Codex uses the exact session cumulative total')
local status_data = '{"context_window":{"total_input_tokens":9876,"current_usage":{"input_tokens":9876}}}'
local tracked_claude = vim.system({ node, bridge, 'claude-status', signal }, { stdin = status_data, text = true }):wait()
assert(tracked_claude.code == 0 and tracked_claude.stdout:find('Input context: 9876 tokens', 1, true)
  and vim.fn.readfile(signal)[5]:find('9876', 1, true), 'Claude input context is recorded and labeled')
local missing = vim.system({ node, bridge, 'codex', signal, vim.json.encode({ type = 'agent-turn-complete', ['thread-id'] = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb' }) }, { env = { CODEX_HOME = home }, text = true }):wait()
assert(missing.code == 0 and #vim.fn.readfile(signal) == 6, 'Unknown session never borrows another session total')
vim.fn.delete(session)
vim.fn.delete(decoy)
for _, dir in ipairs({ session_dir, vim.fs.dirname(session_dir), vim.fs.dirname(vim.fs.dirname(session_dir)), vim.fs.joinpath(home, 'sessions'), home }) do vim.fn.delete(dir, 'd') end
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
local grid = require('config.ai_grid_usage')
local grid_a, grid_b = vim.api.nvim_create_buf(false, true), vim.api.nvim_create_buf(false, true)
local first, second = grid.prepare('Codex', 'fake-codex'), grid.prepare('Codex', 'fake-codex')
assert(first and second and first.event_file ~= second.event_file, 'Grid sessions have separate event files')
grid.track(grid_a, first, 1)
grid.track(grid_b, second, 2)
vim.fn.writefile({ '{"event":"usage","kind":"total","tokens":111}' }, first.event_file)
vim.fn.writefile({ '{"event":"usage","kind":"total","tokens":222}' }, second.event_file)
assert(vim.wait(2000, function() return grid.status(grid_a):find('111', 1, true) and grid.status(grid_b):find('222', 1, true) end, 20), 'Grid session totals remain separate')
vim.api.nvim_buf_delete(grid_a, { force = true })
vim.api.nvim_buf_delete(grid_b, { force = true })
assert(grid.status(grid_a) == '' and vim.fn.filereadable(first.event_file) == 0, 'Closing a grid session cleans up its tracker')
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
vim.fn.writefile({ '{"event":"usage","kind":"total","tokens":12345}' }, launched[1].opts.env.NVIM_AI_PANEL_EVENT, 'a')
assert(vim.wait(2000, function() return panel.status():find('session total 12345', 1, true) end, 20), 'Codex total reaches status line')
vim.api.nvim_set_current_win(vim.fn.win_findbuf(codebuf)[1])
vim.cmd('AIStop')
vim.wait(1000, function() return panel.status() == '' end, 10)
vim.cmd('ClaudePrompt')
assert(#launched == 2 and launched[2].argv[1] == 'fake-claude', 'Claude launches')
assert(launched[2].argv[2] == '--settings' and vim.fn.filereadable(launched[2].argv[3]) == 1, 'Claude uses temporary hook settings')
local settings = vim.json.decode(table.concat(vim.fn.readfile(launched[2].argv[3]), '\n'))
assert(settings.hooks.Stop and settings.hooks.PermissionRequest, 'Completion and permission hooks configured')
assert(settings.statusLine and settings.statusLine.command:find('claude%-status'), 'Claude usage status command configured')
vim.cmd('AIHide')
vim.fn.writefile({ '{"event":"attention"}' }, launched[2].opts.env.NVIM_AI_PANEL_EVENT)
assert(vim.wait(2000, function() return #vim.fn.win_findbuf(launched[2].buf) > 0 end, 20), 'Permission event reopens Claude')
vim.fn.writefile({ '{"event":"usage","kind":"context","tokens":9876}' }, launched[2].opts.env.NVIM_AI_PANEL_EVENT, 'a')
assert(vim.wait(2000, function() return panel.status():find('input context 9876', 1, true) end, 20), 'Claude context reaches status line')
vim.fn.writefile({ '{"event":"usage_unavailable"}' }, launched[2].opts.env.NVIM_AI_PANEL_EVENT, 'a')
assert(vim.wait(2000, function() return panel.status():find('context —', 1, true) end, 20), 'Unavailable context clears stale value')
vim.api.nvim_set_current_win(vim.fn.win_findbuf(launched[2].buf)[1])
vim.cmd('AIStop')
vim.wait(1000, function() return vim.fn.filereadable(launched[2].argv[3]) == 0 end, 10)
vim.fn.exepath = function(name) return name == 'node' and '' or 'fake-' .. name end
vim.cmd('CodexPrompt')
assert(#launched == 3 and launched[3].opts.env == nil and #launched[3].argv == 1,
  'Panel launch without Node omits hook arguments and the job environment override')
assert(panel.close(launched[3].buf), 'A panel started without telemetry can be closed')
vim.fn.stdpath, vim.fn.exepath, vim.fn.jobstart, vim.fn.jobstop = original_stdpath, original_exepath, original_jobstart, original_jobstop
print('PASS: AI panels preserve hidden sessions and reopen on completion or attention')
