vim.cmd("let g:netrw_liststyle = 3")

local opt = vim.opt

opt.relativenumber = true
opt.number = true

-- tabs & indentation
-- opt.tabstop = 4 -- 2 spaces for tabs
-- opt.shiftwidth = 4 -- 2 spaces for indent width
-- opt.expandtab = true -- expand tab to spaces
-- opt.autoindent = true -- copy indent from current line when starting new one

opt.tabstop = 2 -- 2 spaces for tabs
opt.shiftwidth = 2 -- 2 spaces for indent width
opt.expandtab = true -- expand tab to spaces
-- opt.autoindent = true -- copy indent from current line when starting new one

opt.wrap = false

-- 存檔不自動補結尾換行，保留檔案原狀；需要結尾換行的專案由 formatter（prettier/black）負責
opt.fixendofline = false

-- search settings
opt.ignorecase = true -- ignore case when searching
opt.smartcase = true -- if you include mixed case in your search, assumes you want case-sensitive

opt.cursorline = true
opt.laststatus = 3

-- turn on termguicolors for tokyonight colorscheme to work
-- (have to use iterm2 or any other true color terminal)
opt.termguicolors = true
opt.signcolumn = "yes" -- show sign column so that text doesn't shift

-- backspace
opt.backspace = "indent,eol,start" -- allow backspace on indent, end of line or insert mode start position

-- clipboard
opt.clipboard:append("unnamedplus") -- use system clipboard as default register

-- split windows
opt.splitright = true -- split vertical window to the right
opt.splitbelow = true -- split horizontal window to the bottom

-- turn off swapfile
opt.swapfile = false

opt.spell = true

-- Helm filetype detection (files in templates/ with .yaml/.yml)
vim.filetype.add({
  pattern = {
    [".*/templates/.*%.yaml"] = "helm",
    [".*/templates/.*%.yml"] = "helm",
    [".*/templates/.*%.tpl"] = "helm",
    ["helmfile.*%.yaml"] = "helm",
  },
})

-- Go template filetype detection
vim.filetype.add({
  extension = {
    gotmpl = "gotmpl",
    tmpl = "gotmpl",
  },
})


-- Make Go-installed tools (gopls, goimports, ...) visible to Neovim
local gobin = vim.fn.expand("~/go/bin")
if vim.fn.isdirectory(gobin) == 1 and not vim.env.PATH:find(gobin, 1, true) then
  vim.env.PATH = gobin .. ":" .. vim.env.PATH
end

-- Auto-activate ~/venvs/<repo name> (same effect as `source bin/activate`) so pyright,
-- terminals and :!python use the project's environment. Runs before plugins load, so
-- every LSP/job started later inherits it; an already-activated venv wins.
if not vim.env.VIRTUAL_ENV then
  local cwd = vim.uv.cwd()
  local root = vim.fs.root(cwd, ".git") or cwd
  local venv = vim.fn.expand("~/venvs/") .. vim.fs.basename(root)
  if vim.fn.executable(venv .. "/bin/python") == 1 then
    vim.env.VIRTUAL_ENV = venv
    vim.env.PATH = venv .. "/bin:" .. vim.env.PATH
    vim.env.PYTHONHOME = nil
  end
end
