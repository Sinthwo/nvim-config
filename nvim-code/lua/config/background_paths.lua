-- Translate wallpaper records between the user's background folder and disk.
local M = {}

function M.normalize(path)
  if not path or path == "" then return path end
  return vim.fs.normalize(path)
end

function M.root()
  return require("config.paths").background_dir()
end

function M.relative_name(path)
  local root = M.root()
  if path:sub(1, #root):lower() == root:lower() then
    local separator = path:sub(#root + 1, #root + 1)
    if separator == "/" or separator == "\\" then
      return path:sub(#root + 2)
    end
  end
  return vim.fn.fnamemodify(path, ":t")
end

function M.contains(path)
  local root = M.root()
  if path:sub(1, #root):lower() ~= root:lower() then return false end
  local separator = path:sub(#root + 1, #root + 1)
  return separator == "/" or separator == "\\"
end

-- Read legacy absolute records and portable relative records.
function M.resolve_record(path)
  if not path or path == "" then return nil end
  if not path:match("^%a:[/\\]") and not path:match("^[/\\]") then
    path = vim.fs.joinpath(M.root(), path)
  end
  return M.normalize(path)
end

function M.image(path)
  path = M.normalize(path)
  return {
    kind = "image",
    full = path,
    name = vim.fn.fnamemodify(path, ":t"),
    display = M.relative_name(path),
  }
end

return M
