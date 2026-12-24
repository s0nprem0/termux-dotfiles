-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here

vim.g.mapleader = " "
vim.g.maplocalleader = ";"

vim.g.snacks_animate = false

vim.opt.wrap = true

vim.opt.list = true
vim.opt.listchars = { tab = "» ", trail = "·", nbsp = "␣" }

vim.opt.number = true
vim.opt.relativenumber = false

vim.opt.title = true
vim.opt.autoindent = true
vim.opt.smartindent = true
vim.opt.breakindent = true

vim.opt.expandtab = true -- convert tabs to spaces
vim.opt.shiftwidth = 2
vim.opt.tabstop = 2
vim.opt.softtabstop = 2

vim.opt.hlsearch = true
vim.opt.backup = false

vim.opt.cmdheight = 0
vim.opt.laststatus = 0
vim.opt.scrolloff = 10
vim.opt.inccommand = "split"

vim.opt.ignorecase = true

vim.opt.path:append({ "**" })
vim.opt.wildignore:append({ "*/node_modules/*" })

-- ignore files vim doesnt use
vim.opt.wildignore:append(".git,.hg,.svn")
vim.opt.wildignore:append("*.aux,*.out,*.toc")
vim.opt.wildignore:append("*.o,*.obj,*.exe,*.dll,*.manifest,*.rbc,*.class")
vim.opt.wildignore:append("*.ai,*.bmp,*.gif,*.ico,*.jpg,*.jpeg,*.png,*.psd,*.webp")
vim.opt.wildignore:append("*.avi,*.divx,*.mp4,*.webm,*.mov,*.m2ts,*.mkv,*.vob,*.mpg,*.mpeg")
vim.opt.wildignore:append("*.mp3,*.oga,*.ogg,*.wav,*.flac")
vim.opt.wildignore:append("*.eot,*.otf,*.ttf,*.woff")
vim.opt.wildignore:append("*.doc,*.pdf,*.cbr,*.cbz")
vim.opt.wildignore:append("*.zip,*.tar.gz,*.tar.bz2,*.rar,*.tar.xz,*.kgb")
vim.opt.wildignore:append("*.swp,*.lock,.DS_Store,._*")

vim.opt.splitkeep = "cursor"

-- Add asterisks in block comments
vim.opt.formatoptions:append({ "r" })

-- Termux clipboard support via Termux:API. The termux-api package only
-- provides the commands; they need the separate Termux:API add-on app to be
-- installed and responding. Probe once and only override Neovim's clipboard
-- provider when the API actually answers.
local is_termux = vim.env.TERMUX_VERSION ~= nil
  or (vim.env.PREFIX ~= nil and vim.env.PREFIX:match("com%.termux") ~= nil)

local function termux_api_ready()
  if vim.fn.executable("termux-battery-status") == 0 then
    return false
  end
  local ok, proc = pcall(vim.system, { "termux-battery-status" }, { text = true, timeout = 800 })
  if not ok or proc == nil then
    return false
  end
  local res = proc:wait()
  return res.code == 0 and res.stdout ~= nil and res.stdout ~= ""
end

if
  is_termux
  and vim.fn.executable("termux-clipboard-set") == 1
  and vim.fn.executable("termux-clipboard-get") == 1
  and termux_api_ready()
then
  vim.g.clipboard = {
    name = "TermuxClipboard",
    copy = {
      ["+"] = "termux-clipboard-set",
      ["*"] = "termux-clipboard-set",
    },
    paste = {
      ["+"] = "termux-clipboard-get",
      ["*"] = "termux-clipboard-get",
    },
    cache_enabled = 0,
  }
  vim.opt.clipboard = "unnamedplus"
end
