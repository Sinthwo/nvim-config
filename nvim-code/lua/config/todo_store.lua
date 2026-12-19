-- Local TODO records. A list is identified by a stable scope string.
local M = {}
local links = require("config.todo_links")
local steps = require("config.todo_steps")
local uv = vim.uv or vim.loop
local limit = 2 * 1024 * 1024

function M.directory()
  return vim.fs.joinpath(vim.fn.stdpath("state"), "todo")
end

local function suffix(hash)
  return "--" .. hash:sub(1, 16) .. ".json"
end

local function board_filename(name, hash)
  local label = name:gsub('[%c<>:"/\\|?*]', "-"):gsub("%s+", "-")
  label = label:gsub("-+", "-"):gsub("^[.-]+", ""):gsub("[.-]+$", "")
  label = vim.fn.strcharpart(label, 0, 40):gsub("[.-]+$", "")
  return (label ~= "" and label or "Board") .. suffix(hash)
end

local function valid_steps(items)
  if items == nil then return true end -- Boards created before checklists.
  if not vim.islist(items) then return false end
  local ids = {}
  for _, item in ipairs(items) do
    if type(item) ~= "table" or type(item.id) ~= "string" or item.id == "" or ids[item.id]
      or type(item.title) ~= "string" or item.title == "" or item.title:find("[\r\n]")
      or type(item.done) ~= "boolean" or (item.date ~= nil and not steps.valid_date(item.date)) then
      return false
    end
    ids[item.id] = true
  end
  return true
end

local function valid_links(items)
  if items == nil then return true end
  if not vim.islist(items) then return false end
  for _, item in ipairs(items) do
    if type(item) ~= "table" or type(item.label) ~= "string" or item.label == ""
      or item.label:find("%c") or not links.valid_url(item.url) then
      return false
    end
  end
  return true
end

local function valid(record, scope)
  if type(record) ~= "table" or record.version ~= 1 or record.scope ~= scope or not vim.islist(record.tasks) then return false end
  if record.name ~= nil and (type(record.name) ~= "string" or record.name == "") then return false end
  if record.root ~= nil and (type(record.root) ~= "string" or record.root == "") then return false end
  local ids = {}
  for _, task in ipairs(record.tasks) do
    if type(task) ~= "table" or type(task.id) ~= "string" or task.id == "" or ids[task.id]
      or type(task.title) ~= "string" or task.title == "" or task.title:find("[\r\n]")
      or type(task.done) ~= "boolean" or not ({ low = true, normal = true, high = true })[task.priority]
      or (task.status ~= nil and not ({ todo = true, doing = true, done = true })[task.status])
      or type(task.created) ~= "number" or not valid_steps(task.steps) or not valid_links(task.links) then return false end
    ids[task.id] = true
  end
  return true
end

local function read(path)
  local fd, err, code = uv.fs_open(path, "r", 0)
  if not fd then return nil, nil, err, code end
  local stat = uv.fs_fstat(fd)
  if not stat or stat.type ~= "file" or stat.size > limit then
    uv.fs_close(fd)
    return nil, nil, "TODO data is not a regular file or is too large"
  end
  local payload, read_err = uv.fs_read(fd, stat.size, 0)
  uv.fs_close(fd)
  if not payload then return nil, nil, read_err end
  local ok, record = pcall(vim.json.decode, payload)
  if not ok or type(record) ~= "table" or type(record.scope) ~= "string" or not valid(record, record.scope) then
    return nil, nil, "TODO data is invalid; it was not changed"
  end
  return record, payload
end

local function has_suffix(name, ending)
  return name:sub(-#ending):lower() == ending
end

local function is_board_file(name)
  return name:match("^[0-9a-f]+%.json$") or name:lower():match("%-%-[0-9a-f]+%.json$")
end

function M.list()
  local dir = M.directory()
  local scan, err, code = uv.fs_scandir(dir)
  if not scan then return {}, code ~= "ENOENT" and err or nil end
  local records = {}
  while true do
    local name, kind = uv.fs_scandir_next(scan)
    if not name then break end
    if (kind == "file" or kind == nil) and is_board_file(name) then
      local record = read(vim.fs.joinpath(dir, name))
      if record and record.root and record.name then
        local hash = vim.fn.sha256(record.scope)
        if name == hash .. ".json" or has_suffix(name, suffix(hash)) then
          records[#records + 1] = record
        end
      end
    end
  end
  table.sort(records, function(a, b) return a.name:lower() < b.name:lower() end)
  return records
end

local function load(scope)
  local dir = M.directory()
  local hash = vim.fn.sha256(scope)
  local legacy = hash .. ".json"
  local empty = { version = 1, scope = scope, tasks = {} }
  local scan, scan_err, scan_code = uv.fs_scandir(dir)
  if not scan then
    if scan_code == "ENOENT" then return empty, "" end
    return nil, nil, scan_err
  end

  local path, ending = nil, suffix(hash)
  while true do
    local name = uv.fs_scandir_next(scan)
    if not name then break end
    if name == legacy or has_suffix(name, ending) then
      if path then return nil, nil, "Multiple TODO files match this project." end
      path = vim.fs.joinpath(dir, name)
    end
  end
  if not path then return empty, "" end

  local record, payload, err = read(path)
  if not record then return nil, nil, err end
  if record.scope ~= scope then return nil, nil, "TODO file belongs to another project." end
  return record, payload, nil, path
end

function M.load(scope)
  local record, payload, err = load(scope)
  return record, payload, err
end

function M.save(scope, record, expected)
  if not valid(record, scope) then return nil, "Invalid TODO data" end
  local _, current, err, existing = load(scope)
  if err then return nil, err end
  if current ~= expected then return nil, "The TODO list changed elsewhere. Reopen it and try again." end
  local ok, payload = pcall(vim.json.encode, record)
  if not ok or #payload > limit then return nil, "TODO data could not be encoded or is too large" end
  local dir = M.directory()
  local hash = vim.fn.sha256(scope)
  local legacy = hash .. ".json"
  local filename = record.name and board_filename(record.name, hash) or legacy
  local path = existing or vim.fs.joinpath(dir, filename)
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
  -- Publish the save first, so a failed rename leaves a complete board at its old path.
  if filename ~= legacy and vim.fs.basename(path) == legacy then
    local destination = vim.fs.joinpath(dir, filename)
    if not uv.fs_lstat(destination) then uv.fs_rename(path, destination) end
  end
  return true
end

return M
