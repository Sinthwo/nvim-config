local M = {}
local providers = {
  panel = require("config.ai_panel"),
  grid = require("config.ai_sessions"),
}
local project = require("config.ai_project")
local labels = { total = "Session total", context = "Input context" }

local function notify(message, level)
  vim.notify(message, level or vim.log.levels.INFO, { title = "AI sessions" })
end

local function describe(session)
  local location = session.family .. " " .. session.kind
  if session.grid then
    location = string.format("%s %d, slot %d", location, session.grid, session.index)
  end
  local status = session.status == "finished" and "last response complete" or session.status
  local details = { session.name, location, status }
  local label = labels[session.usage_kind]
  if label then
    local count = session.tokens and tostring(session.tokens) .. " tokens" or "unavailable"
    details[#details + 1] = label .. " " .. count
  end
  details[#details + 1] = vim.fn.fnamemodify(session.root, ":~")
  return table.concat(details, "  |  ")
end

local function perform(session, action, ...)
  local called, done, err = pcall(providers[session.kind][action], session.id, ...)
  if not called then
    notify(tostring(done), vim.log.levels.WARN)
  elseif not done then
    notify(err or "This session is no longer open.", vim.log.levels.WARN)
  end
end

local function choose_action(session)
  vim.ui.select({ "Focus", "Rename", "Close" }, {
    prompt = session.name .. " (" .. vim.fn.fnamemodify(session.root, ":t") .. ")",
  }, function(action)
    if action == "Focus" then
      perform(session, "focus")
    elseif action == "Rename" then
      vim.ui.input({ prompt = "Session name ", default = session.name }, function(value)
        if not value then return end
        local name = vim.trim(value)
        if name == "" or name:find("%c") then
          notify("Enter a nonempty name on one line.", vim.log.levels.WARN)
          return
        end
        perform(session, "rename", name)
      end)
    elseif action == "Close" then
      vim.ui.select({ "Keep session", "Close session" }, {
        prompt = "End " .. session.name .. " in " .. session.root .. "?",
      }, function(choice)
        if choice == "Close session" then perform(session, "close") end
      end)
    end
  end)
end

local function pick()
  local sessions = {}
  for _, provider in pairs(providers) do
    vim.list_extend(sessions, provider.list())
  end
  if #sessions == 0 then
    notify("Open a Codex or Claude panel or grid first.")
    return
  end
  table.sort(sessions, function(a, b)
    local left, right = project.key(a.root), project.key(b.root)
    if left ~= right then return left < right end
    if a.family ~= b.family then return a.family < b.family end
    if a.kind ~= b.kind then return a.kind < b.kind end
    return a.id < b.id
  end)
  vim.ui.select(sessions, { prompt = "AI sessions", format_item = describe }, function(session)
    if session then choose_action(session) end
  end)
end

function M.setup()
  vim.api.nvim_create_user_command("AISessions", pick, { desc = "Manage Codex and Claude sessions" })
  vim.keymap.set("n", "<leader>as", pick, { desc = "Manage AI sessions" })
end

return M
