local M = {}

-- Track each preview in its own WezTerm tab.
local previews = {}
local preview_order = {}

local direct_extensions = {
  png = true,
  jpg = true,
  jpeg = true,
  gif = true,
}

local function needs_validation(ext)
  return direct_extensions[ext] or ext == "webp" or ext == "bmp"
end

local supported_extensions = {
  png = true,
  jpg = true,
  jpeg = true,
  gif = true,
  webp = true,
  avif = true,
  svg = true,
  bmp = true,
  tif = true,
  tiff = true,
  pdf = true,
}

local patterns = {}
for ext in pairs(supported_extensions) do
  patterns[#patterns + 1] = "*." .. ext:gsub("%a", function(letter)
    return "[" .. letter:lower() .. letter:upper() .. "]"
  end)
end
table.sort(patterns)

local function trim(value)
  local text = tostring(value or "")
  text = text:gsub("^%s+", "")
  text = text:gsub("%s+$", "")
  return text
end

local function executable(name)
  local path = vim.fn.exepath(name)
  if path == "" then
    return nil
  end
  return path
end

local function extension(path)
  return (path:match("%.([^%.\\/]+)$") or ""):lower()
end

local function delete_file(path)
  if path and path ~= "" and vim.fn.filereadable(path) == 1 then
    pcall(vim.fn.delete, path)
  end
end

local function notify_error(message)
  vim.notify(message, vim.log.levels.ERROR, { title = "Image Preview" })
end

local function validate(path)
  return require("config.image_validation").validate(path)
end

local function start_process(argv, callback)
  local ok, err = pcall(vim.system, argv, { text = true }, function(result)
    vim.schedule(function() callback(result) end)
  end)
  if not ok then callback(nil, tostring(err)) end
end

local function process_error(result, launch_error)
  local detail = trim(launch_error or (result and result.stderr))
  if detail ~= "" then return detail end
  return result and ("Process exited with code " .. tostring(result.code) .. ".") or "Could not start the process."
end

local function cleanup_preview_files(preview)
  if not preview then
    return
  end

  delete_file(preview.temp_file)
  delete_file(preview.script)
end

local function remove_preview_record(pane_id)
  local preview = previews[pane_id]
  cleanup_preview_files(preview)
  previews[pane_id] = nil

  for i = #preview_order, 1, -1 do
    if preview_order[i] == pane_id then
      table.remove(preview_order, i)
      break
    end
  end
end

local function kill_preview(pane_id, silent)
  if not pane_id then
    if not silent then
      vim.notify("No image preview tabs are open.", vim.log.levels.INFO, { title = "Image Preview" })
    end
    return
  end

  local wezterm = executable("wezterm")
  if wezterm then
    pcall(function()
      vim.system({
        wezterm,
        "cli",
        "kill-pane",
        "--pane-id",
        tostring(pane_id),
      }, { text = true }):wait(1500)
    end)
  end

  remove_preview_record(pane_id)

  if not silent then
    vim.notify("Image preview tab closed.", vim.log.levels.INFO, { title = "Image Preview" })
  end
end

local function close_latest_preview(silent)
  local pane_id = preview_order[#preview_order]
  kill_preview(pane_id, silent)
end

local function close_all_previews(silent)
  local ids = vim.deepcopy(preview_order)

  for i = #ids, 1, -1 do
    kill_preview(ids[i], true)
  end

  previews = {}
  preview_order = {}

  if not silent then
    vim.notify("All image preview tabs closed.", vim.log.levels.INFO, { title = "Image Preview" })
  end
end

-- Escape a value for use as a quoted argument inside a .cmd file.
-- Percent signs must be doubled because cmd.exe expands %VAR% even inside quotes.
local function cmd_quote(value)
  value = tostring(value or "")
  assert(not value:find('[\r\n"]'), "Invalid Windows preview path")
  value = value:gsub("%%", "%%%%")
  return '"' .. value .. '"'
end

local function write_preview_script(wezterm, path)
  local script_path = vim.fn.tempname() .. ".cmd"

  local lines = {
    "@echo off",
    "setlocal DisableDelayedExpansion",
    "title Image Preview",
    "chcp 65001 >nul",
    cmd_quote(wezterm) .. " imgcat " .. cmd_quote(path),
    "if errorlevel 1 echo WezTerm could not display this image. Check the file or try a new PNG export.",
    "echo.",
    "echo Image Preview",
    "echo Close this preview using the WezTerm tab close button or Ctrl+Shift+W.",
    "echo This tab stays open until you close it.",
    -- Keep the preview open until the tab is closed.
    "ping -t 127.0.0.1 >nul",
  }

  local ok, result = pcall(vim.fn.writefile, lines, script_path)
  if not ok or result ~= 0 or vim.fn.filereadable(script_path) ~= 1 then
    pcall(vim.fn.delete, script_path)
    return nil
  end

  return script_path
end

local function preview_terminal()
  local wezterm = executable("wezterm")
  local current_pane = vim.env.WEZTERM_PANE

  if not wezterm then
    return nil, "wezterm.exe was not found in PATH."
  end

  if not current_pane or current_pane == "" then
    return nil, "Run Neovim inside WezTerm to open image and PDF previews."
  end

  return wezterm, current_pane
end

local function spawn_wezterm_preview(wezterm, current_pane, path, source_path, temp_file)
  -- Use the Windows command interpreter specified by COMSPEC.
  local cmd = vim.env.ComSpec
  if not cmd or cmd == "" then
    cmd = vim.env.COMSPEC
  end
  if not cmd or cmd == "" then
    cmd = "cmd.exe"
  end

  local display_name = vim.fn.fnamemodify(source_path, ":t")
  local cwd = vim.fn.fnamemodify(source_path, ":h")

  local wrote_script, script_path = pcall(write_preview_script, wezterm, path)
  if not wrote_script or not script_path then
    delete_file(temp_file)
    local detail = wrote_script and "" or (" " .. tostring(script_path))
    notify_error("Could not create the temporary preview script for " .. display_name .. "." .. detail)
    return
  end

  -- Open each preview in a separate WezTerm tab.
  start_process({
    wezterm,
    "cli",
    "spawn",
    "--pane-id",
    tostring(current_pane),
    "--cwd",
    cwd,
    "--",
    cmd,
    "/d",
    "/v:off",
    "/c",
    -- CALL preserves the quoted batch path when the temp directory has spaces.
    "call",
    script_path,
  }, function(result, launch_error)
    if not result or result.code ~= 0 then
      delete_file(script_path)
      delete_file(temp_file)
      notify_error("Could not open the WezTerm image tab for " .. display_name .. ". " .. process_error(result, launch_error))
      return
    end

    -- Keep the pane identifier returned by WezTerm as a string.
    local output = trim(result.stdout)
    local pane_id = output:match("^(%d+)$")

    if not pane_id then
      delete_file(script_path)
      delete_file(temp_file)
      vim.notify(
        "WezTerm did not return a pane identifier for " .. display_name .. ". Close the preview in WezTerm if it opened.",
        vim.log.levels.WARN,
        { title = "Image Preview" }
      )
      return
    end

    previews[pane_id] = {
      pane_id = pane_id,
      source = source_path,
      rendered = path,
      script = script_path,
      temp_file = temp_file,
    }
    table.insert(preview_order, pane_id)

    -- Name the preview tab after its source file.
    pcall(vim.system, {
      wezterm,
      "cli",
      "set-tab-title",
      "--pane-id",
      pane_id,
      "Image: " .. display_name,
    }, { text = true })

    -- Bring the newly created image tab to the front.
    pcall(vim.system, {
      wezterm,
      "cli",
      "activate-pane",
      "--pane-id",
      pane_id,
    }, { text = true })
  end)
end

local function convert_then_preview(wezterm, current_pane, path)
  local magick = executable("magick")

  if not magick then
    vim.notify(
      "ImageMagick (magick.exe) is required to preview this format.",
      vim.log.levels.ERROR,
      { title = "Image Preview" }
    )
    return
  end

  local target = vim.fn.tempname() .. ".png"
  local ext = extension(path)
  local input = path

  if ext == "pdf" or ext == "tif" or ext == "tiff" or ext == "webp" or ext == "avif" then
    -- Keep generated previews to a single PNG for multipage or animated input.
    input = path .. "[0]"
  end

  vim.notify("Preparing preview...", vim.log.levels.INFO, { title = "Image Preview" })

  start_process({
    magick,
    input,
    target,
  }, function(result, launch_error)
    local display_name = vim.fn.fnamemodify(path, ":t")
    if not result or result.code ~= 0 then
      delete_file(target)
      notify_error("Could not convert " .. display_name .. " for preview. " .. process_error(result, launch_error))
      return
    end

    local valid, reason = validate(target)
    if not valid then
      delete_file(target)
      notify_error("Could not convert " .. display_name .. " for preview. The output PNG is invalid. " .. tostring(reason))
      return
    end

    spawn_wezterm_preview(wezterm, current_pane, target, path, target)
  end)
end

function M.open(path)
  path = vim.fn.fnamemodify(path or "", ":p")

  if path == "" or vim.fn.filereadable(path) ~= 1 then
    vim.notify("Preview file not found: " .. path, vim.log.levels.ERROR, { title = "Image Preview" })
    return
  end

  local ext = extension(path)
  if not supported_extensions[ext] then
    vim.notify("Unsupported preview format: ." .. ext, vim.log.levels.WARN, { title = "Image Preview" })
    return
  end

  if needs_validation(ext) then
    local valid, reason = validate(path)
    if not valid then
      notify_error(
        "Could not preview " .. vim.fn.fnamemodify(path, ":t") .. ". " .. tostring(reason)
          .. " Check the file or export it again in the intended format."
      )
      return
    end
  end

  local wezterm, pane_or_error = preview_terminal()
  if not wezterm then return notify_error(pane_or_error) end

  -- Existing previews stay open when another file is opened.
  if direct_extensions[ext] then
    spawn_wezterm_preview(wezterm, pane_or_error, path, path)
  else
    convert_then_preview(wezterm, pane_or_error, path)
  end
end

function M.close()
  close_latest_preview(false)
end

function M.close_all()
  close_all_previews(false)
end

function M.setup()
  vim.api.nvim_create_user_command("ImagePreview", function(opts)
    local path = opts.args ~= "" and opts.args or vim.api.nvim_buf_get_name(0)
    M.open(path)
  end, {
    nargs = "?",
    complete = "file",
    desc = "Preview an image or PDF in a new WezTerm tab",
  })

  vim.api.nvim_create_user_command("ImagePreviewClose", function()
    M.close()
  end, {
    desc = "Close the most recently opened WezTerm image preview tab",
  })

  vim.api.nvim_create_user_command("ImagePreviewCloseAll", function()
    M.close_all()
  end, {
    desc = "Close all WezTerm image preview tabs",
  })

  local group = vim.api.nvim_create_augroup("UserStableWezTermImagePreview", { clear = true })

  -- Open a WezTerm preview before Neovim reads the file as binary text.
  vim.api.nvim_create_autocmd("BufReadCmd", {
    group = group,
    pattern = patterns,
    callback = function(args)
      local path = vim.api.nvim_buf_get_name(args.buf)
      local previous_buf = vim.fn.bufnr("#")
      local win = vim.api.nvim_get_current_win()

      vim.bo[args.buf].buftype = "nofile"
      vim.bo[args.buf].bufhidden = "wipe"
      vim.bo[args.buf].swapfile = false
      vim.bo[args.buf].modifiable = true

      vim.api.nvim_buf_set_lines(args.buf, 0, -1, false, {
        "Opening a preview in a new WezTerm tab...",
        path,
        "",
        "The preview stays open until you close its tab.",
      })

      vim.bo[args.buf].modified = false
      vim.bo[args.buf].modifiable = false
      vim.bo[args.buf].filetype = "imagepreview"

      vim.schedule(function()
        M.open(path)

        if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == args.buf then
          if
            previous_buf > 0
            and previous_buf ~= args.buf
            and vim.api.nvim_buf_is_valid(previous_buf)
            and vim.api.nvim_buf_is_loaded(previous_buf)
          then
            pcall(vim.api.nvim_win_set_buf, win, previous_buf)
          else
            pcall(function()
              vim.api.nvim_set_current_win(win)
              vim.cmd("enew")
            end)
          end
        end

        if vim.api.nvim_buf_is_valid(args.buf) then
          pcall(vim.api.nvim_buf_delete, args.buf, { force = true })
        end
      end)
    end,
  })

  -- When Neovim exits, clean up every image tab that it spawned.
  vim.api.nvim_create_autocmd("VimLeavePre", {
    group = group,
    callback = function()
      close_all_previews(true)
    end,
  })
end

return M
