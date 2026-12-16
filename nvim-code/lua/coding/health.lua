-- Run with :checkhealth coding. This report only inspects the local setup.
local M = {}

local function executable(h, name, purpose, install_hint, required)
  local path = vim.fn.exepath(name)
  if path ~= "" then
    h.ok(purpose .. ": " .. path)
  elseif required then
    h.warn(purpose .. " not found on PATH.", { install_hint })
  else
    h.info(purpose .. " unavailable. " .. install_hint)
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
  executable(h, "git", "Git and plugin installation", "Install Git for Windows and reopen your terminal.", true)
  executable(h, "rg", "Project text search (ripgrep)", "Install ripgrep and reopen your terminal.", true)
  executable(h, "fzf", "File and text pickers (fzf)", "Install fzf and reopen your terminal.", true)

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

  h.start("Tree-sitter parser installation")
  executable(h, "tree-sitter", "Tree-sitter CLI", "Install Tree-sitter CLI 0.26.1 or newer on PATH.")
  executable(h, "curl", "Parser downloads (curl)", "Put curl on PATH to download parsers.")
  executable(h, "tar", "Parser extraction (tar)", "Put tar on PATH to extract parser sources.")
  if vim.fn.executable("cl") ~= 1 and vim.fn.executable("clang") ~= 1 and vim.fn.executable("gcc") ~= 1 then
    h.info("No C compiler found on PATH. Install Clang or launch Neovim from a Developer PowerShell session with MSVC.")
  end
  h.info("Use :checkhealth nvim-treesitter for parser-specific diagnostics.")

  h.start("Optional coding tools")
  executable(h, "python", "Python and Python debugging", "Install Python and add it to PATH.")
  executable(h, "node", "Node.js language tools and AI usage reporting", "Install Node.js and add it to PATH.")
  executable(h, "java", "Java language tools", "See the Java setup in MANUAL.md for the JDK requirement.")
  executable(h, "wezterm", "WezTerm image previews", "Install WezTerm and add it to PATH.")
  executable(h, "magick", "ImageMagick PDF previews", "See the image and PDF setup in SETUP-CLOUD-TOOLS.md.")
  if vim.fn.has("win32") == 1 then
    local powershell = require("config.paths").find_powershell()
    if powershell then
      h.ok("PowerShell: " .. powershell)
    else
      h.info("PowerShell unavailable. Install PowerShell 7 for PowerShell and Azure workflows.")
    end
  end
  h.info("Use :LspInfo for language servers and :ConformInfo for formatters in the current buffer.")
end

return M
