vim.g.mapleader = " "
vim.g.maplocalleader = "\\"

require("config.options")
require("config.filetypes")
require("config.lazy")
require("config.autocmds")
require("config.keymaps")
require("config.todo").setup()
require("config.workspace").setup()
require("config.ai_panel").setup()
require("config.ai_controls").setup()
require("config.background").setup()
-- Extra commands do not affect existing keymaps or wallpaper controls.
require("config.ai_context").setup()
