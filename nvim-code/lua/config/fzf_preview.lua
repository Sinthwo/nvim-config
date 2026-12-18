local M = {}

function M.setup()
  if vim.fn.has("win32") ~= 1 then return end
  local utils = require("fzf-lua.utils")
  if utils._coding_directory_preview_guard then return end
  local read_file = utils.read_file_async
  utils.read_file_async = function(path, callback)
    local stat = type(path) == "string" and vim.uv.fs_stat(path) or nil
    if stat and stat.type == "directory" then
      -- The builtin previewer expects file contents; directories have none.
      callback("")
      return
    end
    return read_file(path, callback)
  end
  utils._coding_directory_preview_guard = true
end

return M
