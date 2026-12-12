-- Run with :checkhealth coding. This report only inspects the local setup.
local M = {}

local function executable(h, name, purpose, required)
  local path = vim.fn.exepath(name)
  if path ~= "" then
    h.ok(purpose .. ": " .. path)
  elseif required then
    h.warn(purpose .. " not found on PATH.", { "Install " .. name .. " and restart Neovim." })
  else
    h.info(purpose .. " not found; only needed for that feature.")
  end
end

function M.check()
  local h = vim.health
  h.start("Coding profile")
  if vim.fn.has("nvim-0.12") == 1 then
    h.ok("Neovim 0.12 or newer")
  else
    h.error("Neovim 0.12 or newer is required.")
  end
  h.info("Profile: " .. (vim.env.NVIM_APPNAME or "default nvim"))
  for _, kind in ipairs({ "config", "data", "state", "cache" }) do
    h.info(kind .. ": " .. vim.fn.stdpath(kind))
  end
  executable(h, "git", "Git and plugin installation", true)
  executable(h, "rg", "Project text search (ripgrep)", true)
  executable(h, "fzf", "File and text pickers (fzf)", true)

  local lazy = vim.fs.joinpath(vim.fn.stdpath("data"), "lazy", "lazy.nvim")
  if vim.uv.fs_stat(lazy) then
    h.ok("Plugin manager: " .. lazy)
  else
    h.warn("Plugin manager not installed.", { "Start the coding profile with Git on PATH to install plugins." })
  end
  local mason = vim.fs.joinpath(vim.fn.stdpath("data"), "mason")
  if vim.uv.fs_stat(mason) then
    h.ok("Mason tool directory: " .. mason)
  else
    h.info("Mason tools have not been installed in this profile yet. Use :Mason to inspect or install them.")
  end
  if vim.env.NVIM_CODE_AUTO_INSTALL == "0" then
    h.info("Automatic language tool and parser installation is disabled (NVIM_CODE_AUTO_INSTALL=0).")
    h.info("Use :Mason for tools and :TSInstall for parsers as needed. Plugin installation remains enabled.")
  else
    h.info("Automatic language tool and parser installation is enabled. Set NVIM_CODE_AUTO_INSTALL=0 to disable it.")
  end

  h.start("Optional coding tools")
  executable(h, "tree-sitter", "Tree-sitter parser installation", false)
  executable(h, "python", "Python and Python debugging", false)
  executable(h, "node", "Node.js language tools", false)
  executable(h, "java", "Java language tools", false)
  executable(h, "wezterm", "WezTerm image previews", false)
  executable(h, "magick", "ImageMagick PDF previews", false)
  if vim.fn.executable("pwsh") ~= 1 and vim.fn.executable("powershell") ~= 1 then
    h.info("PowerShell not found; needed for PowerShell and Azure workflows.")
  end
  if vim.fn.executable("cl") ~= 1 and vim.fn.executable("clang") ~= 1 and vim.fn.executable("gcc") ~= 1 then
    h.info("No C compiler found on PATH; building Tree-sitter parsers requires one.")
  end
  h.info("Use :LspInfo for language servers and :ConformInfo for formatters in the current buffer.")
end

return M
