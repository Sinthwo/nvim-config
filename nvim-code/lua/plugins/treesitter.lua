return {
  {
    "nvim-treesitter/nvim-treesitter",
    lazy = false,
    build = vim.env.NVIM_CODE_AUTO_INSTALL ~= "0" and ":TSUpdate" or nil,

    config = function()
      require("nvim-treesitter").setup({})

      -- Map Neovim filetypes to their Tree-sitter parser names.
      vim.treesitter.language.register("bash", "sh")
      vim.treesitter.language.register("bicep", "bicep-params")
      vim.treesitter.language.register("terraform", "terraform-vars")

      local parsers = {
        "bash",
        "bicep",
        "csv",
        "hcl",
        "java",
        "json",
        "lua",
        "markdown",
        "markdown_inline",
        "powershell",
        "python",
        "query",
        "regex",
        "terraform",
        "toml",
        "tsv",
        "vim",
        "vimdoc",
        "yaml",
      }

      local function install_parsers()
        if vim.env.NVIM_CODE_AUTO_INSTALL == "0" then
          return
        end
        if vim.fn.executable("tree-sitter") == 1 then
          local ok, err = pcall(function()
            local treesitter = require("nvim-treesitter")
            local installed = {}
            for _, parser in ipairs(treesitter.get_installed()) do installed[parser] = true end
            local missing = {}
            for _, parser in ipairs(parsers) do
              if not installed[parser] then missing[#missing + 1] = parser end
            end
            if #missing > 0 then treesitter.install(missing) end
          end)
          if not ok then
            vim.notify("Parser installation failed: " .. tostring(err), vim.log.levels.WARN)
          end
        end
      end

      local group = vim.api.nvim_create_augroup("UserTreesitter", { clear = true })
      vim.api.nvim_create_autocmd("User", {
        group = group,
        pattern = "MasonToolsUpdateCompleted",
        callback = function()
          vim.schedule(install_parsers)
        end,
      })
      vim.schedule(install_parsers)

      local supported = {
        bash = true,
        bicep = true,
        ["bicep-params"] = true,
        csv = true,
        hcl = true,
        java = true,
        json = true,
        lua = true,
        markdown = true,
        ps1 = true,
        python = true,
        sh = true,
        terraform = true,
        ["terraform-vars"] = true,
        toml = true,
        tsv = true,
        vim = true,
        yaml = true,
      }

      local indent_filetypes = {
        bash = true,
        bicep = true,
        ["bicep-params"] = true,
        hcl = true,
        java = true,
        json = true,
        lua = true,
        python = true,
        sh = true,
        terraform = true,
        ["terraform-vars"] = true,
        yaml = true,
      }

      vim.api.nvim_create_autocmd("FileType", {
        group = group,
        callback = function(args)
          local ft = vim.bo[args.buf].filetype

          if not supported[ft] then
            return
          end

          pcall(vim.treesitter.start, args.buf)

          if indent_filetypes[ft] then
            vim.bo[args.buf].indentexpr =
              "v:lua.require'nvim-treesitter'.indentexpr()"
          end
        end,
      })
    end,
  },
}
