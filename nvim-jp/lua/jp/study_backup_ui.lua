local M = {}
local backup = require('jp.study_backup')
local state = require('jp.study_state')

local function with_path(path, prompt, default, action)
  if path and path ~= '' then return action(path) end
  vim.ui.input({ prompt = prompt, completion = 'file', default = default }, function(value)
    if value and value ~= '' then action(value) end
  end)
end

local function notify_error(message, err)
  vim.notify(message .. ' ' .. tostring(err), vim.log.levels.ERROR)
end

function M.export(path)
  local filename = ('japanese-study-%s.json'):format(os.date('%Y%m%d-%H%M%S'))
  with_path(path, 'Save Japanese study backup to ', filename, function(destination)
    local saved, err = backup.export(destination)
    if not saved then return notify_error('Could not export Japanese study data.', err) end
    vim.notify('Japanese study backup saved to ' .. saved)
  end)
end

function M.restore(path)
  with_path(path, 'Open Japanese study backup ', nil, function(source)
    local incoming, read_err = backup.read(source)
    if not incoming then return notify_error('Could not read the study backup.', read_err) end
    local current, snapshot_err = state.snapshot()
    if not current then return notify_error('Could not read current Japanese study data.', snapshot_err) end

    local preview = {
      'Restore Japanese study data',
      'Backup ' .. source .. ' · ' .. incoming.created_at,
    }
    if current.problem then
      preview[#preview + 1] = 'The current study file is unreadable. Restore will save a separate copy of it.'
    elseif current.exists then
      preview[#preview + 1] = 'Restore will replace the current study records and save a recovery copy.'
    else
      preview[#preview + 1] = 'Restore will populate this profile’s study records.'
    end
    vim.list_extend(preview, backup.preview(current.data, incoming.study))

    vim.ui.select({ 'Cancel', 'Restore study data' }, { prompt = table.concat(preview, '\n') }, function(choice)
      if choice ~= 'Restore study data' then return end
      local ok, previous = state.replace(incoming.study, current.revision)
      if not ok then return notify_error('Could not restore Japanese study data.', previous) end
      if vim.bo.filetype == 'jp_dashboard' then require('jp.dashboard').show() end
      local message = 'Japanese study data restored.'
      if previous then message = message .. ' Previous study file saved to ' .. previous end
      vim.notify(message)
    end)
  end)
end

return M
