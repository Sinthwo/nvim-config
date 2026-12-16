local M = {}
local uv = vim.uv
local windows = vim.fn.has("win32") == 1
local max_bytes = 4 * 1024 * 1024

function M.key(path)
  local normalized = vim.fs.normalize(path, { expand_env = false })
  return windows and vim.fn.tolower(normalized) or normalized
end

function M.normalize(path)
  if type(path) ~= "string" or path == "" or path:find("\0", 1, true) then
    return nil
  end
  if path:match("^%a[%w+.-]*://") and not (windows and path:match("^%a:")) then return nil end
  local absolute = vim.fn.fnamemodify(path, ":p")
  local canonical = uv.fs_realpath(absolute)
  local stat = canonical and uv.fs_stat(canonical)
  if stat and stat.type == "directory" then
    return vim.fs.normalize(canonical, { expand_env = false })
  end
end

local function directory()
  return vim.fs.joinpath(vim.fn.stdpath("state"), "workspaces")
end

local function filename(root)
  return vim.fn.sha256(M.key(root)) .. ".json"
end

local function is_snapshot(snapshot)
  return type(snapshot) == "table" and vim.islist(snapshot.tabs) and vim.islist(snapshot.files)
end

local function read(path)
  local fd, err, code = uv.fs_open(path, "r", 0)
  if not fd then
    if code ~= "ENOENT" then return nil, err end
    return nil
  end
  local stat, stat_err = uv.fs_fstat(fd)
  local payload, read_err
  if stat and stat.type == "file" and stat.size <= max_bytes then
    payload, read_err = uv.fs_read(fd, stat.size, 0)
  end
  local closed, close_err = uv.fs_close(fd)
  if not payload or not closed then
    return nil, stat_err or read_err or close_err or "Workspace record is not a regular file or is too large"
  end
  local decoded, record = pcall(vim.json.decode, payload)
  if not decoded or type(record) ~= "table" or record.version ~= 1
    or type(record.root) ~= "string" or record.root == "" or record.root:find("\0", 1, true)
    or type(record.updated_at) ~= "number"
    or record.updated_at <= 0 or record.updated_at >= math.huge or record.updated_at ~= record.updated_at
    or not is_snapshot(record.snapshot)
  then
    return nil, "Invalid workspace record"
  end
  return record
end

local function read_project(root, path)
  local record, err = read(path)
  if record and M.key(record.root) ~= M.key(root) then
    return nil, "Workspace record belongs to a different project"
  end
  return record, err
end

function M.load(path)
  local root = M.normalize(path)
  if not root then return nil, "Project folder does not exist" end
  local record, err = read_project(root, vim.fs.joinpath(directory(), filename(root)))
  return record and record.snapshot, err
end

local function publish(dir, path, payload)
  local fd, temporary = uv.fs_mkstemp(vim.fs.joinpath(dir, ".workspace-XXXXXX"))
  if not fd then return nil, temporary end

  local written, write_err = uv.fs_write(fd, payload, 0)
  local synced, sync_err
  if written == #payload then synced, sync_err = uv.fs_fsync(fd) end
  local closed, close_err = uv.fs_close(fd)
  local renamed, rename_err, code
  if synced and closed then
    renamed, rename_err, code = uv.fs_rename(temporary, path)
    if windows then
      for _, delay in ipairs({ 10, 20, 40, 80 }) do
        if renamed or (code ~= "EPERM" and code ~= "EACCES" and code ~= "EBUSY") then break end
        uv.sleep(delay)
        renamed, rename_err, code = uv.fs_rename(temporary, path)
      end
    end
  end
  if renamed then return true end
  uv.fs_unlink(temporary)
  return nil, rename_err or write_err or sync_err or close_err or "Incomplete workspace write"
end

function M.save(path, snapshot, opts)
  local root = M.normalize(path)
  if not root then return nil, "Project folder does not exist" end
  if not is_snapshot(snapshot) then return nil, "Invalid workspace layout" end

  local dir = directory()
  local record_path = vim.fs.joinpath(dir, filename(root))
  local existing = opts and opts.keep_recency and read_project(root, record_path)
  local updated_at = existing and existing.updated_at
  if not updated_at then
    local seconds, micros = uv.gettimeofday()
    updated_at = seconds + micros / 1000000
  end
  local encoded, payload = pcall(vim.json.encode, {
    version = 1,
    root = root,
    updated_at = updated_at,
    snapshot = snapshot,
  })
  if not encoded then return nil, payload end
  if #payload > max_bytes then return nil, "Workspace layout is too large" end

  local made, mkdir_err = pcall(vim.fn.mkdir, dir, "p", 448)
  if not made then return nil, mkdir_err end
  return publish(dir, record_path, payload)
end

function M.recent()
  local dir = directory()
  local entries = {}
  local scan, err, code = uv.fs_scandir(dir)
  if not scan then return entries, code ~= "ENOENT" and err or nil end
  while true do
    local name, kind = uv.fs_scandir_next(scan)
    if not name then break end
    if (not kind or kind == "file") and name:match("^[0-9a-f]+%.json$") then
      local record = read(vim.fs.joinpath(dir, name))
      local root = record and M.normalize(record.root)
      if root and filename(root) == name and M.key(record.root) == M.key(root) then
        entries[#entries + 1] = { root = root, updated_at = record.updated_at }
      end
    end
  end
  table.sort(entries, function(a, b)
    if a.updated_at == b.updated_at then return a.root < b.root end
    return a.updated_at > b.updated_at
  end)
  return entries
end

return M
