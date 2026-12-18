local function set_markdown_task_highlights()
  vim.api.nvim_set_hl(0, "MarkdownTaskTodoIcon", { fg = "#ff9e64", bold = true })
  vim.api.nvim_set_hl(0, "MarkdownTaskDoneIcon", { fg = "#9ece6a", bold = true })
  vim.api.nvim_set_hl(0, "MarkdownTaskDoneText", { fg = "#565f89", strikethrough = true })
  vim.api.nvim_set_hl(0, "MarkdownTaskWipIcon", { fg = "#e0af68", bold = true })
  vim.api.nvim_set_hl(0, "MarkdownTaskSkippedIcon", { fg = "#7aa2f7", bold = true })
  vim.api.nvim_set_hl(0, "MarkdownTaskSkippedText", { fg = "#565f89", strikethrough = true })
end

return {
  "MeanderingProgrammer/render-markdown.nvim",
  dependencies = {
    "nvim-treesitter/nvim-treesitter",
    "nvim-tree/nvim-web-devicons",
  },
  ft = { "markdown", "codecompanion" },
  cmd = "RenderMarkdown",
  keys = {
    { "<leader>mt", "<cmd>RenderMarkdown buf_toggle<cr>", desc = "Markdown: Toggle rendering" },
    { "<leader>ms", "<cmd>RenderMarkdown preview<cr>", desc = "Markdown: Toggle side preview" },
    { "<leader>mr", "<cmd>RenderMarkdown buf_enable<cr>", desc = "Markdown: Enable rendering" },
    { "<leader>mc", "<cmd>RenderMarkdown buf_disable<cr>", desc = "Markdown: Disable rendering" },
  },
  opts = {
    file_types = { "markdown", "codecompanion" },
    checkbox = {
      unchecked = { icon = "TODO", highlight = "MarkdownTaskTodoIcon" },
      checked = { icon = "DONE", highlight = "MarkdownTaskDoneIcon", scope_highlight = "MarkdownTaskDoneText" },
      custom = {
        wip = { raw = "[/]", rendered = "WIP", highlight = "MarkdownTaskWipIcon" },
        todo = {
          raw = "[-]",
          rendered = "SKIP",
          highlight = "MarkdownTaskSkippedIcon",
          scope_highlight = "MarkdownTaskSkippedText",
        },
      },
    },
    overrides = {
      filetype = {
        -- 閱讀（已渲染）時隱藏行號與拼字底線；進入 insert mode 編輯時恢復
        markdown = {
          win_options = {
            number = { default = true, rendered = false },
            relativenumber = { default = true, rendered = false },
            spell = { default = true, rendered = false },
          },
        },
      },
    },
  },
  config = function(_, opts)
    vim.treesitter.language.register("markdown", "codecompanion")
    require("render-markdown").setup(opts)
    set_markdown_task_highlights()

    local function configure_buffer(bufnr)
      local is_codecompanion = vim.bo[bufnr].filetype == "codecompanion"
      if is_codecompanion then
        vim.wo.spell = false
        vim.treesitter.start(bufnr, "markdown")
      end
      vim.wo.wrap = true
      vim.wo.linebreak = not is_codecompanion
      vim.wo.breakindent = not is_codecompanion
    end

    local group = vim.api.nvim_create_augroup("CtchenMarkdownView", { clear = true })

    vim.api.nvim_create_autocmd("ColorScheme", {
      group = group,
      callback = set_markdown_task_highlights,
    })

    vim.api.nvim_create_autocmd("FileType", {
      group = group,
      pattern = { "markdown", "codecompanion" },
      callback = function(args)
        configure_buffer(args.buf)
        if args.match == "codecompanion" then
          vim.keymap.set("n", "<leader>mw", function()
            vim.wo.wrap = not vim.wo.wrap
          end, { buffer = args.buf, desc = "Markdown: Toggle wrapping for wide tables" })
        end
      end,
    })

    if vim.tbl_contains({ "markdown", "codecompanion" }, vim.bo.filetype) then
      configure_buffer(0)
    end
  end,
}
