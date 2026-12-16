local M = {}
local entries = {}
local uv = vim.uv or vim.loop

-- Each terminal gets a private event file and a Codex notify override. Only
-- the session identified by Codex's own completion event is read by the bridge.
function M.prepare(family, executable)
  if family ~= 'Codex' then return nil end
  local node = vim.fn.exepath('node')
  local script = vim.fs.joinpath(vim.fn.stdpath('config'), 'scripts', 'ai-panel-event.js')
  if node == '' or vim.fn.filereadable(script) ~= 1 then return nil end
  local event_file = vim.fn.tempname()
  return { event_file = event_file, argv = { executable, '-c', 'notify=' .. vim.json.encode({ node, script, 'codex', event_file }) } }
end

function M.track(buf, session, index)
  local entry = { file = session.event_file, offset = 0, index = index }
  entries[buf] = entry
  local timer = uv.new_timer()
  entry.timer = timer
  local function stop()
    if entries[buf] ~= entry then return end
    entries[buf] = nil
    timer:stop()
    timer:close()
    pcall(uv.fs_unlink, entry.file)
  end
  vim.api.nvim_create_autocmd('BufWipeout', { buffer = buf, once = true, callback = stop })
  timer:start(500, 500, vim.schedule_wrap(function()
    if entries[buf] ~= entry then return end
    local fd = io.open(entry.file, 'rb')
    if not fd then return end
    fd:seek('set', entry.offset)
    local bytes = fd:read('*a') or ''
    fd:close()
    local complete = bytes:match('^.*()\n')
    if not complete then return end
    entry.offset = entry.offset + complete
    for line in bytes:sub(1, complete):gmatch('[^\n]+') do
      local ok, event = pcall(vim.json.decode, line)
      if ok and type(event) == 'table' then
        if event.event == 'complete' then
          entry.status = 'finished'
          if event.clear_usage == true then entry.tokens = nil end
        elseif event.event == 'usage' and event.kind == 'total' and type(event.tokens) == 'number' and event.tokens >= 0 then
          entry.tokens = event.tokens
        end
      end
    end
    vim.cmd('redrawstatus')
  end))
end

function M.get(buf)
  local entry = entries[buf]
  if entry then return entry.tokens, entry.status end
end

function M.status(buf)
  local entry = entries[buf]
  if not entry then return '' end
  return 'Codex ' .. entry.index .. ' session total ' .. (entry.tokens and tostring(entry.tokens) or '—')
end
return M
