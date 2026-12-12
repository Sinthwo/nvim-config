local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"

if not (vim.uv or vim.loop).fs_stat(lazypath) then
  if vim.fn.executable("git") ~= 1 then
    error("Cannot install the plugin manager: Git is not on PATH. Install Git and restart the coding profile.")
  end
  vim.api.nvim_echo({ { "First start: installing the plugin manager with Git...", "None" } }, true, {})
  local result = vim.fn.system({
    "git",
    "clone",
    "--filter=blob:none",
    "--branch=stable",
    "https://github.com/folke/lazy.nvim.git",
    lazypath,
  })

  if vim.v.shell_error ~= 0 then
    error("Could not install the plugin manager. Check network access and Git, then restart Neovim.\n" .. result)
  end
end

vim.opt.rtp:prepend(lazypath)

require("lazy").setup("plugins", {
  -- No configured plugins require LuaRocks; avoids hererocks errors on Windows.
  rocks = { enabled = false },

  defaults = {
    lazy = true,
  },

  install = {
    colorscheme = { "tokyonight" },
  },

  checker = {
    enabled = false,
  },

  change_detection = {
    notify = false,
  },

  performance = {
    cache = {
      enabled = true,
    },

    rtp = {
      disabled_plugins = {
        "gzip",
        "tarPlugin",
        "tohtml",
        "tutor",
        "zipPlugin",
      },
    },
  },
})
