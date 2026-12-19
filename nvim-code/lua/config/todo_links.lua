local M = {}

function M.valid_url(url)
  return type(url) == "string" and not url:find('[%s%c"<>\\]')
    and url:lower():match("^https?://[^/%?#]+") ~= nil
end

local function warn(message)
  vim.notify(message, vim.log.levels.WARN, { title = "TODO websites" })
end

local function open(url)
  if not M.valid_url(url) then return end
  if vim.fn.has("win32") == 1 then
    -- Pass the URL as data to the Windows default browser handler.
    local command = "[System.Diagnostics.Process]::Start([System.Diagnostics.ProcessStartInfo]@{"
      .. "FileName = $env:NVIM_TODO_WEBSITE_URL; UseShellExecute = $true }) | Out-Null"
    local ok, err = pcall(vim.system, {
      "powershell.exe", "-NoProfile", "-NonInteractive", "-Command", command,
    }, { env = { NVIM_TODO_WEBSITE_URL = url }, text = true }, function(result)
      if result.code ~= 0 then vim.schedule(function() warn("Could not open the website.") end) end
    end)
    if not ok then warn(tostring(err)) end
    return
  end
  local ok, result, err = pcall(vim.ui.open, url)
  if not ok or err then warn(err or tostring(result)) end
end

function M.pick(links, update, prompt_title)
  local items = vim.deepcopy(links)
  items[#items + 1] = { label = "Add website", action = "add" }
  if #links > 0 then items[#items + 1] = { label = "Remove website", action = "remove" } end
  local function format(link)
    if link.url then return link.label .. "  ·  " .. link.url end
    return link.label
  end
  vim.ui.select(items, { prompt = "Card websites", format_item = format }, function(item)
    if not item then return end
    if item.action == "add" then
      vim.ui.input({ prompt = "Website URL " }, function(value)
        if value == nil then return end
        local url = vim.trim(value)
        if not M.valid_url(url) then warn("Enter an HTTP or HTTPS website URL."); return end
        local host = url:match("^.-://([^/%?#]+)")
        prompt_title("Website label ", host, function(label)
          update(function(current)
            for _, link in ipairs(current) do
              if link.url == url then warn("This website is already on the card."); return false end
            end
            current[#current + 1] = { label = label, url = url }
          end)
        end)
      end)
    elseif item.action == "remove" then
      vim.ui.select(links, { prompt = "Choose a website to remove", format_item = format }, function(link)
        if not link then return end
        update(function(current)
          for index, entry in ipairs(current) do
            if entry.url == link.url then table.remove(current, index); return end
          end
          return false
        end)
      end)
    else
      open(item.url)
    end
  end)
end

return M
