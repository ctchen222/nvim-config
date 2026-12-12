#!/usr/bin/env bash
# 在真實 nvim config 下對 repo 內追蹤的 JS/TS 檔逐一 :w，存檔後 git status 必須乾淨。
# 用法：save-noop-check.sh <repo> [pathspec...]   例：save-noop-check.sh ~/project/scpbackend lite django/templates
set -euo pipefail
repo=${1:?repo}; shift
cd "$repo"
[ -z "$(git status --porcelain --untracked-files=no -- "${@:-.}")" ] || { echo "要測的路徑有未 commit 的改動，先 commit/stash"; exit 2; }

list=$(mktemp); lua=$(mktemp).lua
git ls-files -- "${@:-.}" | grep -E '\.(jsx?|tsx?|mjs|cjs)$' > "$list"
cat > "$lua" <<EOF
local failed = 0
for file in io.lines("$list") do
  local ok, err = pcall(function()
    vim.cmd("edit " .. vim.fn.fnameescape(file))
    vim.cmd("write")
    vim.cmd("bwipeout")
  end)
  if not ok then failed = failed + 1; io.stderr:write("ERR " .. file .. ": " .. tostring(err) .. "\n") end
end
io.stderr:write("write errors: " .. failed .. "\n")
vim.cmd("qa!")
EOF
echo "saving $(wc -l < "$list") files in nvim..."
GIT_OPTIONAL_LOCKS=0 nvim --headless -c "luafile $lua" 2>&1 | grep -E '^(ERR|write errors)' || true
for _ in $(seq 20); do [ -e .git/index.lock ] || break; sleep 0.5; done
changed=$(git status --porcelain --untracked-files=no -- "${@:-.}")
rm -f "$list" "$lua"
if [ -z "$changed" ]; then echo "PASS: git status 乾淨"; else echo "FAIL: $(echo "$changed" | wc -l) 個檔案被存檔改動"; echo "$changed" | head -30; exit 1; fi
