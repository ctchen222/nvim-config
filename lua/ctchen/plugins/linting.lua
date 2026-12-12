return {
  "mfussenegger/nvim-lint",
  event = { "BufReadPre", "BufNewFile" },
  config = function()
    local lint = require("lint")

    local eslint_filetypes = {
      javascript = true,
      javascriptreact = true,
      typescript = true,
      typescriptreact = true,
      svelte = true,
      vue = true,
    }

    local eslint_config_files = {
      "eslint.config.js",
      "eslint.config.mjs",
      "eslint.config.cjs",
      ".eslintrc",
      ".eslintrc.js",
      ".eslintrc.cjs",
      ".eslintrc.json",
      ".eslintrc.yaml",
      ".eslintrc.yml",
    }

    local function find_eslint_root(bufnr)
      local bufname = vim.api.nvim_buf_get_name(bufnr)
      local start = bufname ~= "" and vim.fs.dirname(bufname) or vim.uv.cwd()
      return vim.fs.find(eslint_config_files, { path = start, upward = true })[1]
    end

    lint.linters_by_ft = {
      python = { "ruff" },
      markdown = { "vale" },
      sql = { "sqlfluff" },
    }

    -- scpbackend README：flake8 忽略 E203,W503,E501（W503 ruff 已移除）；不含 isort（I），與存檔的 import 行為一致
    lint.linters.ruff.args = vim.list_extend(
      vim.deepcopy(lint.linters.ruff.args),
      { "--select", "E,F,W", "--ignore", "E203,E501" }
    )

    -- 與存檔格式化（scripts/pyfmt.py）一致：只顯示相對 git HEAD 改動行的診斷，
    -- 沒改過的歷史程式碼（scpbackend views.py 等）不報。新檔/未追蹤檔整檔檢查。
    local function changed_lines(bufnr)
      local file = vim.api.nvim_buf_get_name(bufnr)
      local dir = vim.fs.dirname(file)
      local function git(args)
        local r = vim.system(vim.list_extend({ "git", "-C", dir }, args), { text = true }):wait()
        return r.code, r.stdout or ""
      end
      if git({ "ls-files", "--error-unmatch", file }) ~= 0 then
        return nil -- 未追蹤：全部
      end
      local code, out = git({ "diff", "-U0", "HEAD", "--", file })
      if code ~= 0 then
        return nil
      end
      local set = {}
      for start, count in out:gmatch("\n@@ %-%d+,?%d* %+(%d+),?(%d*) @@") do
        local n = count == "" and 1 or tonumber(count)
        for l = tonumber(start), tonumber(start) + math.max(n, 1) - 1 do
          set[l - 1] = true -- diagnostic lnum 為 0-based
        end
      end
      return set
    end

    local ruff_parser = lint.linters.ruff.parser
    lint.linters.ruff.parser = function(output, bufnr, cwd)
      local diags = ruff_parser(output, bufnr, cwd)
      local set = changed_lines(bufnr)
      if not set then
        return diags
      end
      return vim.tbl_filter(function(d)
        return set[d.lnum] or false
      end, diags)
    end

    lint.linters.sqlfluff.args = {
      "lint",
      "--format=json",
      "--dialect",
      "postgres",
      "-",
    }

    local lint_augroup = vim.api.nvim_create_augroup("lint", { clear = true })

    local function try_lint(bufnr, event)
      bufnr = bufnr or vim.api.nvim_get_current_buf()
      if not vim.api.nvim_buf_is_valid(bufnr) or bufnr ~= vim.api.nvim_get_current_buf() then
        return
      end

      local ft = vim.bo[bufnr].filetype
      if eslint_filetypes[ft] then
        if event == "InsertLeave" then
          return
        end

        local config_path = find_eslint_root(bufnr)
        if not config_path then
          return
        end

        lint.try_lint("eslint", {
          cwd = vim.fs.dirname(config_path),
        })
        return
      end

      lint.try_lint()
    end

    -- 移除 BufEnter 以提升效能，只在儲存和離開 insert mode 時 lint
    vim.api.nvim_create_autocmd({ "BufWritePost", "InsertLeave" }, {
      group = lint_augroup,
      callback = function(args)
        -- 延遲執行以避免阻塞
        vim.defer_fn(function()
          try_lint(args.buf, args.event)
        end, 100)
      end,
    })

    vim.keymap.set("n", "<leader>l", function()
      try_lint()
    end, { desc = "Trigger linting for current file" })
  end,
}

