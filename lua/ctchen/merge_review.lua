local api = vim.api
local M = {}

local function git(root, ...)
  return vim.system({ "git", "-C", root, ... }):wait()
end

local function contents(root, rev, path)
  local blob = git(root, "cat-file", "blob", rev .. ":" .. path)
  if blob.code ~= 0 then
    return { "[File absent or unavailable]" }
  end
  if blob.stdout:find("\0", 1, true) then
    return { "[Binary file]" }
  end
  return vim.split(blob.stdout:gsub("\n$", ""), "\n", { plain = true })
end

local function review(root, commit, tree, paths)
  vim.cmd("tabnew")
  local tab = api.nvim_get_current_tabpage()
  local panel = api.nvim_get_current_win()
  vim.cmd("rightbelow vsplit")
  local before = api.nvim_get_current_win()
  vim.cmd("rightbelow vsplit")
  local after = api.nvim_get_current_win()
  api.nvim_win_set_width(panel, math.min(36, math.floor(vim.o.columns / 4)))
  vim.wo[panel].winfixwidth = true
  vim.cmd("wincmd =")

  local function display(win, title, lines, ft)
    local buf = api.nvim_create_buf(false, true)
    vim.bo[buf].bufhidden = "wipe"
    api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].modifiable = false
    vim.bo[buf].readonly = true
    api.nvim_win_set_buf(win, buf)
    vim.wo[win].winbar = " " .. title:gsub("%%", "%%%%")
    vim.bo[buf].filetype = ft or ""
    vim.keymap.set("n", "q", function()
      if api.nvim_get_current_tabpage() == tab then
        vim.cmd("tabclose")
      end
    end, { buffer = buf })
    return buf
  end

  local list = display(panel, "Conflicts (" .. #paths .. ")", vim.tbl_map(vim.fn.strtrans, paths))
  vim.wo[panel].wrap = true
  vim.wo[panel].cursorline = true
  vim.wo[panel].number = false
  vim.wo[panel].relativenumber = false
  local function open()
    local path = paths[api.nvim_win_get_cursor(panel)[1]]
    local ft = vim.filetype.match({ filename = path })
    local name = vim.fn.strtrans(vim.fs.basename(path))
    for _, side in ipairs({ { before, tree, "Conflict" }, { after, commit, "Resolved " .. commit } }) do
      local win, rev, label = unpack(side)
      api.nvim_set_current_win(win)
      vim.cmd("diffoff")
      local buf = display(win, label .. "  " .. name, contents(root, rev, path), ft)
      vim.keymap.set("n", "<Tab>", function()
        api.nvim_set_current_win(panel)
      end, { buffer = buf, desc = "Focus conflict files" })
      vim.cmd("diffthis")
    end
    vim.cmd("diffupdate")
    api.nvim_set_current_win(before)
    vim.cmd("normal! gg")
    if vim.fn.search("^<<<<<<< ", "cW") == 0 then
      vim.cmd("silent! normal! ]c")
    end
    vim.cmd("normal! zvzz")
    vim.cmd("syncbind")
  end
  vim.keymap.set("n", "<CR>", open, { buffer = list, desc = "Show conflict resolution" })
  open()
  api.nvim_set_current_win(panel)
end

function M.open(root, commit)
  local result = git(root, "merge-tree", "--write-tree", "--name-only", "--no-messages", "-z",
    commit .. "^1", commit .. "^2")
  if result.code == 0 then
    return vim.notify("No conflicts when replaying " .. commit)
  elseif result.code ~= 1 then
    return vim.notify(result.stderr, vim.log.levels.ERROR)
  end
  local paths = vim.split(result.stdout, "\0", { plain = true, trimempty = true })
  local tree = table.remove(paths, 1)
  if #paths == 0 then
    return vim.notify("No conflict paths found for " .. commit)
  end
  review(root, commit, tree, paths)
end

function M.pick()
  local root = vim.fs.root(0, ".git") or vim.fs.root(vim.fn.getcwd(), ".git")
  if not root then
    return vim.notify("No Git repository found", vim.log.levels.WARN)
  end
  local actions = require("telescope.actions")
  require("telescope.pickers").new({}, {
    prompt_title = "Review merge conflicts",
    finder = require("telescope.finders").new_oneshot_job({
      "git", "-C", root, "log", "--merges", "--max-parents=2", "--oneline", "--no-color",
    }, {}),
    sorter = require("telescope.config").values.generic_sorter({}),
    attach_mappings = function()
      actions.select_default:replace(function(prompt)
        local entry = require("telescope.actions.state").get_selected_entry()
        if entry then
          local commit = entry.value:match("^%x+")
          actions.close(prompt)
          vim.schedule(function()
            M.open(root, commit)
          end)
        end
      end)
      return true
    end,
  }):find()
end

return M
