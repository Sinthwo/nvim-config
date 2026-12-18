-- Local TODO records. A list is identified by a stable scope string.
local M = {}
local uv = vim.uv or vim.loop
local limit = 2 * 1024 * 1024

local function location(scope)
  local dir = vim.fs.joinpath(vim.fn.stdpath("state"), "todo")
  return dir, vim.fs.joinpath(dir, vim.fn.sha256(scope) .. ".json")
end

local function valid(record, scope)
  if type(record) ~= "table" or record.version ~= 1 or record.scope ~= scope or not vim.islist(record.tasks) then return false end
  local ids = {}
  for _, task in ipairs(record.tasks) do
    if type(task) ~= "table" or type(task.id) ~= "string" or task.id == "" or ids[task.id]
      or type(task.title) ~= "string" or task.title == "" or task.title:find("[\r\n]")
      or type(task.done) ~= "boolean" or not ({ low = true, normal = true, high = true })[task.priority]
      or type(task.created) ~= "number" then return false end
    ids[task.id] = true
  end
  return true
end

function M.load(scope)
  local _, path = location(scope)
  local fd, err, code = uv.fs_open(path, "r", 0)
  if not fd then
    if code == "ENOENT" then return { version = 1, scope = scope, tasks = {} }, "" end
    return nil, nil, err
  end
  local stat = uv.fs_fstat(fd)
  if not stat or stat.type ~= "file" or stat.size > limit then
    uv.fs_close(fd)
    return nil, nil, "TODO data is not a regular file or is too large"
  end
  local payload, read_err = uv.fs_read(fd, stat.size, 0)
  uv.fs_close(fd)
  if not payload then return nil, nil, read_err end
  local ok, record = pcall(vim.json.decode, payload)
  if not ok or not valid(record, scope) then return nil, nil, "TODO data is invalid; it was not changed" end
  return record, payload
end

function M.save(scope, record, expected)
  if not valid(record, scope) then return nil, "Invalid TODO data" end
  local _, current, err = M.load(scope)
  if err then return nil, err end
  if current ~= expected then return nil, "The TODO list changed elsewhere. Reopen it and try again." end
  local ok, payload = pcall(vim.json.encode, record)
  if not ok or #payload > limit then return nil, "TODO data could not be encoded or is too large" end
  local dir, path = location(scope)
  local made, mkdir_err = pcall(vim.fn.mkdir, dir, "p", 448)
  if not made then return nil, mkdir_err end
  local fd, temp = uv.fs_mkstemp(vim.fs.joinpath(dir, ".todo-XXXXXX"))
  if not fd then return nil, temp end
  local written, write_err = uv.fs_write(fd, payload, 0)
  local synced, sync_err
  if written == #payload then synced, sync_err = uv.fs_fsync(fd) end
  local closed, close_err = uv.fs_close(fd)
  local renamed, rename_err
  if synced and closed then renamed, rename_err = uv.fs_rename(temp, path) end
  if not renamed then
    uv.fs_unlink(temp)
    return nil, rename_err or write_err or sync_err or close_err or "Could not save TODO data"
  end
  return true
end

return M
