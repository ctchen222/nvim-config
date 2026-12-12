local function review_branch()
  local dir = vim.bo.buftype == "" and vim.fs.dirname(vim.api.nvim_buf_get_name(0)) or nil
  local refs = vim.system({
    "git", "for-each-ref", "--format=%(refname:short) %(symref:short)", "refs/remotes", "refs/heads",
  }, { cwd = dir or vim.fn.getcwd(), text = true }):wait()
  if refs.code ~= 0 then
    return vim.notify(refs.stderr, vim.log.levels.ERROR)
  end
  local branches, default = {}, nil
  for name, target in refs.stdout:gmatch("(%S+) ([^\n]*)\n") do
    if target == "" then
      table.insert(branches, name)
    elseif name == "origin/HEAD" or name == "origin" then
      default = target
    end
  end
  if default then
    branches = vim.tbl_filter(function(name) return name ~= default end, branches)
    table.insert(branches, 1, default)
  end
  vim.ui.select(branches, { prompt = "PR base branch" }, function(base)
    if base then
      require("gitsigns").diff(base .. "...HEAD")
    end
  end)
end

local function review_line()
  local file = vim.api.nvim_buf_get_name(0)
  if vim.bo.buftype ~= "" or file == "" then
    return vim.notify("Open a working-tree file first")
  end
  local line = vim.fn.line(".")
  local result = vim.system({
    "git", "blame", "--porcelain", "-L", line .. ",+1", "--contents", "-", "--", vim.fs.basename(file),
  }, { cwd = vim.fs.dirname(file), stdin = vim.api.nvim_buf_get_lines(0, 0, -1, false), text = true }):wait()
  if result.code ~= 0 then
    return vim.notify(result.stderr, vim.log.levels.ERROR)
  end
  local sha = result.stdout:match("^%x+")
  if not sha or sha:match("^0+$") then
    return vim.notify("This line has not been committed yet")
  end
  require("gitsigns").diff(sha, nil, { commit = true })
end

return {
  "lewis6991/gitsigns.nvim",
  event = { "BufReadPre", "BufNewFile" },
  keys = {
    { "<leader>hP", review_branch, desc = "Review branch against PR base" },
    { "<leader>hA", function() require("gitsigns").diff() end, desc = "Review working tree" },
    { "<leader>hc", review_line, desc = "Review commit for current line" },
  },
  opts = {
    on_attach = function(bufnr)
      local gs = package.loaded.gitsigns

      local function map(mode, l, r, desc)
        vim.keymap.set(mode, l, r, { buffer = bufnr, desc = desc })
      end

      -- Navigation
      map("n", "]h", gs.next_hunk, "Next Hunk")
      map("n", "[h", gs.prev_hunk, "Prev Hunk")

      -- Actions
      map("n", "<leader>hs", gs.stage_hunk, "Stage hunk")
      map("n", "<leader>hr", gs.reset_hunk, "Reset hunk")
      map("v", "<leader>hs", function()
        gs.stage_hunk({ vim.fn.line("."), vim.fn.line("v") })
      end, "Stage hunk")
      map("v", "<leader>hr", function()
        gs.reset_hunk({ vim.fn.line("."), vim.fn.line("v") })
      end, "Reset hunk")

      map("n", "<leader>hS", gs.stage_buffer, "Stage buffer")
      map("n", "<leader>hR", gs.reset_buffer, "Reset buffer")

      map("n", "<leader>hu", gs.undo_stage_hunk, "Undo stage hunk")

      map("n", "<leader>hp", gs.preview_hunk, "Preview hunk")

      map("n", "<leader>hb", function()
        gs.blame_line({ full = true })
      end, "Blame line")
      map("n", "<leader>hB", gs.toggle_current_line_blame, "Toggle line blame")

      map("n", "<leader>hd", gs.diffthis, "Diff this")
      map("n", "<leader>hD", function()
        gs.diffthis("~")
      end, "Diff this ~")

      -- Text object
      map({ "o", "x" }, "ih", ":<C-U>Gitsigns select_hunk<CR>", "Gitsigns select hunk")
    end,
  },
}

