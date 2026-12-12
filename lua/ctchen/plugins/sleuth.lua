-- 依檔案內容偵測縮排；空檔/新檔則參考同目錄同類型檔案（如 scpbackend tests/ 是 4 空格、lite/ 是 2 空格）
return {
  "tpope/vim-sleuth",
  event = { "BufReadPre", "BufNewFile" },
}
