#!/usr/bin/env bash
# jsfmt 的驗收：在真實 nvim config 下存檔，檢查 (1) 重存不變 (2) 改一行只排那一段 (3) formatter 選擇。
# 用法：jsfmt-check.sh <repo> <已追蹤的 JS 檔> [新檔路徑]
set -uo pipefail
repo=${1:?repo}; tracked=${2:?tracked js file}; newfile=${3:-}
cd "$repo"
save() { GIT_OPTIONAL_LOCKS=0 nvim --headless -c "edit $1" -c write -c 'qa!' >/dev/null 2>&1; }
ok=0; bad=0; pass() { echo "PASS $*"; ok=$((ok+1)); }; fail() { echo "FAIL $*"; bad=$((bad+1)); }

if [ -n "$newfile" ]; then
  cp "$newfile" "$newfile.jsfmt-bak"; save "$newfile"; cp "$newfile" "$newfile.once"; save "$newfile"
  cmp -s "$newfile" "$newfile.once" && pass "新檔再存一次不變" || fail "新檔再存一次又變了"
  node --check "$newfile" && pass "新檔語法正確" || fail "新檔語法錯誤"
  rm -f "$newfile.once" "$newfile.jsfmt-bak"
fi

# 改既有檔一行（插入一個 2 空格、雙引號、無分號的寫法），存檔後只該有這一段 diff
cp "$tracked" "$tracked.jsfmt-bak"
line=$(grep -n '^    const ' "$tracked" | head -1 | cut -d: -f1)
sed -i '' "${line}a\\
  const probe = \"x\"
" "$tracked"
save "$tracked"
diff_body=$(git diff -U0 -- "$tracked" | grep -E '^[+-][^+-]')
echo "$diff_body"
[ "$(echo "$diff_body" | wc -l | tr -d ' ')" = 1 ] && echo "$diff_body" | grep -qx "+    const probe = 'x';" \
  && pass "改一行只排那一行，照檔案風格(4 空格、單引號、分號)" || fail "改一行影響超出範圍或風格不對"
mv "$tracked.jsfmt-bak" "$tracked"

for f in lite/src/app/App.tsx "$tracked"; do
  nvim --headless -c "edit $f" -c 'lua local r=require("conform").list_formatters_to_run(0); io.stdout:write((r[1] and r[1].name or "none") .. "\n")' -c 'qa!' 2>/dev/null | tail -1 | sed "s|^|formatter[$f] = |"
done
echo "== $ok pass, $bad fail"; [ $bad = 0 ]
