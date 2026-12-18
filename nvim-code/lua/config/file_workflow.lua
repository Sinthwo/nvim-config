local M = {}

local languages = {
  { "Plain text", "text", "txt" }, { "Markdown", "markdown", "md" },
  { "Lua", "lua", "lua" }, { "Python", "python", "py" },
  { "JavaScript", "javascript", "js" }, { "TypeScript", "typescript", "ts" },
  { "HTML", "html", "html" }, { "CSS", "css", "css" },
  { "JSON", "json", "json" }, { "YAML", "yaml", "yaml" },
  { "Terraform", "terraform", "tf" }, { "Terraform variables", "terraform-vars", "tfvars" },
  { "Java", "java", "java" }, { "C", "c", "c" },
  { "C++", "cpp", "cpp" }, { "C#", "cs", "cs" },
  { "Rust", "rust", "rs" }, { "Go", "go", "go" },
  { "Shell", "sh", "sh" }, { "PowerShell", "ps1", "ps1" },
  { "SQL", "sql", "sql" }, { "XML", "xml", "xml" },
}

local function warn(message)
  vim.notify(tostring(message), vim.log.levels.WARN, { title = "File" })
end

-- Filter first, then select; an empty search lists every available language.
local function choose_type(path, callback)
  vim.ui.select({ "Detect from filename", "Choose language", "Cancel" }, { prompt = "File type" }, function(choice)
    if choice == "Detect from filename" then
      callback(path, nil)
    elseif choice == "Choose language" then
      vim.ui.input({ prompt = "Search language (empty lists all): " }, function(query)
        if query == nil then return end
        local matches = {}
        for _, lang in ipairs(languages) do
          if (lang[1] .. " " .. lang[2] .. " " .. lang[3]):lower():find(query:lower(), 1, true) then
            matches[#matches + 1] = lang
          end
        end
        if #matches == 0 then warn("No matching language; try again."); return end
        vim.ui.select(matches, { prompt = "Language", format_item = function(item)
          return item[1] .. " (." .. item[3] .. ")"
        end }, function(lang)
          if not lang then return end
          local name = vim.fn.fnamemodify(path, ":t")
          if not name:find("%.") then path = path .. "." .. lang[3] end
          local detected = vim.filetype.match({ filename = path })
          if detected and detected ~= lang[2] then
            vim.ui.select({ "Use selected language", "Use filename type", "Cancel" }, {
              prompt = "Filename suggests " .. detected .. "; selected " .. lang[1],
            }, function(answer)
              if answer == "Use selected language" then callback(path, lang[2])
              elseif answer == "Use filename type" then callback(path, nil) end
            end)
          else
            callback(path, lang[2])
          end
        end)
      end)
    end
  end)
end

local function ask_path(prompt, callback)
  local cwd = vim.fn.getcwd()
  vim.ui.input({ prompt = prompt, completion = "file" }, function(path)
    if not path or path == "" then return end
    -- Resolve relative names against the project directory at invocation time.
    -- Expand a leading home directory without interpreting filename patterns.
    path = vim.fs.normalize(path, { expand_env = false })
    if not path:match("^%a:[/\\]") and not path:match("^[/\\]") then
      path = vim.fs.joinpath(cwd, path)
    end
    path = vim.fn.fnamemodify(path, ":p")
    choose_type(path, callback)
  end)
end

function M.save(buf, done)
  buf = buf or vim.api.nvim_get_current_buf()
  if not vim.api.nvim_buf_is_valid(buf) then return end
  if vim.bo[buf].buftype ~= "" then warn("This buffer is not a regular file."); return end
  local function write(path, filetype)
    if not vim.api.nvim_buf_is_valid(buf) then return end
    local ok, err = pcall(vim.api.nvim_buf_call, buf, function()
      if path then
        vim.cmd.saveas({ args = { path }, magic = { file = false, bar = false } })
      else
        vim.cmd.write()
      end
    end)
    if not ok then
      local message = tostring(err)
      if path and (message:find("E139:", 1, true) or message:find("E95:", 1, true)) then
        warn("That file is already open in another buffer. Your edits are still here. Choose a different filename to save this buffer.")
      else
        warn(message:match("Vim:E%d+:[^\n]+") or message)
      end
      return
    end
    if filetype then
      vim.bo[buf].filetype = filetype
    elseif path and vim.bo[buf].filetype == "" then
      vim.bo[buf].filetype = vim.filetype.match({ filename = path }) or ""
    end
    if done then done() end
  end
  if vim.api.nvim_buf_get_name(buf) ~= "" then write(); return end
  ask_path("Save as: ", write)
end

function M.close(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  if not vim.api.nvim_buf_is_valid(buf) then return end
  if vim.bo[buf].modified and vim.api.nvim_buf_get_name(buf) == "" and vim.bo[buf].buftype == "" then
    vim.ui.select({ "Save", "Discard", "Cancel" }, { prompt = "Close unnamed buffer?" }, function(choice)
      if not vim.api.nvim_buf_is_valid(buf) then return end
      if choice == "Save" then M.save(buf, function() M.close(buf) end)
      elseif choice == "Discard" then vim.api.nvim_buf_delete(buf, { force = true }) end
    end)
    return
  end
  if rawget(_G, "Snacks") and Snacks.bufdelete then
    Snacks.bufdelete({ buf = buf })
  else
    local ok, err = pcall(vim.api.nvim_buf_delete, buf, { force = false })
    if not ok then warn(err) end
  end
end

function M.new()
  local win = vim.api.nvim_get_current_win()
  ask_path("New file: ", function(path, filetype)
    if not vim.api.nvim_win_is_valid(win) then return end
    if vim.uv.fs_stat(path) then
      warn("A file with that name already exists: " .. path)
      return
    end
    local buf = vim.api.nvim_create_buf(true, false)
    local ok, err = pcall(function()
      vim.api.nvim_buf_set_name(buf, path)
      vim.api.nvim_win_set_buf(win, buf)
      if filetype then vim.bo[buf].filetype = filetype
      else vim.bo[buf].filetype = vim.filetype.match({ filename = path }) or "" end
    end)
    if not ok then
      pcall(vim.api.nvim_buf_delete, buf, { force = true })
      warn(err)
    end
  end)
end

return M
