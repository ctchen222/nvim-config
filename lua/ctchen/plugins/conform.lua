local function prettier_config(dirname)
  return vim.fs.find({
    ".prettierrc",
    ".prettierrc.json",
    ".prettierrc.yaml",
    ".prettierrc.yml",
    ".prettierrc.js",
    ".prettierrc.cjs",
    ".prettierrc.mjs",
    "prettier.config.js",
    "prettier.config.cjs",
    "prettier.config.mjs",
  }, { path = dirname, upward = true })[1]
end

-- 有 prettier 設定 → 專案自己的 prettier；沒有 → jsfmt（只排改動的行、照周圍檔案的風格）
local js = { "prettier", "jsfmt", stop_after_first = true }

return {
  "stevearc/conform.nvim",
  event = { "BufWritePre" },
  cmd = { "ConformInfo" },
  keys = {
    {
      "<leader>cf",
      function()
        require("conform").format({ async = true })
      end,
      mode = "",
      desc = "Format buffer",
    },
  },
  opts = {
    formatters_by_ft = {
      lua = { "stylua" },
      javascript = js,
      javascriptreact = js,
      typescript = js,
      typescriptreact = js,
      go = { "goimports" },
      cs = { "csharpier" },
      xml = { "xmlformatter" },
      sql = { "sqlfluff" },
      mysql = { "sqlfluff" },
      plsql = { "sqlfluff" },
      -- scpbackend README：isort（--profile black）+ black（行寬 88）
      python = { "pyfmt" },
      java = { "google-java-format" },
    },
    formatters = {
      -- 只格式化相對 git HEAD 改動的行（autopep8 E11 → isort → black），
      -- 舊檔案未改動的程式碼保持原樣；任何一步失敗就整個不套用。見 scripts/pyfmt.py
      pyfmt = {
        -- 用 mason black venv 的 Python（3.13）：系統 python3 是 3.9，無法解析 3.10+ 語法
        command = vim.fn.stdpath("data") .. "/mason/packages/black/venv/bin/python",
        args = { "-I", vim.fn.stdpath("config") .. "/scripts/pyfmt.py", "$FILENAME" },
        -- isort 的 first-party 判斷依執行目錄而定；固定在 git 根目錄，不受 nvim 啟動位置影響
        cwd = function(self, ctx)
          return require("conform.util").root_file({ ".git" })(self, ctx)
        end,
      },
      sqlfluff = {
        args = { "format", "--dialect", "postgres", "-" },
      },
      -- 只在專案有 prettier 設定且裝了自己的 prettier 時格式化：
      -- 沒設定的舊 code（如 scpbackend django/templates）從未被 prettier 格式化，整檔重排會毀掉 diff；
      -- mason 的 prettier 版本和專案 lockfile 不同，輸出也不同，所以不 fallback。
      prettier = {
        condition = function(_, ctx)
          local config = prettier_config(ctx.dirname)
          if not config then
            return false
          end
          if vim.fs.find("node_modules/.bin/prettier", { path = ctx.dirname, upward = true })[1] then
            return true
          end
          vim.notify_once(
            "prettier 未安裝於 " .. vim.fs.dirname(config) .. "，存檔不格式化（請先 npm ci）",
            vim.log.levels.WARN
          )
          return false
        end,
      },
      -- 沒 prettier 設定的 JS（scpbackend tests/、django/）：縮排/引號/分號取自檔案的 HEAD 版本，
      -- 新檔取自同目錄的檔案；只排相對 HEAD 改動的行，新檔整檔排。見 scripts/jsfmt.mjs
      jsfmt = {
        command = "node",
        args = {
          vim.fn.stdpath("config") .. "/scripts/jsfmt.mjs",
          "$FILENAME",
          vim.fn.stdpath("data") .. "/mason/packages/prettier/node_modules/prettier/index.mjs",
        },
        condition = function(_, ctx)
          return not prettier_config(ctx.dirname)
        end,
      },
    },
    default_format_opts = {
      lsp_format = "never",
    },
    format_on_save = function(bufnr)
      if vim.g.disable_autoformat or vim.b[bufnr].disable_autoformat then
        return false
      end
      return { timeout_ms = 2000, lsp_format = "never" }
    end,
  },
}

