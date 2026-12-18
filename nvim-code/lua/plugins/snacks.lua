local function dashboard_action(key, desc, action)
  return { icon = key, key = key, desc = desc, action = action }
end

return {
  {
    "folke/snacks.nvim",
    priority = 1000,
    lazy = false,

    opts = {
      bigfile = { enabled = true },
      quickfile = { enabled = true },
      terminal = { enabled = true },
      dashboard = {
        enabled = true,
        -- Keep each shortcut beside its label.
        width = 42,
        row = 1,
        formats = {
          -- Shortcut letters are already shown beside the labels.
          key = function(_)
            return { { "", hl = "key" } }
          end,
        },
        preset = {
          header = "NEOVIM",
          keys = {
            dashboard_action("f", "Find file", ":FzfLua files"),
            dashboard_action("g", "Search text", ":FzfLua live_grep"),
            dashboard_action("r", "Recent files", ":FzfLua oldfiles"),
            dashboard_action("e", "File explorer", ":Neotree show left"),
            dashboard_action("n", "New file", function() require("config.file_workflow").new() end),
            dashboard_action("l", "Manage plugins", ":Lazy"),
            dashboard_action("c", "Config files", function()
              require("fzf-lua").files({ cwd = vim.fn.stdpath("config") })
            end),
            dashboard_action("t", "Terminal", ":TerminalPanel"),
            dashboard_action("d", "TODO boards", ":TodoBoards"),
            dashboard_action("x", "Close dashboard", ":DashboardClose"),
            dashboard_action("Q", "Quit Neovim (Shift+Q)", ":qa"),
          },
        },
        sections = {
          { section = "header", padding = 1 },
          -- Keep actions close together on smaller terminals.
          { section = "keys", gap = 0, padding = 1 },
          {
            icon = "R",
            title = "Recent files",
            section = "recent_files",
            limit = 4,
            padding = 1,
            enabled = function()
              return vim.o.lines >= 31
            end,
          },
          { section = "startup" },
        },
      },
      notifier = { enabled = true, timeout = 3500, style = "compact" },
      statuscolumn = {
        enabled = true,
        left = { "mark", "sign" },
        right = { "fold", "git" },
        folds = { open = false, git_hl = false },
      },
      picker = { enabled = true },
      gitbrowse = { enabled = true },
      lazygit = { enabled = true },
      -- config.image_preview handles image and PDF previews through WezTerm.
      image = { enabled = false },

      input = { enabled = true },
      indent = {
        enabled = true,
        animate = { enabled = false },
      },
    },

    keys = {
      {
        "<leader>tt",
        function()
          Snacks.terminal(nil, {
            cwd = require("config.project").root(),
            win = { position = "bottom", height = 0.30 },
          })
        end,
        desc = "Toggle terminal",
      },
      { "<leader>ac", "<cmd>CodexPrompt<CR>", desc = "Open Codex panel" },
      { "<leader>aC", "<cmd>ClaudePrompt<CR>", desc = "Open Claude panel" },
      {
        "<leader>tf",
        function()
          Snacks.terminal(nil, {
            cwd = require("config.project").root(),
            win = { position = "float", height = 0.75, width = 0.86, border = "rounded" },
          })
        end,
        desc = "Toggle floating terminal",
      },
      {
        "<leader>ud",
        function() Snacks.notifier.hide() end,
        desc = "Dismiss notifications",
      },
      {
        "<leader>un",
        function()
          Snacks.notifier.show_history()
        end,
        desc = "Notification history",
      },
    },
  },
}
