return {
  {
    "mason-org/mason.nvim",
    opts = {},
  },

  {
    "mason-org/mason-lspconfig.nvim",
    dependencies = {
      "mason-org/mason.nvim",
      "neovim/nvim-lspconfig",
    },
    opts = {
      automatic_enable = {
        exclude = { "qmlls" },
      },

      ensure_installed = {
        -- lua_ls is installed from Termux's repo (pkg install lua-language-server):
        -- Mason's prebuilt lua-language-server is a glibc binary and will not
        -- run natively on Termux/Bionic. The remaining servers are npm-based.
        "html",
        "cssls",
        "ts_ls",
        "tailwindcss",
        "eslint",
        "jsonls",
        "emmet_language_server",
      },
    },
  },

  {
    "neovim/nvim-lspconfig",
    config = function()
      -- Lua
      vim.lsp.config("lua_ls", {
        settings = {
          Lua = {
            diagnostics = {
              globals = { "vim" },
            },
          },
        },
      })
      -- lua-language-server comes from Termux's package repo, not Mason, so
      -- mason-lspconfig's automatic_enable does not start it.
      vim.lsp.enable("lua_ls")

      -- QML (only if qmlls is installed on this host)
      if vim.fn.executable("qmlls") == 1 then
        vim.lsp.config("qmlls", {
          cmd = { "qmlls" },
          filetypes = { "qml", "qmljs" },
        })
        vim.lsp.enable("qmlls")
      end
    end,
  },
}
