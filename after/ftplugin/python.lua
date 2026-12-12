-- 保留檔案原本有無結尾換行：repo 有些 .py 結尾沒有換行，nvim 預設會在存檔時補上而產生 git diff
vim.opt_local.fixendofline = false
